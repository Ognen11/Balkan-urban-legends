extends SkeletonModifier3D
## Carries his weight. The clips say how he moves; the ground says where he stands. A foot that comes
## down stays on that exact spot until the clip lifts it again, so he never slides: not on a slope, not
## in a turn, not when he goes a little faster or slower than the clip was made for. On all fours the
## hands do the same. In the air a limb follows the clip again, over whatever lies in its way.
## The body follows: it sinks until every standing leg reaches, lies along the hill on all fours,
## leans into turns and climbs, and looks where he looks.
## From one clip to the next he moves on from the pose he is in; nothing is mixed, so no joint can flip.
## The strike is laid over the upper body here, so that he can hit while his legs run on.

const Moves := preload("res://Models/Drekavac/drekavac_moves.gd")
const DETAIL_RANGE := 110.0
const RESTLESS_STEP := 0.30        # standing: a foot this far from where it belongs is moved
const STEP_TIME := 0.42
const UPPER_BODY := ["Spine", "Chest", "Neck", "Head", "Jaw", "Clavicle", "UpperArm", "Forearm", "Hand", "Index", "Middle", "Ring", "Thumb", "Ear"]

class Limb:
	var side := "L"
	var hand := false
	var root := -1
	var joint := -1
	var tip := -1
	var touch := -1                # the bone that stands on the ground: the ball of the foot, or the palm
	var length := 1.0
	var weight := 1.0              # how much the ground decides. Hands: only when he is down on them
	var placed := false
	var down := false
	var spot := Vector3.ZERO       # where it stands
	var normal := Vector3.UP
	var offset := Vector3.ZERO     # what is drawn, less what the clip says. Fades while in the air
	var drawn := Vector3.ZERO
	var stepping := -1.0           # a small step while standing, 0..1
	var step_from := Vector3.ZERO
	var ground_from := 0.0
	var ground_to := 0.0
	var ground_ahead := 0.0        # the same, without the jumps between two looks at it
	var error := 0.0               # what is left of the height it had when it was lifted or put down
	var probe_left := 0.0
	var tilt := Vector3.UP
	var grip := 1.0                # hands: 1 on the ground, 0 half way through the air, where they belong to the body
	var landing := false           # about to come down: the hips already make room for it
	var leaving := false           # a hand on its way back to the body
	var strained := false          # it could not get where it should: it does not stand there
	# this frame, from the clip
	var at := Vector3.ZERO
	var basis := Basis.IDENTITY
	var to_touch := Vector3.ZERO
	var stretch := 0.0

var creature: CharacterBody3D
## For tests: how far a standing limb moved over the ground since the last frame, in metres.
var slip := 0.0
var _limbs: Array[Limb] = []
var _bones: Dictionary = {}
var _overlay: Array = []            # [bone, track] of the strike clip
var _strike: Animation
var _clip := &""
var _shown: Array[Transform3D] = []      # each bone as it was drawn last, before the ground had its say
var _behind: Array = []                  # [bone, turn, shift] that the new clip still differs from it
var _blend_length := 0.0
var _blend_left := 0.0
var _drop := 0.0
var _slope := 0.0
var _speed := 0.0
var _push := 0.0
var _effort := 0.0
var _clock := randf() * 40.0
var _heading := Vector3.ZERO
var _height := INF
var _climbing := 0.0                # metres a second he gains
var _ray := PhysicsRayQueryParameters3D.new()


func _prepare(skeleton: Skeleton3D) -> void:
	for bone: String in ["Pelvis", "Spine", "Chest", "Neck", "Head"]:
		_bones[StringName(bone)] = skeleton.find_bone(bone)
	for entry: Array in [["L", false, "Thigh.", "Shin.", "Foot.", "Toe."], ["R", false, "Thigh.", "Shin.", "Foot.", "Toe."],
			["L", true, "UpperArm.", "Forearm.", "Hand.", "Hand."], ["R", true, "UpperArm.", "Forearm.", "Hand.", "Hand."]]:
		var limb := Limb.new()
		limb.side = entry[0]
		limb.hand = entry[1]
		limb.root = skeleton.find_bone(entry[2] + entry[0])
		limb.joint = skeleton.find_bone(entry[3] + entry[0])
		limb.tip = skeleton.find_bone(entry[4] + entry[0])
		limb.touch = skeleton.find_bone(entry[5] + entry[0])
		limb.weight = 0.0 if limb.hand else 1.0
		var root := skeleton.get_bone_global_rest(limb.root).origin
		var joint := skeleton.get_bone_global_rest(limb.joint).origin
		limb.length = root.distance_to(joint) + joint.distance_to(skeleton.get_bone_global_rest(limb.tip).origin)
		_limbs.append(limb)
	_ray.collision_mask = 1
	var player: AnimationPlayer = creature.animation_player
	if player.has_animation(&"Strike"):
		_strike = player.get_animation(&"Strike")
		for track in _strike.get_track_count():
			if _strike.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var label := String(_strike.track_get_path(track).get_concatenated_subnames())
			var bone := skeleton.find_bone(label)
			if bone >= 0 and UPPER_BODY.any(func(part: String) -> bool: return label.begins_with(part)):
				_overlay.append([bone, track])


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if not is_instance_valid(creature) or not creature.animation_player:
		return
	if _limbs.is_empty():
		_prepare(skeleton)
	delta = clampf(delta, 0.0, 0.1)
	_lay_strike(skeleton)
	_carry_over(skeleton, delta)
	var camera := get_viewport().get_camera_3d()
	if creature.is_airborne() or (camera and camera.global_position.distance_to(creature.global_position) > DETAIL_RANGE):
		_forget_ground()
		return
	_clock += delta
	# What is drawn lies between two physics ticks. The feet must be fixed to that body, not to the next one.
	var world := skeleton.get_global_transform_interpolated()
	var body := creature.get_global_transform_interpolated()
	var forward := -body.basis.z.normalized()
	var axes := world.basis.inverse() * body.basis
	var animation: AnimationPlayer = creature.animation_player
	var travel: Vector3 = creature.gait_velocity
	var speed := travel.length()
	if delta > 0.0:
		_push = lerpf(_push, clampf((speed - _speed) / delta, -9.0, 9.0), 1.0 - exp(-delta * 5.0))
		if is_finite(_height) and absf(body.origin.y - _height) < 0.5:
			_climbing = lerpf(_climbing, (body.origin.y - _height) / delta, 1.0 - exp(-delta * 12.0))
	_height = body.origin.y
	_speed = speed
	_effort = clampf(_effort + (0.32 if speed > 4.5 else -0.14) * delta, 0.0, 1.0)
	var clip := StringName(animation.assigned_animation)
	var move: Dictionary = Moves.TABLE.get(clip, {})
	var length := animation.current_animation_length if animation.is_playing() else 1.0
	var phase := animation.current_animation_position / length if animation.is_playing() else 0.0
	# The way his steps go: his own heading, unless he is really moving another way (sideways, backwards).
	var way := forward
	if speed > 0.35:
		way = travel / speed * (-1.0 if float(move.get("speed", 0.0)) < 0.0 else 1.0)
	if _heading.is_zero_approx() or _heading.dot(way) < -0.95:
		_heading = way
	_heading = _heading.lerp(way, 1.0 - exp(-delta * 9.0)).normalized()
	for limb in _limbs:
		var tip := skeleton.get_bone_global_pose(limb.tip)
		limb.at = skeleton.get_bone_global_pose(limb.touch).origin
		limb.basis = tip.basis.orthonormalized()
		limb.to_touch = limb.basis.inverse() * (limb.at - tip.origin)
		limb.stretch = skeleton.get_bone_global_pose(limb.root).origin.distance_to(tip.origin)
	slip = 0.0
	for limb in _limbs:
		_place(limb, world, body, forward, travel, move, phase, length, speed, delta)
	_pose_body(skeleton, axes, forward, clip, speed, delta)
	var tips: Array[Vector3] = []
	for limb in _limbs:
		tips.append(_tip(limb, world, skeleton))
	_lower_hips(skeleton, world, tips, clip, delta)
	for index in _limbs.size():
		if _limbs[index].weight > 0.001:
			_reach(skeleton, _limbs[index], tips[index])


func _forget_ground() -> void:
	for limb in _limbs:
		limb.placed = false
		limb.down = false
		limb.stepping = -1.0


# ---------------------------------------------------------------- the strike over the running legs
func _lay_strike(skeleton: Skeleton3D) -> void:
	var weight: float = creature.strike_weight()
	if weight <= 0.001 or not _strike:
		return
	var at: float = creature.strike_clock
	for entry: Array in _overlay:
		var bone: int = entry[0]
		var turn := _strike.rotation_track_interpolate(entry[1], at)
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(turn, weight))


# ---------------------------------------------------------------- from one clip to the next
func _carry_over(skeleton: Skeleton3D, delta: float) -> void:
	var count := skeleton.get_bone_count()
	var clip := StringName(creature.animation_player.assigned_animation)
	if clip != _clip and _shown.size() == count:
		_behind.clear()
		for bone in count:
			var turn := (skeleton.get_bone_pose_rotation(bone).inverse() * _shown[bone].basis.get_rotation_quaternion()).normalized()
			var shift := _shown[bone].origin - skeleton.get_bone_pose_position(bone)
			if turn.w < 0.0:
				turn = -turn
			if turn.w < 0.99999 or shift.length_squared() > 0.000001:
				_behind.append([bone, turn, shift])
		_blend_length = Moves.blend(_clip, clip) * 1.25
		_blend_left = _blend_length
	_clip = clip
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - delta)
		var weight := smoothstep(0.0, 1.0, _blend_left / _blend_length)
		for entry: Array in _behind:
			var bone: int = entry[0]
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion.IDENTITY.slerp(entry[1], weight))
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + entry[2] * weight)
	_shown.resize(count)
	for bone in count:
		_shown[bone] = Transform3D(Basis(skeleton.get_bone_pose_rotation(bone)), skeleton.get_bone_pose_position(bone))


# ---------------------------------------------------------------- where a limb is
func _windows(limb: Limb, move: Dictionary) -> Array:
	var sides: Dictionary = move.get("hands" if limb.hand else "feet", {})
	return sides.get(limb.side, [])


func _stands(limb: Limb, windows: Array, phase: float) -> bool:
	if windows.is_empty():
		return limb.at.y < (0.30 if limb.hand else 0.05)
	for window: Array in windows:
		if fposmod(phase - window[0], 1.0) < window[1]:
			return true
	return false


## How far it is through the air, 0 to 1, and what part of the clip is left until it lands.
func _flight(windows: Array, phase: float) -> Vector2:
	var since := 1.0
	var until := 1.0
	for window: Array in windows:
		if fposmod(phase - window[0], 1.0) < window[1]:
			return Vector2(1.0, 0.0)
		since = minf(since, fposmod(phase - window[0] - window[1], 1.0))
		until = minf(until, fposmod(window[0] - phase, 1.0))
	return Vector2(since / maxf(since + until, 0.001), until)


func _place(limb: Limb, world: Transform3D, body: Transform3D, forward: Vector3, travel: Vector3, move: Dictionary,
		phase: float, length: float, speed: float, delta: float) -> void:
	if limb.hand:
		if not (move.has("hands") or move.has("on_hands")):
			# He takes his hands off the ground. What the ground had changed about them fades away.
			if limb.placed:
				var hand_at := world * limb.at
				if not limb.leaving:
					limb.leaving = true
					limb.step_from = limb.drawn - hand_at if limb.weight >= 0.5 else Vector3.ZERO
				limb.step_from *= exp(-delta * 12.0)
				limb.drawn = hand_at + limb.step_from
				limb.tilt = limb.tilt.lerp(Vector3.UP, 1.0 - exp(-delta * 12.0)).normalized()
				limb.placed = limb.step_from.length_squared() > 0.0001
			limb.down = false
			limb.strained = false
			limb.grip = 1.0
			limb.weight = 1.0 if limb.placed else 0.0
			return
		limb.leaving = false
		limb.weight = move_toward(limb.weight, 1.0, delta * 5.0)
	var windows := _windows(limb, move)
	var clip_speed: float = move.get("speed", 0.0)
	var stride: float = creature.stride
	var ahead_scale := world.basis.z.length()
	var clip_at := world * limb.at
	var from_body := clip_at - body.origin
	var height := from_body.y
	# The clip's step, made longer or shorter and turned the way he is going.
	var middles: Dictionary = move.get("middle_hands" if limb.hand else "middle", {})
	var along := from_body.dot(forward) - float(middles.get(limb.side, 0.0)) * ahead_scale
	var centre := clip_at - forward * along
	var want := centre + _heading * along * stride if clip_speed != 0.0 else clip_at
	want.y = body.origin.y
	var stands := _stands(limb, windows, phase) and not limb.strained
	if not limb.placed or limb.drawn.distance_squared_to(clip_at) > 6.0:
		limb.placed = true
		limb.down = stands
		limb.stepping = -1.0
		limb.offset = Vector3.ZERO
		_probe(limb, want, body.origin)
		limb.ground_from = limb.ground_to
		limb.ground_ahead = limb.ground_to
		limb.error = 0.0
		limb.spot = Vector3(want.x, limb.ground_to, want.z)
		limb.drawn = limb.spot + Vector3.UP * height
		limb.tilt = limb.normal
	if limb.down:
		var gap := (limb.spot - want).slide(Vector3.UP).length()
		var resting := clip_speed == 0.0
		var too_far := gap > (RESTLESS_STEP if resting else 0.55 + speed * 0.05)
		if resting and gap < RESTLESS_STEP * 2.5 and _other_is_moving(limb):
			too_far = false     # one foot at a time
		if stands and not too_far:
			limb.landing = false
			limb.grip = 1.0
			var before := limb.drawn
			limb.error *= exp(-delta * 26.0)
			limb.drawn = Vector3(limb.spot.x, limb.spot.y + height + limb.error, limb.spot.z)
			limb.tilt = limb.tilt.lerp(limb.normal, 1.0 - exp(-delta * 18.0)).normalized()
			slip = maxf(slip, (limb.drawn - before).slide(Vector3.UP).length())
			return
		limb.down = false
		limb.stepping = 0.0 if stands else -1.0
		limb.offset = (limb.drawn - want).slide(Vector3.UP)
		limb.step_from = limb.offset
		limb.ground_from = limb.spot.y
		limb.ground_ahead = limb.spot.y
		limb.probe_left = 0.0
	# In the air.
	var progress := 1.0
	var left := 0.0
	var landing := want
	if limb.stepping >= 0.0:
		var time := STEP_TIME if speed < 0.35 else 0.2
		limb.stepping = minf(1.0, limb.stepping + delta / time)
		progress = limb.stepping
		limb.offset = limb.step_from * (1.0 - smoothstep(0.0, 1.0, progress))
	elif windows.is_empty():
		limb.offset *= exp(-delta * 9.0)
	else:
		var flight := _flight(windows, phase)
		progress = flight.x
		left = flight.y * length / maxf(absf(creature.animation_player.speed_scale), 0.05)
		limb.offset *= exp(-delta * clampf(3.2 / maxf(left, 0.08), 6.0, 20.0))
		var reach: float = clip_speed * ahead_scale * float(windows[0][1]) * length * 0.5 * stride
		landing = centre + _heading * reach + travel * left
	limb.landing = progress > 0.7
	limb.grip = maxf(1.0 - smoothstep(0.0, 0.35, progress), smoothstep(0.6, 1.0, progress)) if limb.hand and limb.stepping < 0.0 else 1.0
	limb.probe_left -= delta
	if limb.probe_left <= 0.0:
		limb.probe_left = 0.07
		_probe(limb, landing, body.origin + Vector3.UP * _climbing * left)
	limb.ground_ahead = lerpf(limb.ground_ahead, limb.ground_to, 1.0 - exp(-delta * 24.0))
	limb.error *= exp(-delta * 26.0)
	# How much of the way from where it stood to where it will stand lies behind it.
	var way := (landing - limb.spot).slide(Vector3.UP)
	var passed := progress
	if limb.stepping < 0.0 and way.length() > 0.12:
		passed = clampf((want + limb.offset - limb.spot).dot(way) / way.length_squared(), 0.0, 1.0)
	var clear := maxf(0.0, limb.ground_ahead - limb.ground_from) * 0.25 * sin(PI * passed)
	if limb.stepping >= 0.0:
		clear += 0.09 * sin(PI * progress)
	var ground := lerpf(limb.ground_from, limb.ground_ahead, passed)
	limb.drawn = Vector3(want.x + limb.offset.x, ground + height + clear + limb.error, want.z + limb.offset.z)
	limb.tilt = limb.tilt.lerp(limb.normal, 1.0 - exp(-delta * 9.0)).normalized()
	if limb.stepping >= 1.0 or (stands and limb.stepping < 0.0):
		limb.down = true
		limb.grip = 1.0
		limb.stepping = -1.0
		_probe(limb, limb.drawn, body.origin)
		limb.spot = Vector3(limb.drawn.x, limb.ground_to, limb.drawn.z)
		limb.error = limb.drawn.y - limb.spot.y - height


func _other_is_moving(limb: Limb) -> bool:
	for other in _limbs:
		if other != limb and other.hand == limb.hand and other.placed and not other.down:
			return true
	return false


## The surface under a place: stairs, paving, the log or the bare hillside.
func _probe(limb: Limb, at: Vector3, origin: Vector3) -> void:
	var height: float = creature.walking_surface_height(at)
	var normal := Vector3.UP
	if is_finite(height):
		normal = creature.terrain.data.get_normal(at)
	_ray.from = Vector3(at.x, origin.y + 1.1, at.z)
	_ray.to = Vector3(at.x, origin.y - 1.1, at.z)
	_ray.exclude = [creature.get_rid(), creature.player.get_rid()]
	var hit := creature.get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty() and (not is_finite(height) or hit.position.y > height - 0.3):
		height = hit.position.y
		normal = hit.normal
	if not is_finite(height) or absf(height - origin.y) > 1.0:
		height = clampf(height if is_finite(height) else origin.y, origin.y - 0.6, origin.y + 0.6)
	limb.ground_to = height
	limb.normal = normal if normal.is_finite() and normal.y > 0.6 else Vector3.UP


## Where the ankle or the wrist has to be for that, in the skeleton's own space.
func _tip(limb: Limb, world: Transform3D, skeleton: Skeleton3D) -> Vector3:
	var clip_tip := skeleton.get_bone_global_pose(limb.tip).origin
	if limb.weight <= 0.0:
		return clip_tip
	if limb.tilt.y < 0.9995:
		var turn := Basis(Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, limb.tilt), 0.85 * limb.weight))
		var frame := world.basis.orthonormalized()
		limb.basis = frame.inverse() * turn * frame * limb.basis
	var target := world.affine_inverse() * limb.drawn - limb.basis * limb.to_touch
	return clip_tip.lerp(target, limb.weight * limb.grip)


# ---------------------------------------------------------------- hips, spine and head
func _pose_body(skeleton: Skeleton3D, axes: Basis, forward: Vector3, clip: StringName, speed: float, delta: float) -> void:
	var gaze: Vector2 = creature.head_look
	var fours := clip == &"Gallop"
	var climb := 0.0
	if _limbs[0].placed and _limbs[1].placed:
		climb = -(_limbs[0].tilt + _limbs[1].tilt).normalized().dot(forward)
	_slope = lerpf(_slope, clampf(climb, -0.6, 0.6) if fours else 0.0, 1.0 - exp(-delta * 7.0))
	if absf(_slope) > 0.002:
		# On all fours the whole body lies along the hill, and he presses himself against it going up.
		var pitch := asin(clampf(_slope, -0.6, 0.6)) * (0.55 if _slope > 0.0 else 0.8)
		var pelvis: int = _bones[&"Pelvis"]
		var pose := skeleton.get_bone_global_pose(pelvis)
		pose.origin -= skeleton.global_basis.inverse() * (Vector3.UP * (_slope * (0.5 if _slope > 0.0 else 0.1)))
		skeleton.set_bone_global_pose(pelvis, pose)
		_rotate_bone(skeleton, &"Pelvis", axes.x, pitch)
		_rotate_bone(skeleton, &"Head", axes.x, -pitch * 0.6)
	if not creature.is_screaming:
		# Weight forward when he speeds up or climbs, back when he brakes or comes downhill.
		var lean := clampf(_push * 0.016 + (0.0 if fours else climb * 0.42), -0.20, 0.30)
		_rotate_bone(skeleton, &"Pelvis", axes.x, -lean * 0.35)
		_rotate_bone(skeleton, &"Spine", axes.x, -lean * 0.35)
		_rotate_bone(skeleton, &"Chest", axes.x, -lean * 0.30)
		_rotate_bone(skeleton, &"Neck", axes.x, lean * 0.40)
		_rotate_bone(skeleton, &"Head", axes.x, lean * 0.45)
		_rotate_bone(skeleton, &"Pelvis", -axes.z, creature.turn_lean * 0.30)
		_rotate_bone(skeleton, &"Spine", -axes.z, creature.turn_lean * 0.30)
		_rotate_bone(skeleton, &"Chest", -axes.z, creature.turn_lean * 0.40)
		# Out of breath after a chase, on top of the breathing in the clips.
		if speed < 3.0 and _effort > 0.05:
			var breath := sin(_clock * lerpf(2.4, 6.2, _effort)) * 0.045 * _effort
			_rotate_bone(skeleton, &"Chest", axes.x, breath)
			_rotate_bone(skeleton, &"Neck", axes.x, -breath * 0.7)
	# Where he looks. With his nose on the ground, dragging or in pain, his head is busy.
	var free := 1.0
	match clip:
		&"Search":
			free = 0.25
		&"Recoil", &"Drag", &"Alert":
			free = 0.35
	_rotate_bone(skeleton, &"Chest", axes.y, gaze.x * 0.13 * free)
	_rotate_bone(skeleton, &"Neck", axes.y, gaze.x * 0.27 * free)
	_rotate_bone(skeleton, &"Head", axes.y, gaze.x * 0.60 * free)
	_rotate_bone(skeleton, &"Head", axes.x, gaze.y * free)
	_rotate_bone(skeleton, &"Head", axes.z, creature.head_tilt * free)


func _lower_hips(skeleton: Skeleton3D, world: Transform3D, tips: Array[Vector3], clip: StringName, delta: float) -> void:
	var pelvis: int = _bones[&"Pelvis"]
	var inverse := world.basis.inverse()
	var up := (inverse * Vector3.UP).normalized()
	var scale_up := (world.basis * up).length()
	var wanted := 0.0
	for index in _limbs.size():
		var limb := _limbs[index]
		if limb.hand or not (limb.down or limb.landing):
			continue
		var offset := skeleton.get_bone_global_pose(limb.root).origin - tips[index]
		var height := offset.dot(up)
		var flat := (offset - up * height).length()
		# As straight as the clip itself has it, but never quite straight.
		var reach := clampf(limb.stretch * 1.01, limb.length * 0.93, limb.length * 0.995)
		wanted = maxf(wanted, (height - sqrt(maxf(0.0, reach * reach - flat * flat))) * scale_up)
	_drop = lerpf(_drop, clampf(wanted, 0.0, 0.60), 1.0 - exp(-delta * (22.0 if clip == &"Gallop" else 14.0)))
	if _drop < 0.0005:
		return
	var pose := skeleton.get_bone_global_pose(pelvis)
	pose.origin -= inverse * (Vector3.UP * _drop)
	skeleton.set_bone_global_pose(pelvis, pose)


func _rotate_bone(skeleton: Skeleton3D, bone_name: StringName, axis: Vector3, angle: float) -> void:
	if is_zero_approx(angle):
		return
	var bone: int = _bones[bone_name]
	if bone < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(axis.normalized(), angle)) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)


# ---------------------------------------------------------------- thigh and shin, or the arm, follow
func _reach(skeleton: Skeleton3D, limb: Limb, target: Vector3) -> void:
	var root_pose := skeleton.get_bone_global_pose(limb.root)
	var joint_pose := skeleton.get_bone_global_pose(limb.joint)
	var tip_pose := skeleton.get_bone_global_pose(limb.tip)
	var upper := joint_pose.origin - root_pose.origin
	var lower := tip_pose.origin - joint_pose.origin
	var target_offset := target - root_pose.origin
	if target_offset.is_zero_approx():
		return
	var axis := target_offset.normalized()
	var upper_length := upper.length()
	var lower_length := lower.length()
	var reach := clampf(target_offset.length(), absf(upper_length - lower_length) + 0.001, upper_length + lower_length - 0.001)
	limb.strained = limb.hand and target_offset.length() > (upper_length + lower_length) * 1.001
	var along := (upper_length * upper_length - lower_length * lower_length + reach * reach) / (2.0 * reach)
	# The joint keeps bending the way the clip bends it, carried over to the new direction of the limb.
	var clip_axis := (tip_pose.origin - root_pose.origin).normalized()
	var bend := upper.slide(clip_axis)
	# Nearly straight: a knee points where he faces, an elbow behind him.
	var ahead := (skeleton.global_basis.inverse() * -creature.global_basis.z).normalized()
	bend += (-ahead if limb.hand else ahead).slide(clip_axis) * upper_length * 0.12
	if clip_axis.dot(axis) > -0.99:
		bend = Quaternion(clip_axis, axis) * bend
	bend = bend.slide(axis).normalized()
	if bend.is_zero_approx():
		return
	var new_upper := axis * along + bend * sqrt(maxf(0.0, upper_length * upper_length - along * along))
	root_pose.basis = Basis(Quaternion(upper.normalized(), new_upper.normalized())) * root_pose.basis
	skeleton.set_bone_global_pose(limb.root, root_pose)

	var bent_joint := skeleton.get_bone_global_pose(limb.joint)
	var bent_lower := skeleton.get_bone_global_pose(limb.tip).origin - bent_joint.origin
	var wanted_lower := root_pose.origin + axis * reach - bent_joint.origin
	bent_joint.basis = Basis(Quaternion(bent_lower.normalized(), wanted_lower.normalized())) * bent_joint.basis
	skeleton.set_bone_global_pose(limb.joint, bent_joint)
	tip_pose.origin = skeleton.get_bone_global_pose(limb.tip).origin
	tip_pose.basis = limb.basis
	skeleton.set_bone_global_pose(limb.tip, tip_pose)
