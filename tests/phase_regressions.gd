extends SceneTree

const CheckpointStore := preload("res://Items/checkpoint_store.gd")
const SightLine := preload("res://Models/sight_line.gd")
const BABA := "res://baba_roga.tscn"
const DREKAVAC := "res://Drekavac.tscn"

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var inventory := root.get_node("AdventureInventory")
	var store := CheckpointStore.new()
	store.directory = "user://checkpoint_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(store.directory)
	inventory._checkpoint_store = store
	inventory.take(&"lighter", "Lighter")
	inventory.save_checkpoint()
	_check(store.save_chapter(BABA, inventory.checkpoint) == OK, "write first checkpoint")
	inventory.take(&"salt_jar", "Salt")
	inventory.save_checkpoint()
	_check(store.save_chapter(BABA, inventory.checkpoint) == OK, "write newer checkpoint")
	var latest := store.load_chapter(BABA)
	_check(latest.get("quests", {}).has(&"salt_jar"), "load newest valid slot")
	_check(store.load_chapter(DREKAVAC).is_empty(), "different chapters keep separate slots")
	var bad := inventory.checkpoint.duplicate(true) as Dictionary
	bad["equipped"] = 15
	_check(store.save_chapter(BABA, bad) == ERR_INVALID_DATA, "reject invalid equipped slot")
	var interrupted := FileAccess.open(store.directory.path_join("checkpoint_baba_roga_1.save"), FileAccess.WRITE)
	if interrupted:
		interrupted.store_8(0)
		interrupted.close()
	var fallback := store.load_chapter(BABA)
	var quests: Dictionary = fallback.get("quests", {})
	_check(quests.has(&"lighter") and not quests.has(&"salt_jar"), "recover from interrupted write")
	var chapter := Node3D.new()
	chapter.scene_file_path = BABA
	root.add_child(chapter)
	_check(inventory.quest_complete(&"lighter") and not inventory.quest_complete(&"salt_jar"), "restore on chapter entry")
	root.remove_child(chapter)
	chapter.free()
	inventory.take(&"cigarette_box", "Cigarettes")
	var next := Node3D.new()
	next.scene_file_path = DREKAVAC
	root.add_child(next)
	_check(inventory.find(&"cigarette_box") >= 0, "chapter transition keeps live inventory")
	inventory.save_checkpoint(DREKAVAC)
	_check(not store.load_chapter(DREKAVAC).is_empty(), "write new chapter entry")
	inventory.consume(-1)
	inventory.swap(0, inventory.SLOT_COUNT)
	_check(inventory.item_at(0) == &"lighter", "reject invalid inventory indices")
	root.remove_child(next)
	next.free()
	await _test_sight_line()
	await _test_drekavac_bridge()
	await _test_city_interior_lighting()
	print("Phase regressions: %d failures" % failures)
	quit(failures)


func _test_sight_line() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var actor := CharacterBody3D.new()
	var observed := CharacterBody3D.new()
	fixture.add_child(actor)
	fixture.add_child(observed)
	observed.position.z = -5.0
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 3, 0.3)
	collider.shape = box
	wall.add_child(collider)
	fixture.add_child(wall)
	wall.position.z = -2.0
	for frame in 2:
		await physics_frame
	var sight := SightLine.new()
	_check(not sight.is_clear(actor, observed, actor.global_position, observed.global_position), "solid wall blocks monster sight")
	wall.position.x = 2.0
	for frame in 2:
		await physics_frame
	_check(sight.is_clear(actor, observed, actor.global_position, observed.global_position), "monster sight clears past wall")
	fixture.queue_free()


func _test_drekavac_bridge() -> void:
	if change_scene_to_file(DREKAVAC) != OK:
		_check(false, "load Drekavac")
		return
	await scene_changed
	for frame in 10:
		await physics_frame
	var creature := current_scene.get_node_or_null("DrekavacCreature") as CharacterBody3D
	if not is_instance_valid(creature) or not creature.spawned or creature.bridge.heights.is_empty():
		_check(false, "Drekavac spawns and builds bridge surface")
		return
	creature.set_physics_process(false)
	var route: RefCounted = creature.bridge
	creature.global_position = route.entry(0)
	var waypoint: Vector3 = creature._bridge_waypoint(route.entry(1))
	_check(creature.bridge_destination == 1 and route.covers(waypoint), "Drekavac chooses the crossing")
	creature.global_position = route.entry(1)
	creature._bridge_waypoint(route.entry(1))
	_check(creature.bridge_destination == -1, "Drekavac leaves the crossing at the far bank")


func _test_city_interior_lighting() -> void:
	if change_scene_to_file("res://SerbianDancingLady.tscn") != OK:
		_check(false, "load the city")
		return
	await scene_changed
	var city := current_scene
	var facade := city.get_node("Apartments3Story/Exterior/Facade_01/FrontEntranceFrame") as MeshInstance3D
	var interior := facade.get_node_or_null(^"InteriorWall") as MeshInstance3D
	if not interior:
		_check(false, "an apartment facade has a separate interior surface")
		return
	var material := interior.get_active_material(0) as ShaderMaterial
	var flashlight: Light3D = city.get_node("CharacterBody3D2").flashlight
	var moon := city.get_node("ColdMoonLight") as Light3D
	_check(facade.mesh.get_surface_count() == 3 and interior.mesh.get_surface_count() == 1,
		"splitting the facade preserves all four surfaces")
	_check(material and material.shader.code.contains("ambient_light_disabled, fog_disabled")
		and (interior.layers & flashlight.light_cull_mask) != 0
		and (interior.layers & moon.light_cull_mask) == 0
		and (facade.layers & moon.light_cull_mask) != 0,
		"facade interior responds to the flashlight and exterior responds to moonlight")
	var player := city.get_node("CharacterBody3D2")
	var pickup := city.get_node("Restaurant/EmptyInterior/DiningRoom/HeadlampPickup")
	var hospital_door := city.get_node("Hospital/Doors/FrontEntrance")
	var inventory := root.get_node("AdventureInventory")
	inventory.has_flashlight = true
	hospital_door.interact(player)
	flashlight.cycle_mode()
	_check(not hospital_door.is_open and not hospital_door._player_reaching and not flashlight.visible,
		"the city and hospital require the restaurant headlamp")
	_check(pickup.collect(player) and not pickup.visible and player.caretaker._headlamp.visible and flashlight.visible,
		"collecting the headlamp equips the cap and lights the beam")
	var charge: float = inventory.flashlight_charge
	flashlight.cycle_mode()
	flashlight._process(100.0)
	_check(flashlight.mode == 2 and flashlight.visible and flashlight.battery == 100.0
		and inventory.flashlight_charge == charge, "the headlamp stays lit at full power")
	city.get_node("Hospital/Doors/Room_03Door")._on_flashlight_cutoff_body_entered(player)
	_check(not flashlight.visible and player.caretaker._headlamp.visible,
		"the hospital interruption switches off the beam while the cap stays equipped")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
