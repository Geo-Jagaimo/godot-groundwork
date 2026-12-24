@tool
class_name GwSceneRoot
extends Node3D
## Root of a generated scene. Converts between geographic and scene coordinates.
##
## "Local" means relative to this node. Use the [code]*_global[/code] variants
## when the scene has been moved, rotated or instanced somewhere else.
## (Named [code]geo_to_local[/code] rather than [code]to_local[/code] because
## [method Node3D.to_local] already exists.)

@export var geo_reference: GwGeoReference
@export var heightfield: GwHeightfield


func _ready() -> void:
	if Engine.is_editor_hint() or not has_node("Attribution/Label") or get_attribution().is_empty():
		return
	var button := Button.new()
	button.name = "Credits"
	button.text = "Map credits"
	get_node("Attribution").add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	button.position -= Vector2(8, 32)
	button.pressed.connect(_show_credits)


func _show_credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Map credits"
	var details := RichTextLabel.new()
	details.selection_enabled = true
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var content := get_attribution()
	var offset := 0
	# Parse only HTTPS links. The remaining provider-supplied text is literal.
	for hit in RegEx.create_from_string("https://[^\\s)]+").search_all(content):
		details.add_text(content.substr(offset, hit.get_start() - offset))
		details.push_meta(hit.get_string())
		details.add_text(hit.get_string())
		details.pop()
		offset = hit.get_end()
	details.add_text(content.substr(offset))
	details.meta_clicked.connect(func(url: String) -> void: OS.shell_open(url))
	dialog.add_child(details)
	add_child(dialog)
	dialog.visibility_changed.connect(
		func() -> void:
			if not dialog.visible:
				dialog.queue_free()
	)
	dialog.popup_centered_clamped(Vector2i(600, 400), 0.9)


## Position of a geographic point in this node's space. When
## [param elevation] is NAN the terrain height at that point is used.
func geo_to_local(lat: float, lon: float, elevation: float = NAN) -> Vector3:
	var p := geo_reference.to_local(lat, lon, 0.0)
	p.y = sample_elevation(Vector2(p.x, p.z)) if is_nan(elevation) else elevation
	return p


## [lat, lon] of a point in this node's space.
func local_to_geo(local: Vector3) -> PackedFloat64Array:
	return geo_reference.to_geo(local)


func geo_to_global(lat: float, lon: float, elevation: float = NAN) -> Vector3:
	return global_transform * geo_to_local(lat, lon, elevation)


func global_to_geo(global_point: Vector3) -> PackedFloat64Array:
	return local_to_geo(global_transform.affine_inverse() * global_point)


## Terrain elevation at a local XZ position (NAN without a heightfield).
func sample_elevation(local_xz: Vector2) -> float:
	if heightfield == null:
		return NAN
	return heightfield.sample(local_xz)


func get_attribution() -> String:
	return geo_reference.attribution if geo_reference != null else ""
