extends Control
## Keeps the chapter's current objective. It draws nothing: the flip phone shows it (held_phone.gd).

## The current objective, its progress or -1, its hint, and a checklist of lines, [s]struck[/s] when done.
signal changed(text: String, progress: float, hint: String, checklist: String)
signal finished(text: String)

var text := ""
var progress := -1.0
var hint := ""
var checklist := ""
var _finished: Dictionary = {}


func _ready() -> void:
	AdventureInventory.item_added.connect(_on_item_added)
	for quest: StringName in _chapter_quests():
		if AdventureInventory.quest_complete(quest):
			mark_finished.call_deferred(_chapter_quests()[quest])


func present_checklist(bbcode: String) -> void:
	present("", -1.0, "", bbcode)


func present(next_text: String, next_progress: float = -1.0, next_hint: String = "", next_checklist: String = "") -> void:
	if next_text == text and next_hint == hint and next_checklist == checklist and is_equal_approx(next_progress, progress):
		return
	# "Offerings found: 1/4" and "Offerings found: 2/4" are one task.
	var before := text.get_slice(":", 0)
	if not before.is_empty() and before != next_text.get_slice(":", 0) and not (next_text.is_empty() and next_checklist.is_empty()):
		mark_finished(before)
	for line in next_checklist.split("\n", false):
		if line.begins_with("[s]"):
			mark_finished(line.replace("[s]", "").replace("[/s]", ""))
	text = next_text
	progress = next_progress
	hint = next_hint
	checklist = next_checklist
	changed.emit(text, progress, hint, checklist)


## Leaves the current objective without finishing it, for when another quest takes over.
func set_aside() -> void:
	text = ""
	checklist = ""


func mark_finished(task: String) -> void:
	if task.is_empty() or _finished.has(task):
		return
	_finished[task] = true
	finished.emit(task)


func _chapter_quests() -> Dictionary:
	var level := owner.get_parent() if owner else null
	if level == null:
		return {}
	if level.is_in_group(&"city_level"):
		return AdventureInventory.CITY_QUESTS
	return AdventureInventory.SCROLL_QUESTS if level.scene_file_path == "res://baba_roga.tscn" else {}


func _on_item_added(item: StringName) -> void:
	if AdventureInventory.quest_complete(item):
		mark_finished(_chapter_quests().get(item, ""))
