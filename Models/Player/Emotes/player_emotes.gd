extends Node3D

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
const Fit := preload("res://Models/Player/Emotes/hand_fit.gd")
const InFront := preload("res://Models/Player/in_front.gd")
const Sounds := preload("res://SFX/interaction_sounds.gd")
const FocusGlow := preload("res://Items/focus_glow.gd")
const REACH_TIME := 0.16
## An open hand on its way to something.
const FLAT_HAND := [Vector3(-0.05, 0.02, 0.0), Vector3(-0.05, 0.02, 0.0), Vector3(-0.05, 0.02, 0.0), Vector3(-0.05, 0.02, 0.0), Vector3(0.0, 0.0, 0.0)]
const OPEN_GRIP := [Vector3(0.30, 0.38, 0.20), Vector3(0.24, 0.34, 0.20), Vector3(0.20, 0.30, 0.18), Vector3(0.18, 0.30, 0.18), Vector3(0.10, 0.06, 0.02)]
## Where the hand takes what it picked up, below the left edge of the view.
const POCKET := Vector3(-0.34, -0.66, -0.30)
const REST := Vector3(-0.30, -0.56, -0.44)
const RELAXED := [Vector3(0.18, 0.28, 0.16), Vector3(0.14, 0.24, 0.15), Vector3(0.10, 0.18, 0.10), Vector3(0.08, 0.16, 0.10), Vector3(0.16, 0.12, 0.08)]
# Little, ring, middle, index, thumb. Each entry contains the three joint bends.
const FIST := [Vector3(1.70, 1.93, 1.15), Vector3(1.70, 1.95, 1.15), Vector3(1.68, 1.95, 1.15), Vector3(1.64, 1.95, 1.15), Vector3(0.16, 0.12, 0.08)]
# Tight fist with the thumb straight up beside the index knuckle.
const LIKE := [FIST[0], FIST[1], FIST[2], FIST[3], Vector3(0.10, -0.08, -0.22)]
# Fist with the middle finger straight and the thumb folded over the curled index and ring fingers.
const MIDDLE := [FIST[0], FIST[1], Vector3(0.02, 0.05, 0.04), FIST[3], Vector3(0.65, 0.45, 0.80)]
# Final hand placement for each gesture, relative to the camera.
const GESTURES := {
	# Knuckles forward, palm turned toward the camera, thumb pointing straight up.
	&"like": {pose = LIKE, swing = 0.30, reach = Vector3(-0.17, -0.21, -0.46), turn = Vector3(-0.25, 0.75, -0.80), wrist = 0.0},
	# Palm toward the camera so the back of the hand faces whoever is in front.
	&"middle": {pose = MIDDLE, swing = -0.30, reach = Vector3(-0.17, -0.22, -0.46), turn = Vector3(-0.22, 0.22, -0.10)},
}
const SMOKE := [Vector3(0.73, 0.91, 0.58), Vector3(0.64, 0.86, 0.46), Vector3(0.17, 0.26, 0.14), Vector3(0.12, 0.23, 0.11), Vector3(0.30, 0.37, 0.16)]
# The cigarette rests between the index and middle fingers, so only the others move with each drag.
const DRAG := [Vector3(1.05, 1.20, 0.70), Vector3(0.92, 1.10, 0.60), SMOKE[2], SMOKE[3], Vector3(0.42, 0.55, 0.40)]
const ASH_FLICK := [Vector3(0.80, 0.95, 0.60), Vector3(0.70, 0.90, 0.50), SMOKE[2], SMOKE[3], Vector3(0.10, 0.75, 0.70)]
# Measured against the pack: the fingers wrap its far edge, the little finger carries it from below.
const PACK_GRIP := [Vector3(0.05, 1.60, 0.65), Vector3(0.34, 1.14, 0.90), Vector3(0.46, 1.16, 1.10), Vector3(0.16, 1.48, 0.45), Vector3(0.34, 0.95, 0.95)]
const PACK_TAP := [Vector3(0.05, 1.60, 0.65), Vector3(0.34, 1.14, 0.90), Vector3(0.46, 1.16, 1.10), Vector3(0.10, 1.40, 0.40), Vector3(0.20, 0.55, 0.45)]
# The lighter stands out of the thumb side of a loose fist; the thumb swings over to its wheel.
const LIGHTER_GRIP := [Vector3(1.10, 1.80, 0.95), Vector3(1.00, 1.80, 0.90), Vector3(0.86, 1.80, 0.77), Vector3(0.56, 1.80, 0.94), Vector3(0.15, 0.95, 1.15)]
const LIGHTER_STRIKE := [LIGHTER_GRIP[0], LIGHTER_GRIP[1], LIGHTER_GRIP[2], LIGHTER_GRIP[3], Vector3(-0.33, 0.92, 0.79)]
# It comes in from below and behind, clear of the hand with the cigarette.
const LIGHTER_TURN := Vector3(0.420, -2.002, 0.643)
# Thumb side up and the front of the pack toward the camera.
const PACK_TURN := Vector3(-0.25, 0.10, -0.85)
const LID_OPEN := 2.06
## Where a thing sits in the closed hand, seen from the wrist.
const GRIP := Vector3(-0.011, 0.102, 0.028)
## The middle of a fist around a rope or a shaft.
const SHAFT_HOLE := Vector3(0.0, 0.088, 0.026)
## Where the palm faces while reaching, in view space: down on most things, up under the edge of a lid.
const PALM_DOWN := Vector3(0.35, -1.0, 0.1)
const PALM_ACROSS := Vector3(1.0, -0.15, 0.1)
const PALM_UP := Vector3(0.25, 1.0, 0.25)
## The hand follows the arm, lifted a little at the wrist.
const WRIST_LIFT := 0.30
const REACH_WRIST_LIMIT := 0.60
## Shoulder to wrist of an outstretched arm. Whatever is further off, the body leans to.
const ARM_REACH := 0.54
## Shoulder to what the hand holds.
const GRASP_REACH := 0.59
## The same with the knuckles upright, which costs some of it at the wrist.
const UPRIGHT_REACH := 0.54
const GRASP_ACROSS := 0.35
const TREMOR := 0.007
# Both hands wrap the sledgehammer shaft; the upper hand sits a little looser so it can slide.
const SHAFT_GRIP := [Vector3(1.42, 1.58, 1.05), Vector3(1.38, 1.56, 1.02), Vector3(1.32, 1.52, 0.98), Vector3(1.24, 1.46, 0.92), Vector3(0.70, 0.50, 0.35)]
# Points along the shaft (in sledgehammer space) where each hand holds it.
const UPPER_GRIP := 0.175
const LOWER_GRIP := 0.035
# The hammer hands sit at the edge of the view, where a flared elbow would show the end of the arm.
const HAMMER_WRIST_LIMIT := 1.15
# Turned in to light the cigarette; any straighter and the forearm lies across the view.
const LIGHTER_WRIST_LIMIT := 0.73
const RIGHT_SHOULDER := Vector3(0.32, -0.60, -0.14)
const LEFT_SHOULDER := Vector3(-0.32, -0.60, -0.14)
## The shoulder comes forward with an arm that reaches.
const REACH_SHOULDER := Vector3(-0.25, -0.38, -0.10)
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
@onready var lid: Node3D = $Hand/Lighter/Model.find_child("Lid")
@onready var flame: Node3D = $Hand/Lighter/Flame
@onready var exhale_smoke: CPUParticles3D = $Exhale

var sequence: Tween
var right_hand: Node3D
var hammer_left: Node3D
var right_skeleton: Skeleton3D
var hammer_skeleton: Skeleton3D
var pose: Array = RELAXED.duplicate()
var thumb_swing := 0.0
var wrist_limit := Arm.WRIST_LIMIT
var right_borrowed := false
var is_gripping_hammer := false
var flame_time := 0.0
var tremor_time := 0.0
var mental_health_reward := 0.0
## How each hand lies around the sledgehammer, see _shaft_fit().
var _upper_hold := {}
var _lower_hold := {}
## A hand that only reaches for something makes way for the next thing at once.
var _reaching := false
## The copy of a picked up item on its way from the world into the bag.
var _taken: Node3D
var _take_order := 0
## The skin of the hands here, see in_front.gd.
var _skin: Array[BaseMaterial3D] = []
## What a reaching hand must stay out of, the lines through the closed hand, and how far it keeps back for that.
var _solids := []
var _reach_wrist := REACH_WRIST_LIMIT
var _closed_lines := PackedVector3Array()
var _way_out := Vector3.ZERO


func _ready() -> void:
	Arm.configure_anatomy($Hand/Anatomy)
	right_hand = Node3D.new()
	right_hand.name = "LightingHand"
	add_child(right_hand)
	right_skeleton = Arm.add_anatomy(right_hand, true)
	hammer_left = Node3D.new()
	hammer_left.name = "HammerLeftHand"
	add_child(hammer_left)
	hammer_skeleton = Arm.add_anatomy(hammer_left, false)
	hammer_left.hide()
	for part in find_children("*", "MeshInstance3D", true, false):
		part.layers = Arm.VIEWMODEL_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	right_hand.hide()
	# The pack's relief map is broken: with it on, the front takes no light and goes black at night.
	for face: MeshInstance3D in pack.find_children("*", "MeshInstance3D", true, false):
		(face.get_active_material(0) as BaseMaterial3D).normal_enabled = false
	_skin = InFront.apply(skeleton)
	InFront.apply(self)
	InFront.apply(hammer)


func _unhandled_key_input(event: InputEvent) -> void:
	if not owner.can_use_items():
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if is_busy():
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
	if is_busy():
		return false
	if not owner.consume_cigarette(slot):
		return false
	mental_health_reward = 5.0
	_smoke_cigarette()
	return true


## True while the left hand smokes or makes a gesture.
func is_busy() -> bool:
	return sequence != null and sequence.is_valid() and sequence.is_running() and not _reaching


func _can_reach() -> bool:
	if is_busy() or owner.online_replica or owner.is_hiding() or owner.is_on_wheelbarrow():
		return false
	# The phone, the sledgehammer and the cross beside the flashlight already take the left hand.
	return not (owner.held_phone.visible or hammer.visible or owner.cross_in_left_hand and owner.has_raised_drekavac_cross())


## The left hand goes to `contact` (a point of `target`), moves along with it for `hold` seconds and lets go.
## `beside` is one more thing the hand stays out of, such as the box under a lid.
## Returns how long it takes to get there, 0 when the hand has something else to do.
func reach_for(target: Node3D, contact: Vector3, hold: float, reach_time := REACH_TIME, palm := PALM_DOWN, beside: Node3D = null) -> float:
	if not _can_reach():
		return 0.0
	reach_time += owner.feel.lean_time(target.to_global(contact), REACH_SHOULDER, _reach_of(palm), _most_lean(palm))
	_start_reach()
	var closed := SHAFT_GRIP if palm == PALM_ACROSS else HANDLE_GRIP
	_reach_wrist = HAMMER_WRIST_LIMIT if palm == PALM_ACROSS else REACH_WRIST_LIMIT
	_way_out = Vector3.ZERO
	# A rope runs through the closed hand. Everything else it stays out of.
	_solids = [] if palm == PALM_ACROSS else Fit.solids_of(FocusGlow.meshes_of(target))
	if beside:
		_solids.append_array(Fit.solids_of(FocusGlow.meshes_of(beside)))
	Arm.bend_fingers(skeleton, closed, -0.49)
	_closed_lines = Fit.lines_of(skeleton)
	_apply_pose(pose, thumb_swing)
	var start := hand.transform
	sequence.tween_method(func(weight: float): _reach_point(target, contact, palm, start, weight), 0.0, 1.0, reach_time)
	_animate_pose(closed, -0.49, reach_time)
	sequence.tween_method(func(_weight: float): _reach_point(target, contact, palm, start, 1.0), 0.0, 1.0, maxf(hold, 0.05))
	sequence.tween_callback(InFront.set_scale.bind(_skin, InFront.NEAR))
	_lower()
	return reach_time


func _start_reach() -> void:
	mental_health_reward = 0.0
	# A second thing right after the first: the hand goes on from where it is.
	var from := hand.transform if _reaching and hand.visible else Transform3D.IDENTITY
	_begin()
	_reaching = true
	if from != Transform3D.IDENTITY:
		hand.transform = from


func _reach_point(target: Node3D, contact: Vector3, palm: Vector3, start: Transform3D, weight: float) -> void:
	if is_instance_valid(target):
		var point := target.to_global(contact)
		owner.feel.lean_within(point, REACH_SHOULDER, _reach_of(palm), _most_lean(palm))
		var at := _hand_at(_in_view(point), palm, SHAFT_HOLE if palm == PALM_ACROSS else GRIP, GRASP_ACROSS if palm == PALM_ACROSS else 1.0)

		_way_out = Fit.way_out(_solids, get_global_transform_interpolated() * at, _closed_lines, _way_out)
		hand.transform = start.interpolate_with(at.translated_local(_way_out), weight)
		# The thing it holds has to be able to hide the fingers behind it.
		InFront.set_scale(_skin, 1.0 if weight > 0.5 else InFront.NEAR)


func _reach_of(palm: Vector3) -> float:
	return UPRIGHT_REACH if palm == PALM_ACROSS else GRASP_REACH


## The well rope hangs further off than anything else, over its wall.
func _most_lean(palm: Vector3) -> float:
	return 1.04 if palm == PALM_ACROSS else 0.84


## `point` from the world as the view shows it in this very frame, also while the view moves.
func _in_view(point: Vector3) -> Vector3:
	return get_global_transform_interpolated().affine_inverse() * point


## The hand with its fingers closed around `point`, or as near to it as the arm goes. Both in view space.
## `across` is how much of the way the arm comes in from the side the hand takes over; the wrist bends for the rest.
func _hand_at(point: Vector3, palm := PALM_DOWN, grip := GRIP, across := 1.0) -> Transform3D:
	var way := (point - REACH_SHOULDER) * Vector3(across, 1.0, 1.0)
	var along := way.normalized()
	along = along.rotated(along.cross(Vector3.UP).normalized(), WRIST_LIFT)
	var inward := (palm - along * palm.dot(along)).normalized()
	if palm == PALM_ACROSS:
		# Around something upright: the knuckles in line with it, the thumb on top.
		var up := get_global_transform_interpolated().basis.inverse() * Vector3.UP
		along = way.slide(up).normalized().slerp(along, 0.4)
		inward = along.cross(up).normalized()
	var hand_turn := Basis(along.cross(inward), along, inward)
	return Transform3D(hand_turn, REACH_SHOULDER + (point - hand_turn * grip - REACH_SHOULDER).limit_length(ARM_REACH))


## Shows `thing` being taken: the hand goes out, closes on it and carries it down to the bag. The thing itself
## may vanish right away, because this moves a copy. `delay` waits for a lid that is still opening.
## Out of a deep box it comes up `rim` metres to the hand, which would otherwise go through the side.
func take(thing: Node3D, item: StringName, delay := 0.0, rim := 0.0) -> void:
	var copy := _copy_of(thing)
	if not copy:
		return
	_take_order += 1
	var order := _take_order
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
		if order != _take_order or not is_instance_valid(copy):
			if is_instance_valid(copy):
				copy.queue_free()
			return
	var box: AABB = copy.get_meta(&"box")
	var start := copy.global_transform
	var middle := box.get_center()
	var grasp := start * middle + Vector3.UP * rim
	var material := Sounds.grab(item)
	owner.feel.lean_to(start * middle, 3.5)
	var with_hand := _can_reach()
	var journey: Tween
	if with_hand:
		_start_reach()
		journey = sequence
	else:
		journey = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(_taken):
		_taken.queue_free()
	_taken = copy
	copy.reparent(self, true)
	var front := InFront.apply(copy, "taken", 1.0)
	var solids := Fit.solids_of(copy.get_children())
	# A bottle is taken by its side, flat things from above.
	var upright := start.basis * box.size
	var palm := PALM_ACROSS if absf(upright.y) > 1.6 * maxf(absf(upright.x), absf(upright.z)) else PALM_DOWN
	_reach_wrist = HAMMER_WRIST_LIMIT
	var hand_start := hand.transform
	# What lies further off than the arm reaches comes the last bit of the way to the hand.
	# The view leans in meanwhile, so both the hand and the thing are placed anew in every frame.
	# `grip` is where its middle goes in the hand, so that its surface lies against the palm.
	var size := start.basis.get_scale()
	# Something long turns in the hand to lie more across the fingers.
	var long_way := Vector3.ZERO
	var sides := (box.size * size).abs()
	if sides[sides.max_axis_index()] > 1.8 * (sides.x + sides.y + sides.z - sides[sides.max_axis_index()] - sides[sides.min_axis_index()]):
		long_way[sides.max_axis_index()] = 1.0
	var held := {hand = Transform3D.IDENTITY, thing = Transform3D.IDENTITY, grip = GRIP, lies = Transform3D.IDENTITY, side = 0.0}
	var reach_time := 0.24
	if with_hand:
		reach_time += owner.feel.lean_time(grasp, REACH_SHOULDER, _reach_of(palm))
	journey.tween_method(func(weight: float):
		if not is_instance_valid(copy):
			return
		var view := get_global_transform_interpolated()
		# The palm comes up beside it and lies down on it last.
		var gap := Vector3.BACK * 0.04 * (1.0 - smoothstep(0.6, 1.0, weight))
		var meeting := _hand_at(_in_view(grasp), palm, held.grip + gap, GRASP_ACROSS)
		var world := view.affine_inverse() * start
		var turned := world.basis
		if with_hand and long_way != Vector3.ZERO:
			var lies := (world.basis * long_way).normalized()
			if held.side == 0.0:
				held.side = signf(lies.dot(meeting.basis.x) + 0.001)
			turned = Basis(Quaternion.IDENTITY.slerp(Quaternion(lies, meeting.basis.x * held.side), 0.35)) * world.basis
		if weight < 0.6:
			held.grip = _grip_on(solids, copy, middle, turned, meeting.basis)
			meeting = _hand_at(_in_view(grasp), palm, held.grip + gap, GRASP_ACROSS)
		var held_at: Vector3 = meeting * (held.grip + gap)
		InFront.set_scale(front, lerpf(1.0, InFront.NEAR, smoothstep(0.0, 0.4, weight)))
		if with_hand:
			owner.feel.lean_within(grasp, REACH_SHOULDER, _reach_of(palm))
			hand.transform = hand_start.interpolate_with(meeting, smoothstep(0.0, 0.85, weight))
		var way := smoothstep(0.6, 1.0, weight)
		var to_hand := held_at - world.basis * middle - world.origin
		# It is lifted on the way, over the rim of whatever it lay in.
		var lift := view.basis.inverse() * Vector3.UP * (minf(to_hand.length() * 0.6, 0.35) * sin(way * PI) if rim == 0.0 else 0.0)
		var middle_at := world * middle + to_hand * way + lift
		var turn := Quaternion.IDENTITY.slerp((turned * world.basis.inverse()).get_rotation_quaternion(), way)
		copy.transform = Transform3D(Basis(turn) * world.basis, middle_at - Basis(turn) * world.basis * middle)
		held.hand = meeting
		held.lies = meeting.affine_inverse() * Transform3D(turned, meeting * held.grip - turned * middle)
		held.thing = meeting.affine_inverse() * copy.transform
	, 0.0, 1.0, reach_time).set_trans(Tween.TRANS_LINEAR)
	if with_hand:
		# A thick thing would already be in the way of bent fingers.
		var flat := sides[sides.min_axis_index()] > 0.06
		_animate_pose(FLAT_HAND if flat else OPEN_GRIP, -0.2, reach_time - 0.09)
		var around := {pose = [], swing = 0.0}
		journey.parallel().tween_method(func(weight: float):
			if not is_instance_valid(copy):
				return
			if around.pose.is_empty():
				# As it will lie in the hand, which is where the fingers have to fit.
				var closing := copy.transform
				copy.transform = held.hand * held.lies
				around.merge(Fit.close_around(skeleton, solids, global_transform * (held.hand as Transform3D), SHAFT_GRIP, -0.35), true)
				copy.transform = closing
			_apply_pose(_blend(FLAT_HAND if flat else OPEN_GRIP, around.pose, weight), lerpf(-0.2, around.swing, weight))
		, 0.0, 1.0, 0.09).set_delay(reach_time - 0.09)
	journey.tween_callback(func():
		Sounds.play(self, material, hand.global_position if with_hand else start * middle, -13.0, 10.0)
		owner.feel.kick(Vector3(-0.35, 0.0, 0.3), Vector3(0.0, -0.5, 0.0)))
	journey.tween_interval(0.05)
	# Long things need to sink further before they are out of sight.
	var longest := (box.size * size)[box.size.max_axis_index()]
	journey.tween_method(func(weight: float):
		var stowed := Transform3D(held.hand.basis * Basis.from_euler(Vector3(0.5, 0.2, 0.3)), POCKET + Vector3.DOWN * longest * 0.6)
		var at: Transform3D = held.hand.interpolate_with(stowed, weight)
		if with_hand:
			hand.transform = at
		if is_instance_valid(copy):
			copy.transform = at * held.thing
	, 0.0, 1.0, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	journey.tween_callback(func():
		Sounds.play(self, &"pocket", global_transform * POCKET, -17.0, 8.0)
		if is_instance_valid(copy):
			copy.queue_free())
	journey.tween_interval(0.05)


## Where the middle of a thing goes in the hand for its near side to lie on the palm.
func _grip_on(solids: Array, copy: Node3D, middle: Vector3, turned: Basis, hand_turn: Basis) -> Vector3:
	var at := copy.transform
	copy.transform = Transform3D(turned, hand_turn * GRIP - turned * middle)
	var surface := Fit.surface_before_palm(solids, global_transform * Transform3D(hand_turn, Vector3.ZERO))
	copy.transform = at
	return GRIP if is_nan(surface) else GRIP + Vector3.BACK * (Fit.PALM_SKIN - surface)


## The meshes of `thing` alone, standing exactly where it stands. Null when there is nothing to see.
func _copy_of(thing: Node3D) -> Node3D:
	var world := get_tree().current_scene
	if not world or not thing.is_inside_tree():
		return null
	var copy := Node3D.new()
	copy.name = "TakenItem"
	var box := AABB()
	for part: MeshInstance3D in FocusGlow.meshes_of(thing):
		if not part.mesh or not part.is_visible_in_tree():
			continue
		var twin := MeshInstance3D.new()
		twin.mesh = part.mesh
		twin.material_override = part.material_override
		for surface in part.get_surface_override_material_count():
			twin.set_surface_override_material(surface, part.get_surface_override_material(surface))
		twin.layers = part.layers | Arm.VIEWMODEL_LAYER
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		twin.transform = thing.global_transform.affine_inverse() * part.global_transform
		var bounds := twin.transform * part.mesh.get_aabb()
		box = bounds if copy.get_child_count() == 0 else box.merge(bounds)
		copy.add_child(twin)
	if copy.get_child_count() == 0:
		copy.free()
		return null
	copy.set_meta(&"box", box)
	world.add_child(copy)
	copy.global_transform = thing.global_transform
	copy.reset_physics_interpolation()
	return copy


func _process(delta: float) -> void:
	if hammer.visible != is_gripping_hammer:
		is_gripping_hammer = hammer.visible
		hammer_left.visible = is_gripping_hammer
		if is_gripping_hammer:
			right_hand.show()
			_fit_hands_to_shaft()
		elif not right_borrowed:
			right_hand.hide()
	follow_hammer()
	if hand.visible:
		tremor_time += delta
		_apply_pose(pose, thumb_swing)
		Arm.aim_forearm(skeleton, to_global(REACH_SHOULDER if _reaching else LEFT_SHOULDER), _reach_wrist if _reaching else wrist_limit)
	if right_hand.visible and not is_gripping_hammer:
		Arm.aim_forearm(right_skeleton, to_global(RIGHT_SHOULDER), LIGHTER_WRIST_LIMIT)
	if flame.is_visible_in_tree():
		flame_time += delta
		# It burns upward, however the lighter is held.
		flame.global_basis = global_basis.scaled_local(Vector3(1, 0.95 + 0.13 * sin(flame_time * 41), 1))


## Puts both hands back on the shaft, wherever the sledgehammer is now.
func follow_hammer() -> void:
	if not is_gripping_hammer:
		return
	var shaft := global_transform.affine_inverse() * hammer.global_transform
	right_hand.transform = _shaft_hold(shaft, UPPER_GRIP, RIGHT_SHOULDER, _upper_hold.hole)
	hammer_left.transform = _shaft_hold(shaft, LOWER_GRIP, LEFT_SHOULDER, _lower_hold.hole)
	Arm.aim_forearm(right_skeleton, to_global(RIGHT_SHOULDER), HAMMER_WRIST_LIMIT)
	Arm.aim_forearm(hammer_skeleton, to_global(LEFT_SHOULDER), HAMMER_WRIST_LIMIT)


## Places a hand so its curled fingers close around the shaft at `along`, with the
## knuckle line running up the shaft (thumb side toward the head) and the wrist
## turned toward that arm's shoulder.
func _shaft_hold(shaft: Transform3D, along: float, shoulder: Vector3, hole: Vector3) -> Transform3D:
	var up := shaft.basis.y.normalized()
	var centre := shaft * Vector3(0.0, along, 0.0)
	var toward_fingers := (centre - shoulder).slide(up).normalized()
	# The mirrored right hand has its thumb on +X, the left hand on -X.
	var across := up if shoulder.x > 0.0 else -up
	var palm := across.cross(toward_fingers)
	var basis := Basis(across, toward_fingers, palm)
	# Where the shaft passes through the closed fist, in hand space.
	return Transform3D(basis, centre - basis * hole)


## Lays the shaft against both palms and closes the fingers only until they meet it. Measured once.
func _fit_hands_to_shaft() -> void:
	if _upper_hold.is_empty():
		_upper_hold = _shaft_fit(right_hand, right_skeleton, UPPER_GRIP, RIGHT_SHOULDER)
		_lower_hold = _shaft_fit(hammer_left, hammer_skeleton, LOWER_GRIP, LEFT_SHOULDER)
	Arm.bend_fingers(right_skeleton, _upper_hold.pose, _upper_hold.swing)
	Arm.bend_fingers(hammer_skeleton, _lower_hold.pose, _lower_hold.swing)


func _shaft_fit(holder: Node3D, rig: Skeleton3D, along: float, shoulder: Vector3) -> Dictionary:
	var solids := Fit.solids_of(hammer.find_children("*", "MeshInstance3D", true, false))
	var shaft := global_transform.affine_inverse() * hammer.global_transform
	var hole := SHAFT_HOLE
	holder.transform = _shaft_hold(shaft, along, shoulder, hole)
	var surface := Fit.surface_before_palm(solids, holder.global_transform)
	if not is_nan(surface):
		hole.z += Fit.PALM_SKIN - surface
	holder.transform = _shaft_hold(shaft, along, shoulder, hole)
	var fit := Fit.close_around(rig, solids, holder.global_transform, SHAFT_GRIP, -0.35)
	fit.hole = hole
	return fit


func _begin() -> void:
	if sequence and sequence.is_valid():
		sequence.kill()
	_reaching = false
	_cleanup()
	InFront.set_scale(_skin, InFront.NEAR)
	caretaker.set_emote_arm_hidden(false, true)
	hand.show()
	fill.show()
	wrist_limit = Arm.WRIST_LIMIT
	hand.position = REST
	hand.rotation = Vector3(0.1, -0.3, -0.15)
	_apply_pose(RELAXED, 0.0)
	sequence = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sequence.finished.connect(_finish)
	owner._update_equipped_model()


func _gesture(spec: Dictionary) -> void:
	_begin()
	wrist_limit = spec.get("wrist", Arm.WRIST_LIMIT)
	var held := Basis.from_euler(spec.turn)
	var lowered := Basis.from_euler(Vector3(0.10, -0.3, -0.15))
	# Raise with a soft settle while the fingers roll shut from the little finger, then the
	# finger that carries the gesture springs up and the hand pushes toward the target.
	_turn(hand.basis, held, 0.34)
	sequence.parallel().tween_property(hand, "position", spec.reach, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_animate_pose(FIST, 0.0, 0.24, [], NAN, 0.45)
	_animate_pose(spec.pose, spec.swing, 0.26, FIST, 0.0, 0.35, 0.24)
	var jab: Vector3 = spec.reach + Vector3(0.012, 0.018, -0.035)
	sequence.tween_property(hand, "position", jab, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	sequence.tween_property(hand, "position", spec.reach, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sequence.tween_interval(0.52)
	_turn(held, lowered, 0.38)
	sequence.parallel().tween_property(hand, "position", REST, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_animate_pose(RELAXED, 0.0, 0.34, spec.pose, spec.swing, 0.35)


## Turns the hand along the shortest arc, so large wrist rolls never swing through odd angles.
func _turn(from: Basis, to: Basis, duration: float) -> void:
	var start := from.get_rotation_quaternion()
	var end := to.get_rotation_quaternion()
	sequence.tween_method(func(weight: float): hand.quaternion = start.slerp(end, weight), 0.0, 1.0, duration)


func _smoke_cigarette() -> void:
	_begin()
	pack.show()
	_apply_pose(PACK_GRIP, 0.52)
	_move(hand, Vector3(-0.17, -0.17, -0.42), PACK_TURN, 0.42)
	# The thumb taps the lid while the pack is looked at.
	for tap in 2:
		sequence.tween_interval(0.06)
		_animate_pose(PACK_TAP, 0.62, 0.14, PACK_GRIP, 0.52)
		_animate_pose(PACK_GRIP, 0.52, 0.10, PACK_TAP, 0.62, 0.0, 0.14)
		sequence.parallel().tween_callback(_sound.bind(&"grab_paper", -26.0))
		sequence.parallel().tween_interval(0.24)
	_move(hand, Vector3(-0.27, -0.46, -0.40), PACK_TURN, 0.30)
	sequence.tween_callback(_prepare_lighting)
	_move(hand, Vector3(-0.19, -0.20, -0.43), Vector3(-0.22, 0.05, -0.75), 0.48)
	sequence.parallel().tween_method(_raise_lighter, 0.0, 1.0, 0.48)
	sequence.parallel().tween_property(lid, "rotation:z", LID_OPEN, 0.14).set_delay(0.30)
	sequence.parallel().tween_callback(_sound.bind(&"lighter_open", -17.0)).set_delay(0.32)
	sequence.tween_callback(_sound.bind(&"lighter_strike", -15.0))
	sequence.tween_method(_strike, 0.0, 1.0, 0.12)
	sequence.tween_callback(flame.show)
	sequence.tween_method(_strike, 1.0, 0.0, 0.25)
	sequence.tween_interval(0.40)
	sequence.tween_callback(_ignite)
	sequence.tween_property(lid, "rotation:z", 0.0, 0.10)
	sequence.tween_callback(_sound.bind(&"lighter_shut", -17.0))
	sequence.tween_property(right_hand, "position", Vector3(0.30, -0.55, -0.38), 0.38)
	sequence.tween_callback(_hide_right)
	for drag in 2:
		_move(hand, Vector3(-0.12, -0.17, -0.22), Vector3(-0.28, 0.10, -0.75), 0.48)
		_animate_pose(DRAG, -0.10, 0.48, SMOKE, -0.18, 0.3)
		sequence.tween_callback(_draw_ember)
		sequence.tween_interval(0.65)
		_move(hand, Vector3(-0.23, -0.26, -0.43), Vector3(-0.20, -0.02, -0.66), 0.50)
		_animate_pose(SMOKE, -0.18, 0.50, DRAG, -0.10, 0.3)
		sequence.tween_callback(_exhale)
		sequence.tween_interval(0.45)
		_flick_ash()
		sequence.tween_interval(0.30)
	_lower()


## A thumb flick against the filter, with the wrist answering it.
func _flick_ash() -> void:
	var held := Vector3(-0.20, -0.02, -0.66)
	sequence.tween_property(hand, "rotation", held + Vector3(-0.05, 0.0, 0.06), 0.14)
	_animate_pose(ASH_FLICK, -0.05, 0.14, SMOKE, -0.18)
	sequence.tween_property(hand, "rotation", held + Vector3(0.07, 0.0, -0.05), 0.06)
	_animate_pose(SMOKE, -0.18, 0.06, ASH_FLICK, -0.05)
	sequence.tween_property(hand, "rotation", held, 0.10)


func _strike(weight: float) -> void:
	Arm.bend_fingers(right_skeleton, _blend(LIGHTER_GRIP, LIGHTER_STRIKE, weight), lerpf(0.18, 0.40, weight))


func _prepare_lighting() -> void:
	pack.hide()
	cigarette.show()
	_apply_pose(SMOKE, -0.18)
	var knuckles := _smoking_finger_midpoint(1)
	var tips := _smoking_finger_midpoint(2)
	# Far enough out for the other hand to get at its tip.
	cigarette.position = knuckles.lerp(tips, 0.35) + knuckles.direction_to(tips) * 0.02
	cigarette.basis = Basis.looking_at(knuckles.direction_to(tips), Vector3.BACK)
	right_borrowed = true
	caretaker.set_emote_arm_hidden(true, true)
	right_hand.position = Vector3(0.30, -0.55, -0.38)
	right_hand.rotation = LIGHTER_TURN
	right_hand.show()
	lighter.reparent(right_hand, false)
	# Upright along the thumb side, front away from the palm.
	lighter.transform = Transform3D(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, Vector3(0.0295, 0.089, 0.0275))
	lighter.show()
	lid.rotation.z = 0.0
	_strike(0.0)


func _smoking_finger_midpoint(joint: int) -> Vector3:
	var index := skeleton.get_bone_global_pose(skeleton.find_bone("Index%d" % joint)).origin
	var middle := skeleton.get_bone_global_pose(skeleton.find_bone("Middle%d" % joint)).origin
	return hand.to_local(skeleton.to_global((index + middle) * 0.5))


func _raise_lighter(weight: float) -> void:
	var lighter_tip := right_hand.to_local(lighter.to_global(flame.position))
	var target := to_local(lit_tip.global_position) + Vector3.DOWN * 0.014 - right_hand.basis * lighter_tip
	right_hand.position = Vector3(0.30, -0.55, -0.38).lerp(target, weight)


func _move(node: Node3D, target: Vector3, turn: Vector3, duration: float) -> void:
	sequence.tween_property(node, "position", target, duration)
	sequence.parallel().tween_property(node, "rotation", turn, duration)


## Bends the fingers from one pose to another alongside the current step. `stagger` is the share of
## the time by which the thumb trails the little finger; `delay` holds the whole move back.
func _animate_pose(target: Array, swing: float, duration: float, from: Array = [], from_swing := NAN, stagger := 0.0, delay := 0.0) -> void:
	var source := from.duplicate() if not from.is_empty() else pose.duplicate()
	var source_swing := thumb_swing if is_nan(from_swing) else from_swing
	sequence.parallel().tween_method(func(weight: float):
		var blended: Array = []
		var eased := 0.0
		for i in 5:
			eased = smoothstep(0.0, 1.0, (weight - stagger * i / 4.0) / (1.0 - stagger))
			blended.append(source[i].lerp(target[i], eased))
		_apply_pose(blended, lerpf(source_swing, swing, eased))
	, 0.0, 1.0, duration).set_trans(Tween.TRANS_LINEAR).set_delay(delay)


func _blend(from: Array, to: Array, weight: float) -> Array:
	var blended: Array = []
	for i in 5:
		blended.append(from[i].lerp(to[i], weight))
	return blended


func _apply_pose(target: Array, swing: float) -> void:
	pose = target.duplicate()
	thumb_swing = swing
	# A held hand is never perfectly still.
	var alive: Array = []
	for i in 5:
		alive.append(target[i] + Vector3.ONE * TREMOR * sin(tremor_time * (5.3 + i * 1.7) + i * 2.1))
	Arm.bend_fingers(skeleton, alive, swing)


func _ignite() -> void:
	flame.hide()
	lit_tip.show()
	tip_smoke.emitting = true


func _sound(sound: StringName, volume: float) -> void:
	Sounds.play(self, sound, hand.global_position, volume, 9.0)


func _draw_ember() -> void:
	_sound(&"inhale", -24.0)
	owner.feel.tilt(2.5, 3.0)
	lit_tip.scale = Vector3(1.28, 1.28, 1.05)
	tip_smoke.emitting = false


func _exhale() -> void:
	_sound(&"exhale", -23.0)
	owner.feel.tilt(0.0, 2.2)
	lit_tip.scale = Vector3.ONE
	tip_smoke.emitting = true
	exhale_smoke.restart()
	exhale_smoke.emitting = true


## Something else wants the hands: a hand that only reaches or carries a thing to the bag drops out of the way.
func let_go() -> void:
	_take_order += 1
	if _reaching:
		sequence.kill()
		_finish()


func _hide_right() -> void:
	right_hand.hide()
	if right_borrowed:
		caretaker.set_emote_arm_hidden(true, false)
		right_borrowed = false


func _cleanup() -> void:
	_hide_right()
	if is_instance_valid(_taken):
		_taken.queue_free()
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
	_reaching = false
	owner.change_mental_health(mental_health_reward)
	mental_health_reward = 0.0
	_cleanup()
	hand.hide()
	fill.hide()
	caretaker.set_emote_arm_hidden(false, false)
	owner._update_equipped_model()
