extends Control
## Health and sanity as two thin strokes in the corner, always on screen. Under water a third one shows the air.
## The picture itself shows the rest: see mental_health_blur.gdshader.

const HEALTH_INK := Color("#e9dfc9")
const SANITY_INK := Color("#9fb3c4")
const OXYGEN_INK := Color("#7dcdda")
const LOW_INK := Color("#d8483a")
const OUTLINE := Color(0, 0, 0, 0.55)
const LINE := Color(0.85, 0.80, 0.71, 0.32)
const MARGIN := Vector2(56, 40)
const ROW := 42.0
const LENGTH := 230.0
const LINE_START := 46.0

var health := 100
var health_fill := 100.0
var health_fill_tween: Tween
var sanity := 50.0
var oxygen := 100
var oxygen_visible := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = MARGIN.x
	offset_right = MARGIN.x + LINE_START + LENGTH
	offset_top = -MARGIN.y - ROW * 3.0
	offset_bottom = -MARGIN.y


func set_health(value: int, drowning := false) -> void:
	if health == value:
		return
	var animate_loss := drowning and value > 0 and value < health
	health = value
	if health_fill_tween:
		health_fill_tween.kill()
	if animate_loss:
		health_fill_tween = create_tween()
		health_fill_tween.tween_method(_set_health_fill, health_fill, float(health), 0.85)
		queue_redraw()
	else:
		_set_health_fill(float(health))


func _set_health_fill(value: float) -> void:
	health_fill = value
	queue_redraw()


func set_sanity(value: float) -> void:
	var displayed := snappedf(value, 0.1)
	if sanity != displayed:
		sanity = displayed
		queue_redraw()


func set_oxygen(value: float, submerged: bool) -> void:
	var displayed := ceili(value)
	if oxygen_visible != submerged or oxygen != displayed:
		oxygen_visible = submerged
		oxygen = displayed
		queue_redraw()


func _draw() -> void:
	var drowning := oxygen_visible and oxygen == 0
	_draw_stroke(2, health_fill, LOW_INK if health <= 25 or drowning else HEALTH_INK, _pulse_icon)
	_draw_stroke(1, sanity, LOW_INK if sanity < 20.0 else SANITY_INK, _eye_icon)
	if oxygen_visible:
		_draw_stroke(3, float(oxygen), LOW_INK if oxygen <= 20 else OXYGEN_INK, _bubbles_icon)


## `row` counts up from the bottom of the screen.
func _draw_stroke(row: int, value: float, ink: Color, icon: Callable) -> void:
	var y := size.y - row * ROW + ROW * 0.5
	for pass_index in 2:
		var tint := OUTLINE if pass_index == 0 else ink
		draw_set_transform(Vector2(15, y))
		icon.call(tint, 5.0 if pass_index == 0 else 2.0)
		draw_set_transform(Vector2(LINE_START, y))
		if pass_index == 0:
			draw_line(Vector2(0, 1), Vector2(LENGTH, -0.6), OUTLINE, 5.0, true)
			draw_line(Vector2(0, 1), Vector2(LENGTH, -0.6), LINE, 1.4, true)
		var reach := LENGTH * clampf(value / 100.0, 0.0, 1.0)
		if reach > 0.0:
			# Drawn like one pull of a pen: it rises a little in the middle.
			var stroke := PackedVector2Array([Vector2(0, 1.4), Vector2(reach * 0.5, -0.8), Vector2(reach, 0.2)])
			var width := 7.0 if pass_index == 0 else 4.2
			draw_polyline(stroke, tint, width, true)
			draw_circle(stroke[0], width * 0.5, tint, true, -1.0, true)
			draw_circle(stroke[2], width * 0.5, tint, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


func _pulse_icon(ink: Color, width: float) -> void:
	draw_polyline(PackedVector2Array([Vector2(-12, 1), Vector2(-6, 1), Vector2(-3, -7), Vector2(2, 8),
		Vector2(6, -2), Vector2(8, 1), Vector2(13, 1)]), ink, width, true)


func _eye_icon(ink: Color, width: float) -> void:
	var lid := PackedVector2Array()
	for step in 25:
		var turn := TAU * step / 24.0
		lid.append(Vector2(13.0 * cos(turn), 7.0 * sin(turn) * absf(sin(turn))))
	draw_polyline(lid, ink, width, true)
	draw_arc(Vector2.ZERO, 3.2, 0.0, TAU, 16, ink, width, true)


func _bubbles_icon(ink: Color, width: float) -> void:
	draw_arc(Vector2(-4, 3), 6.0, 0.0, TAU, 20, ink, width, true)
	draw_arc(Vector2(7, -5), 3.5, 0.0, TAU, 16, ink, width, true)
