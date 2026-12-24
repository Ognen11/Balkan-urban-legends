extends Node3D
## Two lit places where she never comes in: the restaurant and the motel. Resting there steadies the
## player a little. The lamps go out for the last dance, and then no building is safe.

const INTERIOR_LAYER := 1 << 17
const WARM := Color(1.0, 0.74, 0.46)
const REST_LIMIT := 65.0
const REST_RATE := 0.8
const DIMMED := 0.12
const LOBBY_LAMP := Vector3(19.4, 2.5, 13.4)

var _city: Node3D
var _player: CharacterBody3D
var _buildings: Array[Node3D] = []
var _lamps: Dictionary[Light3D, float] = {}
var _over := false
var _tick := 0.0


func setup(city: Node3D, player: CharacterBody3D, buildings: Array[Node3D]) -> void:
	_city = city
	_player = player
	_buildings = buildings
	_add_lobby_lamp()
	var beacon := buildings[0].get_node_or_null(^"OpeningBeacon")
	if beacon:
		for lamp: Light3D in beacon.find_children("*", "Light3D", true, false):
			_lamps[lamp] = lamp.light_energy


func shelters(building: Node3D) -> bool:
	return not _city.can_take_dance_photo() and building in _buildings


func _add_lobby_lamp() -> void:
	var ceiling := LOBBY_LAMP + Vector3.UP * 0.35
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(LOBBY_LAMP - Vector3.UP * 0.6, LOBBY_LAMP + Vector3.UP * 1.5, 1))
	if hit:
		ceiling = hit.position
	var bulb := MeshInstance3D.new()
	var glass := SphereMesh.new()
	glass.radius = 0.07
	glass.height = 0.14
	var glow := StandardMaterial3D.new()
	glow.albedo_color = WARM
	glow.emission_enabled = true
	glow.emission = WARM
	glow.emission_energy_multiplier = 3.0
	glass.material = glow
	bulb.mesh = glass
	var cord := MeshInstance3D.new()
	var flex := CylinderMesh.new()
	flex.top_radius = 0.006
	flex.bottom_radius = 0.006
	flex.radial_segments = 6
	flex.height = maxf(ceiling.y - LOBBY_LAMP.y, 0.05)
	cord.mesh = flex
	for part: MeshInstance3D in [bulb, cord]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.layers = INTERIOR_LAYER
		add_child(part)
	bulb.global_position = LOBBY_LAMP
	cord.global_position = LOBBY_LAMP + Vector3.UP * flex.height * 0.5
	var lamp := OmniLight3D.new()
	lamp.name = "LobbyLamp"
	lamp.light_color = WARM
	lamp.light_energy = 1.5
	lamp.omni_range = 8.0
	lamp.omni_attenuation = 1.2
	lamp.light_cull_mask = INTERIOR_LAYER
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 45.0
	lamp.distance_fade_length = 10.0
	add_child(lamp)
	lamp.global_position = LOBBY_LAMP - Vector3.UP * 0.1
	_lamps[lamp] = lamp.light_energy


func _physics_process(delta: float) -> void:
	_tick += delta
	if _tick < 0.25:
		return
	var elapsed := _tick
	_tick = 0.0
	if not _over and _city.can_take_dance_photo():
		_go_dark()
	if _over or _player.health <= 0 or not shelters(_city.building_at(_player.global_position - Vector3.UP)):
		return
	if _player.mental_health < REST_LIMIT:
		_player.change_mental_health(minf(REST_RATE * elapsed, REST_LIMIT - _player.mental_health))


func _go_dark() -> void:
	_over = true
	var fade := create_tween().set_parallel()
	for lamp in _lamps:
		if is_instance_valid(lamp):
			fade.tween_property(lamp, "light_energy", _lamps[lamp] * DIMMED, 1.6)
	var beacon := _buildings[0].get_node_or_null(^"OpeningBeacon")
	if beacon:
		for card: MeshInstance3D in beacon.find_children("WindowGlow*", "MeshInstance3D", true, false):
			card.hide()
	for building in _buildings:
		for lamp: Light3D in building.find_children("FrontLamp*", "Light3D", false, false):
			fade.tween_property(lamp, "light_energy", lamp.light_energy * DIMMED, 1.6)
		var windows := building.get_node_or_null(^"FrontGlow") as MeshInstance3D
		if windows:
			windows.hide()
	_player.show_interaction_message("The warm lights in town have gone out. Nowhere is safe from her now.")
