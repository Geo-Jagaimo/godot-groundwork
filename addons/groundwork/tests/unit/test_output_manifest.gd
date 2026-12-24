extends GdUnitTestSuite

const Fixtures := preload("res://addons/groundwork/tests/unit/test_world_builder.gd")


func before() -> void:
	Fixtures._write_elevation_tiles()
	var plan := GwImportPlan.from_request(Fixtures._osm_request("probe"))
	Fixtures._write_overpass_fixture(plan.create_geo_reference())


func after() -> void:
	Fixtures._remove_recursive(Fixtures.OUTPUT_DIR)
	Fixtures._remove_recursive(Fixtures.TILE_ROOT)


func test_cleanup_only_removes_unchanged_owned_files() -> void:
	var req := Fixtures._osm_request("ownership")
	req.imagery_provider = null
	req.include_roads = true
	req.include_buildings = true
	req.include_water = true
	var first := await GwWorldBuilder.new().build(req)
	assert_bool(first.ok).is_true()
	var folder := first.output_folder
	var manual := [
		"terrain/chunk_notes.txt",
		"terrain/chunk_099_099.mesh",
		"buildings/chunk_manual.tres",
		"roads/custom.mesh",
		"water/special.mesh",
		"terrain/chunk_003_003.mesh"
	]
	for f: String in manual:
		FileAccess.open(folder.path_join(f), FileAccess.WRITE).store_string("user data")
	req.overwrite = true
	req.chunk_size = 256
	req.include_buildings = false
	req.include_roads = false
	req.include_water = false
	var second := await GwWorldBuilder.new().build(req)
	assert_bool(second.ok).override_failure_message(second.error_message).is_true()
	for f: String in manual:
		assert_str(FileAccess.get_file_as_string(folder.path_join(f))).is_equal("user data")
	for f: String in ["terrain/chunk_003_002.mesh", "roads/residential.mesh", "water/water.mesh"]:
		assert_bool(FileAccess.file_exists(folder.path_join(f))).is_false()
	(
		assert_bool(FileAccess.file_exists(folder.path_join("roads/residential_material.tres")))
		. is_true()
	)
	var saved := load(folder.path_join("import_request.tres")) as GwImportRequest
	assert_bool(saved.overwrite).is_false()


func test_conflicting_output_aborts_before_first_write() -> void:
	var req := Fixtures._request("conflict")
	req.imagery_provider = null
	var first := await GwWorldBuilder.new().build(req)
	assert_bool(first.ok).is_true()
	var folder := first.output_folder
	var path := folder.path_join("terrain/chunk_000_000.mesh")
	FileAccess.open(path, FileAccess.WRITE).store_string("edited")
	var before := FileAccess.get_sha256(folder.path_join("heightfield.res"))
	req.overwrite = true
	req.mesh_decimation = 2
	var failed := await GwWorldBuilder.new().build(req)
	assert_int(failed.error_code).is_equal(GwImportResult.ErrorCode.OUTPUT_EXISTS)
	assert_str(FileAccess.get_file_as_string(path)).is_equal("edited")
	assert_str(FileAccess.get_sha256(folder.path_join("heightfield.res"))).is_equal(before)


func test_missing_or_broken_manifest_does_not_authorize_overwrite() -> void:
	var req := Fixtures._request("untracked")
	req.imagery_provider = null
	req.overwrite = true
	var folder := req.get_output_folder()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("georef.tres")
	FileAccess.open(path, FileAccess.WRITE).store_string("untracked")
	for i in 2:
		if i == 1:
			(
				FileAccess
				. open(folder.path_join(".groundwork-files.json"), FileAccess.WRITE)
				. store_string("{")
			)
		var result := await GwWorldBuilder.new().build(req)
		assert_int(result.error_code).is_equal(GwImportResult.ErrorCode.OUTPUT_EXISTS)
		assert_str(FileAccess.get_file_as_string(path)).is_equal("untracked")
		assert_bool(FileAccess.file_exists(folder.path_join("heightfield.res"))).is_false()


func test_stale_files_keep_import_settings() -> void:
	var folder := Fixtures.OUTPUT_DIR.path_join("stale")
	DirAccess.make_dir_recursive_absolute(folder.path_join("terrain"))
	var first := GwImportResult.new()
	first.output_folder = folder
	for i in 3:
		var path := folder.path_join("terrain/chunk_00%d_000.png" % i)
		FileAccess.open(path, FileAccess.WRITE).store_string("image")
		FileAccess.open(path + ".import", FileAccess.WRITE).store_string("settings")
		first.files.append(path)
	var manifest := GwWorldBuilder.OutputManifest.new(folder)
	manifest.finish(first)
	var edited := first.files[2] + ".import"
	FileAccess.open(edited, FileAccess.WRITE).store_string("edited")
	var second := GwImportResult.new()
	second.output_folder = folder
	second.files.append(first.files[0])
	var next := GwWorldBuilder.OutputManifest.new(folder)
	assert_bool(next.can_write(PackedStringArray(), second)).is_true()
	next.finish(second)
	assert_bool(FileAccess.file_exists(first.files[0] + ".import")).is_true()
	assert_bool(FileAccess.file_exists(first.files[1])).is_false()
	assert_bool(FileAccess.file_exists(first.files[1] + ".import")).is_false()
	assert_str(FileAccess.get_file_as_string(edited)).is_equal("edited")
