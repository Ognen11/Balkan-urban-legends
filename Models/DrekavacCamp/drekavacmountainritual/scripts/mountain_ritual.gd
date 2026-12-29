extends Node3D
## Drekavac mountain and the Forgotten Sanctuary (final chapter location).
## Runtime set-up only: distance culling for props, rocks and plants (scaled by the
## "Small detail distance" setting, like the palace and village), and a few anchor helpers.
## The final chapter (cross, Last Cry, guardians, boss, binding, dawn) lives in
## ForgottenSanctuary/RitualSystems (ritual/scenes/RitualSystems.tscn, see ritual/README.md).

@export var decoration_visibility_end := 60.0
@export var small_prop_visibility_end := 30.0
@export var vegetation_visibility_end := 55.0
@export var rock_detail_visibility_end := 140.0

var _base_ranges := {}
var _detail_scale := 1.0


func _ready() -> void:
	add_to_group(&"detail_distance_listener")
	add_to_group(&"drekavac_mountain")
	_cull(get_node_or_null("EnvironmentalStorytelling"), decoration_visibility_end)
	_cull(get_node_or_null("ForbiddenEntrance/Decorations"), small_prop_visibility_end)
	_cull(get_node_or_null("ForgottenSanctuary/Decorations"), small_prop_visibility_end)
	_cull(get_node_or_null("ForgottenSanctuary/Vegetation"), vegetation_visibility_end)
	_cull(get_node_or_null("Vegetation"), vegetation_visibility_end)
	_cull(get_node_or_null("RockFormations/SmallRocks"), small_prop_visibility_end + 10.0)
	_cull(get_node_or_null("RockFormations/Gravel"), small_prop_visibility_end)
	_cull(get_node_or_null("RockFormations/LargeBoulders"), rock_detail_visibility_end)
	var skin := get_node_or_null("Terrain/CliffSkin")
	for node in find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		# the cliff skin replaces stretched terrain texture: it keeps its range at every detail setting
		if skin and skin.is_ancestor_of(geometry):
			continue
		if geometry.visibility_range_end > 0.0:
			_base_ranges[geometry] = geometry.visibility_range_end
	set_detail_scale(_detail_scale)


## Settings menu ("Small detail distance"): scales how far props, plants and small rocks stay visible.
func set_detail_scale(scale: float) -> void:
	_detail_scale = scale
	for geometry: GeometryInstance3D in _base_ranges:
		if is_instance_valid(geometry):
			geometry.visibility_range_end = _base_ranges[geometry] * scale
			geometry.visibility_range_end_margin = geometry.visibility_range_end * 0.12
	for decal: Decal in find_children("*", "Decal", true, false):
		decal.distance_fade_begin = 24.0 * scale


func _cull(root: Node, distance: float) -> void:
	if not root:
		return
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry.visibility_range_end <= 0.0:
			geometry.visibility_range_end = distance
			geometry.visibility_range_end_margin = distance * 0.12
			geometry.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Anchor lookup for the future ritual / boss implementation, e.g. anchor("CentralAltar/BloodBasin").
func anchor(path: String) -> Node3D:
	return get_node_or_null(NodePath("ForgottenSanctuary/" + path)) as Node3D


## Ritual pillar roots (Eye, Hand, Heart) in the order the palace puzzle uses.
func ritual_pillars() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for pillar_name in ["EyePillar", "HandPillar", "HeartPillar"]:
		var pillar := get_node_or_null(NodePath("ForgottenSanctuary/RitualPillars/" + pillar_name)) as Node3D
		if pillar:
			out.append(pillar)
	return out
