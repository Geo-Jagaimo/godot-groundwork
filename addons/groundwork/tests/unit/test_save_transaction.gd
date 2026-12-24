extends GdUnitTestSuite

const Fixtures := preload("res://addons/groundwork/tests/unit/test_world_builder.gd")


class FailAfterWrite:
	extends GwWorldBuilder

	var fail_at := ".tscn"

	func save_resource(
		res: Resource, path: String, result: GwImportResult, take_path: bool = true
	) -> bool:
		if not super.save_resource(res, path, result, take_path):
			return false
		if path.ends_with(fail_at):
			result.fail(GwImportResult.ErrorCode.SAVE_FAILED, "Injected failure at " + path)
			return false
		return true


func before() -> void:
	Fixtures._write_elevation_tiles()
	var plan := GwImportPlan.from_request(Fixtures._osm_request("probe"))
	Fixtures._write_overpass_fixture(plan.create_geo_reference())


func after() -> void:
	Fixtures._remove_recursive(Fixtures.OUTPUT_DIR)
	Fixtures._remove_recursive(Fixtures.TILE_ROOT)


func test_save_progress_cannot_redirect_scene() -> void:
	var req := Fixtures._request("fixed_destination")
	req.imagery_provider = null
	var expected := req.get_scene_path()
	var builder := GwWorldBuilder.new()
	builder.progress.connect(
		func(stage: String, _done: int, _total: int) -> void:
			if stage == "save":
				req.import_name = "other"
	)
	var result := await builder.build(req)
	assert_str(req.import_name).is_equal("other")
	assert_bool(result.ok).is_true()
	assert_str(result.scene_path).is_equal(expected)
	assert_bool(FileAccess.file_exists(expected)).is_true()


func test_late_failure_restores_files_and_cached_resources() -> void:
	var req := Fixtures._osm_request("rollback")
	req.imagery_provider = null
	req.mesh_decimation = 2
	req.include_roads = true
	var first := await GwWorldBuilder.new().build(req)
	assert_bool(first.ok).is_true()
	var folder := first.output_folder
	var original := {}
	for path in first.files:
		original[path] = FileAccess.get_sha256(path)
	var packed := load(first.scene_path) as PackedScene
	var hf_path := folder.path_join("heightfield.res")
	var hf := load(hf_path) as GwHeightfield
	var material := folder.path_join("roads/residential_material.tres")
	var before := FileAccess.get_sha256(material)
	req.mesh_decimation = 1
	req.include_water = true
	req.include_buildings = true
	req.overwrite = true
	var failed := await FailAfterWrite.new().build(req)
	assert_bool(failed.ok).is_false()
	assert_str(failed.error_message).contains("Injected failure")
	assert_bool(failed.files.is_empty()).is_true()
	for path: String in original:
		assert_str(FileAccess.get_sha256(path)).override_failure_message(path).is_equal(
			original[path]
		)
	assert_str(FileAccess.get_sha256(material)).is_equal(before)
	assert_bool(DirAccess.dir_exists_absolute(folder.path_join("water"))).is_false()
	assert_bool(FileAccess.file_exists(folder.path_join("terrain/chunk_003_003.mesh"))).is_false()
	assert_object(load(first.scene_path)).is_same(packed)
	assert_object(load(hf_path)).is_same(hf)
	assert_str(hf.resource_path).is_equal(hf_path)
	var restored := (
		ResourceLoader.load(first.scene_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		as PackedScene
	)
	var scene := auto_free(restored.instantiate()) as GwSceneRoot
	assert_int(scene.heightfield.width).is_equal(257)
	assert_object(scene.get_node_or_null("Roads/Residential")).is_not_null()
	assert_object(scene.get_node_or_null("Water")).is_null()
	assert_bool((await GwWorldBuilder.new().build(req)).ok).is_true()
	_assert_no_backups(folder)


func test_failed_first_import_allows_a_clean_retry() -> void:
	var req := Fixtures._request("initial")
	req.imagery_provider = null
	var builder := FailAfterWrite.new()
	builder.fail_at = "chunk_000_000.mesh"
	var failed := await builder.build(req)
	assert_int(failed.error_code).is_equal(GwImportResult.ErrorCode.SAVE_FAILED)
	assert_bool(DirAccess.dir_exists_absolute(req.get_output_folder())).is_false()
	assert_bool((await GwWorldBuilder.new().build(req)).ok).is_true()


func test_rollback_restores_png_and_import_settings() -> void:
	var result := GwImportResult.new()
	result.output_folder = Fixtures.OUTPUT_DIR.path_join("textures")
	var dir := result.output_folder.path_join("terrain")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("chunk_000_000.png")
	var transaction := GwWorldBuilder.SaveTransaction.new(result)
	for file: String in [path, path + ".import"]:
		FileAccess.open(file, FileAccess.WRITE).store_string("before")
		assert_bool(transaction.protect(file)).is_true()
		FileAccess.open(file, FileAccess.WRITE).store_string("after")
		assert_bool(transaction.protect(file)).is_true()
	var images := transaction.rollback()
	assert_bool(images.has(path)).is_true()
	assert_str(FileAccess.get_file_as_string(path)).is_equal("before")
	assert_str(FileAccess.get_file_as_string(path + ".import")).is_equal("before")
	_assert_no_backups(result.output_folder)


func _assert_no_backups(folder: String) -> void:
	var dir := DirAccess.open(folder)
	dir.include_hidden = true
	for name in dir.get_directories():
		assert_bool(name.begins_with(".groundwork-backup-")).is_false()
