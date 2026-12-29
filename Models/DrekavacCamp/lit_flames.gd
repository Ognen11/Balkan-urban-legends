extends Node3D
## Puts the village candle flame (candle_flame.tscn) on every candle, lamp, lantern and brazier of the
## palace, the mountain and the village houses. It recognises them by mesh, so candles added to those
## places later burn too. Only a few cast light: a real light on every wick would cost too much.
## Skipped: anything that has tipped over (except the closed lanterns), anything that already has a flame,
## and nodes in `keep_dark`.

const FLAME := preload("res://Models/DrekavacCamp/candle_flame.tscn")
## The imported lamp glass has no transparency, so it hid whatever burned inside. This one is smoked and dusty.
const GLASS := preload("res://Models/DrekavacCamp/lamp_glass.tres")
## Turns the strengths in casts_light into light_energy.
const GLOW := 0.0854

## Wick position on each mesh, then flame size.
const WICKS := {
	&"wooden_candlestick": [[Vector3(0.0, 0.219, 0.0)], 0.8],
	&"vintage_oil_lamp_flame": [[Vector3(0.0, 0.470, 0.0)], 0.9],
	&"Lantern_01": [[Vector3(0.0, 0.070, 0.0)], 0.62],
	&"brass_candleholder_01": [[Vector3(0.0, 0.348, 0.0)], 1.0],
	&"brass_candleholder_02": [[Vector3(0.0, 0.380, 0.0), Vector3(-0.106, 0.362, 0.0), Vector3(0.106, 0.361, 0.0)], 1.0],
	&"brass_candleholder_03": [[Vector3(0.001, 0.807, 0.0), Vector3(0.172, 0.722, 0.0), Vector3(-0.171, 0.722, 0.0),
		Vector3(0.088, 0.727, 0.149), Vector3(-0.088, 0.727, -0.149), Vector3(0.087, 0.727, -0.151), Vector3(-0.087, 0.729, 0.147)], 1.0],
	# the bowl of coals: one tall tongue and a ring of smaller ones
	&"PR_Brazier": [[Vector3(0.0, 0.755, 0.0), Vector3(0.07, 0.755, 0.04), Vector3(-0.06, 0.755, 0.05), Vector3(0.02, 0.755, -0.08),
		Vector3(-0.12, 0.750, -0.04), Vector3(0.05, 0.750, 0.13), Vector3(0.14, 0.750, -0.05)], 6.5],
	&"mr_candle_stubs": [[Vector3(0.009, 0.106, 0.005), Vector3(-0.164, 0.114, 0.036), Vector3(-0.005, 0.081, 0.027), Vector3(0.086, 0.075, -0.008),
		Vector3(0.099, 0.094, -0.039), Vector3(0.060, 0.082, 0.025), Vector3(-0.032, 0.094, -0.026)], 0.9],
}

## Where to look, from the level root.
@export var places: Array[NodePath] = [^"../Campside/VillageOverhaul/Interiors", ^"../PalaceRuins/Furniture", ^"../DrekavacMountainRitual"]
## The altar candles are lit by the ritual itself.
@export var keep_dark: Array[StringName] = [&"AltarCandles0", &"AltarCandles1", &"AltarCandles2"]
## Node name (or its parent's, for imported models) to [energy, range] of the light it casts.
@export var casts_light: Dictionary[StringName, Vector2] = {
	&"Brazier": Vector2(9.0, 9.0),
	&"Candleholders/brass_candleholder_03": Vector2(3.0, 5.0),
	&"AltarHolders/brass_candleholder_03": Vector2(3.0, 5.0),
	&"Residential/Candlestick": Vector2(1.6, 3.6),
	&"Guard_Room/Lantern": Vector2(2.2, 4.5),
	&"Vault/LanternFallen": Vector2(2.2, 4.5),
	&"WestInterior/OilLamp": Vector2(2.0, 4.2),
	&"ForbiddenEntrance/CandleStubs_0": Vector2(1.8, 3.8),
	&"RitualRemnants/Candles1": Vector2(1.8, 3.8),
	&"ForgottenSanctuary/Candles0": Vector2(1.8, 3.8),
	&"ForgottenSanctuary/Candles3": Vector2(1.8, 3.8),
	&"ForgottenSanctuary/Candles6": Vector2(1.8, 3.8),
}

var lit := 0
var _no_card: StandardMaterial3D


func _ready() -> void:
	_light_everything.call_deferred()


func _light_everything() -> void:
	_no_card = StandardMaterial3D.new()
	_no_card.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_no_card.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	for path in places:
		var place := get_node_or_null(path)
		if not place:
			continue
		for node: MeshInstance3D in place.find_children("*", "MeshInstance3D", true, false):
			var kind := _kind(node)
			if kind != &"" and not keep_dark.has(node.name) and not node.has_node("CandleFlame") and (kind == &"Lantern_01" or node.global_basis.y.normalized().y > 0.85):
				_light_one(node, kind)


func _light_one(node: MeshInstance3D, kind: StringName) -> void:
	var glow := _glow_of(node)
	var size := 1.0 / maxf(0.01, node.global_basis.get_scale().y)
	var flames := add_flames(node, kind, glow, size)
	lit += 1
	if kind == &"Lantern_01":
		# In a lantern that lies on its side the flame still stands up, in the middle of the glass.
		flames[0].global_transform = Transform3D(Basis.from_scale(Vector3.ONE * WICKS[kind][1]), node.global_transform * Vector3(0.0, 0.095, 0.0) - Vector3.UP * 0.025)
	var glass := node.get_node_or_null("../Lantern_01_glass" if kind == &"Lantern_01" else "../vintage_oil_lamp_glass") as MeshInstance3D
	if glass:
		glass.set_surface_override_material(0, GLASS)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind == &"vintage_oil_lamp_flame":
		node.set_surface_override_material(0, _no_card)  # the flat flame the model came with
	elif kind.begins_with("brass_candleholder"):
		node.set_surface_override_material(node.mesh.get_surface_count() - 1, _no_card)


## Flames on every wick of `node`. The first one casts light when `glow` is set. Returns them.
static func add_flames(node: MeshInstance3D, kind: StringName, glow := Vector2.ZERO, size := 1.0) -> Array[Node3D]:
	var flames: Array[Node3D] = []
	var wicks: Array = WICKS[kind][0]
	var scale_up: float = WICKS[kind][1]
	for index in wicks.size():
		var flame: Node3D = FLAME.instantiate()
		var burns_bright := index == 0 and glow != Vector2.ZERO
		flame.set("lights_surroundings", burns_bright)
		flame.position = wicks[index]
		var spread := 0.23 if scale_up < 2.0 else 0.5
		var variation := 1.0 if index == 0 else 0.95 - spread * absf(sin(index * 2.4))
		flame.scale = Vector3.ONE * (scale_up * size * variation)
		var tongue: MeshInstance3D = flame.get_node("Flame")
		tongue.visibility_range_end = 60.0 if scale_up < 2.0 else 140.0
		tongue.visibility_range_end_margin = 6.0
		var light: OmniLight3D = flame.get_node("Candlelight")
		if burns_bright:
			light.light_energy = glow.x * GLOW
			light.omni_range = glow.y
			light.light_specular = 0.25
			light.distance_fade_enabled = true
			light.distance_fade_begin = 26.0
			light.distance_fade_length = 10.0
		else:
			light.free()
			flame.set_script(null)
		tongue.set_instance_shader_parameter(&"scaled", 1.0)
		node.add_child(flame)
		if not burns_bright:
			tongue.set_instance_shader_parameter(&"phase", float(str(flame.get_path()).hash() % 10007) * 0.011)
		flames.append(flame)
	return flames


func _kind(node: MeshInstance3D) -> StringName:
	if not node.mesh:
		return &""
	var file := StringName(node.mesh.resource_path.get_file().get_basename())
	if WICKS.has(file):
		return file
	return node.name if WICKS.has(node.name) else &""


## Matches "Room/Item": the item is the node or its imported root, the room is any parent above it.
func _glow_of(node: Node) -> Vector2:
	var trail := str(get_parent().get_path_to(node)).split("/")
	for key: StringName in casts_light:
		var wanted := str(key).split("/")
		var item := trail.find(wanted[-1])
		if item >= 0 and item >= trail.size() - 2 and (wanted.size() == 1 or trail.slice(0, item).has(wanted[0])):
			return casts_light[key]
	return Vector2.ZERO
