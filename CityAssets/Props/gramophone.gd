extends StaticBody3D

signal instrument_broken

const IMPACT := preload("res://SFX/BabaRogaSFX/potion_glass.mp3")
## Every intact gramophone plays her song, muffled like an old record. The town's
## sound occlusion makes it audible through doors before the player finds it.
const RECORD := preload("res://SFX/SerbianDancingLadySFX/DancingMusic.mp3")
const RECORD_REACH := 17.0

## Where every loose piece comes to rest, as a position and a turn in degrees. The horn has its own place.
const DEBRIS := {
	^"Front": [Vector3(0.10, 0.014, 0.60), Vector3(-90, 24, 0)],
	^"Splinter1": [Vector3(-0.27, 0.790, 0.255), Vector3(0, 38, 0)],
	^"Splinter2": [Vector3(0.36, 0.007, 0.49), Vector3(0, -57, 0)],
	^"Splinter3": [Vector3(-0.24, 0.006, 0.66), Vector3(0, 71, 0)],
	^"Shard1": [Vector3(0.29, 0.786, 0.225), Vector3(0, 40, 0)],
	^"Shard2": [Vector3(0.05, 0.786, 0.262), Vector3(0, 155, 0)],
	^"Shard3": [Vector3(-0.31, 0.003, 0.43), Vector3(0, 80, 0)],
	^"Shard4": [Vector3(-0.09, 0.003, 0.50), Vector3(0, -110, 0)],
	^"Shard5": [Vector3(0.33, 0.003, 0.71), Vector3(0, 200, 0)],
	^"Shard6": [Vector3(0.52, 0.003, 0.38), Vector3(0, -30, 0)],
}
## The way the horn points out of its elbow.
const HORN_AXIS := Vector3(-0.064, 0.250, 0.235)

@onready var model: Node3D = $Gramophone
var broken := false
## Her music has stopped everywhere: the record no longer plays, but the table can still be broken.
var silenced := false
var _record: AudioStreamPlayer3D
var _listener_check := 0.0


func _ready() -> void:
	for piece: Node3D in model.get_children():
		if piece.name.begins_with("Shard") or piece.name.begins_with("Splinter") or piece.name == &"BrokenHorn":
			piece.hide()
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
	if animate:
		_scatter(true)
	else:
		_scatter.call_deferred(false)  # a checkpoint breaks it before its candle is placed
	if animate:
		get_tree().call_group("world_audio", "play_at", IMPACT, global_position + Vector3.UP, &"SFX", -6.0, 15.0, 0.83)
		get_tree().call_group("world_audio", "play_effect_at", &"crack", global_position + Vector3.UP, &"SFX", -4.0, 12.0)
		_kick_camera()
	instrument_broken.emit()


func _scatter(animate: bool) -> void:
	for piece: Node3D in model.get_children():
		piece.visible = piece.name not in [&"Horn", &"Record"]
	var burst := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# The box is knocked askew and the motor board drops into it, with the turntable on top.
	var knocked := Transform3D(Basis(Vector3.UP, deg_to_rad(-9)), Vector3(0.012, 0, -0.012))
	var hinge: Vector3 = model.get_node(^"Lid").position + Vector3(0, 0, -0.17)
	var caved := knocked * Transform3D(Basis.IDENTITY, hinge) * Transform3D(Basis.from_euler(Vector3(0.24, 0, -0.09)), Vector3(0, -0.012, 0)) * Transform3D(Basis.IDENTITY, -hinge)
	burst.tween_property(model.get_node(^"Cabinet"), "transform", knocked * model.get_node(^"Cabinet").transform, 0.27)
	for piece: Node3D in [model.get_node(^"Lid"), model.get_node(^"Disc")]:
		burst.tween_property(piece, "transform", caved * piece.transform, 0.34)
	# The horn falls over sideways, away from the candle if there is one.
	var candle := get_node_or_null(^"InteriorLamp") as Node3D
	var side := -1.0 if not candle or candle.position.x > 0.0 else 1.0
	var horn: Node3D = model.get_node(^"BrokenHorn")
	burst.tween_property(horn, "quaternion", Quaternion(HORN_AXIS.normalized(), Vector3(side, 0.03, 0.18).normalized()), 0.45)
	burst.tween_property(horn, "position", Vector3(side * 0.02, 1.005, -0.02), 0.45)
	for path: NodePath in DEBRIS:
		var piece: Node3D = model.get_node(path)
		var landing: Vector3 = DEBRIS[path][0]
		burst.tween_property(piece, "position", piece.position.lerp(landing, 0.3) + Vector3.UP * 0.19, 0.15)
		burst.tween_property(piece, "position", landing, 0.46).set_delay(0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		piece.rotation_degrees = Vector3(360, 0, -360)
		burst.tween_property(piece, "rotation_degrees", DEBRIS[path][1], 0.61)
	if not animate:
		burst.custom_step(0.62)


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
