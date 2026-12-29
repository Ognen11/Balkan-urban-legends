class_name RitualCinematic
extends Node
## A short-lived cinematic camera that starts exactly at the player's eyes, so taking control
## never cuts. The player body stops processing input and movement (its children, audio included,
## keep running) and the HUD is hidden. release() blends back to the player's view.

var player: CharacterBody3D
var camera: Camera3D
var _player_camera: Camera3D
var _hud_nodes: Array[CanvasItem] = []
var _hud_layers: Array[CanvasLayer] = []


static func take(owner_node: Node) -> RitualCinematic:
	var rig := RitualCinematic.new()
	rig.name = "CinematicRig"
	owner_node.get_tree().current_scene.add_child(rig)
	rig._take()
	return rig


func _take() -> void:
	player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	_player_camera = player.get("camera")
	player.call("cancel_peek")
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	player.set_process_input(false)
	player.set_process_unhandled_input(false)
	for path in ["HealthHUD", "AdventureHUD"]:
		var n := player.get_node_or_null(path)
		if n is CanvasLayer:
			_hud_layers.append(n)
			(n as CanvasLayer).visible = false
		elif n is CanvasItem:
			_hud_nodes.append(n)
			(n as CanvasItem).visible = false
	camera = Camera3D.new()
	camera.name = "CinematicCamera"
	camera.fov = _player_camera.fov
	camera.near = _player_camera.near
	camera.far = maxf(_player_camera.far, 2500.0)
	camera.attributes = _player_camera.attributes
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.global_transform = _player_camera.global_transform
	camera.make_current()


## Turn smoothly to look at `target` (a Node3D or Vector3), optionally drifting the camera.
func look(target: Variant, duration: float, move_to: Variant = null, fov := -1.0) -> Tween:
	var start := camera.global_transform
	var end_pos: Vector3 = move_to if move_to is Vector3 else start.origin
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		var e := smoothstep(0.0, 1.0, v)
		var pos := start.origin.lerp(end_pos, e)
		var aim: Vector3 = (target as Node3D).global_position if target is Node3D else target
		var wanted := Transform3D(Basis.IDENTITY, pos).looking_at(aim + Vector3.UP * 0.001, Vector3.UP)
		camera.global_transform = Transform3D(start.basis.slerp(wanted.basis, e), pos), 0.0, 1.0, duration)
	if fov > 0.0:
		t.parallel().tween_property(camera, "fov", fov, duration).set_trans(Tween.TRANS_SINE)
	return t


## Keep looking at a moving target each frame for `duration` seconds.
func track(target: Node3D, duration: float, offset := Vector3.ZERO) -> void:
	var elapsed := 0.0
	while elapsed < duration and is_instance_valid(target) and is_instance_valid(camera):
		var wanted := camera.global_transform.looking_at(target.global_position + offset, Vector3.UP)
		camera.global_transform.basis = camera.global_transform.basis.slerp(wanted.basis, 0.08)
		await get_tree().process_frame
		elapsed += get_process_delta_time()


func shake(duration: float, strength: float) -> void:
	if not bool(player.get_meta(&"camera_shake", true)):
		return
	var t := create_tween()
	var steps := maxi(1, int(duration / 0.04))
	for i in steps:
		var falloff := pow(1.0 - float(i) / steps, 1.5)
		t.tween_property(camera, "h_offset", randf_range(-1, 1) * strength * falloff, 0.04)
		t.parallel().tween_property(camera, "v_offset", randf_range(-1, 1) * strength * falloff, 0.04)
	t.tween_property(camera, "h_offset", 0.0, 0.1)
	t.parallel().tween_property(camera, "v_offset", 0.0, 0.1)


## Blend back to the player's eyes and hand control back.
func release(blend := 1.2) -> void:
	if not is_instance_valid(camera):
		return
	# turn the player body/head to where the cinematic camera looked, so the view does not snap
	var forward := -camera.global_basis.z
	player.rotation.y = atan2(-forward.x, -forward.z)
	var head := player.get_node_or_null("Head") as Node3D
	if head:
		head.rotation.x = clampf(asin(clampf(forward.y, -1.0, 1.0)), -1.2, 1.2)
	await get_tree().physics_frame
	var start := camera.global_transform
	var start_fov := camera.fov
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		var e := smoothstep(0.0, 1.0, v)
		camera.global_transform = start.interpolate_with(_player_camera.global_transform, e)
		camera.fov = lerpf(start_fov, _player_camera.fov, e), 0.0, 1.0, blend)
	await t.finished
	_player_camera.make_current()
	player.set_physics_process(true)
	player.set_process_input(true)
	player.set_process_unhandled_input(true)
	for layer in _hud_layers:
		if is_instance_valid(layer):
			layer.visible = true
	for n in _hud_nodes:
		if is_instance_valid(n):
			n.visible = true
	queue_free()
