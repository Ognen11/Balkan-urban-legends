extends Node3D
## Drekavac village overhaul (campsite hamlet). Runtime set-up only: distance culling for the
## added clutter, plants and decals, hooked into Settings -> Graphics -> "Small detail distance"
## the same way as the palace ruins (group "detail_distance_listener").

@export var yard_visibility_end := 60.0
@export var interior_visibility_end := 26.0
@export var small_prop_visibility_end := 32.0
@export var vegetation_visibility_end := 45.0

var _base_ranges := {}
var _detail_scale := 1.0


func _ready() -> void:
	add_to_group(&"detail_distance_listener")
	_cull(get_node_or_null("Yards"), yard_visibility_end, small_prop_visibility_end)
	_cull(get_node_or_null("Interiors"), interior_visibility_end, interior_visibility_end)
	_cull(get_node_or_null("Vegetation"), vegetation_visibility_end, vegetation_visibility_end)
	for node in find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.visibility_range_end > 0.0:
			_base_ranges[geometry] = geometry.visibility_range_end
	set_detail_scale(_detail_scale)


## Called by the settings menu ("Small detail distance").
func set_detail_scale(scale: float) -> void:
	_detail_scale = scale
	for geometry: GeometryInstance3D in _base_ranges:
		if is_instance_valid(geometry):
			geometry.visibility_range_end = _base_ranges[geometry] * scale
			geometry.visibility_range_end_margin = geometry.visibility_range_end * 0.12
	for decal: Decal in find_children("*", "Decal", true, false):
		decal.distance_fade_begin = 30.0 * scale


func _cull(root: Node, distance: float, small_distance: float) -> void:
	if not root:
		return
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.visibility_range_end > 0.0:
			continue
		var size := 1.0
		if geometry is MeshInstance3D:
			size = (geometry as MeshInstance3D).get_aabb().size.length()
		var end := small_distance if size < 1.2 else distance
		geometry.visibility_range_end = end
		geometry.visibility_range_end_margin = end * 0.12
		geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if size < 0.35:
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
