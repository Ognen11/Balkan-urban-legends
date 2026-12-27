extends SceneTree
## The insides of the village houses and the Christmas table, without the village around them.
## Run: godot --headless --script res://tests/karakundzula_table.gd

const HOUSES := "res://KarakundzulaVillage/Houses/house_%d.tscn"
const THINGS := {4: &"family_pipe", 6: &"red_scarf", 3: &"wooden_horse"}

var _failures := 0
var _inventory: Node
var _player: CharacterBody3D
var _seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_inventory = root.get_node("AdventureInventory")
	_inventory._checkpoint_store.directory = "user://table_test_%d" % OS.get_process_id()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	for i in range(1, 7):
		var house: Node3D = load(HOUSES % i).instantiate()
		house.name = "House%d" % i
		house.position.x = i * 30.0
		world.add_child(house)
	var church: Node3D = load("res://KarakundzulaVillage/Houses/church.tscn").instantiate()
	church.position.x = 240.0
	world.add_child(church)
	_player = load("res://player.tscn").instantiate()
	world.add_child(_player)
	await _ticks(5)
	for i in range(1, 7):
		await _enter(world.get_node("House%d" % i), i)
	await _church(church)
	await _puzzle(world.get_node("House5"))
	print("Karakundzula table test finished with %d failures." % _failures)
	quit(1 if _failures else 0)


## Walks in through the door with the player's own body, and through the door between the rooms.
func _enter(house: Node3D, number: int) -> void:
	var stone := number in [2, 5]
	var side := -1.0 if number == 6 else 1.0
	var ground := 0.12 if stone else 0.76
	var door: Node3D = house.get_node("Door")
	var middle: Vector3 = door.transform * Vector3(0.645, 0, 0)
	var start := middle + Vector3(0, 1.02, 0.75 if stone else 0.62)
	_player.global_position = house.to_global(start)
	_check(not await _walk(house, middle + Vector3(0, 0, -1.4)), "house %d: a shut door keeps you out" % number)
	_player.global_position = house.to_global(start)
	door._set_open(true, false, false, 90.0 if side > 0 else -90.0)
	await _ticks(35)
	_check(await _walk(house, middle + Vector3(0, 0, -1.4)), "house %d: you can walk in" % number)
	_check(absf(_player.global_position.y - ground - 1.0) < 0.12, "house %d: you stand on its floor" % number)
	if not stone:
		_check(await _walk(house, Vector3(-0.1 * side, 0, 1.87)) and await _walk(house, Vector3(1.6 * side, 0, 1.87)) and await _walk(house, Vector3(2.0 * side, 0, -1.2)), "house %d: you can walk to the back of the bedroom" % number)
	if THINGS.has(number):
		var pickup: Area3D = house.find_children("*", "Area3D", true, false).filter(func(a: Node) -> bool: return a.is_in_group(&"pickup"))[0]
		_look_at(pickup.global_position + Vector3.UP * 0.1)
		await _ticks(3)
		_check(_aimed() == pickup, "house %d: the %s can be reached" % [number, pickup.display_name])
		_check(pickup.collect(_player) and _inventory.find(THINGS[number]) >= 0, "house %d: it goes into the bag" % number)


## Up the steps from the lowest one, over the porch and in to the bell.
func _church(church: Node3D) -> void:
	_player.global_position = church.to_global(Vector3(0, 1.22, 10.05))
	_check(await _walk(church, Vector3(0, 0, 8)), "church: you can climb the steps to the porch")
	_check(await _walk(church, Vector3(0, 0, -2.2)), "church: you can walk in")
	_check(absf(_player.global_position.y - 0.72 - 1.0) < 0.12, "church: you stand on its floor")
	var bell: Area3D = church.get_node("Room/ChurchBell")
	_look_at(bell.global_position + Vector3.UP * 0.1)
	await _ticks(3)
	_check(_aimed() == bell, "church: the bell can be reached")


func _puzzle(house: Node3D) -> void:
	var table: Node3D = house.get_node("ChristmasTable")
	for event: String in ["wrong_place", "table_ready", "candles_out", "bell_placed", "finished"]:
		table.connect(event, (func(_at: Variant = null) -> void: _seen[event] = _seen.get(event, 0) + 1))
	_check(table.goal()[0].begins_with("Set the table"), "the goal changes once you have seen the table")
	_check(table.prompt(0, "E").begins_with("Choose"), "with three things you choose one in your hand")
	await _hold(&"red_scarf")
	table.use(0, _player)
	await _ticks(3)
	_check(_seen.get("wrong_place") == 1 and not table.placed[0] and _inventory.find(&"red_scarf") >= 0, "the wrong place calls the monster and you keep the thing")
	await create_timer(1.0).timeout
	_check(not table.get_node("Candle0/Flame").visible, "and its candle blows out")
	for place: Array in [[0, &"family_pipe"], [1, &"red_scarf"], [2, &"wooden_horse"]]:
		await _hold(place[1])
		_stand_by(table, place[0])
		await _ticks(4)
		_check(_aimed() == table.get_node("Place%d" % place[0]), "place %d can be reached" % place[0])
		if _aimed() != table.get_node("Place%d" % place[0]):
			var hit := _player.get_world_3d().direct_space_state.intersect_ray(_player._interaction_probe._ray)
			print("  aims at ", hit.get("collider"), " ", table.to_local(hit.get("position", Vector3.ZERO)), " from ", table.to_local(_player.camera.global_position))
		table.use(place[0], _player)
		_check(table.lit[place[0]] and table.get_node("Thing%d" % place[0]).visible and _inventory.find(place[1]) < 0, "the %s lights its candle" % place[1])
	_check(_seen.get("table_ready") == 1 and table.is_burning(), "three right things make the table ready")
	var before: Vector3 = table.chair.position
	await create_timer(3.0).timeout
	_check(table.chair.position.z - before.z > 0.25, "the fourth chair slides out")
	_check(absf(table.chair.position.z - table.seat.position.z) < 0.02, "and the seat marker is on it")
	table._left = [0.05, 0.6, 3.0]
	await create_timer(0.3).timeout
	_check(not table.lit[0] and table.lit[1] and not _seen.has("candles_out"), "candles go out one by one")
	table.use(0, _player)
	_check(table.lit[0], "one can be lit again while the others burn")
	table._left = [0.05, 0.05, 0.05]
	await create_timer(0.3).timeout
	_check(_seen.get("candles_out") == 1 and not table.is_burning(), "the monster is let go when all are out")
	for i in 3:
		table.use(i, _player)
	_check(_seen.get("table_ready") == 2, "lighting all three again calls it back")
	table.use(3, _player)
	_check(not _seen.has("bell_placed"), "the fourth place wants the bell")
	_player.add_inventory_item(&"church_bell", "Bell")
	table.use(3, _player)
	var door: Node3D = house.get_node("Door")
	_check(_seen.get("bell_placed") == 1 and table.bell.visible and door.locked and not door.is_open, "the bell ends it, and the door shuts")
	table.monster_burned()
	_check(_seen.get("finished") == 1 and not door.locked and not table.lit.has(true), "after its death the candles are out and the door opens")
	_look_at(_player.camera.global_position + house.global_basis.z)
	await _ticks(10)
	_check(table._print == 2, "the photo changes while you look away")
	_player.global_position = house.to_global(Vector3(0.5, 1.2, 14))
	await _ticks(4)
	_check(table._bell_rung, "the bell rings behind you")


func _hold(item: StringName) -> void:
	_inventory.equipped_slot = _inventory.find(item)
	_player._refresh_inventory()
	_player._update_equipped_model()
	await _ticks(4)
	_check(_player.caretaker.held_item == item, "%s is in the hand" % item)


func _stand_by(table: Node3D, place: int) -> void:
	var from := Vector3([1.35, -1.35, -0.9][place], 1.02, [0.75, 1.1, -1.35][place])
	_player.global_position = table.to_global(from)
	_player.velocity = Vector3.ZERO
	_look_at(table.get_node("Place%d" % place).global_position + Vector3.UP * 0.1)


func _aimed() -> Node:
	return _player._interaction_probe.target(_player.camera, _player.PICKUP_DISTANCE)


func _look_at(at: Vector3) -> void:
	var way: Vector3 = at - _player.camera.global_position
	_player.global_rotation.y = atan2(-way.x, -way.z)
	_player.head.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())


## Moves the player's body towards a point in the house. True when it gets there.
func _walk(house: Node3D, to: Vector3) -> bool:
	for i in 150:
		var way: Vector3 = house.to_global(to) - _player.global_position
		way.y = 0
		if way.length() < 0.12:
			return true
		_player.velocity = way.normalized() * 3.0 + Vector3.DOWN * 2.0
		_player._steps.climb(_player, way.normalized() * 3.0 / Engine.physics_ticks_per_second, _player.STEP_HEIGHT)
		_player.move_and_slide()
		await physics_frame
	print("  stuck at ", house.to_local(_player.global_position), " on the way to ", to, " by ", range(_player.get_slide_collision_count()).map(func(i: int) -> String: return str(_player.get_slide_collision(i).get_position() - house.global_position)))
	return false


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
	print("%s: %s" % ["ok" if ok else "FAIL", what])
