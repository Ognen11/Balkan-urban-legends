extends Node3D
## Runtime atmosphere for the city: sodium streetlights that stutter or have died,
## and rain that follows the player.

const Flicker = preload("res://Models/SerbianDancingLady/light_flicker.gd")
const SODIUM := Color(1.0, 0.66, 0.34)
const LAMP_ENERGY := 3.2
## With the music gone, the lamps this close to her stutter and warn the player.
const SHY_RADIUS := 15.0

var _rain: GPUParticles3D
var _player: Node3D
var _city: Node3D
var _lady: Node3D
var _steady_lamps: Array[SpotLight3D] = []
var _shy := false


func populate(city: Node3D, player: Node3D) -> void:
	_player = player
	_city = city
	_lady = city.get_node("CharacterBody3D")
	var index := 0
	for pole: Node in city.get_node("Streetlights").get_children():
		var lamp := pole.get_node_or_null("WhiteLight") as SpotLight3D
		if not lamp:
			continue
		lamp.light_color = SODIUM
		lamp.light_energy = LAMP_ENERGY
		if index % 9 == 4:
			lamp.set_script(Flicker)
			lamp.base_energy = LAMP_ENERGY
			lamp.dead = true
		elif index % 5 == 2:
			lamp.set_script(Flicker)
			lamp.base_energy = LAMP_ENERGY
		else:
			_steady_lamps.append(lamp)
		index += 1
	_add_rain()
	_add_rain_shelters(city)


func _process(_delta: float) -> void:
	var silent: bool = _lady.stage == _lady.Stage.SILENCE
	if silent or _shy:
		_shy = silent
		_stutter_near_her()
	if _rain and _player:
		_rain.global_position = _player.global_position + Vector3(0, 9.0, 0)
		var feet := _player.global_position - Vector3.UP
		_rain.emitting = _city.building_at(feet) == null


func _stutter_near_her() -> void:
	for lamp in _steady_lamps:
		var gap := (lamp.global_position - _lady.global_position).slide(Vector3.UP)
		if not _shy or gap.length_squared() > SHY_RADIUS * SHY_RADIUS:
			lamp.light_energy = LAMP_ENERGY
		elif randf() < 0.3:
			lamp.light_energy = LAMP_ENERGY * (0.0 if randf() < 0.5 else randf_range(0.3, 1.0))


func _add_rain_shelters(city: Node3D) -> void:
	# Invisible boxes over every building and landmark swallow raindrops, so nothing falls through roofs.
	var boxes: Array[AABB] = city.building_bounds()
	for lot: Node3D in get_tree().get_nodes_in_group(&"town_landmark"):
		if not lot.has_meta(&"footprint"):
			continue
		var rect: Rect2 = lot.get_meta(&"footprint")
		var box := AABB(lot.to_global(Vector3(rect.position.x, 0.0, rect.position.y)), Vector3.ZERO)
		boxes.append(box.expand(lot.to_global(Vector3(rect.end.x, 8.0, rect.end.y))))
	for bounds in boxes:
		var shelter := GPUParticlesCollisionBox3D.new()
		shelter.size = bounds.size
		add_child(shelter)
		shelter.global_position = bounds.get_center()


func _add_rain() -> void:
	var rain := GPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 1500
	rain.lifetime = 1.1
	rain.preprocess = 1.0
	rain.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 14, 40))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(16, 0.1, 16)
	process.direction = Vector3(0.12, -1, 0.05)
	process.spread = 2.0
	process.initial_velocity_min = 16.0
	process.initial_velocity_max = 20.0
	process.gravity = Vector3(0, -6, 0)
	process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	rain.process_material = process
	var streak := QuadMesh.new()
	streak.size = Vector2(0.012, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.65, 0.72, 0.85, 0.28)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = mat
	rain.draw_pass_1 = streak
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)
	rain.top_level = true
	_rain = rain
