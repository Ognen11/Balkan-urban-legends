extends Control

const ICONS := {
	&"cigarette_box": preload("res://Items/cigarette_box_icon.png"),
	&"sledgehammer": preload("res://CityAssets/Props/sledgehammer_icon.svg"),
	&"flashlight": preload("res://Items/flashlight_icon.png"),
	&"battery": preload("res://Items/battery_icon.png"),
	&"blinding_despair": preload("res://Items/blinding_despair_icon.png"),
	&"field_scroll": preload("res://Items/field_scroll_icon.png"),
	&"drekavac_world_map": preload("res://Items/field_scroll_icon.png"),
	&"drekavac_cross": preload("res://Items/metal_cross_icon.svg"),
	&"baba_roga_eye": preload("res://Items/baba_roga_eye_icon.png"),
	&"house_key": preload("res://Items/house_key_icon.svg"),
	&"salt_jar": preload("res://Items/salt_jar_icon.svg"),
	&"lighter": preload("res://Items/lighter_icon.svg"),
	&"cake_note": preload("res://Items/cake_note_icon.svg"),
	&"drekavac_blood": preload("res://Models/DrekavacCamp/drekavacoldbigruin/quest_items/drekavac_blood_icon.png"),
}
const PARCHMENT := preload("res://Items/parchment.gdshader")
const GOTHIC := preload("res://UI/Fonts/UnifrakturMaguntia-Book.ttf")
const NEWSREADER := preload("res://UI/Fonts/Newsreader.ttf")
const NOSIFER := preload("res://UI/Fonts/Nosifer-Regular.ttf")
const TerrainMap := preload("res://Items/scroll_terrain_map.gd")
const DrekavacMap := preload("res://Items/drekavac_world_map.gd")
const INK := Color("#3a2316")
const RED_INK := Color("#941d27")
const CAKE_NOTE_TEXT := "Happy birthday Lilith!"

class BatteryBars extends Control:
	const BAR_SIZE := Vector2(8, 10)
	const BAR_STEP := 11.0
	const WIDTH := 41.0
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

@export var baba_roga_portrait_texture: Texture2D = preload("res://Items/baba_roga_portrait_placeholder.svg")

var veil: ColorRect
var inventory_panel: PanelContainer
var scroll_panel: Control
var map_panel: Control
var world_map_panel: Control
var world_map_hint: Label
var world_map: DrekavacMap
var cake_note_panel: Control
var note_panel: Control
var note_title: Label
var note_body: Label
var photo_panel: PanelContainer
var photo_print: TextureRect
var terrain_map: TerrainMap
var held_map_ready := false
var scroll_checkmarks: Dictionary = {}
var scroll_strikes: Dictionary = {}
var quest_notice: PanelContainer
var slots: Array[Button] = []
var slot_counts: Array[Label] = []
var slot_equipped_labels: Array[Label] = []
var monochrome_icons: Dictionary = {}
var slot_normal: StyleBoxFlat
var slot_hover: StyleBoxFlat
var slot_selected: StyleBoxFlat
var hotbar_normal: StyleBoxFlat
var hotbar_equipped: StyleBoxFlat
var count_label: Label
var detail_label: Label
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
## Slot picked up with the controller's Y button, waiting for a slot to move to. -1 when none.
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
	var scroll_center := CenterContainer.new()
	owner.get_node("Head/Camera3D/HeldFieldScroll/Page").add_child(scroll_center)
	scroll_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_scroll(scroll_center)
	_build_map(scroll_center)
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
	_build_quest_notice()
	AdventureInventory.scroll_completed.connect(_show_quest_notice)


func _build_quick_controls(controls: VBoxContainer) -> void:
	flashlight_row = HBoxContainer.new()
	flashlight_row.alignment = BoxContainer.ALIGNMENT_END
	flashlight_row.add_theme_constant_override("separation", 10)
	flashlight_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(flashlight_row)

	flashlight_battery = BatteryBars.new()
	flashlight_battery.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flashlight_row.add_child(flashlight_battery)
	if owner.unlimited_flashlight:
		flashlight_battery.hide()
		var unlimited := _label("∞", 24, Color.WHITE)
		unlimited.mouse_filter = Control.MOUSE_FILTER_IGNORE
		unlimited.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		unlimited.add_theme_color_override("font_outline_color", Color.BLACK)
		unlimited.add_theme_constant_override("outline_size", 4)
		flashlight_row.add_child(unlimited)

	var slot := Panel.new()
	slot.custom_minimum_size = Vector2(74, 72)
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
	icon.offset_left = 8.0
	icon.offset_top = 6.0
	icon.offset_right = -8.0
	icon.offset_bottom = -8.0

	flashlight_key = _label("", 16, Color.WHITE)
	flashlight_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	flashlight_key.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	flashlight_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flashlight_key.add_theme_color_override("font_outline_color", Color.BLACK)
	flashlight_key.add_theme_constant_override("outline_size", 4)
	slot.add_child(flashlight_key)
	flashlight_key.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flashlight_key.offset_right = -7.0
	flashlight_key.offset_bottom = -4.0

	control_hints = _label("", 18, Color.WHITE)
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
	slot_normal = _style(Color("#1c1c1c"), Color("#353535"), 1, 0)
	slot_hover = _style(Color("#303030"), Color("#a3a3a3"), 1, 0)
	slot_selected = _style(Color("#333333"), Color("#f5f5f5"), 2, 0)
	hotbar_normal = _style(Color(0.06, 0.06, 0.06, 0.9), Color("#626262"), 1, 4)
	hotbar_equipped = _style(Color(0.16, 0.16, 0.16, 0.94), Color.WHITE, 2, 4)
	inventory_panel = PanelContainer.new()
	inventory_panel.custom_minimum_size.x = 752
	var shell := _style(Color("#101010"), Color("#454545"), 1, 28)
	shell.set_corner_radius_all(14)
	shell.shadow_color = Color(0, 0, 0, 0.55)
	shell.shadow_size = 16
	inventory_panel.add_theme_stylebox_override("panel", shell)
	center.add_child(inventory_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	inventory_panel.add_child(content)

	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 20)
	content.add_child(heading)
	var title := _label("Inventory", 36, Color("#f5f5f5"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	count_label = _label("", 16, Color("#b8b8b8"))
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(count_label)
	close_button = _button("Close  [Tab]")
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(toggle)
	heading.add_child(close_button)

	if owner.get_parent().is_in_group("city_level"):
		city_quest_label = _label("", 16, Color("#d8c9af"))
		content.add_child(city_quest_label)
	var hotbar := _slot_grid(content, "Hotbar")
	var storage := _slot_grid(content, "Backpack")
	for index in AdventureInventory.SLOT_COUNT:
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(116, 84)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.add_theme_constant_override("icon_max_width", 66)
		slot.add_theme_stylebox_override("hover", slot_hover)
		slot.add_theme_stylebox_override("pressed", slot_selected)
		slot.pressed.connect(_select.bind(index))
		slot.focus_entered.connect(func():
			if Controller.using_gamepad:
				_select(index))
		slot.set_drag_forwarding(_start_drag.bind(index), _can_drop_item.bind(index), _drop_item.bind(index))
		var is_hotbar := index < AdventureInventory.HOTBAR_COUNT
		var grid := hotbar if is_hotbar else storage
		grid.add_child(slot)
		slots.append(slot)
		if is_hotbar:
			var key := _label(str(index + 1), 15, Color("#cdcdcd"))
			key.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(key)
			key.position = Vector2(9, 4)
		var quantity := _label("", 15, Color("#ededed"))
		quantity.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quantity.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		slot.add_child(quantity)
		quantity.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		quantity.offset_right = -9
		quantity.offset_bottom = -5
		slot_counts.append(quantity)
		var equipped := _label("Equipped", 12, Color("#ededed"))
		equipped.mouse_filter = Control.MOUSE_FILTER_IGNORE
		equipped.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		slot.add_child(equipped)
		equipped.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		equipped.offset_top = 5
		equipped.offset_right = -9
		slot_equipped_labels.append(equipped)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	content.add_child(footer)
	detail_label = _label("", 17, Color("#e5e5e5"))
	detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(detail_label)
	use_button = _button("Use")
	use_button.custom_minimum_size = Vector2(108, 42)
	use_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	use_button.add_theme_stylebox_override("normal", _style(Color("#e8e8e8"), Color.WHITE, 1, 9))
	use_button.add_theme_stylebox_override("hover", _style(Color.WHITE, Color.WHITE, 1, 9))
	use_button.add_theme_stylebox_override("pressed", _style(Color("#b8b8b8"), Color.WHITE, 1, 9))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		use_button.add_theme_color_override(state, Color("#141414"))
	use_button.pressed.connect(_use)
	footer.add_child(use_button)


func _slot_grid(content: VBoxContainer, title: String) -> GridContainer:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 6)
	content.add_child(section)
	section.add_child(_label(title, 16, Color("#b8b8b8")))
	var grid := GridContainer.new()
	grid.columns = AdventureInventory.HOTBAR_COUNT
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	section.add_child(grid)
	return grid


func _build_scroll(center: CenterContainer) -> void:
	scroll_panel = _parchment_panel(center, Vector2(960, 800))
	var content := _parchment_content(scroll_panel, 72)
	content.add_theme_constant_override("separation", 9)
	var mission := _scroll_label("YOU ARE HERE TO PHOTOGRAPH BABA ROGA WHILE STIRRING HER POT", 27)
	mission.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission.custom_minimum_size.x = 800
	mission.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(mission)
	content.add_child(_scroll_label("Baba Roga", 63))

	var portrait := TextureRect.new()
	portrait.name = "BabaRogaPortrait"
	portrait.texture = baba_roga_portrait_texture
	portrait.material = _paper_material(true)
	portrait.custom_minimum_size = Vector2(300, 110)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	content.add_child(portrait)
	content.add_child(_scroll_label("Weaknesses:", 37))
	content.add_child(_scroll_label("light", 32))
	content.add_child(_scroll_label("Objectives:", 37))
	var checklist := VBoxContainer.new()
	checklist.custom_minimum_size.x = 265
	checklist.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	checklist.add_theme_constant_override("separation", 3)
	content.add_child(checklist)
	var checkbox_style := _style(Color.TRANSPARENT, INK, 2, 0)
	checkbox_style.set_corner_radius_all(1)
	for item_id: StringName in AdventureInventory.SCROLL_QUESTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 13)
		checklist.add_child(row)
		var checkbox := Panel.new()
		checkbox.custom_minimum_size = Vector2(20, 20)
		checkbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		checkbox.add_theme_stylebox_override("panel", checkbox_style)
		row.add_child(checkbox)
		var checkmark := Line2D.new()
		checkmark.default_color = INK
		checkmark.width = 2.5
		checkmark.antialiased = true
		checkmark.points = PackedVector2Array([Vector2(4, 10), Vector2(8, 14), Vector2(16, 5)])
		checkbox.add_child(checkmark)
		scroll_checkmarks[item_id] = checkmark
		var wording := _scroll_label(AdventureInventory.SCROLL_QUESTS[item_id], 32)
		wording.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(wording)
		var strike := ColorRect.new()
		strike.color = INK
		strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wording.add_child(strike)
		strike.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		strike.offset_left = -2
		strike.offset_right = wording.get_minimum_size().x + 2.0
		strike.offset_top = -1
		strike.offset_bottom = 2
		scroll_strikes[item_id] = strike
	var warning := _scroll_label("NOTE: \"WELL, WELL, WELL, YOU WANNA ENTER MY HOUSE?\"", 25, RED_INK, NOSIFER)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.custom_minimum_size.x = 660
	warning.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(warning)


func _build_map(center: CenterContainer) -> void:
	map_panel = _parchment_panel(center, Vector2(960, 800))
	var content := _parchment_content(map_panel)
	content.add_child(_scroll_label("Baba Roga's land", 51))
	terrain_map = TerrainMap.new()
	terrain_map.custom_minimum_size = Vector2(800, 464.3)
	terrain_map.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(terrain_map)
	content.add_child(_scroll_label("Place the lighter, salt, birthday card, and photo in the stone recesses.", 24))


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


func _refresh_scroll_checklist() -> void:
	for item_id: StringName in AdventureInventory.SCROLL_QUESTS:
		var done := AdventureInventory.quest_complete(item_id)
		scroll_checkmarks[item_id].visible = done
		scroll_strikes[item_id].visible = done


func _build_quest_notice() -> void:
	quest_notice = PanelContainer.new()
	quest_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_notice.add_theme_stylebox_override("panel", _style(Color("#0b0b0b"), Color.WHITE, 1, 10))
	var caption := _label("check the scroll", 23, Color.WHITE)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quest_notice.add_child(caption)
	add_child(quest_notice)
	quest_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	quest_notice.offset_left = -110
	quest_notice.offset_right = 110
	quest_notice.offset_top = 34
	quest_notice.offset_bottom = 84
	quest_notice.hide()


func _show_quest_notice() -> void:
	quest_notice.modulate.a = 1.0
	quest_notice.show()
	var fade := create_tween()
	fade.tween_interval(5.0)
	fade.tween_property(quest_notice, "modulate:a", 0.45, 0.35)
	fade.tween_callback(quest_notice.hide)


func icon_for(item_id: StringName) -> Texture2D:
	if item_id == AdventureInventory.PHOTO_QUEST:
		return AdventureInventory.photo_texture()
	if not ICONS.has(item_id):
		return null
	if not monochrome_icons.has(item_id):
		var image: Image = ICONS[item_id].get_image()
		image.adjust_bcs(1.15, 0.70, 0.0)
		monochrome_icons[item_id] = ImageTexture.create_from_image(image)
	return monochrome_icons[item_id]


func hotbar_style(equipped: bool) -> StyleBoxFlat:
	return hotbar_equipped if equipped else hotbar_normal


func update_slot_count(label: Label, entry: Dictionary) -> void:
	label.text = "" if entry.is_empty() else str(entry["count"])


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
	var used := 0
	for index in AdventureInventory.SLOT_COUNT:
		var entry: Dictionary = AdventureInventory.slots[index]
		var slot := slots[index]
		slot.icon = icon_for(AdventureInventory.item_at(index))
		slot.text = entry.get("name", "") if slot.icon == null else ""
		slot.tooltip_text = entry.get("name", "")
		slot.add_theme_stylebox_override("normal", slot_selected if index == selected else slot_normal)
		slot.add_theme_stylebox_override("hover", slot_selected if index == selected else slot_hover)
		update_slot_count(slot_counts[index], entry)
		slot_equipped_labels[index].visible = index == AdventureInventory.equipped_slot
		used += int(not entry.is_empty())
	count_label.text = "%d / %d slots" % [used, AdventureInventory.SLOT_COUNT]
	var item := AdventureInventory.item_at(selected)
	use_button.disabled = item in [&"", &"salt_jar", &"lighter"]
	match item:
		&"blinding_despair", &"field_scroll", &"sledgehammer", &"drekavac_cross":
			use_button.text = "Unequip" if selected == AdventureInventory.equipped_slot else "Equip"
		&"cake_note":
			use_button.text = "Read"
		&"drekavac_world_map":
			use_button.text = "Open map"
			use_button.disabled = not can_open_world_map()
		&"baba_roga_eye", &"house_key", AdventureInventory.PHOTO_QUEST, &"drekavac_blood":
			use_button.text = "Inspect"
		_:
			use_button.text = "Use"
	if pad_moving_slot >= 0:
		detail_label.text = "Moving %s  ·  Pick a slot and press Y. B cancels." % AdventureInventory.slots[pad_moving_slot].get("name", "item")
	elif item == &"" and Controller.using_gamepad:
		detail_label.text = "A  Select    X  Use    Y  Move item    B  Close"
	elif item == &"":
		detail_label.text = "Drag items to rearrange them. Click an item to select it."
	elif item == &"blinding_despair":
		detail_label.text = "Blinding Despair  ·  Equip, then %s to throw." % Controller.pick("left-click", "RT")
	elif item == &"baba_roga_eye":
		detail_label.text = "Baba Roga's Eye  ·  A trophy from defeating her."
	elif item == &"drekavac_blood":
		detail_label.text = "Blood of a Dead Drekavac  ·  A sealed glass vial containing the preserved blood of a deceased Drekavac. Despite its age, the dark crimson liquid remains unnaturally fresh. Its true purpose is unknown."
	else:
		detail_label.text = AdventureInventory.slots[selected]["name"]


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


func refresh_held_document() -> void:
	if AdventureInventory.all_scroll_quests_complete() and not held_map_ready:
		held_map_ready = terrain_map.refresh(get_tree().current_scene)
	var show_map := held_map_ready and AdventureInventory.all_scroll_quests_complete()
	_refresh_scroll_checklist()
	scroll_panel.visible = not show_map
	map_panel.visible = show_map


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
	close_button.text = Controller.pick("Close  [Tab]", "Close  [B]")
	refresh()
	slots[maxi(selected, 0)].grab_focus()


func _input(event: InputEvent) -> void:
	if not is_open() or not inventory_panel.visible or not event is InputEventJoypadButton or not event.pressed:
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


## Controller stand-in for drag and drop: Y picks the selected item up, Y on another slot puts it there.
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


func _select(index: int) -> void:
	selected = index
	refresh()


func _start_drag(_position: Vector2, index: int) -> Variant:
	if AdventureInventory.item_at(index) == &"":
		return null
	var source := slots[index]
	var preview := Button.new()
	preview.icon = source.icon
	preview.text = source.text
	preview.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview.add_theme_constant_override("icon_max_width", 48)
	preview.add_theme_stylebox_override("normal", slot_selected)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.size = Vector2(68, 64)
	preview.position = Vector2(12, 12)
	source.set_drag_preview(preview)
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
	else:
		owner.use_inventory_slot(selected)
		if AdventureInventory.item_at(selected) in [&"blinding_despair", &"baba_roga_eye", &"field_scroll", &"sledgehammer", &"drekavac_cross"]:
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
