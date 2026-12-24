extends Node
## Films the video messages that follow the first one, live and in the level itself: the street the
## player is really on, the building they are really in, and in the last one their own back.
##
## Nothing it adds to the world can be seen, or lights anything, outside of the video. The pictures come
## slowly and small, like a cheap phone's, which also keeps the second view of the town affordable.

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
const Turn := preload("res://Models/Phone/clip_turn.gd")
const LADY := preload("res://Models/SerbianDancingLady/serbian_dancing_lady_animated.glb")
const PHONE := preload("res://Models/Phone/flip_phone.glb")
## Seen only by this camera.
const LAYER := 1 << 19
## The player's own body, which their own eyes do not see (player_appearance.gd).
const BODY_LAYER := 2
const SIZE := Vector2i(240, 320)
const PICTURES_PER_SECOND := 12.0
## An eye level at which her arm comes in from below the picture.
const HER_EYES := 1.52

enum Shot { FAR, NEAR, BEHIND }

## How far from the player each one is filmed, and how long it is.
const DISTANCE := {Shot.FAR: 34.0, Shot.NEAR: 15.0, Shot.BEHIND: 3.0}
const LENGTH := {Shot.FAR: 8.6, Shot.NEAR: 10.8, Shot.BEHIND: 9.0}
## She is this far in front of whoever films, in the two that she is in.
const LADY_AHEAD := 5.2
const LADY_ASIDE := 1.35
const CLOSEST := 1.05
const HEAD_BOW := 0.30
const HAND_AT := 7.0
## A moment of this clip has her right arm stretched out in front of her.
const REACH: StringName = &"RoofThrow"
const REACH_AT := 0.40

var shot := Shot.FAR
var _city: Node3D
var _player: CharacterBody3D
var _view: SubViewport
var _lens: Camera3D
var _torch: SpotLight3D
var _fill: OmniLight3D
var _lady: Node3D
var _turn: Turn
var _prop: Node3D
var _eye := Vector3.ZERO
var _behind := Vector3.BACK
var _reach := 0.0
var _next_picture := 0.0
var _noise := FastNoiseLite.new()
var _head_rest := {}
## Whether the player themselves can be seen, and not only the building they are in.
var _in_sight := true


func setup(city: Node3D, player: CharacterBody3D) -> void:
	_city = city
	_player = player
	_player.camera.cull_mask &= ~LAYER


## Sets the scene around the player as they are now. False when there is nowhere to film it from.
func open(wanted: Shot) -> bool:
	close()
	shot = wanted
	_next_picture = 0.0
	if shot == Shot.BEHIND and not _player.is_hiding():
		_behind = _player.global_basis.z
		_reach = DISTANCE[shot]
	else:
		_eye = _find_spot(4.5 if shot == Shot.BEHIND else DISTANCE[shot])
		if _eye == Vector3.INF:
			return false
	_build_view()
	_light_player()
	_hold_phone()
	if shot != Shot.BEHIND or not _player.is_hiding():
		_place_lady()
	return true


func close() -> void:
	for part: Node in [_view, _fill, _lady, _prop]:
		if is_instance_valid(part):
			part.queue_free()
	_view = null
	_fill = null
	_lady = null
	_prop = null
	for bone: int in _head_rest:
		_player.caretaker.skeleton.set_bone_pose_rotation(bone, _head_rest[bone])
	if not _head_rest.is_empty():
		_player.caretaker._release_arm(".L")
	_head_rest.clear()


func picture() -> Texture2D:
	return _view.get_texture()


## Moves the camera to `time` seconds into the video and takes the next picture when it is due.
func film(time: float, delta: float) -> void:
	match shot:
		Shot.FAR:
			_film_far(time)
		Shot.NEAR:
			_film_near(time)
		Shot.BEHIND:
			_film_behind(time, delta)
	if not _player.is_hiding():
		_pose_player()
	if time >= _next_picture:
		_next_picture = maxf(_next_picture + 1.0 / PICTURES_PER_SECOND, time)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------------------------------------------------------------- the three videos

## She dances, and then the camera finds the player far behind her and zooms in.
func _film_far(time: float) -> void:
	var past := smoothstep(3.3, 5.0, time)
	_aim(_lady.global_position + Vector3.UP * 0.95, _subject(), past, time, 0.012)
	_lens.fov = lerpf(46.0, _fov_around(2.6), smoothstep(3.7, 5.8, time))


## First only the player, close to. Then the view widens: she stands there too, watching them, and turns round.
func _film_near(time: float) -> void:
	var wide := smoothstep(2.4, 4.2, time)
	_aim(_lady.global_position + Vector3.UP * 1.15, _subject(), 1.0 - 0.62 * wide - 0.24 * smoothstep(5.4, 9.2, time), time, 0.014)
	_lens.fov = lerpf(_fov_around(2.2), 46.0, wide)
	# Whoever films cannot look away from her once she moves.
	_lens.fov = lerpf(_lens.fov, 30.0, smoothstep(5.4, 9.2, time))
	_turn.pose(time)


## The player's own back, closer and closer.
func _film_behind(time: float, delta: float) -> void:
	if _player.is_hiding():
		_aim(_subject(), _subject(), 0.0, time, 0.02)
		_lens.fov = lerpf(58.0, 30.0, smoothstep(1.0, 8.0, time))
		return
	# Whoever it is stays behind the player, however they turn.
	_behind = _behind.slerp(_player.global_basis.z, 1.0 - exp(-3.5 * delta)).slide(Vector3.UP).normalized()
	var wanted := lerpf(DISTANCE[shot], CLOSEST, smoothstep(0.8, HAND_AT, time))
	var head: Vector3 = _player.head.global_position
	var side := _behind.cross(Vector3.UP) * 0.34
	var ray := PhysicsRayQueryParameters3D.create(head, head + side + _behind * (wanted + 0.3), 1, [_player.get_rid()])
	var hit := _city.get_world_3d().direct_space_state.intersect_ray(ray)
	var room := wanted if hit.is_empty() else maxf(0.45, head.distance_to(hit.position) - 0.3)
	_reach = minf(lerpf(_reach, minf(wanted, room), 1.0 - exp(-6.0 * delta)), room)
	_eye = head + side + _behind * _reach + Vector3.UP * 0.10
	var breathing := sin(time * 2.2) * 0.012
	_eye.y += breathing
	_aim(head + Vector3.DOWN * 0.12, head, 0.0, time, 0.010)
	_lens.fov = 62.0
	_reach_out(time)


func _aim(first: Vector3, second: Vector3, share: float, time: float, shake: float) -> void:
	var toward := (first - _eye).normalized().slerp((second - _eye).normalized(), share)
	_lens.global_transform = Transform3D(Basis.looking_at(toward, Vector3.UP), _eye)
	# A narrow view shakes more, but not so much that nothing can be made out.
	var hand := shake * clampf(_lens.fov / 46.0, 0.35, 1.0)
	_lens.rotate_object_local(Vector3.UP, _noise.get_noise_2d(time * 46.0, 0.0) * 2.4 * hand)
	_lens.rotate_object_local(Vector3.RIGHT, _noise.get_noise_2d(time * 40.0, 300.0) * 2.4 * hand)
	_lens.rotate_object_local(Vector3.BACK, _noise.get_noise_2d(time * 24.0, 700.0) * 0.05)


## What the camera looks for: the player, or the front of the building they are in, at their floor.
func _subject() -> Vector3:
	return _player.global_position + Vector3.UP * 0.35


## The vertical field of view that shows this many meters around the subject.
func _fov_around(height: float) -> float:
	if not _in_sight:
		height *= 2.6
	return clampf(rad_to_deg(2.0 * atan(height * 0.5 / maxf(_eye.distance_to(_subject()), 0.5))), 5.0, 60.0)


# ---------------------------------------------------------------- setting the scene

## An open place on the street, about this far away, with a clear view of the player or their building.
func _find_spot(distance: float) -> Vector3:
	var feet := _player.global_position - Vector3.UP
	var subject := _subject()
	var building: Node3D = _city.building_at(feet)
	var start: float = atan2(_player.global_basis.z.z, _player.global_basis.z.x)
	var best := Vector3.INF
	var best_miss := INF
	_in_sight = true
	for step in 40:
		var bearing := start + TAU * step / 40.0
		for share: float in [1.0, 0.85, 1.2, 0.7]:
			var wish := Vector2(feet.x, feet.z) + Vector2.from_angle(bearing) * distance * share
			var cell: Vector2i = _city._nearest_street(wish)
			if cell == _city.NO_STREET_CELL:
				continue
			var eye := _ground(Vector3(cell.x, feet.y, cell.y)) + Vector3.UP * 1.5
			var miss := absf(eye.distance_to(subject) - distance)
			var blocker := _blocker(eye, subject)
			if blocker:
				if building == null or not building.is_ancestor_of(blocker):
					continue
				miss += distance  # a wall is better than nothing, a window is better than a wall
			if miss >= best_miss:
				continue
			if shot != Shot.BEHIND and not _is_clear(eye, _lady_place(eye, subject) + Vector3.UP * 1.1):
				continue
			best = eye
			best_miss = miss
			_in_sight = blocker == null
	return best


## What stands between the camera and the player, if anything.
func _blocker(eye: Vector3, subject: Vector3) -> Node:
	var exclude: Array[RID] = [_player.get_rid()]
	if _player.is_hiding():
		exclude.append(_player.hiding_spot.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(eye, subject, 1, exclude)
	var hit := _city.get_world_3d().direct_space_state.intersect_ray(ray)
	return null if hit.is_empty() else hit.collider


func _is_clear(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1, [_player.get_rid()])
	return _city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _lady_place(eye: Vector3, subject: Vector3) -> Vector3:
	var ahead := (subject - eye).slide(Vector3.UP).normalized()
	return _ground(eye + ahead * LADY_AHEAD + ahead.cross(Vector3.UP) * LADY_ASIDE)


## The road is only solid around the player, so farther away its height comes from the terrain.
func _ground(point: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0, point + Vector3.DOWN * 4.0, 1, [_player.get_rid()])
	var hit := _city.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		return hit.position
	var height: float = _city.get_node(^"Terrain3D").data.get_height(point)
	return Vector3(point.x, 0.0 if is_nan(height) else height, point.z)


func _build_view() -> void:
	_view = SubViewport.new()
	_view.name = "Film"
	_view.size = SIZE
	_view.world_3d = _city.get_world_3d()
	_view.positional_shadow_atlas_size = 1024
	_view.use_occlusion_culling = get_viewport().use_occlusion_culling
	_view.mesh_lod_threshold = 4.0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_lens = Camera3D.new()
	_lens.near = 0.05
	_lens.far = 90.0
	_lens.cull_mask = (_player.camera.cull_mask | LAYER | BODY_LAYER) & ~Arm.VIEWMODEL_LAYER
	_lens.environment = _night_vision(_city.get_node(^"WorldEnvironment").environment)
	_view.add_child(_lens)
	_lens.make_current()
	# Only she is caught in this light. The street stays as dark as the player knows it.
	_torch = SpotLight3D.new()
	_torch.light_color = Color(0.86, 0.93, 1.0)
	_torch.light_energy = 0.32 if shot == Shot.BEHIND else 1.5
	_torch.spot_range = 11.0
	_torch.spot_angle = 40.0
	_torch.light_cull_mask = LAYER | (BODY_LAYER if shot == Shot.BEHIND else 0)
	_torch.light_volumetric_fog_energy = 0.0
	_lens.add_child(_torch)


## A cheap phone sees more in the dark than the eye, with a grey-green cast.
func _night_vision(night: Environment) -> Environment:
	var seen := night.duplicate() as Environment
	seen.tonemap_exposure = night.tonemap_exposure * 3.9
	seen.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	seen.ambient_light_color = Color(0.50, 0.62, 0.66)
	seen.ambient_light_energy = 0.34
	seen.fog_density = night.fog_density * 0.35
	seen.volumetric_fog_enabled = false
	seen.ssao_enabled = false
	seen.glow_enabled = false
	seen.adjustment_enabled = true
	seen.adjustment_saturation = 0.6
	seen.adjustment_contrast = 1.05
	return seen


## The player holds a lit phone in the video too, or at a distance nobody could tell that it is them.
func _light_player() -> void:
	_fill = OmniLight3D.new()
	_fill.light_color = Color(0.66, 0.86, 0.92)
	_fill.light_energy = 0.3 if shot == Shot.BEHIND else 0.36
	_fill.omni_range = 2.6
	_fill.light_cull_mask = BODY_LAYER | LAYER
	_fill.light_volumetric_fog_energy = 0.0
	_player.add_child(_fill)
	_fill.position = Vector3(-0.12, 0.42, -0.55)


func _place_lady() -> void:
	_lady = LADY.instantiate()
	_lady.name = "FilmedLady"
	for mesh: MeshInstance3D in _lady.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_lady.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_city.add_child(_lady)
	var body: AnimationPlayer = _lady.get_node(^"AnimationPlayer")
	if shot == Shot.BEHIND:
		_lady.hide()
		body.play(REACH)
		body.seek(REACH_AT, true)
		body.pause()
		return
	_lady.global_position = _lady_place(_eye, _subject())
	_lady.rotation.y = _yaw_to(_lady.global_position, _subject())
	if shot == Shot.FAR:
		body.get_animation(&"SerbianDance").loop_mode = Animation.LOOP_LINEAR
		body.play(&"SerbianDance")
	else:
		body.play(&"StreetWalk")
		body.seek(0.1, true)
		body.pause()
		_turn = Turn.new()
		_turn.setup(_lady.find_children("*", "Skeleton3D", true, false)[0], angle_difference(_lady.rotation.y, _yaw_to(_lady.global_position, _eye)))


## In the last seconds it turns out who is holding the camera.
func _reach_out(time: float) -> void:
	if not _lady or time < HAND_AT:
		return
	_lady.show()
	_lady.rotation.y = _yaw_to(_eye, _eye - _behind)
	var away := 1.0 - smoothstep(HAND_AT, LENGTH[Shot.BEHIND] - 0.8, time)
	var right := Vector3.UP.cross(_behind)
	_lady.global_position = _eye - Vector3.UP * (HER_EYES + 0.42 * away) + _behind * (0.10 + 0.25 * away) + right * 0.45 * away


## Her model faces +Z.
func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, to.z - from.z)


## The phone in the hand of the body that the player cannot see (their own view has a hand of its own).
func _hold_phone() -> void:
	_prop = PHONE.instantiate()
	_prop.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for part: MeshInstance3D in _prop.find_children("*", "MeshInstance3D", true, false):
		part.layers = LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part.name == &"Screen":
			var lit := StandardMaterial3D.new()
			lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lit.albedo_color = Color(1.5, 1.9, 2.0)
			part.material_override = lit
	_player.caretaker.add_child(_prop)
	_prop.visible = not _player.is_hiding()
	var lid: AnimationPlayer = _prop.find_children("*", "AnimationPlayer", true, false)[0]
	lid.play(&"FlipOpen")
	lid.advance(10.0)


## The left hand holds the phone up, and the head is bent over it.
func _pose_player() -> void:
	var body: Node3D = _player.caretaker
	var skeleton: Skeleton3D = body.skeleton
	for part: String in ["neck01", "head"]:
		var bone := skeleton.find_bone(part)
		if not _head_rest.has(bone):
			_head_rest[bone] = skeleton.get_bone_pose_rotation(bone)
		var frame := skeleton.get_bone_global_rest(skeleton.get_bone_parent(bone)).basis.get_rotation_quaternion()
		var rest := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(bone, frame.inverse() * Quaternion(Vector3.RIGHT, HEAD_BOW) * rest)
	var arm: Dictionary = body.cross_rigs[".L"]
	body._raise_arm(arm, 1.0, 0.0, Vector3(-0.22, -0.86, -0.30), Vector3(0.36, 0.42, -0.82), Vector3(0.30, 0.62, -0.62), Vector3(-0.72, 0.62, 0.10))
	var wrist := skeleton.get_bone_global_pose(arm.wrist).origin
	var knuckle := skeleton.get_bone_global_pose(arm.knuckle).origin
	var grip: Vector3 = body.to_local(skeleton.to_global(wrist.lerp(knuckle, 0.8)))
	_prop.transform = Transform3D(Basis(Vector3.RIGHT, 0.95), grip + Vector3(0.0, 0.035, 0.03))
