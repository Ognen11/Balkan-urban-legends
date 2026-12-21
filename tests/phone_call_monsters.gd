extends SceneTree
## A call must bring each level's monster to the caller's position from far away.
## Run: godot --headless --fixed-fps 60 --script res://tests/phone_call_monsters.gd -- baba|lady|drekavac

const LEVELS := {
	"baba": ["res://baba_roga.tscn", "BabaRoga", 3.0],
	"lady": ["res://SerbianDancingLady.tscn", "CharacterBody3D", 3.0],
	"drekavac": ["res://Drekavac.tscn", "DrekavacCreature", 3.0],
}
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(11)
	var which: String = OS.get_cmdline_user_args()[0]
	root.get_node("AdventureInventory")._checkpoint_store.directory = "user://phone_monsters_%d" % OS.get_process_id()
	change_scene_to_file(LEVELS[which][0])
	await scene_changed
	await _ticks(90)
	var level := current_scene
	var player := get_first_node_in_group(&"player") as CharacterBody3D
	player.set_physics_process(false)
	var monster: Node3D
	var spots: Array[Vector3] = []
	match which:
		"baba":
			monster = get_first_node_in_group(&"baba_roga")
			# The starting hilltop is out of her reach, so call from the campsite trail and the ritual path.
			spots = [Vector3(-35, 0, 9), Vector3(-106.5, 0, -17.6)]
			for index in spots.size():
				spots[index].y = level.get_node("Terrain3D").data.get_height(spots[index])
		"lady":
			monster = level.get_node("CharacterBody3D")
			# The sledgehammer ends the opening and hands her back to her own behavior.
			var inventory := root.get_node("AdventureInventory")
			inventory.take(&"headlamp", "Headlamp", inventory.source_key(level.get_node("Restaurant/EmptyInterior/DiningRoom/HeadlampPickup")))
			inventory.take(&"sledgehammer", "Sledgehammer", inventory.source_key(level.get_node("Restaurant/SledgehammerPickup")))
			await _ticks(30)
			_check(not monster.scripted, "the opening is over")
			player.health = 0
			level.get_node("Terrain3D").collision.mode = Terrain3DCollision.FULL_GAME  # as in co-op
			print("lady starts at ", monster.global_position)
			spots = [level.get_node("Restaurant").global_position, level.get_node("Hospital").global_position]
		"drekavac":
			monster = level.get_node("DrekavacCreature")
			player.health = 0
			await _ticks(30)
			spots = [player.global_position, monster.home]
	for spot in spots:
		var start := _flat(monster, spot)
		monster.hear_call(spot)
		await _ticks(2)
		var goal: Vector3 = monster.get("_call_goal") if monster.get("_call_goal") != null else monster.get("last_known_position")
		var closest := INF
		var seconds := 0.0
		var gap := INF
		while seconds < 100.0 and gap > 2.0 and closest > LEVELS[which][2]:
			await _ticks(15)
			seconds += 0.25
			closest = minf(closest, _flat(monster, spot))
			gap = minf(gap, _flat(monster, goal))
			if "trace" in OS.get_cmdline_user_args() and fmod(seconds, 4.0) == 0.0:
				print(seconds, " ", monster.global_position, " state ", monster.get("state"), " stuck ", monster.get("travel_stuck"), " to ", goal, " chase ", monster.get("_state"), " call ", monster.get("_call_left"), " left ", monster.get("state_left"))
		print("%s: %.0f m away, %.1f m from the caller after %.0f s, %.1f m from the reachable spot" % [which, start, closest, seconds, gap])
		_check(gap < 3.5 or closest <= LEVELS[which][2], "%s reaches the caller" % which)
	print("Phone monsters %s: %d failures" % [which, failures])
	quit(1 if failures else 0)


func _flat(monster: Node3D, spot: Vector3) -> float:
	return (monster.global_position - spot).slide(Vector3.UP).length()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
