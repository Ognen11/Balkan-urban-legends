extends Node3D

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
const DOOR_REACH_TIME := 0.16
const REST := Vector3(-0.30, -0.56, -0.44)
const RELAXED := [Vector3(0.18, 0.28, 0.16), Vector3(0.14, 0.24, 0.15), Vector3(0.10, 0.18, 0.10), Vector3(0.08, 0.16, 0.10), Vector3(0.16, 0.12, 0.08)]
# Little, ring, middle, index, thumb. Each entry contains the three joint bends.
const LIKE := [Vector3(1.12, 1.58, 0.90), Vector3(1.15, 1.62, 0.92), Vector3(1.12, 1.60, 0.88), Vector3(1.08, 1.54, 0.82), Vector3(0.03, 0.08, 0.04)]
const MIDDLE := [Vector3(1.06, 1.62, 0.95), Vector3(1.10, 1.65, 0.92), Vector3(0.04, 0.04, 0.06), Vector3(1.10, 1.60, 0.90), Vector3(0.69, 0.73, 0.45)]
const SMOKE := [Vector3(0.73, 0.91, 0.58), Vector3(0.64, 0.86, 0.46), Vector3(0.17, 0.26, 0.14), Vector3(0.12, 0.23, 0.11), Vector3(0.30, 0.37, 0.16)]
const PACK_GRIP := [Vector3(0.54, 0.79, 0.42), Vector3(0.49, 0.75, 0.40), Vector3(0.44, 0.72, 0.37), Vector3(0.38, 0.61, 0.35), Vector3(0.43, 0.35, 0.17)]
const HANDLE_GRIP := [Vector3(0.72, 0.92, 0.48), Vector3(0.66, 0.90, 0.52), Vector3(0.60, 0.84, 0.53), Vector3(0.49, 0.78, 0.46), Vector3(0.47, 0.36, 0.20)]

@onready var hand: Node3D = $Hand
@onready var fill: OmniLight3D = $EmoteFill
@onready var caretaker: Node3D = owner.get_node("Caretaker")
@onready var hammer: Node3D = get_parent().get_node("HammerPivot")
@onready var skeleton: Skeleton3D = $Hand/Anatomy.find_children("*", "Skeleton3D", true, false)[0]
@onready var pack: Node3D = $Hand/Pack
@onready var cigarette: Node3D = $Hand/Cigarette
@onready var lit_tip: Node3D = $Hand/Cigarette/LitTip
@onready var tip_smoke: CPUParticles3D = $Hand/Cigarette/TipSmoke
@onready var lighter: Node3D = $Hand/Lighter
@onready var flame: Node3D = $Hand/Lighter/Flame
@onready var exhale_smoke: CPUParticles3D = $Exhale

var sequence: Tween
var right_hand: Node3D
var right_skeleton: Skeleton3D
var left_sleeve: MeshInstance3D
var right_sleeve: MeshInstance3D
var pose: Array = RELAXED.duplicate()
var thumb_swing := 0.0
var right_borrowed := false
var is_gripping_hammer := false
var flame_time := 0.0
var mental_health_reward := 0.0


func _ready() -> void:
	Arm.configure_anatomy($Hand/Anatomy)
	right_hand = Node3D.new()
	right_hand.name = "LightingHand"
	add_child(right_hand)
	right_skeleton = Arm.add_anatomy(right_hand, true)
	for part in find_children("*", "MeshInstance3D", true, false):
		part.layers = Arm.VIEWMODEL_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	left_sleeve = Arm.add_sleeve(self)
	right_sleeve = Arm.add_sleeve(self)
	left_sleeve.hide()
	right_sleeve.hide()
	right_hand.hide()


func _unhandled_key_input(event: InputEvent) -> void:
	if not owner.is_gameplay_input_available():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if sequence and sequence.is_valid() and sequence.is_running():
		return
	match event.physical_keycode:
		KEY_F1:
			caretaker.broadcast_action(&"like")
			_gesture(LIKE, 0.64, Vector3(-0.24, -0.42, -1.22))
		KEY_F2:
			caretaker.broadcast_action(&"middle")
			_gesture(MIDDLE, -0.93, Vector3(-0.12, -0.38, -0.26))
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			var slot: int = event.physical_keycode - KEY_1
			if not smoke_from_slot(slot):
				return
		_:
			return
	get_viewport().set_input_as_handled()


func smoke_from_slot(slot: int) -> bool:
	if sequence and sequence.is_valid() and sequence.is_running():
		return false
	if not owner.consume_cigarette(slot):
		return false
	mental_health_reward = 20.0
	_smoke_cigarette()
	return true


func reach_for_door(pivot: Node3D, contact: Vector3, swing_time: float) -> float:
	if sequence and sequence.is_running():
		return 0.0
	mental_health_reward = 0.0
	_begin()
	var start := hand.transform
	sequence.tween_method(func(weight: float): _reach_handle(pivot, contact, start, weight), 0.0, 1.0, DOOR_REACH_TIME)
	_animate_pose(HANDLE_GRIP, -0.49, DOOR_REACH_TIME)
	sequence.tween_method(func(_weight: float): _reach_handle(pivot, contact, start, 1.0), 0.0, 1.0, swing_time * 0.68)
	_lower()
	return DOOR_REACH_TIME


func _reach_handle(pivot: Node3D, contact: Vector3, start: Transform3D, weight: float) -> void:
	if not is_instance_valid(pivot):
		return
	var target := to_local(pivot.to_global(contact))
	var hand_turn := Basis.from_euler(Vector3(-0.60, -0.25, -0.65 if target.x > -0.12 else -0.30))
	var grip := hand_turn * Vector3(-0.011, 0.102, 0.028)
	var shoulder := Vector3(-0.23, -0.29, -0.12)
	var wrist := shoulder + (target - grip - shoulder).limit_length(0.76)
	hand.transform = start.interpolate_with(Transform3D(hand_turn, wrist), weight)


func _process(delta: float) -> void:
	if hammer.visible != is_gripping_hammer:
		is_gripping_hammer = hammer.visible
		if is_gripping_hammer:
			right_hand.show()
			Arm.bend_fingers(right_skeleton, HANDLE_GRIP, -0.52)
		elif not right_borrowed:
			right_hand.hide()
	if is_gripping_hammer:
		var grip := global_transform.affine_inverse() * hammer.global_transform
		right_hand.position = grip * Vector3(0.025, 0.078, -0.035)
		right_hand.basis = grip.basis.orthonormalized() * Basis.from_euler(Vector3(0.0, 0.14, -0.72))
	left_sleeve.visible = hand.visible
	right_sleeve.visible = right_hand.visible
	if hand.visible:
		Arm.aim_sleeve(left_sleeve, hand.position, Vector3(-0.32, -0.60, -0.14), hand.basis.x)
	if right_hand.visible:
		Arm.aim_sleeve(right_sleeve, right_hand.position, Vector3(0.32, -0.60, -0.14), right_hand.basis.x)
	if flame.is_visible_in_tree():
		flame_time += delta
		flame.scale = Vector3(1, 0.95 + 0.13 * sin(flame_time * 41), 1)


func _begin() -> void:
	if sequence and sequence.is_valid():
		sequence.kill()
	_cleanup()
	caretaker.set_emote_arm_hidden(false, true)
	hand.show()
	fill.show()
	hand.position = REST
	hand.rotation = Vector3(0.1, -0.3, -0.15)
	_apply_pose(RELAXED, 0.0)
	sequence = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sequence.finished.connect(_finish)
	owner._update_equipped_model()


func _gesture(target: Array, swing: float, rotation_target: Vector3) -> void:
	_begin()
	_move(hand, Vector3(-0.19, -0.24, -0.49), rotation_target, 0.32)
	_animate_pose(target, swing, 0.30)
	sequence.tween_interval(0.74)
	_move(hand, REST, Vector3(0.10, -0.3, -0.15), 0.40)


func _smoke_cigarette() -> void:
	_begin()
	pack.show()
	_apply_pose(PACK_GRIP, -0.63)
	_move(hand, Vector3(-0.20, -0.25, -0.46), Vector3(0.08, -0.35, -0.18), 0.42)
	sequence.tween_interval(0.6)
	_move(hand, Vector3(-0.27, -0.43, -0.40), Vector3(0.12, -0.25, -0.25), 0.30)
	sequence.tween_callback(_prepare_lighting)
	_move(hand, Vector3(-0.19, -0.20, -0.43), Vector3(0.02, 0.08, -1.10), 0.48)
	sequence.parallel().tween_method(_raise_lighter, 0.0, 1.0, 0.48)
	sequence.tween_callback(flame.show)
	sequence.tween_interval(0.65)
	sequence.tween_callback(_ignite)
	sequence.tween_property(right_hand, "position", Vector3(0.30, -0.55, -0.38), 0.38)
	sequence.tween_callback(_hide_right)
	for drag in 2:
		_move(hand, Vector3(-0.12, -0.17, -0.22), Vector3(-0.18, 0.16, -1.0), 0.48)
		sequence.tween_callback(_draw_ember)
		sequence.tween_interval(0.65)
		_move(hand, Vector3(-0.23, -0.26, -0.43), Vector3(0.08, -0.12, -0.92), 0.50)
		sequence.tween_callback(_exhale)
		sequence.tween_interval(1.05)
	_lower()


func _prepare_lighting() -> void:
	pack.hide()
	cigarette.show()
	_apply_pose(SMOKE, -0.18)
	var knuckles := _smoking_finger_midpoint(1)
	var tips := _smoking_finger_midpoint(2)
	cigarette.position = knuckles.lerp(tips, 0.35)
	cigarette.basis = Basis.looking_at(knuckles.direction_to(tips), Vector3.BACK)
	right_borrowed = true
	caretaker.set_emote_arm_hidden(true, true)
	right_hand.position = Vector3(0.30, -0.55, -0.38)
	right_hand.rotation = Vector3(0.05, -0.25, 0.18)
	right_hand.show()
	lighter.reparent(right_hand, false)
	lighter.position = Vector3(0.024, 0.103, 0.041)
	lighter.rotation = Vector3(-0.15, 0.04, 0.23)
	lighter.show()
	Arm.bend_fingers(right_skeleton, HANDLE_GRIP, -0.57)


func _smoking_finger_midpoint(joint: int) -> Vector3:
	var index := skeleton.get_bone_global_pose(skeleton.find_bone("Index%d" % joint)).origin
	var middle := skeleton.get_bone_global_pose(skeleton.find_bone("Middle%d" % joint)).origin
	return hand.to_local(skeleton.to_global((index + middle) * 0.5))


func _raise_lighter(weight: float) -> void:
	var lighter_tip := right_hand.to_local(flame.global_position) + Vector3.UP * 0.018
	var target := to_local(lit_tip.global_position) - right_hand.basis * lighter_tip
	right_hand.position = Vector3(0.30, -0.55, -0.38).lerp(target, weight)


func _move(node: Node3D, target: Vector3, turn: Vector3, duration: float) -> void:
	sequence.tween_property(node, "position", target, duration)
	sequence.parallel().tween_property(node, "rotation", turn, duration)


func _animate_pose(target: Array, swing: float, duration: float) -> void:
	var source := pose.duplicate()
	var source_swing := thumb_swing
	sequence.parallel().tween_method(func(weight: float):
		var blended: Array = []
		for i in 5:
			blended.append(source[i].lerp(target[i], weight))
		_apply_pose(blended, lerpf(source_swing, swing, weight))
	, 0.0, 1.0, duration)


func _apply_pose(target: Array, swing: float) -> void:
	pose = target.duplicate()
	thumb_swing = swing
	Arm.bend_fingers(skeleton, target, swing)


func _ignite() -> void:
	flame.hide()
	lit_tip.show()
	tip_smoke.emitting = true


func _draw_ember() -> void:
	lit_tip.scale = Vector3(1.28, 1.28, 1.05)
	tip_smoke.emitting = false


func _exhale() -> void:
	lit_tip.scale = Vector3.ONE
	tip_smoke.emitting = true
	exhale_smoke.restart()
	exhale_smoke.emitting = true


func _hide_right() -> void:
	right_hand.hide()
	if right_borrowed:
		caretaker.set_emote_arm_hidden(true, false)
		right_borrowed = false


func _cleanup() -> void:
	_hide_right()
	pack.hide()
	cigarette.hide()
	lighter.hide()
	flame.hide()
	lit_tip.hide()
	lit_tip.scale = Vector3.ONE
	tip_smoke.emitting = false


func _lower() -> void:
	_move(hand, REST, Vector3(0.10, -0.3, -0.15), 0.42)


func _finish() -> void:
	owner.change_mental_health(mental_health_reward)
	mental_health_reward = 0.0
	_cleanup()
	hand.hide()
	fill.hide()
	caretaker.set_emote_arm_hidden(false, false)
	owner._update_equipped_model()
