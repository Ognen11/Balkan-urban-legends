extends SceneTree

const CheckpointStore := preload("res://Items/checkpoint_store.gd")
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
	inventory.swap(0, 15)
	_check(inventory.item_at(0) == &"lighter", "reject invalid inventory indices")
	print("Phase regressions: %d failures" % failures)
	quit(failures)


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
