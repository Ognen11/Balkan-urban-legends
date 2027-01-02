extends SceneTree
## How things feel in the hands, with the real player in an empty room: doors eased, opened and shouldered, a locked
## door, a pickup carried to the bag, climbing into a hiding spot and out, and pushes on the view that always settle.
## Needs a window, it captures the mouse. Add --fixed-fps 60.

const Fit := preload("res://Models/Player/Emotes/hand_fit.gd")

var _failures := 0
var _player: CharacterBody3D
var _world: Node3D
var _noises: Array[float] = []


class Ears extends Node:
	var heard: Array[float]

	func hear_noise(_origin: Vector3, radius: float) -> void:
		heard.append(radius)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://interaction_feel_%d" % OS.get_process_id()
	_world = Node3D.new()
	root.add_child(_world)
	current_scene = _world
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 60)
	ground.add_child(shape)
	ground.position.y = -0.5
	_world.add_child(ground)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	_world.add_child(sky)
	var ears := Ears.new()
	ears.heard = _noises
	ears.add_to_group(&"karakundzula")
	_player = load("res://player.tscn").instantiate()
	_player.position.y = 1.2
	_world.add_child(_player)
	_world.add_child(ears)
	await _wait(40)
	await _test_doors()
	await _test_pickup()
	await _test_reach()
	await _test_crate()
	await _test_both_hands()
	await _test_hiding()
	await _test_pushes()
	print("Interaction feel: %d failures" % _failures)
	quit(_failures)


func _test_doors() -> void:
	var times := {}
	for manner: StringName in [&"", &"ease", &"shove"]:
		var door := _door()
		await _wait(2)
		_noises.clear()
		_player.is_crouched = manner == &"ease"
		_player.is_sprinting = manner == &"shove"
		_check(_player.touch_manner() == manner, "the player's pace decides how a door is handled (%s)" % manner)
		door.interact(_player)
		_player.is_crouched = false
		_player.is_sprinting = false
		var tick := 0
		var furthest := 0.0
		var open_at := -1
		var hand_near := INF
		var through := 0
		while tick < 150:
			await physics_frame
			tick += 1
			var angle := absf(rad_to_deg(door.pivot.rotation.y))
			furthest = maxf(furthest, angle)
			if open_at < 0 and angle > 80.0:
				open_at = tick
			if _player.emotes.hand.visible and angle < 60.0 and _player.emotes._closed_lines.size() > 0 and hand_near < 0.06 and open_at < 0:
				if not Fit.clears(Fit.solids_of(door.pivot.find_children("*", "MeshInstance3D", true, false)), _player.emotes.hand.global_transform, Fit.lines_of(_player.emotes.skeleton)):
					through += 1
			if _player.emotes.hand.visible and angle < 5.0 and open_at < 0:
				hand_near = minf(hand_near, _player.emotes.to_global(_player.emotes.hand.transform * _player.emotes.GRIP).distance_to(door.pivot.to_global(door._contact(_player))))
		times[manner] = open_at / 60.0
		_check(through == 0, "\"%s\": no finger goes into the door (%d frames)" % [manner, through])
		_check(hand_near < 0.06, "\"%s\": the hand is on the handle before it moves (%.3f m away)" % [manner, hand_near])
		_check(open_at > 0 and absf(absf(rad_to_deg(door.pivot.rotation.y)) - 90.0) < 0.5, "\"%s\": it opens after %.2f s and comes to rest" % [manner, times[manner]])
		_check(_noises == ([{&"": 15.0, &"ease": 5.0, &"shove": 22.0}[manner]] as Array[float]), "\"%s\": monsters hear it from %s m" % [manner, _noises])
		_check(not _player.emotes.hand.visible, "\"%s\": the hand is gone again" % manner)
		door.free()
	_check(times[&"shove"] < times[&""] and times[&""] < times[&"ease"] * 0.6, "shouldering is quickest and easing slowest %s" % times)
	var locked := _door()
	locked.locked = true
	await _wait(2)
	_noises.clear()
	locked.interact(_player)
	var jump := 0.0
	for i in 60:
		await physics_frame
		jump = maxf(jump, absf(rad_to_deg(locked.pivot.rotation.y)))
	_check(not locked.is_open and jump > 0.5 and jump < 2.0 and is_zero_approx(locked.pivot.rotation.y), "a locked door jumps %.1f degrees in its frame and stays shut" % jump)
	_check(_noises.size() == 1, "and can be heard once %s" % str(_noises))
	locked.free()


func _test_pickup() -> void:
	var bottle: Area3D = load("res://Items/Supplies/rakija.tscn").instantiate()
	_world.add_child(bottle)
	bottle.global_position = _player.camera.global_position + Vector3(0.1, -0.6, -1.9)
	await _wait(3)
	_check(bottle.collect(_player) and not bottle.visible, "the bottle is in the bag at once")
	var copy: Node3D = _player.emotes._taken
	_check(is_instance_valid(copy) and copy.global_position.distance_to(bottle.global_position) < 0.02, "and still seen where it stood")
	var last := copy.global_position
	var longest_jump := 0.0
	var ticks := 0
	var through: Array[bool] = []
	while is_instance_valid(copy) and ticks < 90:
		await physics_frame
		ticks += 1
		if is_instance_valid(copy):
			# Lines through the fingers and the palm against the glass.
			through.append(not Fit.clears(Fit.solids_of(copy.get_children()), _player.emotes.hand.global_transform, Fit.lines_of(_player.emotes.skeleton)))
			longest_jump = maxf(longest_jump, copy.global_position.distance_to(last))
			last = copy.global_position
	_check(ticks > 25 and ticks < 64, "the hand has put it away after %.2f s" % (ticks / 60.0))
	_check(through.count(true) == 0, "the hand holds it from outside, not through the glass (inside in frames %s)" % [range(through.size()).filter(func(i: int) -> bool: return through[i])])
	_check(longest_jump < 0.30, "it never jumps (%.2f m in one frame at most)" % longest_jump)
	_check(_player.camera.to_local(last).y < -0.5, "and leaves the view at the bottom")
	_check(not _player.emotes.is_busy(), "the hand is free for something else meanwhile")
	await _wait(40)
	_check(not _player.emotes.hand.visible and _world.find_children("TakenItem*", "", true, false).is_empty(), "nothing is left behind")
	bottle.free()


## Something further off than the arm: the arm keeps its length, the view leans in and comes back.
func _test_reach() -> void:
	var post := Node3D.new()
	_world.add_child(post)
	var eyes: Vector3 = _player.camera.global_position
	post.global_position = eyes - _player.camera.global_basis.z * 1.3 - _player.camera.global_basis.y * 0.3
	_check(_player.emotes.reach_for(post, Vector3.ZERO, 0.4) > 0.0, "the hand sets out")
	var rig: Skeleton3D = _player.emotes.skeleton
	var nearest := INF
	var longest := 1.0
	var furthest := 0.0
	for i in 40:
		await physics_frame
		await process_frame
		nearest = minf(nearest, _player.emotes.hand.to_global(_player.emotes.GRIP).distance_to(post.global_position))
		longest = maxf(longest, rig.get_bone_pose_scale(rig.find_bone("Forearm")).y)
		furthest = maxf(furthest, _player.camera.global_position.distance_to(eyes))
	_check(nearest < 0.06, "it gets there (%.3f m off)" % nearest)
	_check(longest < 1.001, "the arm is not stretched")
	_check(furthest > 0.3 and furthest < 0.95, "the view leans in (%.2f m)" % furthest)
	await _wait(60)
	_check(_player.camera.global_position.distance_to(eyes) < 0.02, "and comes back")
	post.free()


## The camp crate: its model stands the way its hinge and its collision do, and the hand lifts the lid from outside.
func _test_crate() -> void:
	var crate: Node3D = load("res://Models/Campsite/campsite.tscn").instantiate().get_node("WoodenCrate")
	var camp := crate.get_parent()
	camp.remove_child(crate)
	camp.free()
	crate.owner = null
	crate.transform = Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.3))
	_world.add_child(crate)
	var box: MeshInstance3D = crate.get_node("CrateModel/wooden_crate_02_crate")
	var size := (box.transform * box.get_aabb()).size
	size = (crate.get_node("CrateModel").transform.basis * size).abs()
	var solid: Vector3 = crate.get_node("Collision").shape.size
	_check(absf(size.x - solid.x) < 0.1 and absf(size.z - solid.z) < 0.1, "the crate is where it can be bumped into %s %s" % [size, solid])
	_player.global_position = Vector3(0, _player.global_position.y, 0.15)
	_player.rotation = Vector3.ZERO
	_player.head.rotation.x = -0.9
	await _wait(10)
	crate.interact(_player)
	var deepest := 0
	while crate.opening:
		await _wait(1)
		if crate.hinge.rotation.z < -0.02 and crate.hinge.rotation.z > -0.3:
			deepest = maxi(deepest, _fingers_in(_player.emotes.skeleton, [crate.hinge, crate.get_node("CrateModel")]))
	_check(deepest <= 1, "no hand in the crate or its lid (%d parts of fingers)" % deepest)
	crate.queue_free()
	await _wait(60)


## The sledgehammer in both hands, also in the middle of a blow, and the lighter at the cigarette.
func _test_both_hands() -> void:
	var inventory := root.get_node("AdventureInventory")
	var emotes: Node3D = _player.emotes
	inventory.take(&"sledgehammer", "Sledgehammer")
	_player.use_inventory_slot(inventory.find(&"sledgehammer"))
	await _wait(5)
	_player._swing_sledgehammer()
	var deepest := 0
	for tick in 60:
		await process_frame
		for rig: Skeleton3D in [emotes.right_skeleton, emotes.hammer_skeleton]:
			deepest = maxi(deepest, _fingers_in(rig, [emotes.hammer]))
		var shaft: Vector3 = emotes.hammer.to_global(Vector3.UP * emotes.UPPER_GRIP)
		if shaft.distance_to(emotes.right_hand.to_global(emotes._upper_hold.hole)) > 0.002:
			deepest = 99
	_check(deepest == 0, "the hands stay around the sledgehammer, not in it (%d)" % deepest)
	_player.use_inventory_slot(inventory.find(&"sledgehammer"))
	inventory.consume(inventory.find(&"sledgehammer"))
	await _wait(5)

	inventory.take(&"cigarette_box", "Cigarettes")
	_check(emotes.smoke_from_slot(inventory.find(&"cigarette_box")), "a cigarette is lit")
	while not emotes.flame.visible and emotes.is_busy():
		await _wait(1)
	var apart := INF
	var left := Fit.lines_of(emotes.skeleton)
	var right := Fit.lines_of(emotes.right_skeleton)
	for i in range(0, left.size(), 2):
		for j in range(0, right.size(), 2):
			var near := Geometry3D.get_closest_points_between_segments(emotes.hand.transform * left[i], emotes.hand.transform * left[i + 1],
				emotes.right_hand.transform * right[j], emotes.right_hand.transform * right[j + 1])
			apart = minf(apart, near[0].distance_to(near[1]))
	_check(apart > 0.017, "the hands do not run into each other over the flame (%.3f m)" % apart)
	_check(_fingers_in(emotes.right_skeleton, [emotes.cigarette]) == 0, "no finger in the cigarette")
	emotes.sequence.kill()
	emotes._finish()
	await _wait(5)


## How many parts of the fingers of `rig` run through `things`.
func _fingers_in(rig: Skeleton3D, things: Array) -> int:
	var parts := []
	for thing: Node in things:
		parts.append_array(thing.find_children("*", "MeshInstance3D", true, false))
	var solids := Fit.solids_of(parts)
	var lines := Fit.lines_of(rig)
	return range(0, 30, 2).filter(func(i: int) -> bool: return Fit.crosses(solids, rig.global_transform, lines[i], lines[i + 1])).size()


func _test_hiding() -> void:
	var cabinet: StaticBody3D = load("res://Models/Hiding/clothing_cabinet.tscn").instantiate()
	_world.add_child(cabinet)
	cabinet.global_position = _player.global_position + Vector3(0.0, -1.0, -1.6)
	await _wait(3)
	for entering in [true, false]:
		_player.head.rotation.x = -0.9
		await _wait(2)
		var before: Vector3 = _player.camera.global_position
		if entering:
			cabinet.interact(_player)
		else:
			cabinet.leave(_player)
		_check(_player.is_hiding() == entering, "hidden at once" if entering else "out at once")
		var step: float = _player.camera.global_position.distance_to(before)
		_check(step < 0.02, "the eyes have not jumped (%.3f m)" % step)
		var body: Node3D = _player.caretaker.get_node("Model")
		_check(not body.visible, "the own body is out of sight on the way")
		var last: Vector3 = _player.camera.global_position
		var fastest := 0.0
		for i in 60:
			await physics_frame
			await process_frame
			var now: Vector3 = _player.camera.global_position
			fastest = maxf(fastest, now.distance_to(last))
			last = now
		_check(fastest < 0.12, "they travel there (%.3f m in one frame at most)" % fastest)
		_check(last.distance_to(_player.head.to_global(_player.camera_rest)) < 0.06 and not _player.feel.is_gliding(), "and arrive")
		_check(body.visible, "the body is back")
		_check(_player.camera.rotation.length() < 0.01, "looking straight ahead again, wherever the eyes came from")
	cabinet.free()


func _test_pushes() -> void:
	var rest: Transform3D = _player.camera.transform
	for i in 20:
		_player.feel.kick(Vector3(5, 5, 5), Vector3(5, 5, 5))
	var furthest := 0.0
	for i in 90:
		await physics_frame
		await process_frame
		furthest = maxf(furthest, _player.camera.position.distance_to(rest.origin))
	_check(furthest > 0.02 and furthest < 0.16, "many pushes at once stay small (%.3f m)" % furthest)
	_check(_player.camera.position.distance_to(rest.origin) < 0.02 and absf(_player.camera.rotation.x) < 0.005, "and settle again")
	_player.set_meta(&"camera_shake", false)
	_player.feel.kick(Vector3(5, 5, 5))
	_check(_player.feel._turn_speed.length() < 0.01, "none with camera shake switched off in the settings")


func _door() -> Node3D:
	var door := Node3D.new()
	door.set_script(load("res://door.gd"))
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	door.add_child(pivot)
	_world.add_child(door)
	door.global_position = _player.global_position + Vector3(-1.05, -1.0, -0.45)
	return door


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _check(passed: bool, what: String) -> void:
	print(("  ok   " if passed else "  FAIL ") + what)
	_failures += int(not passed)
