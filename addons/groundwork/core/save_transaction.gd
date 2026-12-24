@tool
extends RefCounted
## Undo a failed save without changing the final resource paths recorded in
## .tscn, .tres and editor import files. Back up only files about to be written.

var _backup_dir := ""
var _backups := {}
var _cached := {}
var _new_dirs: Array[String] = []
var _result: GwImportResult


func _init(result: GwImportResult) -> void:
	_result = result
	var folder := result.output_folder
	for subdir in ["", "terrain", "buildings", "roads", "water"]:
		var path := folder if subdir == "" else folder.path_join(subdir)
		if not DirAccess.dir_exists_absolute(path):
			_new_dirs.push_front(path)


## Called before any operation that might truncate a file, even on error.
func protect(path: String) -> bool:
	if _backups.has(path):
		return true
	var copy := ""
	if FileAccess.file_exists(path):
		if _backup_dir.is_empty():
			var name := ".groundwork-backup-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
			var dir := _result.output_folder.path_join(name)
			if DirAccess.make_dir_absolute(dir) != OK:
				return _fail(path)
			_backup_dir = dir
		copy = _backup_dir.path_join(str(_backups.size()))
		var err := DirAccess.copy_absolute(path, copy)
		var digest := FileAccess.get_sha256(copy) if err == OK else ""
		if digest.is_empty() or digest != FileAccess.get_sha256(path):
			if FileAccess.file_exists(copy):
				DirAccess.remove_absolute(copy)
			return _fail(path)
	_backups[path] = copy
	if ResourceLoader.has_cached(path):
		_cached[path] = ResourceLoader.load(path)
	return true


func _fail(path: String) -> bool:
	_result.fail(GwImportResult.ErrorCode.SAVE_FAILED, "Could not back up %s." % path)
	return false


func commit() -> void:
	for copy: String in _backups.values():
		if not copy.is_empty() and DirAccess.remove_absolute(copy) != OK:
			_result.warnings.append("Could not remove backup %s." % copy)
	_remove_backup_dir()


## Rename on the same filesystem so restoration works even if the disk filled
## up during the save. Never discard a backup if restoration itself fails.
func rollback() -> PackedStringArray:
	var images := PackedStringArray()
	var paths := _backups.keys()
	paths.reverse()
	for path: String in paths:
		var copy: String = _backups[path]
		if copy.is_empty():
			if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
				_result.warnings.append("Could not remove new file %s." % path)
		elif DirAccess.rename_absolute(copy, path) != OK:
			_result.warnings.append("Could not restore %s. Backup retained at %s." % [path, copy])
		elif path.ends_with(".png"):
			images.append(path)
		_restore_cache(path)
	_remove_backup_dir()
	# remove_absolute only removes empty directories.
	for path in _new_dirs:
		if DirAccess.dir_exists_absolute(path):
			DirAccess.remove_absolute(path)
	_result.files.clear()
	_result.scene_path = ""
	return images


func _restore_cache(path: String) -> void:
	# take_over_path evicts the old resource even when it is still in an
	# open scene. Give that exact instance its path back on rollback.
	var original: Resource = _cached.get(path)
	if original != null:
		original.take_over_path(path)
	elif ResourceLoader.has_cached(path):
		var current := ResourceLoader.load(path)
		if current != null:
			current.resource_path = ""


func _remove_backup_dir() -> void:
	if not _backup_dir.is_empty() and DirAccess.remove_absolute(_backup_dir) != OK:
		_result.warnings.append("Backups remain in %s." % _backup_dir)
