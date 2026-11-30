extends Control

const ICONS := {
	&"cigarette_box": preload("res://Items/cigarette_box_icon.png"),
	&"flashlight": preload("res://Items/flashlight_icon.png"),
	&"battery": preload("res://Items/battery_icon.png"),
	&"blinding_despair": preload("res://Items/blinding_despair_icon.png"),
	&"field_scroll": preload("res://Items/field_scroll_icon.png"),
	&"baba_roga_eye": preload("res://Items/baba_roga_eye_icon.png"),
	&"house_key": preload("res://Items/house_key_icon.svg"),
	&"salt_jar": preload("res://Items/salt_jar_icon.svg"),
	&"lighter": preload("res://Items/lighter_icon.svg"),
	&"cake_note": preload("res://Items/cake_note_icon.svg"),
}
const PARCHMENT := preload("res://Items/parchment.gdshader")
const GOTHIC := preload("res://UI/Fonts/UnifrakturMaguntia-Book.ttf")
const NEWSREADER := preload("res://UI/Fonts/Newsreader.ttf")
const NOSIFER := preload("res://UI/Fonts/Nosifer-Regular.ttf")
const TerrainMap := preload("res://Items/scroll_terrain_map.gd")
const INK := Color("#3a2316")
const RED_INK := Color("#941d27")
const CAKE_NOTE_TEXT := "Happy birthday Lilith!"

@export var baba_roga_portrait_texture: Texture2D = preload("res://Items/baba_roga_portrait_placeholder.svg")

var veil: ColorRect
var inventory_panel: PanelContainer
var scroll_panel: Control
var map_panel: Control
var cake_note_panel: Control
var terrain_map: TerrainMap
var scroll_map_button: Button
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
var status_label: Label
var use_button: Button
var selected := -1
var previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var status_fade: Tween


func _ready() -> void:
	veil = ColorRect.new()
	veil.color = Color(0.02, 0.02, 0.02, 0.84)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var center := CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_inventory(center)
	_build_scroll(center)
	_build_map(center)
	_build_cake_note(center)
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
	var close_button := _button("Close  [Tab]")
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(toggle)
	heading.add_child(close_button)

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
	scroll_panel = _parchment_panel(center, Vector2(700, 800))
	var content := _parchment_content(scroll_panel)
	content.add_child(_scroll_label("Baba Roga", 63))

	var portrait := TextureRect.new()
	portrait.name = "BabaRogaPortrait"
	portrait.texture = baba_roga_portrait_texture
	portrait.material = _paper_material(true)
	portrait.custom_minimum_size = Vector2(360, 220)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	content.add_child(portrait)
	content.add_child(_scroll_label("known weaknesses:", 37))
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
	var warning := _scroll_label("well well well,\nyou want to enter my house?", 25, RED_INK, NOSIFER)
	warning.add_theme_constant_override("line_spacing", 5)
	content.add_child(warning)
	var actions := _document_actions(content)
	_add_parchment_button(actions, "Back to inventory", _show_inventory)
	scroll_map_button = _add_parchment_button(actions, "Read map", open_scroll)
	scroll_map_button.hide()


func _build_map(center: CenterContainer) -> void:
	map_panel = _parchment_panel(center, Vector2(928, 682))
	var content := _parchment_content(map_panel)
	content.add_child(_scroll_label("Baba Roga's land", 51))
	terrain_map = TerrainMap.new()
	terrain_map.custom_minimum_size = Vector2(800, 464.3)
	terrain_map.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_child(terrain_map)
	var actions := _document_actions(content)
	_add_parchment_button(actions, "Back to inventory", _show_inventory)
	_add_parchment_button(actions, "Checklist", _show_document.bind(scroll_panel))


func _build_cake_note(center: CenterContainer) -> void:
	cake_note_panel = _parchment_panel(center, Vector2(590, 277))
	var content := _parchment_content(cake_note_panel)
	content.add_child(_scroll_label(CAKE_NOTE_TEXT, 52, INK, GOTHIC))
	_add_parchment_button(_document_actions(content), "Back to inventory", _show_inventory)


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


func _parchment_content(panel: Control) -> VBoxContainer:
	var margin := MarginContainer.new()
	panel.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 46 if side in ["left", "right"] else 25)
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
	if not ICONS.has(item_id):
		return null
	if not monochrome_icons.has(item_id):
		var image: Image = ICONS[item_id].get_image()
		image.adjust_bcs(1.15, 0.70, 0.0)
		monochrome_icons[item_id] = ImageTexture.create_from_image(image)
	return monochrome_icons[item_id]


func hotbar_style(equipped: bool) -> StyleBoxFlat:
	return hotbar_equipped if equipped else hotbar_normal


func count_for(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	if entry["id"] == &"flashlight":
		return "∞" if owner.permanent_flashlight else "%d%%" % ceili(AdventureInventory.flashlight_charge)
	return "%d" % entry["count"]


func refresh() -> void:
	if slots.is_empty():
		return
	var used := 0
	for index in AdventureInventory.SLOT_COUNT:
		var entry: Dictionary = AdventureInventory.slots[index]
		var slot := slots[index]
		slot.icon = icon_for(AdventureInventory.item_at(index))
		slot.text = entry.get("name", "") if slot.icon == null else ""
		slot.tooltip_text = entry.get("name", "")
		slot.add_theme_stylebox_override("normal", slot_selected if index == selected else slot_normal)
		slot.add_theme_stylebox_override("hover", slot_selected if index == selected else slot_hover)
		slot_counts[index].text = count_for(entry)
		slot_equipped_labels[index].visible = index == AdventureInventory.equipped_slot
		used += int(not entry.is_empty())
	count_label.text = "%d / %d slots" % [used, AdventureInventory.SLOT_COUNT]
	var item := AdventureInventory.item_at(selected)
	use_button.disabled = item in [&"", &"salt_jar", &"lighter"]
	match item:
		&"blinding_despair":
			use_button.text = "Unequip" if selected == AdventureInventory.equipped_slot else "Equip"
		&"field_scroll", &"cake_note":
			use_button.text = "Read Map" if item == &"field_scroll" and AdventureInventory.all_scroll_quests_complete() else "Read"
		&"baba_roga_eye", &"house_key":
			use_button.text = "Inspect"
		_:
			use_button.text = "Use"
	if item == &"":
		detail_label.text = "Drag items to rearrange them. Click an item to select it."
	elif item == &"blinding_despair":
		detail_label.text = "Blinding Despair  ·  Equip, then left-click to throw."
	elif item == &"baba_roga_eye":
		detail_label.text = "Baba Roga's Eye  ·  A trophy from defeating her."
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
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	veil.hide()
	Input.mouse_mode = previous_mouse_mode


func open_scroll() -> void:
	var show_map := AdventureInventory.all_scroll_quests_complete() and terrain_map.refresh(get_tree().current_scene)
	_refresh_scroll_checklist()
	scroll_map_button.visible = show_map
	_show_document(map_panel if show_map else scroll_panel)


func open_cake_note() -> void:
	_show_document(cake_note_panel)


func _show_document(panel: Control) -> void:
	_open_veil()
	inventory_panel.hide()
	scroll_panel.visible = panel == scroll_panel
	map_panel.visible = panel == map_panel
	cake_note_panel.visible = panel == cake_note_panel


func _open_veil() -> void:
	if not is_open():
		previous_mouse_mode = Input.mouse_mode
	veil.show()
	status_label.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_inventory() -> void:
	_open_veil()
	scroll_panel.hide()
	map_panel.hide()
	cake_note_panel.hide()
	inventory_panel.show()
	refresh()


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
		if AdventureInventory.item_at(selected) in [&"blinding_despair", &"baba_roga_eye"]:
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
