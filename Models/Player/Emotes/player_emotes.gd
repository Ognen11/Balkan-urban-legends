extends Node3D

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
const DOOR_REACH_TIME := 0.16
const REST := Vector3(-0.30, -0.56, -0.44)
const RELAXED := [Vector3(0.18, 0.28, 0.16), Vector3(0.14, 0.24, 0.15), Vector3(0.10, 0.18, 0.10), Vector3(0.08, 0.16, 0.10), Vector3(0.16, 0.12, 0.08)]
# Little, ring, middle, index, thumb. Each entry contains the three joint bends.
# Tight fist with the thumb straight up beside the index knuckle.
const LIKE := [Vector3(1.62, 1.75, 1.15), Vector3(1.56, 1.74, 1.12), Vector3(1.50, 1.72, 1.08), Vector3(1.42, 1.66, 1.02), Vector3(0.22, -0.05, -0.12)]
# Fist with the middle finger straight and the thumb folded over the curled index and middle knuckles.
const MIDDLE := [Vector3(1.62, 1.75, 1.15), Vector3(1.56, 1.74, 1.12), Vector3(0.02, 0.03, 0.02), Vector3(1.48, 1.70, 1.10), Vector3(0.55, 0.60, 0.50)]
# Final hand placement for each gesture, relative to the camera.
const GESTURES := {
	# Knuckles forward, palm turned toward the camera, thumb pointing straight up.
	&"like": {pose = LIKE, swing = 0.95, reach = Vector3(-0.17, -0.22, -0.46), turn = Vector3(0.0, 1.0208, -1.4508)},
	# Palm toward the camera so the back of the hand faces whoever is in front.
	&"middle": {pose = MIDDLE, swing = -1.30, reach = Vector3(-0.17, -0.22, -0.46), turn = Vector3(0.15, -0.25, -0.12)},
}
const SMOKE := [Vector3(0.73, 0.91, 0.58), Vector3(0.64, 0.86, 0.46), Vector3(0.17, 0.26, 0.14), Vector3(0.12, 0.23, 0.11), Vector3(0.30, 0.37, 0.16)]
const PACK_GRIP := [Vector3(0.54, 0.79, 0.42), Vector3(0.49, 0.75, 0.40), Vector3(0.44, 0.72, 0.37), Vector3(0.38, 0.61, 0.35), Vector3(0.43, 0.35, 0.17)]
# Both hands wrap the sledgehammer shaft; the upper hand sits a little looser so it can slide.
const SHAFT_GRIP := [Vector3(1.42, 1.58, 1.05), Vector3(1.38, 1.56, 1.02), Vector3(1.32, 1.52, 0.98), Vector3(1.24, 1.46, 0.92), Vector3(0.70, 0.50, 0.35)]
# Points along the shaft (in sledgehammer space) where each hand holds it.
const UPPER_GRIP := 0.175
const LOWER_GRIP := 0.035
const RIGHT_SHOULDER := Vector3(0.32, -0.60, -0.14)
const LEFT_SHOULDER := Vector3(-0.32, -0.60, -0.14)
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
var hammer_left: Node3D
var hammer_left_sleeve: MeshInstance3D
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
	hammer_left = Node3D.new()
	hammer_left.name = "HammerLeftHand"
	add_child(hammer_left)
	Arm.bend_fingers(Arm.add_anatomy(hammer_left, false), SHAFT_GRIP, -0.35)
	hammer_left.hide()
	for part in find_children("*", "MeshInstance3D", true, false):
		part.layers = Arm.VIEWMODEL_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	left_sleeve = Arm.add_sleeve(self)
	hammer_left_sleeve = Arm.add_sleeve(self)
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
			play_gesture(&"like")
		KEY_F2:
			play_gesture(&"middle")
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			var slot: int = event.physical_keycode - KEY_1
			if not smoke_from_slot(slot):
				return
		_:
			return
	get_viewport().set_input_as_handled()


func play_gesture(gesture: StringName) -> void:
	caretaker.broadcast_action(gesture)
	_gesture(GESTURES[gesture])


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
		hammer_left.visible = is_gripping_hammer
		if is_gripping_hammer:
			right_hand.show()
			Arm.bend_fingers(right_skeleton, SHAFT_GRIP, -0.35)
		elif not right_borrowed:
			right_hand.hide()
	if is_gripping_hammer:
		var shaft := global_transform.affine_inverse() * hammer.global_transform
		right_hand.transform = _shaft_hold(shaft, UPPER_GRIP, RIGHT_SHOULDER)
		hammer_left.transform = _shaft_hold(shaft, LOWER_GRIP, LEFT_SHOULDER)
	left_sleeve.visible = hand.visible
	right_sleeve.visible = right_hand.visible
	hammer_left_sleeve.visible = hammer_left.visible
	if hammer_left.visible:
		Arm.aim_sleeve(hammer_left_sleeve, hammer_left.position, LEFT_SHOULDER, hammer_left.basis.x)
	if hand.visible:
		Arm.aim_sleeve(left_sleeve, hand.position, Vector3(-0.32, -0.60, -0.14), hand.basis.x)
	if right_hand.visible:
		Arm.aim_sleeve(right_sleeve, right_hand.position, Vector3(0.32, -0.60, -0.14), right_hand.basis.x)
	if flame.is_visible_in_tree():
		flame_time += delta
		flame.scale = Vector3(1, 0.95 + 0.13 * sin(flame_time * 41), 1)


## Places a hand so its curled fingers close around the shaft at `along`, with the
## knuckle line running up the shaft (thumb side toward the head) and the wrist
## turned toward that arm's shoulder.
func _shaft_hold(shaft: Transform3D, along: float, shoulder: Vector3) -> Transform3D:
	var up := shaft.basis.y.normalized()
	var centre := shaft * Vector3(0.0, along, 0.0)
	var toward_fingers := (centre - shoulder).slide(up).normalized()
	# The mirrored right hand has its thumb on +X, the left hand on -X.
	var across := up if shoulder.x > 0.0 else -up
	var palm := across.cross(toward_fingers)
	var basis := Basis(across, toward_fingers, palm)
	# Where the shaft passes through the closed fist, in hand space.
	return Transform3D(basis, centre - basis * Vector3(0.0, 0.088, 0.026))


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


func _gesture(spec: Dictionary) -> void:
	_begin()
	var held := Basis.from_euler(spec.turn)
	var lowered := Basis.from_euler(Vector3(0.10, -0.3, -0.15))
	# Raise with a soft settle while the fingers close, then a short push toward the target.
	_turn(hand.basis, held, 0.34)
	sequence.parallel().tween_property(hand, "position", spec.reach, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_animate_pose(spec.pose, spec.swing, 0.24)
	var jab: Vector3 = spec.reach + Vector3(0.012, 0.018, -0.035)
	sequence.tween_property(hand, "position", jab, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	sequence.tween_property(hand, "position", spec.reach, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sequence.tween_interval(0.52)
	_turn(held, lowered, 0.38)
	sequence.parallel().tween_property(hand, "position", REST, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_animate_pose(RELAXED, 0.0, 0.30, spec.pose, spec.swing)


## Turns the hand along the shortest arc, so large wrist rolls never swing through odd angles.
func _turn(from: Basis, to: Basis, duration: float) -> void:
	var start := from.get_rotation_quaternion()
	var end := to.get_rotation_quaternion()
	sequence.tween_method(func(weight: float): hand.quaternion = start.slerp(end, weight), 0.0, 1.0, duration)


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


func _animate_pose(target: Array, swing: float, duration: float, from: Array = [], from_swing := NAN) -> void:
	var source := from.duplicate() if not from.is_empty() else pose.duplicate()
	var source_swing := thumb_swing if is_nan(from_swing) else from_swing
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
