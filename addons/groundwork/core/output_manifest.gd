@tool
extends RefCounted
## Per-import ownership record. Paths in the JSON are lookup keys only:
## never construct a deletion target from a path read from the manifest.

const FILE_NAME := ".groundwork-files.json"
const LAYERS := ["terrain", "buildings", "roads", "water"]

var _folder: String
var _previous := {}


func _init(folder: String) -> void:
	_folder = folder


## Check all destinations before the first write. A missing manifest grants
## no ownership, including when upgrading an import made by an older version.
func can_write(targets: PackedStringArray, result: GwImportResult) -> bool:
	var manifest := _folder.path_join(FILE_NAME)
	var output := DirAccess.open(_folder)
	if output != null:
		for name in LAYERS + [FILE_NAME]:
			if output.is_link(name):
				return _conflict(_folder.path_join(name), result)
	if DirAccess.dir_exists_absolute(manifest):
		return _conflict(manifest, result)
	if FileAccess.file_exists(manifest):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(manifest)) != OK:
			return _conflict(manifest, result)
		var data: Variant = json.data
		if (
			not data is Dictionary
			or typeof(data.get("version")) not in [TYPE_INT, TYPE_FLOAT]
			or data.get("version") != 1.0
			or not data.get("files") is Dictionary
		):
			return _conflict(manifest, result)
		_previous = data["files"]
	for key in targets:
		var path := _folder.path_join(key)
		if (
			output != null
			and (output.is_link(key) or (key.ends_with(".png") and output.is_link(key + ".import")))
		):
			return _conflict(path, result)
		if (
			key.ends_with(".png")
			and not FileAccess.file_exists(path)
			and FileAccess.file_exists(path + ".import")
		):
			return _conflict(path + ".import", result)
		if DirAccess.dir_exists_absolute(path):
			return _conflict(path, result)
		if FileAccess.file_exists(path) and not _unchanged(key, path):
			return _conflict(path, result)
	return true


func _unchanged(key: String, path: String) -> bool:
	var digest: Variant = _previous.get(key)
	return digest is String and not digest.is_empty() and FileAccess.get_sha256(path) == digest


static func _conflict(path: String, result: GwImportResult) -> bool:
	result.fail(
		GwImportResult.ErrorCode.OUTPUT_EXISTS,
		"Cannot verify ownership of %s (modified or untracked). Choose a new import name." % path
	)
	return false


## Only a successful scene save replaces the ownership record. If we cannot
## persist it, leave all prior files alone and warn the caller.
func finish(result: GwImportResult) -> void:
	var current := {}
	var prefix := _folder + "/"
	for path in result.files:
		var key := path.trim_prefix(prefix)
		if key.ends_with("_material.tres"):
			continue
		var digest := FileAccess.get_sha256(path)
		if digest.is_empty():
			result.warnings.append("Could not fingerprint %s. Skipping cleanup." % path)
			return
		current[key] = digest
		if path.ends_with(".png") and FileAccess.file_exists(path + ".import"):
			var sidecar := key + ".import"
			# Do not adopt edits to the user's texture import settings.
			if not _previous.has(key) or _unchanged(sidecar, path + ".import"):
				current[sidecar] = FileAccess.get_sha256(path + ".import")
	var path := _folder.path_join(FILE_NAME)
	var json := JSON.stringify({"version": 1, "files": current}, "\t")
	var temp := path + ".%d-%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()]
	if FileAccess.file_exists(temp):
		result.warnings.append("Cannot create %s. Skipping cleanup." % temp)
		return
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file != null:
		file.store_string(json)
		file.close()
	if (
		file == null
		or FileAccess.get_file_as_string(temp) != json
		or DirAccess.rename_absolute(temp, path) != OK
	):
		if file != null:
			DirAccess.remove_absolute(temp)
		result.warnings.append("Could not write %s. Skipping cleanup." % path)
		return
	result.files.append(path)
	for layer: String in LAYERS:
		_clean_layer(layer, current, result)


func _clean_layer(layer: String, current: Dictionary, result: GwImportResult) -> void:
	var parent := DirAccess.open(_folder)
	if parent == null or parent.is_link(layer):
		return
	var dir := DirAccess.open(_folder.path_join(layer))
	if dir == null:
		return
	for name in dir.get_files():
		var key := layer.path_join(name)
		if current.has(key) or not _previous.has(key) or name.ends_with(".import"):
			continue
		if name.get_extension() not in ["mesh", "res", "png"] or dir.is_link(name):
			continue
		var path := _folder.path_join(key)
		if name.ends_with(".png") and dir.is_link(name + ".import"):
			continue
		var has_settings := name.ends_with(".png") and FileAccess.file_exists(path + ".import")
		if (
			not _unchanged(key, path)
			or (has_settings and not _unchanged(key + ".import", path + ".import"))
		):
			result.warnings.append("Kept edited file: %s" % path)
			continue
		if dir.remove(name) != OK:
			result.warnings.append("Could not remove %s." % path)
		elif has_settings and dir.remove(name + ".import") != OK:
			result.warnings.append("Could not remove %s.import." % path)
