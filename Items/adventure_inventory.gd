extends Node

signal scroll_completed
signal item_added(item_id: StringName)

const CheckpointStore := preload("res://Items/checkpoint_store.gd")
const SLOT_COUNT := CheckpointStore.SLOT_COUNT
const PROFILE_PATH := "user://profile.cfg"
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
	&"patient_list": "Find the four pieces of the hospital's patient list",
}
## The list is torn: its pieces share one slot, and only the last one completes the quest.
const PATIENT_LIST_PIECES := 4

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
## Persistent world state for level puzzles (e.g. the Drekavac palace ruins). Saved with checkpoints.
var world_flags: Dictionary = {}
var checkpoint: Dictionary
var _checkpoint_store := CheckpointStore.new()
var _checkpoint_chapter := ""
var _started_campaign := false
## Session-only. Checkpoint retries deliberately do not rewind captures.
var catch_count := 0
var _party_active := false
var _solo_catch_count := 0
var _campaign_id := ""
var _campaign_mode := ""


func _init() -> void:
	for index in SLOT_COUNT:
		slots.append({})


func _ready() -> void:
	get_tree().node_added.connect(_on_chapter_added)


func _on_chapter_added(node: Node) -> void:
	if node.get_parent() != get_tree().root or not CheckpointStore.CHAPTERS.has(node.scene_file_path):
		return
	_checkpoint_chapter = node.scene_file_path
	if _party_active or has_campaign():
		return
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


## Gear that is worn, and a further piece of the patient list, need no slot of their own.
func has_space_for(item_id: StringName) -> bool:
	return has_space() or item_id in [&"headlamp", &"flashlight"] or (item_id == &"patient_list" and find(item_id) >= 0)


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
	if item_id == &"patient_list" and find(item_id) >= 0:
		var sheet := slots[find(item_id)]
		sheet["count"] = mini(sheet["count"] + 1, PATIENT_LIST_PIECES)
		sheet["key"] = key
		if not key.is_empty():
			collected[key] = true
		if sheet["count"] == PATIENT_LIST_PIECES:
			complete_quest(item_id)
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
	if SCROLL_QUESTS.has(item_id):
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
	return completed_quests.has(quest) or (quest not in [PHOTO_QUEST, &"patient_list"] and find(quest) >= 0)


func patient_list_pieces() -> int:
	if completed_quests.has(&"patient_list"):
		return PATIENT_LIST_PIECES
	var index := find(&"patient_list")
	return slots[index]["count"] if index >= 0 else 0


func scroll_quest_count() -> int:
	var count := 0
	for quest: StringName in SCROLL_QUESTS:
		count += int(quest_complete(quest))
	return count


func all_scroll_quests_complete() -> bool:
	return scroll_quest_count() == SCROLL_QUESTS.size()


func consume(index: int) -> void:
	if item_at(index).is_empty():
		return
	var entry := slots[index]
	entry["count"] -= 1
	if entry["count"] > 0:
		return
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
	# A mid-chapter checkpoint also remembers how its chapter began, because co-op always starts there.
	var mid_chapter := _is_mid_chapter()
	var opening: Variant = checkpoint.get("chapter_start") if mid_chapter else null
	if not chapter.is_empty() and not mid_chapter:
		# A new chapter has begun: the last one's checkpoint notes are no longer needed.
		for flag: Variant in world_flags.keys():
			if str(flag).begins_with("checkpoint/"):
				world_flags.erase(flag)
	checkpoint = _snapshot()
	if opening is Dictionary:
		checkpoint["chapter_start"] = opening
	if chapter.is_empty() or chapter != _checkpoint_chapter:
		return
	var error := OK
	if has_campaign():
		error = write_campaign_checkpoint()
	elif not _party_active and not mid_chapter:
		error = _checkpoint_store.save_chapter(chapter, checkpoint)
	if error != OK:
		push_warning("Could not write checkpoint for %s (%s)." % [chapter, error_string(error)])


func _is_mid_chapter() -> bool:
	return not _checkpoint_chapter.is_empty() and world_flags.has("checkpoint/%s/anchor" % CheckpointStore.CHAPTERS.get(_checkpoint_chapter, ""))


## A checkpoint in the middle of a chapter. A campaign writes it to disk. A level opened on its own,
## such as from the editor, keeps it in memory so that the next launch still begins at the start.
func save_progress(minimum_charge: float) -> void:
	if _party_active:
		return
	var opening: Dictionary = checkpoint.get("chapter_start", {})
	if opening.is_empty() and not checkpoint.is_empty():
		opening = checkpoint.duplicate(true)
		for index in SLOT_COUNT:
			# Photos are only kept in the checkpoint itself.
			if opening["slots"][index].has("photo"):
				opening["slots"][index] = {}
				if opening["equipped"] == index:
					opening["equipped"] = -1
			elif not opening["slots"][index].is_empty():
				opening["slots"][index]["source"] = null
	checkpoint = _snapshot()
	checkpoint["charge"] = maxf(flashlight_charge, minimum_charge)
	if not opening.is_empty():
		checkpoint["chapter_start"] = opening
	if has_campaign():
		var error := write_campaign_checkpoint()
		if error != OK:
			push_warning("Could not write the mid-chapter checkpoint (%s)." % error_string(error))


## The state a chapter began with, for play that cannot continue from the middle of one.
func chapter_start(snapshot: Dictionary) -> Dictionary:
	return snapshot.get("chapter_start", snapshot)


func _snapshot() -> Dictionary:
	return {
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
		"world_flags": world_flags.duplicate(true),
	}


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
	# The task scroll was removed (objectives live on the phone); drop it from older saves.
	var old_scroll_slot := find(&"field_scroll")
	if old_scroll_slot >= 0:
		consume(old_scroll_slot)
	flashlight_charge = checkpoint["charge"]
	baba_roga_blinded = checkpoint["blinded"]
	baba_roga_defeated = checkpoint["defeated"]
	baba_roga_drop_position = checkpoint["drop_position"]
	world_flags = checkpoint.get("world_flags", {}).duplicate(true)


func is_party_item(item: StringName) -> bool:
	return item in [&"house_key", &"baba_roga_eye", &"family_pipe", &"red_scarf", &"wooden_horse", &"church_bell"] or SCROLL_QUESTS.has(item) or CITY_QUESTS.has(item)


func list_campaigns() -> Array[Dictionary]:
	return _checkpoint_store.list_campaigns()


func read_campaign(id: String) -> Dictionary:
	return _checkpoint_store.load_campaign(id)


func open_solo_campaign(id: String, first_chapter: String) -> Error:
	var save := read_campaign(id) if not id.is_empty() else {"chapter": first_chapter, "state": _empty_checkpoint()}
	if save.is_empty():
		return ERR_FILE_CORRUPT
	var new_id := id if save.get("mode") == "Solo" else _new_campaign_id()
	var chapter: String = save["chapter"]
	if new_id != id:
		var error := _checkpoint_store.save_campaign(new_id, "Solo", chapter, save["state"])
		if error != OK:
			return error
	var result := get_tree().change_scene_to_file(chapter)
	if result == OK:
		_campaign_id = new_id
		_campaign_mode = "Solo"
		checkpoint = save["state"]
		catch_count = 0
		_started_campaign = true
		restore_checkpoint()
	return result


func has_campaign() -> bool:
	return not _campaign_id.is_empty()


func write_campaign_checkpoint() -> Error:
	return _checkpoint_store.save_campaign(_campaign_id, _campaign_mode, _checkpoint_chapter, checkpoint)


## Records that the campaign's ending was reached: in this campaign's save and in the player profile.
func mark_campaign_finished() -> Error:
	var profile := ConfigFile.new()
	profile.load(PROFILE_PATH)
	profile.set_value("campaign", "finished", true)
	profile.set_value("campaign", "times_finished", int(profile.get_value("campaign", "times_finished", 0)) + 1)
	profile.set_value("campaign", "last_finished", int(Time.get_unix_time_from_system()))
	var result := profile.save(PROFILE_PATH)
	if has_campaign() and not checkpoint.is_empty():
		var saved := _checkpoint_store.save_campaign(_campaign_id, _campaign_mode, _checkpoint_chapter, checkpoint, true)
		if saved != OK:
			result = saved
	if result != OK:
		push_warning("Could not record the finished campaign (%s)." % error_string(result))
	return result


func campaign_finished() -> bool:
	var profile := ConfigFile.new()
	return profile.load(PROFILE_PATH) == OK and bool(profile.get_value("campaign", "finished", false))


func close_campaign() -> void:
	_campaign_id = ""
	_campaign_mode = ""


func begin_party(snapshot: Dictionary, leader: bool, campaign_id := "") -> void:
	_party_active = true
	_solo_catch_count = catch_count
	catch_count = 0
	close_campaign()
	if leader:
		_campaign_id = _new_campaign_id() if campaign_id.is_empty() else campaign_id
		_campaign_mode = "Co-op"
	checkpoint = snapshot.duplicate(true) if not snapshot.is_empty() else _empty_checkpoint()
	if not checkpoint["has_flashlight"]:
		checkpoint["has_flashlight"] = true
		checkpoint["charge"] = 100.0
	restore_checkpoint()


func shared_checkpoint(snapshot: Dictionary) -> Dictionary:
	if snapshot.is_empty():
		return {}
	var shared := _empty_checkpoint()
	for field in ["collected", "quests", "unlocked_doors", "blinded", "defeated", "drop_position"]:
		shared[field] = snapshot[field]
	shared["world_flags"] = snapshot.get("world_flags", {})
	for index in SLOT_COUNT:
		var entry: Dictionary = snapshot["slots"][index]
		var item: StringName = entry.get("id", &"")
		if is_party_item(item) and item != PHOTO_QUEST:
			shared["slots"][index] = {"id": item, "name": entry["name"], "key": entry["key"], "count": entry["count"]}
	return shared


func is_shared_checkpoint(snapshot: Dictionary) -> bool:
	return snapshot.is_empty() or _checkpoint_store._valid_state(snapshot)


func end_party(solo_checkpoint: Dictionary) -> void:
	_party_active = false
	close_campaign()
	catch_count = _solo_catch_count
	checkpoint = solo_checkpoint
	restore_checkpoint()


func _empty_checkpoint() -> Dictionary:
	var empty_slots: Array[Dictionary] = []
	for index in SLOT_COUNT:
		empty_slots.append({})
	return {
		"slots": empty_slots, "collected": {}, "quests": {}, "unlocked_doors": {}, "equipped": -1,
		"has_flashlight": false, "has_headlamp": false, "charge": 100.0, "blinded": false,
		"defeated": false, "drop_position": Vector3.ZERO, "world_flags": {},
	}


func _new_campaign_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()
