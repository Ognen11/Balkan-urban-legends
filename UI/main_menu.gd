extends Control

const Serif := preload("res://UI/Fonts/Newsreader.ttf")
const INK := Color("#ded4bb")
const MUTED := Color("#a69c88")
const RUST := Color("#c4715b")
const CHAPTER_NAMES := ["Baba Roga", "Drekavac", "Karakundzula", "Serbian Dancing Lady"]

var home: VBoxContainer
var solo: VBoxContainer
var lobby: VBoxContainer
var join_input: LineEdit
var join_button: Button
var create_button: Button
var solo_button: Button
var solo_start: Button
var solo_saves: OptionButton
var party_saves: OptionButton
var party_code: Button
var roster: Label
var start_button: Button
var wait_label: Label
var status: Label
var _solo_open := false
var _digit_pad: PanelContainer
var _lobby_code := ""


func _ready() -> void:
	if Party.relay_only:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var background := ColorRect.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 uv = UV;
	float glow = exp(-4.2 * length((uv - vec2(0.27, 0.44)) * vec2(0.85, 1.35)));
	float grain = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	float lines = sin((uv.x - uv.y * 0.45) * 200.0) * 0.002 * smoothstep(0.28, 0.78, uv.x);
	COLOR = vec4(vec3(0.037, 0.036, 0.035) + glow * vec3(0.14, 0.068, 0.046) + 0.021 * (grain - 0.5) + lines, 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	background.material = material
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 120)
	center.add_child(layout)
	var title_column := VBoxContainer.new()
	title_column.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_child(title_column)
	_label(title_column, "BALKAN", 100, INK, Serif)
	_label(title_column, "URBAN LEGENDS", 59, INK, Serif)
	var divider := ColorRect.new()
	divider.color = RUST
	divider.custom_minimum_size = Vector2(72, 2)
	divider.size_flags_horizontal = SIZE_SHRINK_BEGIN
	title_column.add_child(divider)
	if AdventureInventory.campaign_finished():
		_label(title_column, "Campaign completed", 22, MUTED)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 500
	column.add_theme_constant_override("separation", 16)
	layout.add_child(column)
	home = VBoxContainer.new()
	home.add_theme_constant_override("separation", 14)
	column.add_child(home)
	_label(home, "Play", 46, INK, Serif)
	create_button = _button(home, "Create Game", Party.create_game, true)
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 12)
	home.add_child(join_row)
	join_input = LineEdit.new()
	join_input.placeholder_text = "6-digit code"
	join_input.max_length = 6
	join_input.size_flags_horizontal = SIZE_EXPAND_FILL
	join_input.add_theme_font_size_override("font_size", 23)
	join_input.add_theme_stylebox_override("normal", _box("#1c1917", "#625044"))
	join_input.add_theme_stylebox_override("focus", _box("#241d19", "#d08269"))
	join_input.text_changed.connect(func(_value: String): _refresh())
	join_input.text_submitted.connect(func(value: String): Party.join_game(value))
	join_row.add_child(join_input)
	join_input.gui_input.connect(_on_join_input_gui)
	join_button = _button(join_row, "Join Game", func(): Party.join_game(join_input.text))
	join_button.custom_minimum_size.x = 170
	solo_button = _button(home, "Play Solo", _open_solo)
	_button(home, "Quit", func(): get_tree().quit())
	solo = VBoxContainer.new()
	solo.add_theme_constant_override("separation", 14)
	column.add_child(solo)
	_label(solo, "Local campaign", 46, INK, Serif)
	solo_saves = _campaign_picker(solo)
	solo_saves.item_selected.connect(func(index: int):
		solo_start.text = "New Local Game" if index == 0 else "Load Local Save"
	)
	solo_start = _button(solo, "New Local Game", _start_solo, true)
	_label(solo, "Saves resume at the chapter entrance.", 20, MUTED)
	_button(solo, "Back", _close_solo)
	lobby = VBoxContainer.new()
	lobby.add_theme_constant_override("separation", 14)
	column.add_child(lobby)
	_label(lobby, "Your party", 46, INK, Serif)
	_label(lobby, "Room code · click to copy", 20, MUTED)
	party_code = _button(lobby, "", _copy_code)
	party_code.add_theme_font_size_override("font_size", 36)
	roster = _label(lobby, "", 23, INK)
	party_saves = _campaign_picker(lobby)
	start_button = _button(lobby, "Start Game", func(): Party.start_game(_chosen_save(party_saves)), true)
	wait_label = _label(lobby, "Waiting for the party leader to start.", 21, MUTED)
	_button(lobby, "Leave Party", Party.leave_game)
	status = _label(column, "", 20, RUST)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 52
	Party.lobby_changed.connect(_refresh)
	_build_digit_pad()
	_refresh()
	create_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not _digit_pad or not event.is_action_pressed(&"ui_cancel"):
		return
	if _digit_pad.visible:
		_close_digit_pad()
	elif _solo_open:
		_close_solo()
	else:
		return
	get_viewport().set_input_as_handled()


## A controller cannot type, so pressing A on the room code field opens an on-screen number pad.
func _on_join_input_gui(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.is_action(&"ui_accept") and join_input.editable:
		join_input.accept_event()
		_digit_pad.show()
		_digit_pad.get_node("Grid").get_child(0).grab_focus()


func _build_digit_pad() -> void:
	_digit_pad = PanelContainer.new()
	_digit_pad.add_theme_stylebox_override("panel", _box("#161311", "#955642"))
	_digit_pad.get_theme_stylebox("panel").set_content_margin_all(18)
	add_child(_digit_pad)
	_digit_pad.set_anchors_and_offsets_preset(PRESET_CENTER)
	_digit_pad.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_digit_pad.grow_vertical = Control.GROW_DIRECTION_BOTH
	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_digit_pad.add_child(grid)
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "Done"]:
		var button := _button(grid, key, _press_digit.bind(key))
		button.custom_minimum_size = Vector2(96, 64)
	_digit_pad.hide()


func _press_digit(key: String) -> void:
	if key == "Done":
		_close_digit_pad()
		if not join_button.disabled:
			join_button.grab_focus()
		return
	if key == "⌫":
		join_input.text = join_input.text.left(-1)
	elif join_input.text.length() < join_input.max_length:
		join_input.text += key
	_refresh()


func _close_digit_pad() -> void:
	_digit_pad.hide()
	join_input.grab_focus()


func _refresh() -> void:
	var in_lobby := not Party.code.is_empty()
	home.visible = not in_lobby and not _solo_open
	solo.visible = not in_lobby and _solo_open
	lobby.visible = in_lobby
	status.text = Party.last_message
	create_button.disabled = Party.busy
	solo_button.disabled = Party.busy
	join_button.disabled = Party.busy or join_input.text.length() != 6
	join_input.editable = not Party.busy
	if not in_lobby:
		_lobby_code = ""
		return
	if _lobby_code != Party.code and Party.is_leader():
		_fill_campaign_picker(party_saves)
	_lobby_code = Party.code
	party_code.text = Party.code
	start_button.visible = Party.is_leader()
	start_button.disabled = Party.starting
	party_saves.visible = Party.is_leader()
	party_saves.disabled = Party.starting
	wait_label.visible = not Party.is_leader()
	roster.text = "%d / 4 players\n" % Party.members.size()
	for index in 4:
		if index >= Party.members.size():
			roster.text += "\nOpen slot"
			continue
		var entry := "\nPlayer %d" % (index + 1)
		if index == 0:
			entry += "   ·   Leader"
		if Party.members[index] == Party.player_id():
			entry += "   ·   You"
		roster.text += entry


func _copy_code() -> void:
	DisplayServer.clipboard_set(Party.code)
	status.text = "Room code copied."


func _open_solo() -> void:
	_solo_open = true
	_fill_campaign_picker(solo_saves)
	solo_start.text = "New Local Game"
	_refresh()
	solo_saves.grab_focus()


func _close_solo() -> void:
	_solo_open = false
	_refresh()
	solo_button.grab_focus()


func _start_solo() -> void:
	var error := AdventureInventory.open_solo_campaign(_chosen_save(solo_saves), Party.Relay.CHAPTERS[0])
	if error != OK:
		status.text = "Could not open the campaign. " + error_string(error)


func _campaign_picker(parent: Control) -> OptionButton:
	var picker := OptionButton.new()
	picker.custom_minimum_size.y = 54
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_size_override("font_size", 22)
	picker.add_theme_stylebox_override("normal", _box("#211b18", "#584338"))
	picker.add_theme_stylebox_override("hover", _box("#382821", "#d08269"))
	picker.add_theme_stylebox_override("focus", _box("#00000000", "#e4a187"))
	parent.add_child(picker)
	return picker


func _fill_campaign_picker(picker: OptionButton) -> void:
	picker.clear()
	picker.add_item("New Game")
	picker.set_item_metadata(0, "")
	var timezone: Dictionary = Time.get_time_zone_from_system()
	for save in AdventureInventory.list_campaigns():
		var chapter := Party.Relay.CHAPTERS.find(save["chapter"])
		if chapter < 0:
			continue
		var date := Time.get_datetime_string_from_unix_time(save["updated"] + int(timezone["bias"]) * 60, true)
		var entry := "%s · %s · %s" % [CHAPTER_NAMES[chapter], save["mode"], date]
		if save.get("finished", false):
			entry = "Completed · " + entry
		picker.add_item(entry)
		picker.set_item_metadata(picker.item_count - 1, save["id"])
	picker.select(0)


func _chosen_save(picker: OptionButton) -> String:
	return str(picker.get_item_metadata(picker.selected)) if picker.selected >= 0 else ""


func _label(parent: Control, title: String, font_size: int, color: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if font:
		label.add_theme_font_override("font", font)
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 54
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_stylebox_override("normal", _box("#623329" if primary else "#211b18", "#955642" if primary else "#584338"))
	button.add_theme_stylebox_override("hover", _box("#754133" if primary else "#382821", "#d08269"))
	button.add_theme_stylebox_override("pressed", _box("#4f2720", "#d08269"))
	button.add_theme_stylebox_override("focus", _box("#00000000", "#e4a187"))
	button.add_theme_stylebox_override("disabled", _box("#191817", "#37312d"))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _box(fill: String, border: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.border_color = Color(border)
	style.set_border_width_all(1)
	style.content_margin_left = 14
	style.content_margin_right = 14
	return style
