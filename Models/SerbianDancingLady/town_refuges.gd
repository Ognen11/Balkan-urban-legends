extends Node3D
## Two lit places where she never comes in: the restaurant and the motel. Resting there steadies the
## player a little. The lamps go out for the last dance, and then no building is safe.

const LandmarkBuildings = preload("res://CityAssets/Landmarks/landmark_buildings.gd")
const REST_LIMIT := 65.0
const REST_RATE := 0.8
const DIMMED := 0.12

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
	for building in buildings:
		for lamp: Light3D in building.find_children("*", "Light3D", true, false):
			if lamp.name != &"RoomLamp":  # lights the computer for the photo
				_lamps[lamp] = lamp.light_energy


func shelters(building: Node3D) -> bool:
	return not _city.can_take_dance_photo() and building in _buildings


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
	for building in _buildings:
		LandmarkBuildings.put_out(building)
	_player.show_interaction_message("The warm lights in town have gone out. Nowhere is safe from her now.")
