extends Control
## The main menu. Behind it plays a film of the level that was last saved in, with its monster waiting there.
## Someone without a save sees the closed book of legends. The films are made by tools/video/main_menu.

const Serif := preload("res://UI/Fonts/Newsreader.ttf")
const Settings := preload("res://UI/game_settings.gd")
const INK := Color("#e6dcc6")
const LIT := Color("#fff6e2")
const DIM := Color("#cbbfa6")
const MUTED := Color("#c9bca1")
const RED := Color("#b3261a")
const CHAPTER_NAMES := ["Baba Roga", "Drekavac", "Karakundzula", "Serbian Dancing Lady"]
const FILMS := ["res://UI/Menu/baba.ogv", "res://UI/Menu/drekavac.ogv", "res://UI/Menu/karakundzula.ogv", "res://UI/Menu/lady.ogv"]
const BOOK := "res://UI/Menu/book.jpg"
## Where the entries begin, from the left. The red mark stands just before them.
const LEFT := 120.0
const MARK := 34.0

var home: VBoxContainer
var friends: VBoxContainer
var solo: VBoxContainer
var lobby: VBoxContainer
var join_input: LineEdit
var join_button: Button
var create_button: Button
var continue_button: Button
var new_button: Button
var load_button: Button
var friends_button: Button
var settings_button: Button
var settings: Settings
var solo_start: Button
var solo_saves: OptionButton
var party_saves: OptionButton
var party_code: Button
var roster: Label
var start_button: Button
var wait_label: Label
var status: Label
var _page: VBoxContainer
var _latest_save := ""
var _digit_pad: PanelContainer
var _lobby_code := ""


func _ready() -> void:
	if Party.relay_only:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var saves := AdventureInventory.list_campaigns().filter(func(save: Dictionary): return Party.Relay.CHAPTERS.has(save["chapter"]))
	_build_background(Party.Relay.CHAPTERS.find(saves[0]["chapter"]) if not saves.is_empty() else -1)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	column.position = Vector2(LEFT - MARK, 0)
	column.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE, PRESET_MODE_KEEP_WIDTH)
	column.offset_left = LEFT - MARK
	column.offset_right = LEFT + 760.0
	column.offset_top = 140.0
	var title := VBoxContainer.new()
	title.add_theme_constant_override("separation", -26)
	column.add_child(title)
	_title(title, "BALKAN", 112, 5)
	_title(title, "URBAN LEGENDS", 47, 7)
	var gap := Control.new()
	gap.custom_minimum_size.y = 74
	column.add_child(gap)

	home = _page_in(column)
	if not saves.is_empty():
		_latest_save = saves[0]["id"]
		continue_button = _entry(home, "Continue", func(): _open_campaign(_latest_save))
		var place := _label(home, "%s, %s" % [CHAPTER_NAMES[Party.Relay.CHAPTERS.find(saves[0]["chapter"])], _day(saves[0]["updated"])], 25, MUTED)
		home.remove_child(place)
		continue_button.add_child(place)
		place.position = Vector2(MARK + Serif.get_string_size("Continue", HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x + 26.0, 25)
	new_button = _entry(home, "New game", func(): _open_campaign(""))
	if saves.size() > 1:
		load_button = _entry(home, "Load game", _open_solo)
	friends_button = _entry(home, "Play with friends", _open_friends)
	settings_button = _entry(home, "Settings", _open_settings)
	_entry(home, "Quit", func(): get_tree().quit())
	if AdventureInventory.campaign_finished():
		_note(home, "Campaign completed")

	friends = _page_in(column)
	create_button = _entry(friends, "Create a game", Party.create_game)
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 0)
	friends.add_child(join_row)
	join_button = _entry(join_row, "Join a game", func(): Party.join_game(join_input.text))
	join_input = LineEdit.new()
	join_input.placeholder_text = "6-digit code"
	join_input.max_length = 6
	join_input.custom_minimum_size.x = 220
	join_input.size_flags_vertical = SIZE_SHRINK_CENTER
	join_input.add_theme_font_override("font", Serif)
	join_input.add_theme_font_size_override("font_size", 28)
	join_input.add_theme_color_override("font_color", LIT)
	join_input.add_theme_stylebox_override("normal", _box("#0b0a09a0", "#8b816c"))
	join_input.add_theme_stylebox_override("focus", _box("#0b0a09c0", "#f0c987"))
	join_input.text_changed.connect(func(_value: String): _refresh())
	join_input.text_submitted.connect(func(value: String): Party.join_game(value))
	join_input.gui_input.connect(_on_join_input_gui)
	join_row.add_child(join_input)
	_entry(friends, "Back", _go_home)

	solo = _page_in(column)
	solo_saves = _campaign_picker(solo)
	solo_saves.item_selected.connect(func(index: int): solo_start.text = "New game" if index == 0 else "Load this save")
	solo_start = _entry(solo, "New game", _start_solo)
	_entry(solo, "Back", _go_home)

	lobby = _page_in(column)
	_note(lobby, "Room code. Click it to copy.")
	party_code = _entry(lobby, "", _copy_code)
	roster = _note(lobby, "")
	party_saves = _campaign_picker(lobby)
	start_button = _entry(lobby, "Start game", func(): Party.start_game(_chosen_save(party_saves)))
	wait_label = _note(lobby, "Waiting for the party leader to start.")
	_entry(lobby, "Leave party", Party.leave_game)
	status = _note(column, "")
	status.add_theme_color_override("font_color", Color("#e08a78"))
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 52

	settings = Settings.new()
	settings.closed.connect(func(): settings_button.grab_focus())
	add_child(settings)
	_page = home
	Party.lobby_changed.connect(_refresh)
	_build_digit_pad()
	_refresh()
	_focus_first(home)


func _build_background(chapter: int) -> void:
	var frame := AspectRatioContainer.new()
	frame.ratio = 16.0 / 9.0
	frame.stretch_mode = AspectRatioContainer.STRETCH_COVER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if chapter < 0:
		var book := TextureRect.new()
		book.texture = load(BOOK)
		book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		book.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		book.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(book)
	else:
		var film := VideoStreamPlayer.new()
		film.stream = load(FILMS[chapter])
		film.expand = true
		film.loop = true
		film.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(film)
		film.play()
	# Darker on the left, so the words can be read over any picture.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.32, 0.58])
	fade.colors = PackedColorArray([Color(0.02, 0.024, 0.04, 0.8), Color(0.02, 0.024, 0.04, 0.47), Color(0.02, 0.024, 0.04, 0.0)])
	var shade := TextureRect.new()
	shade.texture = GradientTexture2D.new()
	shade.texture.gradient = fade
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _page_in(column: Control) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 0)
	column.add_child(page)
	return page


func _focus_first(page: Control) -> void:
	for control: Control in page.find_children("*", "Button", true, false):
		if control.is_visible_in_tree() and not control.disabled:
			control.grab_focus()
			return


func _day(unix_time: int) -> String:
	var date := Time.get_datetime_dict_from_unix_time(unix_time + int(Time.get_time_zone_from_system()["bias"]) * 60)
	var months := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	return "%d %s" % [date["day"], months[date["month"] - 1]]


func _unhandled_input(event: InputEvent) -> void:
	if not _digit_pad or not event.is_action_pressed(&"ui_cancel"):
		return
	if _digit_pad.visible:
		_close_digit_pad()
	elif settings.menu_open:
		settings._show_pause()
	elif _page != home and Party.code.is_empty():
		_go_home()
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
	for page: VBoxContainer in [home, friends, solo]:
		page.visible = not in_lobby and page == _page
	lobby.visible = in_lobby
	status.text = Party.last_message
	create_button.disabled = Party.busy
	new_button.disabled = Party.busy
	if continue_button:
		continue_button.disabled = Party.busy
	join_button.disabled = Party.busy or join_input.text.length() != 6
	join_input.editable = not Party.busy
	if not in_lobby:
		_lobby_code = ""
		return
	var entered := _lobby_code != Party.code
	if entered and Party.is_leader():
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
	if entered:
		_focus_first(lobby)


func _copy_code() -> void:
	DisplayServer.clipboard_set(Party.code)
	status.text = "Room code copied."


func _open_solo() -> void:
	_page = solo
	_fill_campaign_picker(solo_saves)
	if solo_saves.item_count > 1:
		solo_saves.select(1)
	solo_start.text = "New game" if solo_saves.selected == 0 else "Load this save"
	_refresh()
	solo_saves.grab_focus()


func _open_friends() -> void:
	_page = friends
	_refresh()
	_focus_first(friends)


func _open_settings() -> void:
	settings.open_from_menu()


func _go_home() -> void:
	var came_from := load_button if _page == solo else friends_button
	_page = home
	_refresh()
	if came_from:
		came_from.grab_focus()


func _start_solo() -> void:
	_open_campaign(_chosen_save(solo_saves))


## An empty id begins a new campaign.
func _open_campaign(id: String) -> void:
	var error := AdventureInventory.open_solo_campaign(id, Party.Relay.CHAPTERS[0])
	if error != OK:
		status.text = "Could not open the campaign. " + error_string(error)


func _campaign_picker(parent: Control) -> OptionButton:
	var picker := OptionButton.new()
	picker.custom_minimum_size.y = 54
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.add_theme_font_override("font", Serif)
	picker.add_theme_font_size_override("font_size", 26)
	picker.add_theme_color_override("font_color", INK)
	picker.add_theme_stylebox_override("normal", _box("#0b0a09a0", "#8b816c"))
	picker.add_theme_stylebox_override("hover", _box("#241d16c0", "#f0c987"))
	picker.add_theme_stylebox_override("focus", _box("#00000000", "#f0c987"))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", int(MARK))
	margin.add_theme_constant_override("margin_bottom", 10)
	parent.add_child(margin)
	margin.add_child(picker)
	picker.visibility_changed.connect(func(): margin.visible = picker.visible)
	return picker


func _fill_campaign_picker(picker: OptionButton) -> void:
	picker.clear()
	picker.add_item("New game")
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


func _label(parent: Control, title: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_override("font", Serif)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_outline_size", 8)
	parent.add_child(label)
	return label


## A line of the menu: plain words, with a red mark in front of the one that is chosen.
func _entry(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 72
	button.add_theme_font_override("font", Serif)
	button.add_theme_font_size_override("font_size", 42)
	button.add_theme_color_override("font_color", DIM)
	button.add_theme_color_override("font_disabled_color", Color(DIM, 0.4))
	button.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	button.add_theme_constant_override("shadow_outline_size", 8)
	for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, LIT)
	var plain := StyleBoxEmpty.new()
	plain.content_margin_left = MARK
	plain.content_margin_right = MARK
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, plain)
	var mark := StyleBoxFlat.new()
	mark.draw_center = false
	mark.border_color = RED
	mark.border_width_left = 4
	mark.expand_margin_top = -14
	mark.expand_margin_bottom = -14
	button.add_theme_stylebox_override("focus", mark)
	button.mouse_entered.connect(func():
		if not button.disabled:
			button.grab_focus())
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _title(parent: Control, text: String, font_size: int, spacing: int) -> void:
	var label := _label(parent, text, font_size, INK)
	var font := FontVariation.new()
	font.base_font = Serif
	font.spacing_glyph = spacing
	label.add_theme_font_override("font", font)
	var margin := StyleBoxEmpty.new()
	margin.content_margin_left = MARK
	label.add_theme_stylebox_override("normal", margin)


func _note(parent: Control, text: String) -> Label:
	var label := _label(parent, text, 25, MUTED)
	var margin := StyleBoxEmpty.new()
	margin.content_margin_left = MARK
	margin.content_margin_top = 8
	margin.content_margin_bottom = 8
	label.add_theme_stylebox_override("normal", margin)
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
