extends Control

const ICONS := {
	&"cigarette_box": preload("res://Items/cigarette_box_icon.png"),
	&"flashlight": preload("res://Items/flashlight_icon.png"),
	&"battery": preload("res://Items/battery_icon.png"),
	&"blinding_despair": preload("res://Items/blinding_despair_icon.png"),
	&"field_scroll": preload("res://Items/field_scroll_icon.png"),
	&"baba_roga_eye": preload("res://Items/baba_roga_eye_icon.png"),
}
const PARCHMENT := preload("res://Items/parchment.gdshader")
const PORTRAIT := preload("res://Items/baba_roga_scroll_portrait.png")
const INK := Color("#3a2316")
const PARCHMENT_TEXT := "1.  Use the flashlight to blind Baba Roga.\n2.  Steal the potion from Baba Roga’s basement.\n3.  Get batteries for the flashlight."

var veil: ColorRect
var inventory_panel: PanelContainer
var scroll_panel: Control
var slots: Array[Button] = []
var count_label: Label
var detail_label: Label
var status_label: Label
var use_button: Button
var move_button: Button
var selected := -1
var move_from := -1
var previous_mouse_mode := Input.MOUSE_MODE_CAPTURED
var status_fade: Tween
var serif := SystemFont.new()


func _ready() -> void:
	serif.font_names = PackedStringArray(["Georgia", "Liberation Serif", "DejaVu Serif"])
	veil = ColorRect.new()
	veil.color = Color(0.025, 0.021, 0.021, 0.80)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var center := CenterContainer.new()
	veil.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_inventory(center)
	_build_scroll(center)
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


func _build_inventory(center: CenterContainer) -> void:
	inventory_panel = PanelContainer.new()
	inventory_panel.custom_minimum_size.x = 648
	inventory_panel.add_theme_stylebox_override("panel", _style(Color("#24201e"), Color("#705b48"), 2, 24))
	center.add_child(inventory_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 17)
	inventory_panel.add_child(content)

	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := _label("Inventory", 36, Color("#ead8bb"), true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	count_label = _label("", 18, Color("#c9ad8d"))
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(count_label)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	for index in AdventureInventory.SLOT_COUNT:
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(112, 82)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.focus_mode = Control.FOCUS_NONE
		slot.add_theme_constant_override("icon_max_width", 48)
		slot.add_theme_stylebox_override("normal", _style(Color("#342e2b"), Color("#4d423a"), 1, 7))
		slot.add_theme_stylebox_override("hover", _style(Color("#514439"), Color("#a27951"), 1, 7))
		slot.add_theme_font_size_override("font_size", 15)
		slot.pressed.connect(_select.bind(index))
		grid.add_child(slot)
		slots.append(slot)

	detail_label = _label("", 19, Color("#ead9bd"))
	detail_label.custom_minimum_size.y = 30
	content.add_child(detail_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)
	use_button = _button("Use")
	use_button.pressed.connect(_use)
	actions.add_child(use_button)
	move_button = _button("Move")
	move_button.pressed.connect(_begin_move)
	actions.add_child(move_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	var close_button := _button("Close  [Tab]")
	close_button.pressed.connect(func(): toggle())
	actions.add_child(close_button)


func _build_scroll(center: CenterContainer) -> void:
	scroll_panel = Control.new()
	scroll_panel.custom_minimum_size = Vector2(697, 680)
	center.add_child(scroll_panel)
	var paper := ColorRect.new()
	paper.material = _paper_material(false)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll_panel.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	scroll_panel.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 49 if side in ["left", "right"] else 26)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)
	var portrait := TextureRect.new()
	portrait.texture = PORTRAIT
	portrait.material = _paper_material(true)
	portrait.custom_minimum_size = Vector2(330, 250)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	content.add_child(portrait)

	var title := _label("Baba Roga", 43, INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	var rule := ColorRect.new()
	rule.color = Color("#9e7044")
	rule.custom_minimum_size.y = 2
	content.add_child(rule)
	var instructions := _label(PARCHMENT_TEXT, 23, INK, true)
	instructions.add_theme_constant_override("line_spacing", 15)
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(instructions)

	var back := _button("Back to inventory")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show_inventory())
	content.add_child(back)
	scroll_panel.hide()


func icon_for(item_id: StringName) -> Texture2D:
	return ICONS.get(item_id)


func count_for(entry: Dictionary) -> String:
	if entry.is_empty():
		return ""
	if entry["id"] == &"flashlight":
		return "%d%%" % ceili(AdventureInventory.flashlight_charge)
	return "%d" % entry["count"]


func refresh() -> void:
	if slots.is_empty():
		return
	var used := 0
	for index in AdventureInventory.SLOT_COUNT:
		var entry: Dictionary = AdventureInventory.slots[index]
		var slot := slots[index]
		slot.icon = icon_for(AdventureInventory.item_at(index))
		slot.text = count_for(entry) if not entry.is_empty() else str(index + 1) if index < AdventureInventory.HOTBAR_COUNT else ""
		slot.tooltip_text = entry.get("name", "")
		slot.modulate = Color("#c4eba0") if index == AdventureInventory.equipped_slot else Color("#f1cd96") if index == selected else Color.WHITE
		used += int(not entry.is_empty())
	count_label.text = "%d / %d slots" % [used, AdventureInventory.SLOT_COUNT]
	var item := AdventureInventory.item_at(selected)
	move_button.disabled = item == &"" and move_from < 0
	move_button.text = "Cancel move" if move_from >= 0 else "Move"
	use_button.disabled = item == &""
	match item:
		&"blinding_despair":
			use_button.text = "Unequip" if selected == AdventureInventory.equipped_slot else "Equip"
		&"field_scroll":
			use_button.text = "Read"
		&"baba_roga_eye":
			use_button.text = "Inspect"
		_:
			use_button.text = "Use"
	if move_from >= 0:
		detail_label.text = "Choose a destination slot."
	elif item == &"":
		detail_label.text = "Select an item. Slots 1–5 are available in the hotbar."
	elif item == &"blinding_despair":
		detail_label.text = "Blinding Despair  ·  Equip, then left-click to throw."
	elif item == &"baba_roga_eye":
		detail_label.text = "Baba Roga's Eye  ·  Offer it at the glowing hollow on the western mountain."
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
	move_from = -1
	veil.hide()
	Input.mouse_mode = previous_mouse_mode


func open_scroll() -> void:
	_open_veil()
	inventory_panel.hide()
	scroll_panel.show()


func _open_veil() -> void:
	if not is_open():
		previous_mouse_mode = Input.mouse_mode
	veil.show()
	status_label.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_inventory() -> void:
	_open_veil()
	scroll_panel.hide()
	inventory_panel.show()
	refresh()


func _select(index: int) -> void:
	if move_from >= 0:
		AdventureInventory.swap(move_from, index)
		move_from = -1
		owner._refresh_inventory()
	selected = index
	refresh()


func _begin_move() -> void:
	if move_from >= 0:
		move_from = -1
	elif AdventureInventory.item_at(selected) != &"":
		move_from = selected
	refresh()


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


func _label(value: String, size: int, tint: Color, use_serif := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	if use_serif:
		label.add_theme_font_override("font", serif)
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


func _button(value: String) -> Button:
	var button := Button.new()
	button.text = value
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", _style(Color("#49392d"), Color("#8b6d4e"), 1, 9))
	button.add_theme_stylebox_override("hover", _style(Color("#69503b"), Color("#d3a876"), 1, 9))
	button.add_theme_stylebox_override("disabled", _style(Color("#352d28"), Color("#57473a"), 1, 9))
	return button


func _paper_material(ink_portrait: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PARCHMENT
	material.set_shader_parameter("ink_portrait", ink_portrait)
	return material
