extends Node
## Hold-to-interact for the ritual (placing the cross, pouring the blood, waking a guardian).
## The player's existing interaction ray starts it (interact() on the target); holding the
## Interact key keeps it going. Progress is kept when the key is released or the creature knocks
## the player down, so an interrupted action never starts from zero again.
## Targets implement: on_channel_progress(p: float), on_channel_paused(), on_channel_completed(player).

signal started(target: Node)
signal paused(target: Node)
signal completed(target: Node)

const NEWSREADER := preload("res://UI/Fonts/Newsreader.ttf")
## A paused action starts to slip back only after this long, and never below the last quarter it reached.
const DECAY_DELAY := 2.5
const DECAY_RATE := 0.06

var player: CharacterBody3D
var active_target: Node
var _duration := 1.0
var _range := 2.7
var _anchor: Node3D
var _label_text := ""
var _progress: Dictionary = {}  # target -> float
var _floor: Dictionary = {}     # target -> float (progress never decays below this)
var _idle: Dictionary = {}      # target -> seconds since last progress
var _hud: CanvasLayer
var _bar: ProgressBar
var _label: Label
var _hud_alpha := 0.0


func _ready() -> void:
	_build_hud()


func progress_of(target: Node) -> float:
	return _progress.get(target, 0.0)


func reset(target: Node) -> void:
	_progress.erase(target)
	_floor.erase(target)
	_idle.erase(target)


func is_channeling() -> bool:
	return is_instance_valid(active_target)


func begin(target: Node, who: CharacterBody3D, duration: float, label: String, anchor: Node3D, reach := 2.7) -> void:
	if is_instance_valid(active_target) and active_target != target:
		_pause()
	player = who
	active_target = target
	_duration = maxf(0.1, duration)
	_label_text = label
	_anchor = anchor
	_range = reach
	_idle[target] = 0.0
	started.emit(target)


## The creature reached the player: the action stops and loses half of what was done (never below its floor).
func interrupt() -> void:
	if not is_instance_valid(active_target):
		return
	var t := active_target
	_progress[t] = maxf(_floor.get(t, 0.0), _progress.get(t, 0.0) * 0.5)
	_pause()
	if t.has_method("on_channel_progress"):
		t.on_channel_progress(_progress[t])


func cancel() -> void:
	if is_instance_valid(active_target):
		_pause()


func _pause() -> void:
	var t := active_target
	active_target = null
	if is_instance_valid(t):
		_idle[t] = 0.0
		if t.has_method("on_channel_paused"):
			t.on_channel_paused()
		paused.emit(t)


func _process(delta: float) -> void:
	_decay(delta)
	var show := false
	if is_instance_valid(active_target):
		var t := active_target
		var holding := Input.is_action_pressed(&"interact")
		var available: bool = is_instance_valid(player) and player.is_gameplay_input_available()
		var near := false
		if is_instance_valid(_anchor) and is_instance_valid(player):
			var off := player.global_position - _anchor.global_position
			near = Vector2(off.x, off.z).length() <= _range and absf(off.y) < 3.0
		if not holding or not available or not near:
			_pause()
		else:
			var p: float = minf(1.0, _progress.get(t, 0.0) + delta / _duration)
			_progress[t] = p
			_floor[t] = floorf(p * 4.0) / 4.0
			_idle[t] = 0.0
			if t.has_method("on_channel_progress"):
				t.on_channel_progress(p)
			show = true
			_bar.value = p
			_label.text = _label_text
			if p >= 1.0:
				active_target = null
				_progress.erase(t)
				_floor.erase(t)
				completed.emit(t)
				if t.has_method("on_channel_completed"):
					t.on_channel_completed(player)
	_hud_alpha = move_toward(_hud_alpha, 1.0 if show else 0.0, delta * (6.0 if show else 2.5))
	_hud.visible = _hud_alpha > 0.01
	(_hud.get_child(0) as Control).modulate.a = _hud_alpha


func _decay(delta: float) -> void:
	for t in _progress.keys():
		if t == active_target:
			continue
		if not is_instance_valid(t):
			_progress.erase(t)
			continue
		_idle[t] = _idle.get(t, 0.0) + delta
		if _idle[t] > DECAY_DELAY:
			var p: float = maxf(_floor.get(t, 0.0), _progress[t] - DECAY_RATE * delta)
			if p != _progress[t]:
				_progress[t] = p
				if t.has_method("on_channel_progress"):
					t.on_channel_progress(p)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "RitualChannelHUD"
	_hud.layer = 4
	add_child(_hud)
	var root := VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 6)
	_hud.add_child(root)
	root.set_anchor_and_offset(SIDE_LEFT, 0.5, -170)
	root.set_anchor_and_offset(SIDE_RIGHT, 0.5, 170)
	root.set_anchor_and_offset(SIDE_TOP, 1.0, -260)
	root.set_anchor_and_offset(SIDE_BOTTOM, 1.0, -210)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font", NEWSREADER)
	_label.add_theme_font_size_override("font_size", 19)
	_label.add_theme_color_override("font_color", Color(0.86, 0.8, 0.7))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(_label)
	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(340, 7)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.04, 0.035, 0.03, 0.7)
	back.border_color = Color(0.55, 0.47, 0.37, 0.6)
	back.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.48, 0.1, 0.08, 0.95)
	_bar.add_theme_stylebox_override("background", back)
	_bar.add_theme_stylebox_override("fill", fill)
	root.add_child(_bar)
	_hud.visible = false
