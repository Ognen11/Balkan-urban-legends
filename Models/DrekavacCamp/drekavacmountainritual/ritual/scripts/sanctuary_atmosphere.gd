extends Node3D
## Arriving at the Forgotten Sanctuary: the wind picks up on the plateau, the forest below falls
## quieter, the altar becomes the focal point, and now and then something moves just behind the
## outer wall - a breath, a heavy step, loose stones. Nothing attacks until the Last Cry is released.

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const PRESENCE := [preload(ROOT + "audio/rt_breath.wav"), preload(ROOT + "audio/rt_step_2.wav"), preload(ROOT + "audio/rt_step_3.wav"),
	preload("res://Models/DrekavacCamp/drekavacmountainritual/audio/mr_stones_trickle_2.wav")]

@export var centre_path: NodePath = ^"../../../BindingCircle"
@export var ridge_wind_path: NodePath = ^"../../../../../Audio/MountainWind"
@export var forest_wind_path: NodePath = ^"../../../../../Audio/ForestAmbience"
@export var drone_path: NodePath = ^"../../../../../Audio/SanctuaryAmbience/SanctuaryDrone"
@export var discover_radius := 30.0
@export var influence_radius := 55.0

var _player: Node3D
var _base_db := {}
var _weight := 0.0
var _presence_left := 18.0
var _duck_db := 0.0
var _duck_target := 0.0
var _duck_left := 0.0


func _ready() -> void:
	add_to_group(&"ritual_atmosphere")
	_setup.call_deferred()


## The wind holds its breath for a moment (used by the Last Cry).
func duck_wind(db: float, seconds: float) -> void:
	_duck_target = db
	_duck_left = seconds


func _setup() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	for path in [ridge_wind_path, forest_wind_path]:
		var root := get_node_or_null(path)
		if root:
			for p in root.get_children():
				if p is AudioStreamPlayer3D:
					_base_db[p] = (p as AudioStreamPlayer3D).volume_db
	var drone := get_node_or_null(drone_path) as AudioStreamPlayer3D
	if drone:
		_base_db[drone] = drone.volume_db


func _process(delta: float) -> void:
	var centre := get_node_or_null(centre_path) as Node3D
	if not is_instance_valid(_player) or not centre or RitualState.defeated():
		return
	var d := _player.global_position.distance_to(centre.global_position)
	if d < discover_radius and not RitualState.get_flag(RitualState.SANCTUARY_DISCOVERED):
		_discover()
	var target := 1.0 - smoothstep(discover_radius * 0.6, influence_radius, d)
	_weight = move_toward(_weight, target, delta * 0.2)
	_duck_left -= delta
	_duck_db = move_toward(_duck_db, _duck_target if _duck_left > 0.0 else 0.0, delta * (12.0 if _duck_left > 0.0 else 2.5))
	for p in _base_db:
		if not is_instance_valid(p):
			continue
		var base: float = _base_db[p]
		var player_node := p as AudioStreamPlayer3D
		if player_node.get_parent().name == "MountainWind":
			player_node.volume_db = base + 6.0 * _weight + _duck_db
		elif player_node.get_parent().name == "ForestAmbience":
			player_node.volume_db = base - 12.0 * _weight
		else:
			player_node.volume_db = base + 4.0 * _weight * (0.0 if RitualState.encounter_active() else 1.0)
	if _weight > 0.6 and not RitualState.get_flag(RitualState.BLOOD_POURED):
		_presence_left -= delta
		if _presence_left <= 0.0:
			_presence_left = randf_range(22.0, 40.0)
			var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			var at := centre.global_position + dir * randf_range(24.0, 31.0) + Vector3.UP * 0.8
			RitualFX.play(self, PRESENCE.pick_random(), at, &"Ambience", -12.0, 40.0, randf_range(0.85, 1.0))


func _discover() -> void:
	RitualState.set_flag(RitualState.SANCTUARY_DISCOVERED)
	var revealed := RitualState.reveal_sanctuary_on_map()
	RitualState.save_progress()
	if _player.has_method("show_interaction_message"):
		_player.show_interaction_message("The Forgotten Sanctuary." + (" You mark it on your map." if revealed else ""))
	get_tree().call_group(&"ritual_quest", "refresh")
	print("[Ritual] sanctuary discovered")
