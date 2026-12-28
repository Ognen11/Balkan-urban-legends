extends Node3D
## Her trust fall. Whoever comes near the piece on the roof is held: she stands on the front edge, dances with her feet
## together and her arms straight out, and lets herself fall backwards. The player walks to the edge to look, she comes up
## screaming, and leaves them with little sanity. It never catches or hurts anyone.
## Sits at the hospital's own origin, whose +z is the street. Every player in a party sees their own.
const MODEL := preload("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb")
const RoofGrin := preload("res://Models/SerbianDancingLady/roof_grin.gd")
const Tones := preload("res://SFX/ambience_tones.gd")
const STEP := preload("res://SFX/Footsteps/stone.res")
const SANITY_LEFT := 20.0
const REACH := 3.4
const ROOF := 30.0
const EDGE := Vector3(0, ROOF, -0.06)
const WATCH := Vector3(0, ROOF, -3.3)
## Leaning out far enough to see past the hospital's sign.
const LOOK := Vector3(0, ROOF, 0.62)
const BACK := Vector3(0.4, ROOF, -2.3)
const HEEL := 0.08
const TURNS := 8.0
## When each beat begins, in seconds.
const APPEAR := 0.7
const STILL := 7.4
const LEAN := 8.7
const WALK := 11.6
const LOOK_DOWN := 14.0
const RISE := 16.0
const SHOVE := 16.55
const GONE := 17.5

@export var piece: Area3D
var player: CharacterBody3D
var lady: Node3D
var time := 0.0
var _done := false
var _real: CharacterBody3D
var _skeleton: Skeleton3D
var _animation: AnimationPlayer
var _grin: Node3D
var _music: AudioStreamPlayer3D
var _glow: OmniLight3D
var _street: OmniLight3D
var _start: Vector3
var _tilt := 0.0
var _tilt_speed := 0.0
var _drop := 0.0
var _drop_speed := 0.0
var _head_turn := 0.0
var _steps := 0
var _friends := {}


func _ready() -> void:
	# A saved game that already has this piece has seen her fall.
	_done = piece.collected


func _physics_process(delta: float) -> void:
	if Party.is_leader():
		_spare_friends()
	if player:
		_play(delta)
	elif not _done:
		for candidate: Node in get_tree().get_nodes_in_group(&"player"):
			if candidate is CharacterBody3D and not candidate.online_replica and _is_near(candidate):
				_begin(candidate)


## A friend's own game plays this for them, while the leader's still runs the real one. She leaves them be until it is over.
func _spare_friends() -> void:
	for friend: Node in get_tree().get_nodes_in_group(&"player"):
		if friend is CharacterBody3D and friend.online_replica and not _friends.has(friend.party_member_id) and _is_near(friend):
			_friends[friend.party_member_id] = true
			friend.replica_busy = true
			get_tree().create_timer(GONE + 1.0, false, true).timeout.connect(friend.set.bind(&"replica_busy", false))


func _is_near(candidate: CharacterBody3D) -> bool:
	var feet := to_local(candidate.global_position) - Vector3.UP
	return feet.y > ROOF - 0.5 and feet.distance_to(piece.position) < REACH


func _begin(candidate: CharacterBody3D) -> void:
	if not candidate.begin_capture(self, false):
		return
	player = candidate
	_done = true
	time = 0.0
	player.capture_light.hide()
	_start = to_local(player.global_position) - Vector3.UP
	var city := get_tree().get_first_node_in_group(&"city_level")
	_real = city.get_node_or_null(^"CharacterBody3D") if city else null
	if _real and not Party.in_game():
		# There is only one of her.
		_real.scripted = true
		_real.hide()
	lady = MODEL.instantiate()
	add_child(lady)
	lady.hide()
	_skeleton = lady.find_children("*", "Skeleton3D", true, false)[0]
	_animation = lady.get_node(^"AnimationPlayer")
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_animation.play(&"Stare")
	_grin = RoofGrin.new()
	_grin.configure(_skeleton)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.67, 0.78, 0.93)
	_glow.light_energy = 1.6
	_glow.omni_range = 3.2
	_glow.position = Vector3(-0.2, 1.6, 1.0)
	lady.add_child(_glow)


func _play(delta: float) -> void:
	if not is_instance_valid(player) or player.captor != self:
		_finish()
		return
	var before := time
	time += delta
	var begins := func(moment: float) -> bool: return before < moment and time >= moment
	if begins.call(APPEAR):
		lady.show()
		_sound(Tones.stream(&"crack"), 0.0, 0.7)
		_sound(Tones.stream(&"hiss"), 2.0, 0.6)
		if _real:
			_music = AudioStreamPlayer3D.new()
			_music.stream = _real.dance_music.stream
			_music.bus = _real.dance_music.bus
			_music.unit_size = 9.0
			lady.add_child(_music)
			_music.position.y = 1.4
			_music.play()
	if begins.call(STILL) and _music:
		_music.stop()
	if begins.call(LEAN):
		_sound(Tones.stream(&"rasp"), -4.0, 0.8)
		_tilt = 0.03
	if begins.call(WALK):
		# Enough light on the ground below to see that nobody is lying there.
		_street = OmniLight3D.new()
		_street.position = Vector3(0, 6.0, 9.0)
		_street.light_color = Color(1.0, 0.82, 0.58)
		_street.light_energy = 14.0
		_street.omni_range = 16.0
		add_child(_street)
	if begins.call(RISE):
		_animation.play(&"Scream")
		_drop = -7.0
		_glow.light_energy = 0.12
		_street.hide()
		_sound(_real.jumpscare.stream if _real else Tones.stream(&"screech"), 6.0, 1.0)
		_sound(Tones.stream(&"screech"), 4.0, 1.25)
		player.change_mental_health(SANITY_LEFT - player.mental_health)
	_animation.advance(delta)
	if time < RISE:
		_pose_lady(delta)
	else:
		_rise_lady()
	_move_player(delta)
	if time >= GONE:
		_finish()


func _pose_lady(delta: float) -> void:
	var danced := clampf((time - APPEAR) / (STILL - APPEAR), 0.0, 1.0)
	var spin := PI + TAU * TURNS * pow(danced, 1.45)
	var dancing := danced > 0.0 and danced < 1.0
	var bob := absf(sin(time * 6.4)) * 0.045 if dancing else 0.0
	if _tilt > 0.0:
		# She tips like a plank, slowly and then all at once, and drops once her heels leave the edge.
		_tilt_speed += 6.6 * sin(minf(_tilt, PI / 2.0)) * delta if _tilt < 1.35 else 0.0
		_tilt += _tilt_speed * delta
		if _tilt > 1.35:
			_drop_speed += 9.8 * delta
			_drop -= _drop_speed * delta
	lady.visible = time >= APPEAR and _drop > -24.0
	var heel := Transform3D(Basis(Vector3.RIGHT, _tilt), EDGE + Vector3(0, _drop + bob, _drop * -0.05))
	lady.transform = heel * Transform3D(Basis(Vector3.UP, spin), Vector3(0, 0, -HEEL))
	var speed := pow(danced, 0.45) if dancing else 0.0
	for side: float in [1.0, -1.0]:
		var mark := "L" if side > 0.0 else "R"
		var wave := 0.10 * sin(time * 3.2 + side) * float(dancing)
		_aim("UpperArm." + mark, "Forearm." + mark, Vector3(side, wave, 0.0))
		_aim("Forearm." + mark, "Hand." + mark, Vector3(side, wave * 0.5, 0.0))
		_aim("Hand." + mark, "Middle1." + mark, Vector3(side, 0.0, 0.0))
		_aim("Thigh." + mark, "Shin." + mark, Vector3(-side * 0.066, -1.0, 0.0))
		_aim("Shin." + mark, "Foot." + mark, Vector3(-side * 0.066, -1.0, 0.0))
		_turn_to(_skeleton.find_bone("Foot." + mark), _skeleton.get_bone_global_rest(_skeleton.find_bone("Foot." + mark)).basis)
	for ring in 12:
		# The skirt lifts as she spins.
		var bone := _skeleton.find_bone("Skirt%02d.1" % ring)
		var out := (_skeleton.get_bone_global_rest(bone).origin * Vector3(1, 0, 1)).normalized()
		_turn_by(bone, Vector3.DOWN.cross(out), 0.42 * speed)
	# Her head stays on whoever is watching for as long as her neck allows, then whips round.
	var watched := wrapf(PI - spin, -PI, PI)
	var wanted := clampf(watched, -1.25, 1.25) if absf(watched) < 2.4 else 0.0
	_head_turn = lerpf(_head_turn, wanted, 1.0 - exp(-16.0 * delta))
	_turn_by(_skeleton.find_bone("Neck"), Vector3.UP, _head_turn * 0.45)
	_turn_by(_skeleton.find_bone("Head"), Vector3.UP, _head_turn * 0.55)
	if time > STILL:
		_turn_by(_skeleton.find_bone("Head"), Vector3.BACK, 0.42 * smoothstep(STILL + 0.3, STILL + 1.0, time))
	_grin.present(smoothstep(STILL, STILL + 0.8, time))


func _rise_lady() -> void:
	# Both arms reach past the player, and her face is held level with theirs whatever the scream does to her body.
	var shake := 0.05 * sin(time * 61.0)
	for side: float in [1.0, -1.0]:
		var mark := "L" if side > 0.0 else "R"
		_aim("UpperArm." + mark, "Forearm." + mark, Vector3(side * 0.62, 0.05, 0.78))
		_aim("Forearm." + mark, "Hand." + mark, Vector3(side * 0.05, 0.22, 1.0))
	for title: String in ["Neck", "Head"]:
		var bone := _skeleton.find_bone(title)
		_turn_to(bone, Basis(Vector3.BACK, 0.16 + shake) * _skeleton.get_bone_global_rest(bone).basis)
	var up := smoothstep(RISE, RISE + 0.16, time)
	var eyes := to_local(player.camera.global_position)
	var near := lerpf(0.72, 0.54, smoothstep(RISE + 0.16, SHOVE, time))
	var head := _skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).origin
	var facing := Basis(Vector3.UP, PI)
	lady.visible = true
	lady.transform = Transform3D(facing, Vector3(0, lerpf(_drop, 0.0, up), 0) + Vector3(eyes.x, eyes.y, maxf(LOOK.z, eyes.z) + near) - facing * (head + Vector3.UP * 0.07))
	if time < RISE + 0.05:
		lady.reset_physics_interpolation()
	_grin.present(1.0)


func _move_player(delta: float) -> void:
	var feet := _start.lerp(WATCH, smoothstep(APPEAR + 0.4, APPEAR + 3.6, time))
	var head := _skeleton.get_bone_global_pose(_skeleton.find_bone("Head"))
	var face := to_local(_skeleton.to_global(head.origin + Vector3.UP * 0.06))
	var focus := EDGE + Vector3.UP * 1.45
	if time >= APPEAR and time < WALK:
		focus = face if _drop > -3.0 else EDGE
	elif time >= WALK and time < RISE:
		feet = WATCH.lerp(LOOK, smoothstep(WALK, LOOK_DOWN, time))
		var sweep := sin((time - LOOK_DOWN) * 2.1) * 2.6 * smoothstep(LOOK_DOWN, LOOK_DOWN + 0.4, time)
		focus = EDGE.lerp(Vector3(sweep, 0, 9.0), smoothstep(WALK + 1.1, LOOK_DOWN, time))
	elif time >= RISE:
		feet = LOOK.lerp(BACK, smoothstep(SHOVE, SHOVE + 0.55, time))
		focus = face
		player.capture_pressure = 1.0
	var walking := (time > APPEAR + 0.6 and time < APPEAR + 3.4 and _start.distance_to(WATCH) > 0.8) or (time > WALK and time < LOOK_DOWN - 0.2)
	if walking:
		feet.y += 0.03 * absf(sin(time * 5.2))
		if int(time * 5.2 / PI) != _steps:
			_steps = int(time * 5.2 / PI)
			get_tree().call_group(&"world_audio", &"play_at", STEP, to_global(feet), &"SFX", -10.0, 12.0)
	player.follow_capture(to_global(feet), to_global(focus), delta if time < RISE else delta * 2.4)
	if time > GONE - 0.12:
		player.bite_curtain.show()


func _finish() -> void:
	set_physics_process(Party.is_leader())
	for made: Node in [lady, _street]:
		if is_instance_valid(made):
			made.queue_free()
	if is_instance_valid(_real) and not Party.in_game():
		_real.show()
		_real.release_to_patrol(15.0)
	if is_instance_valid(player) and player.captor == self:
		player.follow_capture(to_global(BACK), to_global(EDGE + Vector3.UP * 1.3), 0.0)
		player.velocity = Vector3.ZERO
		player.end_capture()
		player.show_interaction_message("She is gone. Rakija or a cigarette would steady you.")
	player = null


func _sound(clip: AudioStream, volume: float, pitch: float) -> void:
	get_tree().call_group(&"world_audio", &"play_at", clip, lady.global_position + Vector3.UP * 1.5, &"Voice/Monster", volume, 40.0, pitch)


func _aim(bone_name: String, child_name: String, way: Vector3) -> void:
	var bone := _skeleton.find_bone(bone_name)
	var from := _skeleton.get_bone_global_pose(bone)
	var to := _skeleton.get_bone_global_pose(_skeleton.find_bone(child_name)).origin
	_turn_to(bone, Basis(Quaternion((to - from.origin).normalized(), way.normalized())) * from.basis)


func _turn_by(bone: int, axis: Vector3, angle: float) -> void:
	_turn_to(bone, Basis(axis.normalized(), angle) * _skeleton.get_bone_global_pose(bone).basis)


func _turn_to(bone: int, wanted: Basis) -> void:
	var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(bone)).basis
	_skeleton.set_bone_pose_rotation(bone, (parent.inverse() * wanted).get_rotation_quaternion())
