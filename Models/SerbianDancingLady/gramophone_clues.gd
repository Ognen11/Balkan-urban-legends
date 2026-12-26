extends Node3D
## Shows the way to the gramophones. Each flat that still has one burns a candle: its curtains glow with
## the Lady's shadow on them, light leaks out under its door, and its mailbox is scratched and wears a
## red ribbon. Breaking the gramophone puts the light out. Runs after BuildingInteriors.

const KIT := "res://CityAssets/Interiors/GramophoneClues/"
const Interiors := preload("res://Models/SerbianDancingLady/building_interiors.gd")
const CANDLE := preload("res://Models/BabaRoga/interior_lamp.tscn")
const CURTAIN := preload("res://CityAssets/Interiors/GramophoneClues/lit_curtain.gdshader")
const DOOR_LIGHT := preload("res://CityAssets/Interiors/GramophoneClues/door_light.gdshader")
const DANCE := preload("res://CityAssets/Interiors/GramophoneClues/dance_shadow.png")
const SCRATCHES := preload("res://CityAssets/Interiors/GramophoneClues/scratched_name.png")
const RIBBON := preload("res://CityAssets/Interiors/GramophoneClues/red_ribbon.res")
## A corner of the gramophone's table that the horn leaves free.
const CANDLE_AT := Vector3(0.375, 0.78, 0.2)
const DARK := 0.0
const GLOW := 0.75

## The light under each door, with the door: an open door has no gap to leak through.
var _door_lights: Dictionary[Node3D, Node3D] = {}
var _city: Node3D


func populate(city: Node3D) -> void:
	_city = city
	for gramophone: Node3D in get_tree().get_nodes_in_group("gramophone"):
		if city.is_ancestor_of(gramophone):
			_mark(gramophone)


func _process(_delta: float) -> void:
	for light in _door_lights:
		var door := _door_lights[light]
		light.visible = absf(door.pivot.rotation.y - door._closed_y) < 0.03


func _mark(gramophone: Node3D) -> void:
	var building: Node3D = _city.get_node(NodePath(_city.get_path_to(gramophone).get_name(0)))
	var room := gramophone.get_parent()
	var door: Node3D = building.get_node(^"Doors/ApartmentEntrance" if room.name == &"EnterableApartment" else NodePath("Doors/%sDoor" % room.name))
	var leaf: Node3D = door.get_node(^"Pivot").find_children("FlatDoor*", "Node3D", false, false)[0]
	_ribbon(building.get_node(^"Mailboxes"), Interiors.number_on(leaf))
	var phase := fposmod(gramophone.global_position.x * 1.3 + gramophone.global_position.z * 0.7, 60.0)
	var curtains := _curtains(building, gramophone, phase)
	var candle := _candle(gramophone, leaf.to_global(Vector3(0.8, 0, 0)))
	if gramophone.broken:
		_put_out(candle, null, curtains)
		return
	var glow := _door_light(building, leaf, phase)
	_door_lights[glow] = door
	gramophone.instrument_broken.connect(_put_out.bind(candle, glow, curtains))


func _put_out(candle: Node3D, glow: Node3D, curtains: Array[ShaderMaterial]) -> void:
	candle.get_node(^"Flame").hide()
	candle.get_node(^"Light").hide()
	for curtain in curtains:
		curtain.set_shader_parameter(&"brightness", DARK)
	if glow:
		_door_lights.erase(glow)
		glow.queue_free()


func _candle(gramophone: Node3D, doorway: Vector3) -> Node3D:
	var candle := CANDLE.instantiate() as Node3D
	gramophone.add_child(candle)
	# The corner nearest the door, or the horn would keep the light from the room.
	var toward := gramophone.to_local(doorway)
	candle.position = Vector3(CANDLE_AT.x * signf(toward.x), CANDLE_AT.y, CANDLE_AT.z * signf(toward.z))
	var dark: Dictionary[BaseMaterial3D, BaseMaterial3D] = {}
	for part: MeshInstance3D in candle.find_children("*", "MeshInstance3D", true, false):
		_city._darken_geometry(part, Interiors.LAYER, dark)
	var light: OmniLight3D = candle.get_node(^"Light")
	light.light_cull_mask = Interiors.LAYER
	light.light_energy = 0.8
	# Its shadows keep it from shining through the walls and floors.
	light.shadow_enabled = true
	light.distance_fade_shadow = 14.0
	return candle


func _door_light(building: Node3D, leaf: Node3D, phase: float) -> Node3D:
	var glow := Node3D.new()
	glow.name = "GramophoneDoorLight"
	building.add_child(glow, true)
	glow.global_transform = leaf.global_transform
	var tiles: bool = Interiors.STYLES[building.name][2] == "tiles"
	var hall_floor := load(Interiors.KIT + ("hall_cement_tiles_color.png" if tiles else "hall_terrazzo_color.png"))
	var line := _sheet(glow, Vector2(1.52, 0.016), DOOR_LIGHT, {"on_floor": false, "brightness": 1.5, "phase": phase}, Interiors.LAYER)
	line.position = Vector3(0.8, 0.068, 0.052)
	var fan := _sheet(glow, Vector2(2.3, 1.5), DOOR_LIGHT, {"brightness": 2.3, "phase": phase, "hall_floor": hall_floor,
		"to_building": Projection(building.global_transform.affine_inverse())}, Interiors.LAYER)
	fan.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.8, 0.066, 0.052 + 0.75))
	var spill := OmniLight3D.new()
	spill.light_color = Color(1.0, 0.55, 0.24)
	spill.light_energy = 0.22
	spill.light_specular = 0.0
	spill.omni_range = 2.0
	spill.omni_attenuation = 1.4
	spill.light_cull_mask = Interiors.LAYER
	spill.distance_fade_enabled = true
	spill.distance_fade_begin = 20.0
	glow.add_child(spill)
	spill.position = Vector3(0.8, 0.12, 0.30)
	return glow


func _curtains(building: Node3D, gramophone: Node3D, phase: float) -> Array[ShaderMaterial]:
	var home := building.global_transform.affine_inverse()
	var table := home * gramophone.global_position
	var left := -INF
	var right := INF
	for wall: MeshInstance3D in building.find_children("*Divider*", "MeshInstance3D", true, false):
		var box := home * wall.global_transform * wall.get_aabb()
		if box.position.y < table.y + 1.0 and box.end.y > table.y + 1.0:
			if box.get_center().x < table.x:
				left = maxf(left, box.get_center().x)
			else:
				right = minf(right, box.get_center().x)
	var panes: Array[ShaderMaterial] = []
	var widest: ShaderMaterial
	var width := 0.0
	for part: MeshInstance3D in building.get_node(^"Exterior").find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not _is_window(part):
			continue
		var pose := home * part.global_transform
		var box := part.mesh.get_aabb()
		var middle := pose * box.get_center()
		if middle.x < left or middle.x > right or middle.z < -6.1 or middle.y < table.y or middle.y > table.y + 3.0:
			continue
		# A whole wall piece has a frame round its glass, a loose window is all glass.
		var inset := Vector2(0.3, 0.4) if box.size.y > 2.5 else Vector2(0.06, 0.06)
		var size := Vector2(box.size.x * pose.basis.x.length(), box.size.y * pose.basis.y.length()) - inset
		var curtain := _sheet(building, size, CURTAIN, {"dance": DANCE, "size": size, "brightness": GLOW, "phase": phase,
			"sill": middle.y - size.y / 2.0 - table.y}, 1)
		curtain.name = "GramophoneCurtain"
		curtain.transform = Transform3D(pose.basis.orthonormalized(), pose * Vector3(box.get_center().x, box.get_center().y, box.position.z - 0.014))
		var material: ShaderMaterial = curtain.mesh.surface_get_material(0)
		panes.append(material)
		if size.x > width:
			width = size.x
			widest = material
	if widest:
		widest.set_shader_parameter(&"dancer", 1.0)
	return panes


func _is_window(part: MeshInstance3D) -> bool:
	for surface in part.mesh.get_surface_count():
		var material := part.get_active_material(surface)
		if material and material.resource_name.contains("lass") or material and material.resource_name.contains("glazing"):
			return true
	return false


func _ribbon(mailboxes: Node3D, number: String) -> void:
	for flap in mailboxes.get_children():
		if flap is MeshInstance3D or Interiors.number_on(flap) != number:
			continue
		var card: MeshInstance3D = flap.find_children("NameCard*", "MeshInstance3D", false, false)[0]
		var box := card.mesh.get_aabb()
		var ink := StandardMaterial3D.new()
		ink.albedo_texture = SCRATCHES
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.roughness = 0.9
		ink.disable_ambient_light = true
		ink.disable_fog = true
		var quad := QuadMesh.new()
		quad.size = Vector2(box.size.x * 1.25, box.size.y * 1.7)
		quad.material = ink
		_fit(card, quad, Interiors.LAYER).position.z = box.end.z + 0.0006
		var bow := _fit(flap, RIBBON, Interiors.LAYER)
		bow.name = "RedRibbon"
		bow.transform = Transform3D(Basis(Vector3.BACK, -0.12).scaled(Vector3.ONE * 0.9), Vector3(0.206, 0.172, 0.012))


func _sheet(holder: Node3D, size: Vector2, shader: Shader, settings: Dictionary, layer: int) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = shader
	for key: String in settings:
		material.set_shader_parameter(key, settings[key])
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	return _fit(holder, quad, layer)


func _fit(holder: Node3D, mesh: Mesh, layer: int) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.layers = layer
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	holder.add_child(part, true)
	return part
