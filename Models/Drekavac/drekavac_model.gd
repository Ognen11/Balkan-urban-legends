@tool
extends CharacterBody3D
## Reference-inspired rigged creature. F6 on DrekavacModel.tscn opens its showcase.
## Instancing it in a level creates no camera, lights, floor or environment.

signal scream_started
signal scream_finished

const Moves := preload("res://Models/Drekavac/drekavac_moves.gd")
const Voice := preload("res://Models/Drekavac/drekavac_voice.gd")
const ScreamFx := preload("res://Models/Drekavac/drekavac_scream_fx.gd")
## Both screams open with an indrawn breath, together with the clip. The scream itself lands SCREAM_ATTACK
## later, as he throws himself open.
const SCREAM_ATTACK := 0.74
const SCREAM_RISE_END := 0.8
const SCREAM_DESCENT_START := 5.6
const SCREAM_LENGTH := 6.6

@export_group("Editor preview")
@export_enum("Hunched idle", "Stalking walk", "Scream", "Watching", "Limping", "Trot", "On all fours", "Strike", "Searching", "Burned by the cross", "Dragging") var editor_pose := 0:
	set(value):
		editor_pose = value
		editor_animation_time = 1.6 if value == 2 else 0.0
		if is_node_ready() and Engine.is_editor_hint():
			_apply_editor_pose.call_deferred()
@export_range(0.0,4.0,0.01) var editor_animation_time := 0.0:
	set(value):
		editor_animation_time = value
		if is_node_ready() and Engine.is_editor_hint():
			_apply_editor_pose.call_deferred()
@export var animate_in_editor := false

@export_group("Creature")
@export var automatic_screams := true
@export_range(2.0,60.0,0.5) var scream_interval := 8.0
@export var patrol_enabled := false
@export_range(0.2,5.0,0.1) var walk_speed := 1.4
@export_range(1.0,30.0,0.5) var patrol_distance := 5.0
@export var scream_sound_enabled := true

const EDITOR_POSES := ["Idle", "Walk", "Scream", "Watch", "Limp", "Trot", "Gallop", "Strike", "Search", "Recoil", "Drag"]
var animation_player: AnimationPlayer
var voice: Voice
## How much longer or shorter his steps are than in the clip (set_pace).
var stride := 1.0
var gait_velocity := Vector3.ZERO
## A clip that is played whatever he does: the showcase and the final ritual use it. Empty for none.
var pinned_move := &""
## Set once drekavac_foot_placement.gd looks after his bones: it also leads from one clip to the next.
var grounded_pose := false
## Seconds into the strike, -1 when he is not striking.
var strike_clock := -1.0
var strike_rate := 1.0
var strike_held := false
var is_screaming := false
var is_walking := true
var scream_elapsed := 0.0
var scream_timer := 0.0
var scream_audio_played := false
var standalone := false
var start_position := Vector3.ZERO
var editor_time := 0.0
var preview_camera: Camera3D
var preview_stage: Node3D
var preview_status: Label
var camera_yaw := 0.66
var camera_pitch := 0.11
var camera_distance := 5.7
var orbit_dragging := false


func _ready() -> void:
	_setup.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(preview_stage):
		preview_stage.queue_free()


func _setup() -> void:
	animation_player = find_child("AnimationPlayer",true,false) as AnimationPlayer
	if not animation_player:
		push_error("Drekavac model has no AnimationPlayer.")
		return
	for name: StringName in Moves.TABLE:
		if animation_player.has_animation(name):
			animation_player.get_animation(name).loop_mode = Animation.LOOP_LINEAR if Moves.TABLE[name].loop else Animation.LOOP_NONE
	if Engine.is_editor_hint():
		_apply_editor_pose()
		return
	start_position = global_position
	standalone = get_tree().current_scene == self
	if standalone:
		_create_showcase()
	voice = Voice.new()
	voice.name = "Voice"
	voice.creature = self
	add_child(voice)
	var scream_fx := ScreamFx.new()
	scream_fx.name = "ScreamFx"
	scream_fx.creature = self
	add_child(scream_fx)
	animation_player.animation_finished.connect(_on_animation_finished)
	_play_locomotion()


func _apply_editor_pose() -> void:
	if not animation_player:
		return
	var name: String = _available(StringName(EDITOR_POSES[editor_pose]))
	animation_player.play(name)
	animation_player.seek(minf(editor_animation_time,animation_player.get_animation(name).length-0.001),true)
	animation_player.advance(0.0)
	animation_player.pause()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		if animate_in_editor and animation_player:
			editor_time += delta
			var name: String = _available(StringName(EDITOR_POSES[editor_pose]))
			animation_player.play(name)
			animation_player.seek(fmod(editor_time,animation_player.get_animation(name).length),true)
			animation_player.advance(0.0)
			animation_player.pause()
		return
	if preview_camera:
		_update_preview_camera()
	if preview_status:
		preview_status.text = animation_player.assigned_animation.to_upper() if animation_player else ""


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not animation_player:
		return
	if is_screaming:
		scream_elapsed += delta
		var pose_time := animation_player.current_animation_position
		if not scream_audio_played:
			scream_audio_played = true
			if scream_sound_enabled:
				$ScreamSound.play()
		var stand := smoothstep(0.0, SCREAM_RISE_END, pose_time) * (1.0 - smoothstep(SCREAM_DESCENT_START, SCREAM_LENGTH, pose_time))
		_update_collision(stand)
	else:
		_update_collision(0.0)
		if automatic_screams:
			scream_timer += delta
			if scream_timer >= scream_interval:
				scream()
	_advance_strike(delta)
	if standalone and not is_screaming:
		_play_locomotion()
		var shown: Dictionary = Moves.TABLE.get(StringName(animation_player.assigned_animation), {})
		set_pace(absf(shown.get("speed", 0.0)) * clip_scale() * 1.05)
	var motion := Vector3.ZERO if is_screaming else _horizontal_motion(delta)
	velocity.x = motion.x
	velocity.z = motion.z
	if not is_on_floor():
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity",9.8))*delta
	else:
		velocity.y = -0.1
	_before_move(delta)
	move_and_slide()


func _before_move(_delta: float) -> void:
	pass


func _horizontal_motion(_delta: float) -> Vector3:
	if not patrol_enabled or standalone or not is_walking:
		return Vector3.ZERO
	if global_position.distance_to(start_position) > patrol_distance:
		rotation.y += PI
		start_position = global_position
	return -global_basis.z * walk_speed


func _update_collision(standing: float) -> void:
	var collider := $BodyCollision as CollisionShape3D
	var capsule := collider.shape as CapsuleShape3D
	capsule.height = lerpf(2.3,2.5,standing)
	collider.position.y = capsule.height/2.0
	$ScreamSound.position.y = lerpf(2.2,2.35,standing)


func scream() -> void:
	if Engine.is_editor_hint() or not animation_player or is_screaming:
		return
	is_screaming = true
	scream_elapsed = 0.0
	scream_audio_played = false
	scream_timer = 0.0
	cancel_strike()
	animation_player.speed_scale = 1.0
	_start_clip(&"", &"Scream")
	scream_started.emit()


func _on_animation_finished(name: StringName) -> void:
	if name == &"Scream":
		is_screaming = false
		animation_player.speed_scale = 1.0
		_update_collision(0.0)
		_play_locomotion()
		scream_finished.emit()
	elif name == pinned_move:
		_play_locomotion()


## Which clip fits what he is doing. His mind (drekavac_ai.gd) knows more of them.
func _choose_move() -> StringName:
	return &"Walk" if is_walking else &"Idle"


func _available(move: StringName) -> StringName:
	return move if not animation_player or animation_player.has_animation(move) else Moves.STAND_IN.get(move, &"Idle")


func _play_locomotion() -> void:
	if not animation_player or is_screaming:
		return
	var move := _available(pinned_move if pinned_move != &"" else _choose_move())
	var current := StringName(animation_player.assigned_animation)
	if current == move and animation_player.is_playing():
		return
	_start_clip(current, move)
	if move == &"Strike" and strike_clock >= 0.0:
		animation_player.seek(strike_clock, true)


func _start_clip(from: StringName, to: StringName) -> void:
	animation_player.play(to, 0.0 if grounded_pose else Moves.blend(from, to))


## Metres in the level for one metre in the clips. The level makes him narrower than he is tall.
func clip_scale() -> float:
	return $Visual.global_basis.z.length()


## Fits the clip to the speed he really has: partly longer or shorter steps, partly quicker or slower ones.
func set_pace(speed: float) -> void:
	stride = 1.0
	var move: Dictionary = Moves.TABLE.get(StringName(animation_player.assigned_animation), {})
	if strike_clock >= 0.0 and animation_player.assigned_animation == "Strike":
		animation_player.speed_scale = 0.0 if strike_held and strike_clock >= Moves.STRIKE_COIL else strike_rate
		return
	if absf(move.get("speed", 0.0)) < 0.01:
		animation_player.speed_scale = 1.0
		return
	var ratio: float = speed / (absf(move.speed) * clip_scale())
	stride = clampf(sqrt(ratio), move.stride.x, move.stride.y)
	var rate := ratio / stride
	if rate < move.slowest:
		rate = move.slowest
		stride = ratio / rate
	animation_player.speed_scale = minf(rate, 2.2)


## Plays one clip until it is let go (an empty name). `rate` is its speed; 1 is as it was made.
func pin_move(move: StringName, rate := 1.0) -> void:
	pinned_move = move
	if not animation_player or is_screaming:
		return
	_play_locomotion()
	stride = 1.0 if gait_velocity.length() > 0.3 or standalone else 0.35
	animation_player.speed_scale = rate


# ---------------------------------------------------------------- the strike
## He coils up, for as long as `windup` lasts, and stays coiled until release_strike().
func begin_strike(windup: float) -> void:
	strike_clock = 0.0
	strike_rate = Moves.STRIKE_COIL / maxf(windup, 0.05)
	strike_held = true
	if voice:
		voice.strike(-0.001, 0.0)


func release_strike() -> void:
	if strike_clock < 0.0:
		begin_strike(0.05)
	strike_held = false
	strike_rate = 1.35


func cancel_strike() -> void:
	strike_clock = -1.0
	strike_held = false


func _advance_strike(delta: float) -> void:
	if strike_clock < 0.0:
		return
	var before := strike_clock
	strike_clock += delta * strike_rate
	if strike_held:
		strike_clock = minf(strike_clock, Moves.STRIKE_COIL)
	elif strike_clock > Moves.STRIKE_THROUGH:
		strike_rate = 1.0
	if voice:
		voice.strike(before, strike_clock)
	if strike_clock >= Moves.STRIKE_LENGTH:
		cancel_strike()


## How much of the strike is laid over his upper body. Nothing while the whole clip plays anyway.
func strike_weight() -> float:
	if strike_clock < 0.0 or animation_player.assigned_animation == "Strike":
		return 0.0
	return smoothstep(0.0, 0.18, strike_clock) * (1.0 - smoothstep(Moves.STRIKE_THROUGH + 0.1, Moves.STRIKE_THROUGH + 0.75, strike_clock))


func toggle_walk() -> void:
	is_walking = not is_walking
	pinned_move = &""
	_play_locomotion()


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not standalone:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			scream()
		elif event.physical_keycode == KEY_W:
			toggle_walk()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			orbit_dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = maxf(2.5,camera_distance-0.3)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = minf(9.0,camera_distance+0.3)
	if event is InputEventMouseMotion and orbit_dragging:
		camera_yaw -= event.relative.x*0.008
		camera_pitch = clampf(camera_pitch+event.relative.y*0.006,-0.15,0.8)


func _update_preview_camera() -> void:
	var target := global_position+Vector3(0,1.25,0)
	preview_camera.global_position = target+Vector3(sin(camera_yaw)*camera_distance,
		0.5+sin(camera_pitch)*camera_distance,-cos(camera_yaw)*camera_distance)
	preview_camera.look_at(target)


func _create_showcase() -> void:
	var stage := Node3D.new()
	preview_stage = stage
	stage.name = "StandalonePreview"
	get_parent().add_child(stage)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.018,0.023,0.024)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.52,0.60,0.62)
	environment.environment.ambient_light_energy = 0.45
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	stage.add_child(environment)
	var floor_body := StaticBody3D.new()
	stage.add_child(floor_body)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200,0.1,200)
	shape.position.y = -0.05
	floor_body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(200,200)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.045,0.048,0.043)
	floor_material.roughness = 0.95
	floor_mesh.material_override = floor_material
	stage.add_child(floor_mesh)
	for entry in [[Vector3(-3,4,-4),Color(0.8,0.89,1),3.0],
			[Vector3(3,2,-1),Color(0.76,0.82,0.86),1.3],
			[Vector3(1,3,3),Color(0.55,0.75,0.85),3.0]]:
		var light := OmniLight3D.new()
		light.position = entry[0]
		light.light_color = entry[1]
		light.light_energy = entry[2]
		light.omni_range = 12
		light.shadow_enabled = true
		stage.add_child(light)
	preview_camera = Camera3D.new()
	preview_camera.fov = 40
	preview_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.add_child(preview_camera)
	preview_camera.make_current()
	_update_preview_camera()
	var hud := CanvasLayer.new()
	stage.add_child(hud)
	var title := Label.new()
	title.text = "D R E K A V A C"
	title.position = Vector2(36,26)
	title.add_theme_font_size_override("font_size",26)
	title.modulate = Color(0.83,0.82,0.73)
	hud.add_child(title)
	preview_status = Label.new()
	preview_status.position = Vector2(36,66)
	preview_status.add_theme_font_size_override("font_size",16)
	preview_status.modulate = Color(0.6,0.65,0.62)
	hud.add_child(preview_status)
	var controls := HBoxContainer.new()
	controls.position = Vector2(36,110)
	controls.add_theme_constant_override("separation",12)
	hud.add_child(controls)
	var moves := HBoxContainer.new()
	moves.position = Vector2(36,196)
	moves.add_theme_constant_override("separation",8)
	hud.add_child(moves)
	for move: StringName in Moves.TABLE:
		if move == &"Scream" or not animation_player.has_animation(move):
			continue
		var pick := Button.new()
		pick.text = move
		pick.pressed.connect(pin_move.bind(move))
		moves.add_child(pick)
	for entry in [["Scream · Space",scream],["Walk / Idle · W",toggle_walk]]:
		var button := Button.new()
		button.text = entry[0]
		button.pressed.connect(entry[1])
		controls.add_child(button)
	var hint := Label.new()
	hint.text = "Right-drag to orbit  ·  Mouse wheel to zoom"
	hint.position = Vector2(36,156)
	hint.add_theme_font_size_override("font_size",16)
	hint.modulate = Color(0.6,0.65,0.62)
	hud.add_child(hint)
