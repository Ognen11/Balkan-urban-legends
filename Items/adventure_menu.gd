extends Control

const ICONS := {
	&"cigarette_box": preload("res://Items/Icons/cigarette_box.png"),
	&"sledgehammer": preload("res://Items/Icons/sledgehammer.png"),
	&"flashlight": preload("res://Items/Icons/flashlight.png"),
	&"battery": preload("res://Items/Icons/battery.png"),
	&"blinding_despair": preload("res://Items/Icons/blinding_despair.png"),
	&"drekavac_world_map": preload("res://Items/Icons/drekavac_world_map.png"),
	&"drekavac_cross": preload("res://Items/Icons/drekavac_cross.png"),
	&"baba_roga_eye": preload("res://Items/Icons/baba_roga_eye.png"),
	&"house_key": preload("res://Items/Icons/house_key.png"),
	&"salt_jar": preload("res://Items/Icons/salt_jar.png"),
	&"lighter": preload("res://Items/Icons/lighter.png"),
	&"cake_note": preload("res://Items/Icons/cake_note.png"),
	&"patient_list": preload("res://Items/Icons/patient_list.png"),
	&"rakija": preload("res://Items/Icons/rakija.png"),
	&"family_pipe": preload("res://Items/Icons/family_pipe.png"),
	&"red_scarf": preload("res://Items/Icons/red_scarf.png"),
	&"wooden_horse": preload("res://Items/Icons/wooden_horse.png"),
	&"church_bell": preload("res://Items/Icons/church_bell.png"),
	&"drekavac_blood": preload("res://Items/Icons/drekavac_blood.png"),
}
const HeldItems := preload("res://Models/Player/held_items.gd")
const PARCHMENT := preload("res://Items/parchment.gdshader")
const GOTHIC := preload("res://UI/Fonts/UnifrakturMaguntia-Book.ttf")
const NEWSREADER := preload("res://UI/Fonts/Newsreader.ttf")
const NOSIFER := preload("res://UI/Fonts/Nosifer-Regular.ttf")
const DrekavacMap := preload("res://Items/drekavac_world_map.gd")
const INK := Color("#3a2316")
const RED_INK := Color("#941d27")
const CAKE_NOTE_TEXT := "Happy birthday Lilith!"
const BAG := preload("res://UI/Bag/bag.jpg")
const BAG_INK := Color("#e6dcc6")
const BAG_MUTED := Color("#cfc3aa")
const AMBER := Color("#f0c987")
## Where the picture of the bag has its pockets, on a 1920 x 1080 page. See tools/inventory_art/bag.py.
const PAGE := Vector2(1920, 1080)
const POCKET := 161.5
const FIRST_POCKET := Vector2(213.3, 171.2)
const STRAP_Y := 913.3
const DESCRIPTIONS := {
	&"cigarette_box": "Each one smoked steadies your mind a little.",
	&"sledgehammer": "Heavy enough to break a gramophone.",
	&"battery": "Fresh power for the flashlight.",
	&"drekavac_world_map": "The forest, and where you are in it.",
	&"drekavac_cross": "Old and weathered. Hold it up and he keeps back. The strange symbols carved into its back are unusually clear.",
	&"drekavac_blood": "Still fresh. The old alchemist believed it holds the creature's final cry, something another Drekavac could still hear.",
	&"salt_jar": "Coarse salt, from the house.",
	&"lighter": "It still catches.",
	&"cake_note": "A card from a birthday cake.",
	&"baba_roga_photo": "Baba Roga, stirring her pot.",
}

class BatteryBars extends Control:
	const BAR_SIZE := Vector2(6, 8)
	const BAR_STEP := 9.0
	const WIDTH := 33.0
	var filled := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(WIDTH, BAR_SIZE.y)

	func refresh() -> void:
		var charge := AdventureInventory.flashlight_bars()
		if filled != charge:
			filled = charge
			queue_redraw()

	func _draw() -> void:
		for index in AdventureInventory.FLASHLIGHT_BAR_COUNT:
			var bar := Rect2(Vector2(index * BAR_STEP, 0), BAR_SIZE)
			draw_rect(bar, Color("#eeeeee") if index < filled else Color("#242424"))
			draw_rect(bar, Color("#626262"), false, 1.0)

var veil: ColorRect
var inventory_panel: Control
var world_map_panel: Control
var world_map_hint: Label
var world_map: DrekavacMap
var cake_note_panel: Control
var note_panel: Control
var note_title: Label
var note_body: Label
var photo_panel: PanelContainer
var photo_print: TextureRect
var slots: Array[Button] = []
var slot_counts: Array[Label] = []
var slot_equipped_labels: Array[Label] = []
var slot_shadows: Array[TextureRect] = []
var slot_hover: StyleBoxFlat
var slot_selected: StyleBoxFlat
var hotbar_normal: StyleBoxFlat
var hotbar_equipped: StyleBoxFlat
var preview: TextureRect
var preview_shadow: TextureRect
var name_label: Label
var detail_label: Label
var actions_row: HBoxContainer
var use_key: Label
var move_key: Label
var close_key: Label
var move_button: Button
var city_quest_label: Label
var status_label: Label
var use_button: Button
var selected := -1
var previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var status_fade: Tween
var flashlight_row: HBoxContainer
var flashlight_key: Label
var flashlight_battery: BatteryBars
var control_hints: Label
var close_button: Button
## Slot picked up with R or the controller's Y button, waiting for a slot to move to. -1 when none.
var pad_moving_slot := -1


func _ready() -> void:
	veil = ColorRect.new()
	veil.color = Color(0.02, 0.02, 0.02, 0.84)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var center := CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_inventory(center)
	_build_quick_controls(owner.get_node("HealthHUD/QuickControls"))
	_build_cake_note(center)
	_build_note(center)
	_build_photo(center)
	_build_world_map(center)
	veil.hide()

	status_label = _label("", 21, Color("#e7d5b8"))
	status_label.add_theme_color_override("font_outline_color", Color("#231713"))
	status_label.add_theme_constant_override("outline_size", 6)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(status_label)
	status_label.anchor_left = 0.10
	status_label.anchor_right = 0.90
	status_label.anchor_top = 1.0
	status_label.anchor_bottom = 1.0
	status_label.offset_top = -192.0
	status_label.offset_bottom = -160.0
	status_label.hide()


func _build_quick_controls(controls: VBoxContainer) -> void:
	controls.modulate.a = 0.8
	controls.add_theme_constant_override("separation", 6)
	flashlight_row = HBoxContainer.new()
	flashlight_row.alignment = BoxContainer.ALIGNMENT_END
	flashlight_row.add_theme_constant_override("separation", 8)
	flashlight_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(flashlight_row)

	flashlight_battery = BatteryBars.new()
	flashlight_battery.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flashlight_row.add_child(flashlight_battery)
	if owner.unlimited_flashlight:
		flashlight_battery.hide()
		var unlimited := _label("∞", 19, Color.WHITE)
		unlimited.mouse_filter = Control.MOUSE_FILTER_IGNORE
		unlimited.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		unlimited.add_theme_color_override("font_outline_color", Color.BLACK)
		unlimited.add_theme_constant_override("outline_size", 4)
		flashlight_row.add_child(unlimited)

	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(59, 58)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_theme_stylebox_override("panel", hotbar_style(false))
	flashlight_row.add_child(slot)

	var icon := TextureRect.new()
	icon.texture = icon_for(&"flashlight")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 6.0
	icon.offset_top = 5.0
	icon.offset_right = -6.0
	icon.offset_bottom = -6.0

	flashlight_key = _label("", 13, Color.WHITE)
	flashlight_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	flashlight_key.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	flashlight_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flashlight_key.add_theme_color_override("font_outline_color", Color.BLACK)
	flashlight_key.add_theme_constant_override("outline_size", 4)
	slot.add_child(flashlight_key)
	flashlight_key.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flashlight_key.offset_right = -6.0
	flashlight_key.offset_bottom = -3.0

	control_hints = _label("", 14, Color.WHITE)
	control_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	control_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control_hints.add_theme_color_override("font_outline_color", Color.BLACK)
	control_hints.add_theme_constant_override("outline_size", 4)
	controls.add_child(control_hints)
	refresh_control_hints()


func refresh_control_hints() -> void:
	if world_map_hint:
		world_map_hint.text = "Red arrow · You     |     %s or Esc · Close" % owner.control_key_label(&"world_map", "M")
	flashlight_key.text = owner.control_key_label(&"flashlight_toggle", "F")
	var move_keys := PackedStringArray([
		owner.control_key_label(&"move_forward", "W"),
		owner.control_key_label(&"move_left", "A"),
		owner.control_key_label(&"move_back", "S"),
		owner.control_key_label(&"move_right", "D"),
	])
	var move := "WASD" if "".join(move_keys) == "WASD" else " / ".join(move_keys)
	if Controller.using_gamepad:
		move = "Left stick"
	control_hints.text = "%s - Use/Hide\n%s - Move\n%s - Jump\n%s - Crouch" % [
		owner.control_key_label(&"interact", "E"), move, owner.control_key_label(&"jump", "Space"),
		owner.control_key_label(&"crouch", "Ctrl"),
	]
	control_hints.text += "\n%s - Phone" % ("Tap " + Controller.binding_label(&"push_to_talk", "D-pad ↑") if Controller.using_gamepad else owner.control_key_label(&"phone", "T"))
	if Controller.using_gamepad:
		control_hints.text += "\nD-pad ← → - Hotbar\n%s - Use item\nView - Inventory" % owner.control_key_label(&"use_item", "RB")


func _build_inventory(center: CenterContainer) -> void:
	slot_hover = _style(Color(1.0, 0.92, 0.75, 0.10), Color(0.94, 0.79, 0.53, 0.45), 2, 0)
	slot_selected = _style(Color(0.95, 0.65, 0.25, 0.12), AMBER, 3, 0)
	slot_selected.shadow_color = Color(0.91, 0.60, 0.24, 0.30)
	slot_selected.shadow_size = 18
	hotbar_normal = _quick_style(Color(0.0, 0.0, 0.0, 0.5), Color(0.545, 0.506, 0.424, 0.45), 2)
	hotbar_equipped = _quick_style(Color(0.19, 0.15, 0.09, 0.62), AMBER, 3)
	inventory_panel = Control.new()
	inventory_panel.custom_minimum_size = PAGE
	inventory_panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	center.add_child(inventory_panel)
	# The picture is larger than the page, so that the table also fills screens of other shapes.
	var bag := TextureRect.new()
	bag.texture = BAG
	bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inventory_panel.add_child(bag)
	bag.position = (PAGE - BAG.get_size()) * 0.5

	for index in AdventureInventory.SLOT_COUNT:
		_add_slot(index)

	preview_shadow = _picture(Vector2(1215, 145), 500.0)
	preview_shadow.position += Vector2(26, 30)
	preview_shadow.modulate = Color(0, 0, 0, 0.42)
	preview = _picture(Vector2(1215, 145), 500.0)

	name_label = _bag_label("", 60, BAG_INK)
	name_label.position = Vector2(1130, 660)
	inventory_panel.add_child(name_label)
	detail_label = _bag_label("", 28, BAG_MUTED)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_label.position = Vector2(1130, 744)
	detail_label.size = Vector2(700, 84)
	inventory_panel.add_child(detail_label)
	actions_row = HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 12)
	actions_row.position = Vector2(1130, 862)
	inventory_panel.add_child(actions_row)
	use_key = _key_chip()
	use_button = _bag_button(_use)
	move_key = _key_chip()
	move_button = _bag_button(_pad_move)
	close_key = _key_chip()
	close_button = _bag_button(toggle)
	if owner.get_parent().is_in_group("city_level"):
		city_quest_label = _bag_label("", 22, BAG_MUTED)
		city_quest_label.position = Vector2(1130, 950)
		inventory_panel.add_child(city_quest_label)


## The first five slots are the loops of the strap, the rest are the pockets above it.
func _add_slot(index: int) -> void:
	var is_hotbar := index < AdventureInventory.HOTBAR_COUNT
	var cell := index if is_hotbar else index - AdventureInventory.HOTBAR_COUNT
	var row := floori(float(cell) / AdventureInventory.HOTBAR_COUNT)
	var middle := Vector2(FIRST_POCKET.x + cell % AdventureInventory.HOTBAR_COUNT * POCKET,
		STRAP_Y if is_hotbar else FIRST_POCKET.y + row * POCKET)
	var slot := Button.new()
	slot.size = Vector2.ONE * (POCKET - 12.0)
	slot.position = middle - slot.size * 0.5
	slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.expand_icon = true
	slot.clip_text = true
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.add_theme_font_override("font", NEWSREADER)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		slot.add_theme_color_override(state, Color.WHITE)
	slot.add_theme_stylebox_override("pressed", slot_selected)
	slot.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	slot.pressed.connect(_press.bind(index))
	slot.focus_entered.connect(_select.bind(index))
	slot.set_drag_forwarding(_start_drag.bind(index), _can_drop_item.bind(index), _drop_item.bind(index))
	inventory_panel.add_child(slot)
	slots.append(slot)
	var shadow := TextureRect.new()
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.show_behind_parent = true
	shadow.modulate = Color(0, 0, 0, 0.45)
	slot.add_child(shadow)
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shadow.position += Vector2(8, 9)
	slot_shadows.append(shadow)
	if is_hotbar:
		var key := _bag_label(str(index + 1), 25, Color("#f0dfbb"))
		slot.add_child(key)
		key.position = Vector2(12, 4)
	var quantity := _bag_label("", 25, Color("#f0dfbb"))
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	slot.add_child(quantity)
	quantity.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quantity.offset_right = -10
	quantity.offset_bottom = -4
	slot_counts.append(quantity)
	var equipped := _bag_label("In hand", 17, AMBER)
	equipped.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.add_child(equipped)
	equipped.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	equipped.offset_top = 6
	equipped.offset_right = -10
	slot_equipped_labels.append(equipped)


func _picture(at: Vector2, side: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inventory_panel.add_child(picture)
	picture.position = at
	picture.size = Vector2(side, side)
	return picture


func _bag_label(value: String, size: int, tint: Color) -> Label:
	var label := _label(value, size, tint)
	label.add_theme_font_override("font", NEWSREADER)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _key_chip() -> Label:
	var chip := _label("", 19, BAG_INK)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.custom_minimum_size.x = 34
	var frame := _style(Color(0, 0, 0, 0.25), Color("#b9ad95"), 1, 9)
	frame.content_margin_top = 3
	frame.content_margin_bottom = 3
	chip.add_theme_stylebox_override("normal", frame)
	actions_row.add_child(chip)
	return chip


func _bag_button(pressed: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", NEWSREADER)
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", BAG_INK)
	button.add_theme_color_override("font_hover_color", AMBER)
	button.add_theme_color_override("font_pressed_color", AMBER)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_right = 26
		button.add_theme_stylebox_override(state, empty)
	button.pressed.connect(pressed)
	actions_row.add_child(button)
	return button


func _quick_style(fill: Color, line: Color, thickness: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = line
	style.border_width_bottom = thickness
	style.set_content_margin_all(4)
	return style


func _build_cake_note(center: CenterContainer) -> void:
	cake_note_panel = _parchment_panel(center, Vector2(590, 277))
	var content := _parchment_content(cake_note_panel)
	content.add_child(_scroll_label(CAKE_NOTE_TEXT, 52, INK, GOTHIC))
	_add_parchment_button(_document_actions(content), "Back to inventory", _show_inventory)


func _build_note(center: CenterContainer) -> void:
	note_panel = _parchment_panel(center, Vector2(760, 560))
	var content := _parchment_content(note_panel, 34)
	note_title = _scroll_label("", 34, INK, NEWSREADER)
	content.add_child(note_title)
	note_body = _scroll_label("", 22, INK, NEWSREADER)
	note_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_body.custom_minimum_size.x = 640
	content.add_child(note_body)
	var actions := _document_actions(content)
	_add_parchment_button(actions, "Close", close)


## Shows a handwritten document (journal pages, research notes) on the parchment panel.
func open_note(title: String, body: String) -> void:
	note_title.text = title
	note_body.text = body
	_show_document(note_panel)


func _build_world_map(center: CenterContainer) -> void:
	world_map_panel = _parchment_panel(center, Vector2(850, 914))
	var content := _parchment_content(world_map_panel, 18)
	content.add_child(_scroll_label("Drekavac Forest", 42, INK, NEWSREADER))
	world_map = DrekavacMap.new()
	world_map.custom_minimum_size = Vector2(715, 715)
	world_map.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	world_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(world_map)
	world_map_hint = _scroll_label("Red arrow · You     |     M or Esc · Close", 19, INK, NEWSREADER)
	content.add_child(world_map_hint)
	_add_parchment_button(_document_actions(content), "Back to inventory", _show_inventory)


func _build_photo(center: CenterContainer) -> void:
	photo_panel = PanelContainer.new()
	photo_panel.add_theme_stylebox_override("panel", _style(Color("#1c1c1c"), Color("#626262"), 1, 18))
	center.add_child(photo_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	photo_panel.add_child(content)
	photo_print = TextureRect.new()
	photo_print.custom_minimum_size = Vector2(680, 400)
	photo_print.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo_print.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	content.add_child(photo_print)
	var back := _button("Back to inventory")
	back.pressed.connect(_show_inventory)
	content.add_child(back)
	photo_panel.hide()


func _parchment_panel(center: CenterContainer, minimum: Vector2) -> Control:
	var panel := Control.new()
	panel.custom_minimum_size = minimum
	center.add_child(panel)
	var paper := ColorRect.new()
	paper.material = _paper_material(false)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.hide()
	return panel


func _parchment_content(panel: Control, vertical_padding := 25) -> VBoxContainer:
	var margin := MarginContainer.new()
	panel.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 46 if side in ["left", "right"] else vertical_padding)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 13)
	margin.add_child(content)
	return content


func _document_actions(content: VBoxContainer) -> HBoxContainer:
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)
	return actions


func _add_parchment_button(actions: HBoxContainer, title: String, pressed: Callable) -> Button:
	var button := _button(title, true)
	button.add_theme_font_override("font", NEWSREADER)
	button.add_theme_font_size_override("font_size", 23)
	button.pressed.connect(pressed)
	actions.add_child(button)
	return button


func icon_for(item_id: StringName) -> Texture2D:
	if item_id == AdventureInventory.PHOTO_QUEST:
		return AdventureInventory.photo_texture()
	if not ICONS.has(item_id):
		return null
	return ICONS[item_id]


func hotbar_style(equipped: bool) -> StyleBoxFlat:
	return hotbar_equipped if equipped else hotbar_normal


func update_slot_count(label: Label, entry: Dictionary) -> void:
	label.text = str(entry["count"]) if entry.get("count", 1) > 1 else ""


func refresh() -> void:
	if slots.is_empty():
		return
	flashlight_row.visible = owner.has_inventory_item(&"flashlight")
	flashlight_battery.refresh()
	if city_quest_label:
		var objectives := PackedStringArray()
		for item_id: StringName in AdventureInventory.CITY_QUESTS:
			var mark := "✓" if AdventureInventory.quest_complete(item_id) else "□"
			objectives.append("%s  %s" % [mark, AdventureInventory.CITY_QUESTS[item_id]])
		city_quest_label.text = "\n".join(objectives)
	for index in AdventureInventory.SLOT_COUNT:
		var entry: Dictionary = AdventureInventory.slots[index]
		var slot := slots[index]
		slot.icon = icon_for(AdventureInventory.item_at(index))
		slot.text = entry.get("name", "") if slot.icon == null else ""
		slot.tooltip_text = entry.get("name", "")
		slot.self_modulate.a = 0.45 if index == pad_moving_slot else 1.0
		slot_shadows[index].texture = slot.icon
		if index == selected:
			slot.add_theme_stylebox_override("normal", slot_selected)
		else:
			slot.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		slot.add_theme_stylebox_override("hover", slot_selected if index == selected else slot_hover)
		update_slot_count(slot_counts[index], entry)
		slot_equipped_labels[index].visible = index == AdventureInventory.equipped_slot
	var item := AdventureInventory.item_at(selected)
	use_button.disabled = item == &""
	match item:
		&"blinding_despair", &"sledgehammer", &"drekavac_cross":
			use_button.text = "Put away" if selected == AdventureInventory.equipped_slot else "Take in hand"
		&"cake_note":
			use_button.text = "Read"
		&"drekavac_world_map":
			use_button.text = "Open map"
			use_button.disabled = not can_open_world_map()
		AdventureInventory.PHOTO_QUEST:
			use_button.text = "Inspect"
		_:
			use_button.text = "Use"
			if HeldItems.can_hold(item):
				use_button.text = "Put away" if selected == AdventureInventory.equipped_slot else "Take in hand"
	for control: Control in [use_key, use_button, move_key, move_button]:
		control.visible = item != &""
	preview.texture = icon_for(item)
	preview_shadow.texture = preview.texture
	use_key.text = Controller.pick(owner.control_key_label(&"interact", "E"), "X")
	move_key.text = Controller.pick("R", "Y")
	close_key.text = Controller.pick("Tab", "B")
	move_button.text = "Move"
	close_button.text = "Close"
	name_label.text = "" if item == &"" else AdventureInventory.slots[selected]["name"]
	if pad_moving_slot >= 0:
		name_label.text = "Moving %s" % AdventureInventory.slots[pad_moving_slot].get("name", "item")
		detail_label.text = "Pick a pocket and put it there."
		use_key.hide()
		use_button.hide()
		move_button.text = "Put here"
		move_key.show()
		move_button.show()
	else:
		detail_label.text = _describe(item)


func _describe(item: StringName) -> String:
	match item:
		&"":
			return ""
		&"blinding_despair":
			return "Take it in your hand, then %s to throw it." % Controller.pick("left-click", "RT")
		&"rakija":
			return "Plum brandy. It mends you completely and steadies your mind. In your hand, %s to drink." % Controller.pick("left-click", "RT")
		&"patient_list":
			return "%d of %d pieces." % [AdventureInventory.patient_list_pieces(), AdventureInventory.PATIENT_LIST_PIECES]
	return DESCRIPTIONS.get(item, owner.HELD_ITEM_HINTS.get(item, ""))


func is_open() -> bool:
	return veil != null and veil.visible


func toggle() -> void:
	if is_open():
		close()
	else:
		_show_inventory()
	owner._update_equipped_model()


func close() -> void:
	if not is_open():
		return
	pad_moving_slot = -1
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	veil.hide()
	Input.mouse_mode = previous_mouse_mode


func open_cake_note() -> void:
	_show_document(cake_note_panel)


func can_open_world_map() -> bool:
	var level := get_tree().current_scene
	return level != null and level.scene_file_path == "res://Drekavac.tscn" and AdventureInventory.find(&"drekavac_world_map") >= 0


func open_world_map() -> void:
	if can_open_world_map():
		world_map.refresh(get_tree().current_scene, owner as Node3D)
		_show_document(world_map_panel)


func open_photo() -> void:
	photo_print.texture = AdventureInventory.photo_texture()
	if photo_print.texture:
		_show_document(photo_panel)


func _show_document(panel: Control) -> void:
	_open_veil()
	inventory_panel.hide()
	cake_note_panel.visible = panel == cake_note_panel
	note_panel.visible = panel == note_panel
	photo_panel.visible = panel == photo_panel
	world_map_panel.visible = panel == world_map_panel
	var buttons := panel.find_children("*", "Button", true, false)
	if not buttons.is_empty():
		(buttons[0] as Button).grab_focus()


func _open_veil() -> void:
	if not is_open():
		previous_mouse_mode = Input.mouse_mode
	veil.show()
	status_label.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_inventory() -> void:
	_open_veil()
	cake_note_panel.hide()
	note_panel.hide()
	photo_panel.hide()
	world_map_panel.hide()
	inventory_panel.show()
	refresh()
	slots[maxi(selected, 0)].grab_focus()


func _input(event: InputEvent) -> void:
	if not is_open() or not inventory_panel.visible or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		if event.is_action(&"interact"):
			if not use_button.disabled:
				_use()
		elif event.physical_keycode == KEY_R:
			_pad_move()
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventJoypadButton:
		return
	match event.button_index:
		JOY_BUTTON_X:
			if not use_button.disabled:
				_use()
		JOY_BUTTON_Y:
			_pad_move()
		JOY_BUTTON_B:
			if pad_moving_slot < 0:
				return
			pad_moving_slot = -1
			refresh()
		_:
			return
	get_viewport().set_input_as_handled()


## Drag and drop without the mouse: R or Y picks the selected item up, and again on another slot puts it there.
func _pad_move() -> void:
	if selected < 0:
		return
	if pad_moving_slot < 0:
		if AdventureInventory.item_at(selected) != &"":
			pad_moving_slot = selected
		refresh()
		return
	if pad_moving_slot != selected:
		AdventureInventory.swap(pad_moving_slot, selected)
	pad_moving_slot = -1
	owner._refresh_inventory()


func _press(index: int) -> void:
	_select(index)
	if pad_moving_slot >= 0 and pad_moving_slot != index:
		_pad_move()


func _select(index: int) -> void:
	selected = index
	refresh()


func _start_drag(_position: Vector2, index: int) -> Variant:
	if AdventureInventory.item_at(index) == &"":
		return null
	var source := slots[index]
	var held := TextureRect.new()
	held.texture = source.icon
	held.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	held.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	held.size = Vector2(120, 120)
	held.position = -held.size * 0.5
	var holder := Control.new()
	holder.add_child(held)
	source.set_drag_preview(holder)
	return source


func _can_drop_item(_position: Vector2, data: Variant, index: int) -> bool:
	if not data is Button or data == slots[index]:
		return false
	var source_index := slots.find(data)
	return source_index >= 0 and AdventureInventory.item_at(source_index) != &""


func _drop_item(_position: Vector2, data: Variant, index: int) -> void:
	AdventureInventory.swap(slots.find(data), index)
	selected = index
	owner._refresh_inventory()


func _use() -> void:
	if AdventureInventory.item_at(selected) == &"cigarette_box":
		# Close the overlay so the existing first-person smoking animation is visible.
		close()
		owner.get_node("Head/Camera3D/Emotes").smoke_from_slot(selected)
	elif HeldItems.can_read(AdventureInventory.item_at(selected)):
		owner.read_document(AdventureInventory.item_at(selected))
	else:
		owner.use_inventory_slot(selected)
		var item := AdventureInventory.item_at(selected)
		if item in [&"blinding_despair", &"sledgehammer", &"drekavac_cross"] or HeldItems.can_hold(item):
			close()
	owner._refresh_inventory()


func show_status(message: String) -> void:
	if status_fade and status_fade.is_valid():
		status_fade.kill()
	status_label.text = message
	status_label.modulate.a = 1.0
	status_label.show()
	status_fade = create_tween()
	status_fade.tween_interval(2.6)
	status_fade.tween_property(status_label, "modulate:a", 0.0, 0.35)
	status_fade.tween_callback(status_label.hide)


func _label(value: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	return label


func _scroll_label(value: String, size: int, tint := INK, font: Font = NEWSREADER) -> Label:
	var label := _label(value, size, tint)
	label.add_theme_font_override("font", font)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _style(fill: Color, border: Color, thickness: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(thickness)
	style.set_corner_radius_all(5)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


func _button(value: String, parchment := false) -> Button:
	var button := Button.new()
	button.text = value
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", _style(Color("#49392d") if parchment else Color("#252525"), Color("#8b6d4e") if parchment else Color("#727272"), 1, 9))
	button.add_theme_stylebox_override("hover", _style(Color("#69503b") if parchment else Color("#404040"), Color("#d3a876") if parchment else Color.WHITE, 1, 9))
	button.add_theme_stylebox_override("pressed", _style(Color("#333333"), Color.WHITE, 1, 9))
	button.add_theme_stylebox_override("disabled", _style(Color("#161616"), Color("#343434"), 1, 9))
	return button


func _paper_material(ink_portrait: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PARCHMENT
	material.set_shader_parameter("ink_portrait", ink_portrait)
	return material
