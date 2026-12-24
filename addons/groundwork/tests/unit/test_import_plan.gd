extends GdUnitTestSuite


static func _provider(kind: GwTileProvider.Kind, max_zoom: int = 15) -> GwTileProvider:
	var p := GwTileProvider.new()
	p.id = "test_%d" % kind
	p.kind = kind
	p.url_template = "user://nowhere/{z}/{x}/{y}.png"
	p.max_zoom = max_zoom
	p.decoder = (
		GwTileProvider.Decoder.TERRARIUM
		if kind == GwTileProvider.Kind.ELEVATION
		else GwTileProvider.Decoder.NONE
	)
	return p


static func _request(size_m: float = 2000.0, lat: float = 35.36) -> GwImportRequest:
	var req := GwImportRequest.new()
	req.import_name = "plan_test"
	req.bbox = GwGeoBBox.from_center_size(lat, 138.73, size_m, size_m)
	req.elevation_provider = _provider(GwTileProvider.Kind.ELEVATION)
	return req


func test_valid_plan() -> void:
	var plan := GwImportPlan.from_request(_request())
	assert_bool(plan.is_valid()).is_true()
	assert_int(plan.elevation_zoom).is_equal(14)
	assert_int(plan.grid_width).is_equal(plan.elevation_tiles.size.x * 256)
	assert_float(plan.cell_size_m).is_equal_approx(GwTileMath.ground_resolution(35.36, 14), 0.01)
	assert_int(plan.triangle_count).is_equal(2 * (plan.grid_width - 1) * (plan.grid_height - 1))
	assert_int(plan.imagery_zoom).is_equal(-1)


func test_wrong_provider_roles() -> void:
	var req := _request()
	req.imagery_provider = GwProviderRegistry.find("osm_standard")
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	req.imagery_provider = null
	req.elevation_provider.kind = GwTileProvider.Kind.IMAGERY
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	req = _request()
	req.include_water = true
	req.osm_provider = _provider(GwTileProvider.Kind.IMAGERY)
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()


func test_basemap_alias_rejected_by_both_builders() -> void:
	var req := _request()
	req.imagery_provider = _provider(GwTileProvider.Kind.IMAGERY)
	req.imagery_provider.url_template = "https://A.Tile.OpenStreetMap.org.:443/{z}/{x}/{y}.png"
	var result := await GwWorldBuilder.new().build(req)
	assert_int(result.error_code).is_equal(GwImportResult.ErrorCode.INVALID_REQUEST)
	result = GwImportResult.new()
	assert_object(await GwWorldBuilder.new().build_nodes(req, result)).is_null()
	assert_int(result.error_code).is_equal(GwImportResult.ErrorCode.INVALID_REQUEST)
	req.imagery_provider.url_template = "https://tile.openstreetmap.org.example.org/tiles"
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_true()


func test_bbox_samples_inside_grid() -> void:
	var plan := GwImportPlan.from_request(_request(3000.0))
	var cells := plan.bbox_samples()
	var raw := Rect2i(0, 0, plan.elevation_tiles.size.x * 256, plan.elevation_tiles.size.y * 256)
	assert_bool(raw.encloses(cells)).is_true()
	# ~3 km at ~7.8 m per sample.
	assert_int(cells.size.x).is_between(380, 390)


func test_grid_covers_bbox() -> void:
	var req := _request(3000.0)
	var plan := GwImportPlan.from_request(req)
	var g := plan.create_geo_reference()
	var sw := g.to_local(req.bbox.south, req.bbox.west)
	var ne := g.to_local(req.bbox.north, req.bbox.east)
	var extent := Vector2(plan.grid_width - 1, plan.grid_height - 1) * plan.cell_size_m
	assert_float(plan.grid_origin.x).is_less_equal(sw.x)
	assert_float(plan.grid_origin.y).is_less_equal(ne.z)
	assert_float(plan.grid_origin.x + extent.x).is_greater_equal(ne.x)
	assert_float(plan.grid_origin.y + extent.y).is_greater_equal(sw.z)


func test_output_must_stay_in_project() -> void:
	var req := _request()
	for path in [
		"res://../testonly",
		"res://geo/../test",
		"res://geo\\..\\test",
		"res:///tmp",
		"res://a//b",
		"res://./geo",
		"res://user://geo"
	]:
		req.output_dir = path
		assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	for path in ["res://", "res://geo/maps/", "res://地形"]:
		req.output_dir = path
		assert_bool(GwImportPlan.from_request(req).is_valid()).is_true()
	for name in [".", "..", "../other", ".. ", "a/b", "a\\b"]:
		req.import_name = name
		assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()


func test_output_symlink_ancestor() -> void:
	var req := _request()
	var link := "res://.gw_link_%s" % Time.get_ticks_usec()
	var absolute := ProjectSettings.globalize_path(link)
	if (
		DirAccess.open("res://").create_link(ProjectSettings.globalize_path("user://"), absolute)
		!= OK
	):
		return  # Link creation requires privileges on some platforms.
	req.output_dir = link + "/nested"
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	req.output_dir = "res://"
	req.import_name = link.get_file()
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	assert_int(DirAccess.remove_absolute(absolute)).is_equal(OK)


func test_errors() -> void:
	var req := _request()
	req.bbox = null
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()

	req = _request()
	req.import_name = "bad/name"
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()

	req = _request()
	req.output_dir = "user://geo"
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()

	req = _request(60000.0)
	var plan := GwImportPlan.from_request(req)
	assert_bool(plan.is_valid()).is_false()
	assert_str(plan.errors[0]).contains("limit")


func test_warnings() -> void:
	var req := _request(25000.0)
	req.mesh_decimation = 2
	var plan := GwImportPlan.from_request(req)
	assert_bool(plan.is_valid()).is_true()
	assert_bool(plan.warnings.size() > 0).is_true()
	var high := GwImportPlan.from_request(_request(2000.0, 65.0))
	var warned := Array(high.warnings).any(func(w: String) -> bool: return w.contains("Latitude"))
	assert_bool(warned).is_true()


func test_coverage() -> void:
	var req := _request()
	req.elevation_provider.coverage_bbox = Vector4(0, 0, 10, 10)
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	req.elevation_provider.coverage_bbox = Vector4(20, 122, 46, 154)
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_true()


func test_api_key_required() -> void:
	var req := _request()
	req.elevation_provider.requires_api_key = true
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_false()
	var keys := {req.elevation_provider.id: "k"}
	assert_bool(GwImportPlan.from_request(req, keys).is_valid()).is_true()


func test_gsi_aerial_zoom_and_credits() -> void:
	var req := GwTerrainLoader.request_around(
		35.6595, 139.7005, 1000, "terrarium_aws", "gsi_seamlessphoto"
	)
	req.target_resolution_m = 100
	var plan := GwImportPlan.from_request(req)
	assert_int(plan.imagery_zoom).is_equal(14)
	assert_str(req.imagery_provider.attribution_short).contains("Axelspace")
	assert_str(GwProviderRegistry.find("gsi_pale").attribution).contains("VMAP0")
	req.target_resolution_m = 500
	req.elevation_provider = _provider(GwTileProvider.Kind.ELEVATION, 7)
	plan = GwImportPlan.from_request(req)
	assert_int(plan.remote_tile_count()).is_greater(GwImportPlan.MAX_TILES)
	assert_bool(plan.is_valid()).is_false()


func test_imagery_zoom_and_tiles() -> void:
	var req := _request()
	req.imagery_provider = _provider(GwTileProvider.Kind.IMAGERY, 18)
	req.imagery_zoom_offset = 2
	var plan := GwImportPlan.from_request(req)
	assert_int(plan.imagery_zoom).is_equal(16)
	# 4x the elevation tiles per side, minus the half-pixel border at most.
	assert_int(plan.imagery_tiles.size.x).is_between(
		plan.elevation_tiles.size.x * 4 - 1, plan.elevation_tiles.size.x * 4
	)
	req.imagery_provider.max_zoom = 15
	assert_int(GwImportPlan.from_request(req).imagery_zoom).is_equal(15)


func test_decimation() -> void:
	var req := _request()
	req.mesh_decimation = 2
	var plan := GwImportPlan.from_request(req)
	assert_int(plan.grid_width).is_equal(plan.elevation_tiles.size.x * 128 + 1)
	# The decimated grid reaches at least as far as the full one.
	var extent := (plan.grid_width - 1) * plan.cell_size_m
	var full := (plan.elevation_tiles.size.x * 256 - 1) * plan.cell_size_m / 2.0
	assert_float(extent).is_greater_equal(full)
	assert_float(plan.cell_size_m).is_equal_approx(
		GwTileMath.ground_resolution(35.36, 14) * 2, 0.02
	)


func test_osm_area_limit() -> void:
	var req := _request(6000.0)
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_true()
	req.include_buildings = true
	var plan := GwImportPlan.from_request(req)
	assert_bool(plan.is_valid()).is_false()
	assert_str(plan.errors[0]).contains("km²")
	req.bbox = GwGeoBBox.from_center_size(35.36, 138.73, 4000.0, 4000.0)
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_true()


func test_osm_endpoints_order() -> void:
	var req := _request()
	req.include_roads = true
	var custom := _provider(GwTileProvider.Kind.VECTOR)
	custom.id = "custom_overpass"
	req.osm_provider = custom
	req.osm_use_fallbacks = false
	assert_int(GwImportPlan.from_request(req).osm_endpoints().size()).is_equal(1)
	req.osm_use_fallbacks = true
	var endpoints := GwImportPlan.from_request(req).osm_endpoints()
	assert_str(endpoints[0].id).is_equal("custom_overpass")
	assert_int(endpoints.size()).is_equal(1)
	req.osm_fallback_provider = GwProviderRegistry.find("overpass_main")
	assert_int(GwImportPlan.from_request(req).osm_endpoints().size()).is_equal(2)
	req.osm_use_fallbacks = false
	req.osm_provider = null
	assert_int(GwImportPlan.from_request(req).osm_endpoints().size()).is_equal(1)


func test_512_px_elevation_provider() -> void:
	var req := _request(3000.0)
	req.elevation_provider.tile_size = 512
	var plan := GwImportPlan.from_request(req)
	# 10 m target: z13 at 512 px (~3.9 m at 35°N, the closest on a log scale is z13).
	assert_int(plan.elevation_zoom).is_equal(13)
	assert_int(plan.grid_width).is_equal(plan.elevation_tiles.size.x * 512)
	assert_float(plan.cell_size_m).is_equal_approx(
		GwTileMath.ground_resolution(35.36, 13, 512), 0.01
	)
	var g := plan.create_geo_reference()
	var sw := g.to_local(req.bbox.south, req.bbox.west)
	assert_float(plan.grid_origin.x).is_less_equal(sw.x)


func test_tile_limit() -> void:
	var req := _request(25000.0)
	req.imagery_provider = _provider(GwTileProvider.Kind.IMAGERY, 18)
	req.imagery_zoom_offset = 3
	# Isolate server limits from the independent terrain memory budget.
	req.terrain_budget_mib = 16384
	# Local providers (files) put no load on a server and are not limited.
	assert_bool(GwImportPlan.from_request(req).is_valid()).is_true()
	req.imagery_provider.url_template = "https://example.invalid/{z}/{x}/{y}.png"
	var plan := GwImportPlan.from_request(req)
	assert_int(plan.remote_tile_count()).is_greater(GwImportPlan.MAX_TILES)
	assert_bool(plan.is_valid()).is_false()
	assert_str(plan.errors[0]).contains("tiles")
	req.imagery_zoom_offset = 2
	plan = GwImportPlan.from_request(req)
	assert_int(plan.remote_tile_count()).is_between(
		GwImportPlan.WARN_TILES + 1, GwImportPlan.MAX_TILES
	)
	assert_bool(plan.is_valid()).is_true()
	var warned := Array(plan.warnings).any(func(w: String) -> bool: return w.contains("tiles"))
	assert_bool(warned).is_true()


func test_memory_budget_catches_large_dem_before_fetch() -> void:
	var req := _request(14500.0)
	req.bbox = GwGeoBBox.from_center_size(35.6595, 139.7005, 14500.0, 14500.0)
	req.elevation_provider = _provider(GwTileProvider.Kind.ELEVATION, 17)
	req.target_resolution_m = 1.0
	var plan := GwImportPlan.from_request(req)
	assert_bool(plan.is_valid()).is_false()
	assert_str(" ".join(plan.errors)).contains("MiB")
	assert_int(plan.estimated_mesh_bytes).is_greater(15000000000)
	req = _request()
	plan = GwImportPlan.from_request(req)
	assert_int(plan.estimated_collision_bytes).is_greater(0)
	assert_int(plan.estimated_lod_bytes).is_greater(0)
	req.terrain_budget_mib = 1
	req.imagery_provider = _provider(GwTileProvider.Kind.IMAGERY, 18)
	plan = GwImportPlan.from_request(req)
	assert_int(plan.estimated_imagery_bytes).is_greater(0)
	assert_bool(plan.is_valid()).is_false()


func test_exhausted_tile_budget_still_serves_cache() -> void:
	var p := _provider(GwTileProvider.Kind.IMAGERY)
	p.url_template = "https://example.invalid/{z}/{x}/{y}"
	var cache := GwTileCache.new("user://test_import_budget")
	cache.store(p, Vector3i.ZERO, PackedByteArray([1]))
	var fetcher := GwTileFetcher.new(null, cache)
	fetcher.remote_limit = 0
	var tiles: Array[Vector3i] = [Vector3i.ZERO, Vector3i.ONE]
	var response := await fetcher.fetch_tiles(p, tiles)
	assert_int(response["failed"].size()).is_equal(1)
	assert_int(response["data"].size()).is_equal(1)
	assert_int(fetcher.remote_skipped).is_equal(1)
	assert_int(fetcher.remote_started).is_equal(0)
	fetcher.dispose()
	cache.clear()
