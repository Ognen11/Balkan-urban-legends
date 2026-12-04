extends Node

signal scroll_completed
signal item_added(item_id: StringName)

const CheckpointStore := preload("res://Items/checkpoint_store.gd")
const SLOT_COUNT := 15
const HOTBAR_COUNT := 5
const FLASHLIGHT_BAR_COUNT := 4
const PHOTO_QUEST := &"baba_roga_photo"
const SCROLL_QUESTS := {
	&"salt_jar": "Find a jar of salt in the house",
	&"lighter": "Find a lighter near a campsite",
	&"cake_note": "Find Baba Rogas name (look for a birthday present)",
	PHOTO_QUEST: "Photograph Baba Roga while she stirs her pot",
}

const CITY_QUESTS := {
	&"patient_list": "Retrieve the hospital's patient list",
	&"rakija": "Find the bottle labeled rakija",
}

var slots: Array[Dictionary] = []
var collected: Dictionary = {}
var completed_quests: Dictionary = {}
var unlocked_doors: Dictionary = {}
var equipped_slot := -1
var has_flashlight := false
var has_headlamp := false
var flashlight_charge := 100.0
var baba_roga_blinded := false
var baba_roga_defeated := false
var baba_roga_drop_position := Vector3.ZERO
var checkpoint: Dictionary
var _checkpoint_store := CheckpointStore.new()
var _checkpoint_chapter := ""
var _started_campaign := false
## Session-only. Checkpoint retries deliberately do not rewind captures.
var catch_count := 0


func _init() -> void:
	for index in SLOT_COUNT:
		slots.append({})


func _ready() -> void:
	get_tree().node_added.connect(_on_chapter_added)


func _on_chapter_added(node: Node) -> void:
	if node.get_parent() != get_tree().root or not CheckpointStore.CHAPTERS.has(node.scene_file_path):
		return
	_checkpoint_chapter = node.scene_file_path
	if not _started_campaign:
		_started_campaign = true
		var saved := _checkpoint_store.load_chapter(_checkpoint_chapter)
		if not saved.is_empty():
			checkpoint = saved
			restore_checkpoint()


func find(item_id: StringName) -> int:
	for index in SLOT_COUNT:
		if item_at(index) == item_id:
			return index
	return -1


func item_at(index: int) -> StringName:
	if index < 0 or index >= SLOT_COUNT:
		return &""
	return slots[index].get("id", &"")


func has_space() -> bool:
	return find(&"") >= 0


func take(item_id: StringName, display_name: String, key: String = "", source: Node = null, photo: Texture2D = null) -> bool:
	if not key.is_empty() and collected.has(key):
		return false
	if item_id == &"flashlight":
		if has_flashlight:
			return false
		has_flashlight = true
		if not key.is_empty():
			collected[key] = true
		item_added.emit(item_id)
		return true
	if item_id == &"headlamp":
		if has_headlamp:
			return false
		has_headlamp = true
		if not key.is_empty():
			collected[key] = true
		item_added.emit(item_id)
		return true
	var index := find(&"")
	if index < 0:
		return false
	if item_id == PHOTO_QUEST and not photo:
		return false
	slots[index] = {
		"id": item_id,
		"name": display_name,
		"count": 20 if item_id == &"cigarette_box" else 1,
		"key": key,
		"source": weakref(source) if is_instance_valid(source) else null,
	}
	if not key.is_empty():
		collected[key] = true
	if item_id == PHOTO_QUEST:
		slots[index]["photo"] = photo
	if SCROLL_QUESTS.has(item_id) or CITY_QUESTS.has(item_id):
		complete_quest(item_id)
	item_added.emit(item_id)
	return true


func photo_texture() -> Texture2D:
	var index := find(PHOTO_QUEST)
	return slots[index].get("photo") if index >= 0 else null


func complete_quest(quest: StringName) -> bool:
	if completed_quests.has(quest) or (not SCROLL_QUESTS.has(quest) and not CITY_QUESTS.has(quest)):
		return false
	if quest == PHOTO_QUEST and not photo_texture():
		return false
	completed_quests[quest] = true
	if SCROLL_QUESTS.has(quest) and all_scroll_quests_complete():
		scroll_completed.emit()
	return true


func flashlight_bars() -> int:
	return ceili(clampf(flashlight_charge / 100.0, 0.0, 1.0) * FLASHLIGHT_BAR_COUNT)


func quest_complete(quest: StringName) -> bool:
	return completed_quests.has(quest) or (quest != PHOTO_QUEST and find(quest) >= 0)


func scroll_quest_count() -> int:
	var count := 0
	for quest: StringName in SCROLL_QUESTS:
		count += int(quest_complete(quest))
	return count


func all_scroll_quests_complete() -> bool:
	return scroll_quest_count() == SCROLL_QUESTS.size()


func consume(index: int, respawn_source := false) -> void:
	if item_at(index).is_empty():
		return
	var entry := slots[index]
	entry["count"] -= 1
	if entry["count"] > 0:
		return
	if respawn_source:
		collected.erase(entry["key"])
		var source: Node = entry["source"].get_ref() if entry["source"] else null
		var scene := get_tree().current_scene
		if not is_instance_valid(source) and scene:
			var key: String = entry["key"]
			var prefix := scene.scene_file_path + ":"
			if key.begins_with(prefix):
				source = scene.get_node_or_null(NodePath(key.trim_prefix(prefix)))
		if is_instance_valid(source) and source.has_method("respawn"):
			source.respawn()
	slots[index] = {}
	if equipped_slot == index:
		equipped_slot = -1


func swap(from_slot: int, to_slot: int) -> void:
	if from_slot < 0 or from_slot >= SLOT_COUNT or to_slot < 0 or to_slot >= SLOT_COUNT:
		return
	var item := slots[from_slot]
	slots[from_slot] = slots[to_slot]
	slots[to_slot] = item
	if equipped_slot == from_slot:
		equipped_slot = to_slot
	elif equipped_slot == to_slot:
		equipped_slot = from_slot


func source_key(node: Node) -> String:
	var scene := node
	while scene.get_parent() and scene.get_parent() != get_tree().root:
		scene = scene.get_parent()
	return "%s:%s" % [scene.scene_file_path, scene.get_path_to(node)]


func save_checkpoint(chapter: String = "") -> void:
	checkpoint = {
		"slots": slots.duplicate(true),
		"collected": collected.duplicate(),
		"quests": completed_quests.duplicate(),
		"unlocked_doors": unlocked_doors.duplicate(),
		"equipped": equipped_slot,
		"has_flashlight": has_flashlight,
		"has_headlamp": has_headlamp,
		"charge": flashlight_charge,
		"blinded": baba_roga_blinded,
		"defeated": baba_roga_defeated,
		"drop_position": baba_roga_drop_position,
	}
	if chapter.is_empty() or chapter != _checkpoint_chapter:
		return
	var error := _checkpoint_store.save_chapter(chapter, checkpoint)
	if error != OK:
		push_warning("Could not write checkpoint for %s (%s)." % [chapter, error_string(error)])


func restore_checkpoint() -> void:
	if checkpoint.is_empty():
		return
	slots.assign(checkpoint["slots"].duplicate(true))
	collected = checkpoint["collected"].duplicate()
	completed_quests = checkpoint.get("quests", checkpoint.get("weaknesses", {})).duplicate()
	unlocked_doors = checkpoint.get("unlocked_doors", {}).duplicate()
	equipped_slot = checkpoint["equipped"]
	has_flashlight = checkpoint.get("has_flashlight", false)
	has_headlamp = checkpoint.get("has_headlamp", false)
	var old_flashlight_slot := find(&"flashlight")
	if old_flashlight_slot >= 0:
		has_flashlight = true
		consume(old_flashlight_slot)
	flashlight_charge = checkpoint["charge"]
	baba_roga_blinded = checkpoint["blinded"]
	baba_roga_defeated = checkpoint["defeated"]
	baba_roga_drop_position = checkpoint["drop_position"]
