extends Node3D
## Abandoned palace ruins (Drekavac forest). Runtime set-up only: distance culling for
## imported decoration, and the readable notes report to the quest.

@export var decoration_visibility_end := 55.0
@export var small_prop_visibility_end := 28.0
@export var vegetation_visibility_end := 45.0


var _base_ranges := {}
var _detail_scale := 1.0


func _ready() -> void:
	add_to_group(&"detail_distance_listener")
	_cull(get_node_or_null("Furniture"), decoration_visibility_end)
	_cull(get_node_or_null("Decorations"), small_prop_visibility_end)
	_cull(get_node_or_null("Vegetation"), vegetation_visibility_end)
	_cull(get_node_or_null("QuestItems"), small_prop_visibility_end)
	for readable in find_children("*", "StaticBody3D", true, false):
		if readable.has_signal("read"):
			readable.read.connect(func(r: Node) -> void: get_tree().call_group("palace_quest", "on_readable_read", r))
	for node in find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.visibility_range_end > 0.0:
			_base_ranges[geometry] = geometry.visibility_range_end
	set_detail_scale(_detail_scale)


## Called by the settings menu ("Small detail distance"): scales how far props,
## vegetation, rubble and decals stay visible.
func set_detail_scale(scale: float) -> void:
	_detail_scale = scale
	for geometry: GeometryInstance3D in _base_ranges:
		if is_instance_valid(geometry):
			geometry.visibility_range_end = _base_ranges[geometry] * scale
			geometry.visibility_range_end_margin = geometry.visibility_range_end * 0.12
	for decal: Decal in find_children("*", "Decal", true, false):
		decal.distance_fade_begin = 22.0 * scale


func _cull(root: Node, distance: float) -> void:
	if not root:
		return
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.visibility_range_end <= 0.0:
			geometry.visibility_range_end = distance
			geometry.visibility_range_end_margin = distance * 0.12
			geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if geometry is MeshInstance3D and distance <= small_prop_visibility_end:
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if geometry.get_aabb().size.length() < 0.35 else geometry.cast_shadow
