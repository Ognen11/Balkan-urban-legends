extends StaticBody3D

signal instrument_broken

const IMPACT := preload("res://SFX/BabaRogaSFX/potion_glass.mp3")
## Every intact gramophone plays her song, muffled like an old record. The town's
## sound occlusion makes it audible through doors before the player finds it.
const RECORD := preload("res://SFX/SerbianDancingLadySFX/DancingMusic.mp3")
const RECORD_REACH := 17.0

@onready var cabinet: Node3D = $Cabinet
@onready var horn: Node3D = $Cabinet/Horn
@onready var disc: Node3D = $Cabinet/Disc
@onready var fragments: Node3D = $Fragments
var broken := false
## Her music has stopped everywhere: the record no longer plays, but the table can still be broken.
var silenced := false
var _record: AudioStreamPlayer3D
var _listener_check := 0.0


func _ready() -> void:
	_record = AudioStreamPlayer3D.new()
	_record.name = "Record"
	_record.stream = RECORD
	_record.bus = &"Music"
	_record.position = Vector3(0, 1.15, 0)
	_record.volume_db = -13.0
	_record.unit_size = 2.2
	_record.max_distance = RECORD_REACH
	_record.pitch_scale = 0.94
	# Thin and crackly, like a worn 78 heard across a room.
	_record.attenuation_filter_cutoff_hz = 2600.0
	_record.attenuation_filter_db = -18.0
	add_child(_record)
	_listener_check = fposmod(global_position.x * 0.37 + global_position.z * 0.11, 0.5)


func _process(delta: float) -> void:
	_listener_check -= delta
	if _listener_check > 0.0:
		return
	_listener_check = 0.5
	var camera := get_viewport().get_camera_3d()
	var near := not broken and not silenced and camera and camera.global_position.distance_to(global_position) < RECORD_REACH + 3.0
	if near and not _record.playing:
		# Each table is at a different point in the song.
		_record.play(fposmod(global_position.x * 3.1 + global_position.z * 1.7, maxf(RECORD.get_length() - 1.0, 1.0)))
	elif not near and _record.playing and not broken:
		_record.stop()


## The record is the cue the player hunts by ear.
func is_playing_record() -> bool:
	return is_instance_valid(_record) and _record.playing


func strike_instrument(shape: int) -> void:
	if shape_owner_get_owner(shape_find_owner(shape)) == $InstrumentCollision:
		break_apart()


func break_apart(animate := true) -> void:
	if broken:
		return
	broken = true
	set_process(false)
	if is_instance_valid(_record):
		if animate and _record.playing:
			# The needle drags across the disc and the song dies on the hit.
			var stop := create_tween()
			stop.tween_property(_record, "pitch_scale", 0.32, 0.16).set_ease(Tween.EASE_IN)
			stop.parallel().tween_property(_record, "volume_db", -40.0, 0.16)
			stop.tween_callback(_record.stop)
		else:
			_record.stop()
	$InstrumentCollision.set_deferred("disabled", true)
	fragments.show()
	var burst := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	burst.tween_property(horn, "rotation_degrees", Vector3(66, 28, -73), 0.45)
	burst.tween_property(horn, "position", Vector3(0.29, 0.15, 0.08), 0.45)
	burst.tween_property(cabinet, "rotation_degrees", Vector3(-11, 18, 14), 0.27)
	burst.tween_property(disc, "rotation_degrees", Vector3(-36, 21, -23), 0.34)
	burst.tween_property(disc, "position", Vector3(-0.22, 0.16, 0.13), 0.40)
	for fragment: Node3D in fragments.get_children():
		var radial := (fragment.position - Vector3.UP * fragment.position.y).normalized()
		var landing := fragment.position + radial * 0.56
		landing.y = 0.045
		burst.tween_property(fragment, "position", fragment.position + radial * 0.19 + Vector3.UP * 0.19, 0.15)
		burst.tween_property(fragment, "position", landing, 0.46).set_delay(0.15)
		burst.tween_property(fragment, "rotation_degrees", fragment.rotation_degrees + Vector3(150, -170, 120), 0.61)
	if animate:
		get_tree().call_group("world_audio", "play_at", IMPACT, global_position + Vector3.UP, &"SFX", -6.0, 15.0, 0.83)
		get_tree().call_group("world_audio", "play_effect_at", &"crack", global_position + Vector3.UP, &"SFX", -4.0, 12.0)
		_kick_camera()
	else:
		burst.custom_step(0.62)
	instrument_broken.emit()



func _kick_camera() -> void:
	# A short jolt through the handle so the blow lands.
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_to(global_position) > 3.5:
		return
	var kick := camera.create_tween()
	kick.tween_property(camera, "v_offset", -0.045, 0.04).set_ease(Tween.EASE_OUT)
	kick.parallel().tween_property(camera, "h_offset", 0.018, 0.04)
	kick.tween_property(camera, "v_offset", 0.0, 0.22).set_trans(Tween.TRANS_SINE)
	kick.parallel().tween_property(camera, "h_offset", 0.0, 0.22)
