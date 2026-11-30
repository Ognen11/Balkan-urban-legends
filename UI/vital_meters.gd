extends Control

const PANEL := Color("#0d0d0d")
const OUTLINE := Color("#626262")
const TRACK := Color("#333333")
const VALUE_INK := Color("#e8e8e8")
const HEALTH_INK := Color("#eeeeee")
const SANITY_INK := Color("#cccccc")
const OXYGEN_INK := Color("#7dcdda")
const CRITICAL_INK := Color.WHITE
const ROW_HEIGHT := 48.0
const ROW_GAP := 7.0
const NOTCH := 9.0
const WIDTH := 280.0
const MARGIN := 24.0

enum MeterIcon { HEARTBEAT, EYE, BUBBLES }

var health := 100
var health_fill := 100.0
var health_fill_tween: Tween
var sanity := 50.0
var oxygen := 100
var oxygen_visible := false
var digits := SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -MARGIN - WIDTH
	offset_right = -MARGIN
	offset_bottom = -MARGIN
	_fit_rows()
	digits.font_names = PackedStringArray(["Consolas", "Liberation Mono", "monospace"])


func _fit_rows() -> void:
	var rows := 3 if oxygen_visible else 2
	offset_top = -MARGIN - rows * ROW_HEIGHT - (rows - 1) * ROW_GAP - 3.0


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
		_fit_rows()
		queue_redraw()


func _draw() -> void:
	var health_critical := health <= 25 or (oxygen_visible and oxygen == 0)
	_draw_meter(1.0, "HEALTH", "%d / 100" % health, health_fill / 100.0, HEALTH_INK, health_critical, MeterIcon.HEARTBEAT)
	_draw_meter(ROW_HEIGHT + ROW_GAP + 1.0, "SANITY", "%.1f / 100" % sanity, sanity / 100.0, SANITY_INK, sanity < 20.0, MeterIcon.EYE)
	if oxygen_visible:
		_draw_meter(2.0 * (ROW_HEIGHT + ROW_GAP) + 1.0, "OXYGEN", "%d / 100" % oxygen,
			oxygen / 100.0, OXYGEN_INK, oxygen <= 20, MeterIcon.BUBBLES)


func _draw_meter(y: float, title: String, value: String, fraction: float, accent: Color, critical: bool, icon: MeterIcon) -> void:
	var w := size.x - 2.0
	var edge := CRITICAL_INK if critical else OUTLINE
	var ink := CRITICAL_INK if critical else accent
	var outline := PackedVector2Array([
		Vector2(1.0, y), Vector2(w - NOTCH, y), Vector2(w, y + NOTCH),
		Vector2(w, y + ROW_HEIGHT), Vector2(1.0, y + ROW_HEIGHT), Vector2(1.0, y),
	])
	draw_colored_polygon(outline.slice(0, -1), PANEL)
	draw_polyline(outline, edge, 1.0, true)
	draw_line(Vector2(2.0, y + 1.0), Vector2(2.0, y + ROW_HEIGHT - 1.0), ink.darkened(0.13), 2.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(36.0, y + 21.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, accent)
	var value_width := digits.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(digits, Vector2(w - 13.0 - value_width, y + 21.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink if critical else VALUE_INK)
	_draw_icon(Vector2(20.0, y + 16.0), ink, icon)

	var track := Rect2(12.0, y + 31.0, w - 25.0, 7.0)
	draw_rect(track, TRACK)
	var fill_width := track.size.x * clampf(fraction, 0.0, 1.0)
	if fill_width > 0.0:
		draw_rect(Rect2(track.position, Vector2(fill_width, track.size.y)), ink.darkened(0.27))
		draw_line(track.position, track.position + Vector2(fill_width, 0.0), ink, 1.0)
	for index in range(1, 10):
		var tick := track.position + Vector2(track.size.x * index * 0.1, 4.0)
		draw_line(tick, tick + Vector2(0.0, 3.0), PANEL, 1.0)


func _draw_icon(center: Vector2, ink: Color, icon: MeterIcon) -> void:
	draw_set_transform(center)
	if icon == MeterIcon.EYE:
		draw_polyline(PackedVector2Array([Vector2(-8, 0), Vector2(-4, -4), Vector2(4, -4),
			Vector2(8, 0), Vector2(4, 4), Vector2(-4, 4), Vector2(-8, 0)]), ink, 1.25, true)
		draw_line(Vector2(0, -2), Vector2(0, 2), ink, 1.5, true)
	elif icon == MeterIcon.BUBBLES:
		draw_arc(Vector2(-3, 2), 4.0, 0.0, TAU, 16, ink, 1.25, true)
		draw_arc(Vector2(4, -3), 2.5, 0.0, TAU, 12, ink, 1.25, true)
	else:
		draw_polyline(PackedVector2Array([Vector2(-8, 1), Vector2(-4, 1), Vector2(-1, -5),
			Vector2(2, 5), Vector2(5, -1), Vector2(9, -1)]), ink, 1.4, true)
	draw_set_transform(Vector2.ZERO)
