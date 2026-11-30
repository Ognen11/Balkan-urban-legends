extends Node

signal scroll_completed

const SLOT_COUNT := 15
const HOTBAR_COUNT := 5
const PHOTO_QUEST := &"baba_roga_photo"
const SCROLL_QUESTS := {
	&"salt_jar": "Salt",
	&"lighter": "Fire",
	&"cake_note": "Her real name",
	PHOTO_QUEST: "Photograph Baba Roga",
}

var slots: Array[Dictionary] = []
var collected: Dictionary = {}
var completed_quests: Dictionary = {}
var unlocked_doors: Dictionary = {}
var equipped_slot := -1
var flashlight_charge := 100.0
var baba_roga_blinded := false
var baba_roga_defeated := false
var baba_roga_drop_position := Vector3.ZERO
var checkpoint: Dictionary
## Session-only. Checkpoint retries deliberately do not rewind captures.
var catch_count := 0


func _ready() -> void:
	for index in SLOT_COUNT:
		slots.append({})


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


func take(item_id: StringName, display_name: String, key: String = "", source: Node = null) -> bool:
	var index := find(&"")
	if index < 0 or (not key.is_empty() and collected.has(key)):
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
	if SCROLL_QUESTS.has(item_id) and item_id != PHOTO_QUEST:
		complete_quest(item_id)
	return true


func complete_quest(quest: StringName) -> bool:
	if not SCROLL_QUESTS.has(quest) or completed_quests.has(quest):
		return false
	completed_quests[quest] = true
	if all_scroll_quests_complete():
		scroll_completed.emit()
	return true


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
	var entry := slots[index]
	entry["count"] -= 1
	if entry["count"] > 0:
		return
	if respawn_source:
		collected.erase(entry["key"])
		var source: Node = entry["source"].get_ref() if entry["source"] else null
		if is_instance_valid(source):
			source.respawn()
	slots[index] = {}
	if equipped_slot == index:
		equipped_slot = -1


func swap(from_slot: int, to_slot: int) -> void:
	var item := slots[from_slot]
	slots[from_slot] = slots[to_slot]
	slots[to_slot] = item
	if equipped_slot == from_slot:
		equipped_slot = to_slot
	elif equipped_slot == to_slot:
		equipped_slot = from_slot


func source_key(node: Node) -> String:
	var scene := node
	while scene.get_parent() != get_tree().root:
		scene = scene.get_parent()
	return "%s:%s" % [scene.scene_file_path, scene.get_path_to(node)]


func save_checkpoint() -> void:
	checkpoint = {
		"slots": slots.duplicate(true),
		"collected": collected.duplicate(),
		"quests": completed_quests.duplicate(),
		"unlocked_doors": unlocked_doors.duplicate(),
		"equipped": equipped_slot,
		"charge": flashlight_charge,
		"blinded": baba_roga_blinded,
		"defeated": baba_roga_defeated,
		"drop_position": baba_roga_drop_position,
	}


func restore_checkpoint() -> void:
	slots = checkpoint["slots"].duplicate(true)
	collected = checkpoint["collected"].duplicate()
	completed_quests = checkpoint.get("quests", checkpoint.get("weaknesses", {})).duplicate()
	unlocked_doors = checkpoint.get("unlocked_doors", {}).duplicate()
	equipped_slot = checkpoint["equipped"]
	flashlight_charge = checkpoint["charge"]
	baba_roga_blinded = checkpoint["blinded"]
	baba_roga_defeated = checkpoint["defeated"]
	baba_roga_drop_position = checkpoint["drop_position"]
