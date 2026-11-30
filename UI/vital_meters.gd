extends Control

const PANEL := Color("#130f15")
const OUTLINE := Color("#382d3b")
const TRACK := Color("#2b232e")
const VALUE_INK := Color("#eee4e6")
const HEALTH_INK := Color("#ed747e")
const SANITY_INK := Color("#bdabd8")
const CRITICAL_INK := Color("#ff5767")
const ROW_HEIGHT := 48.0
const ROW_GAP := 7.0
const NOTCH := 9.0

var health := 100
var sanity := 50.0
var digits := SystemFont.new()


func _ready() -> void:
	digits.font_names = PackedStringArray(["Consolas", "Liberation Mono", "monospace"])


func set_health(value: int) -> void:
	if health != value:
		health = value
		queue_redraw()


func set_sanity(value: float) -> void:
	var displayed := snappedf(value, 0.1)
	if sanity != displayed:
		sanity = displayed
		queue_redraw()


func _draw() -> void:
	_draw_meter(1.0, "HEALTH", "%d / 100" % health, health / 100.0, HEALTH_INK, health <= 25, false)
	_draw_meter(ROW_HEIGHT + ROW_GAP + 1.0, "SANITY", "%.1f / 100" % sanity, sanity / 100.0, SANITY_INK, sanity < 20.0, true)


func _draw_meter(y: float, title: String, value: String, fraction: float, accent: Color, critical: bool, eye: bool) -> void:
	var w := size.x - 2.0
	var edge := Color("#8c3345") if critical else OUTLINE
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
	_draw_icon(Vector2(20.0, y + 16.0), ink, eye)

	var track := Rect2(12.0, y + 31.0, w - 25.0, 7.0)
	draw_rect(track, TRACK)
	var fill_width := track.size.x * clampf(fraction, 0.0, 1.0)
	if fill_width > 0.0:
		draw_rect(Rect2(track.position, Vector2(fill_width, track.size.y)), ink.darkened(0.27))
		draw_line(track.position, track.position + Vector2(fill_width, 0.0), ink, 1.0)
	for index in range(1, 10):
		var tick := track.position + Vector2(track.size.x * index * 0.1, 4.0)
		draw_line(tick, tick + Vector2(0.0, 3.0), PANEL, 1.0)


func _draw_icon(center: Vector2, ink: Color, eye: bool) -> void:
	draw_set_transform(center)
	if eye:
		draw_polyline(PackedVector2Array([Vector2(-8, 0), Vector2(-4, -4), Vector2(4, -4),
			Vector2(8, 0), Vector2(4, 4), Vector2(-4, 4), Vector2(-8, 0)]), ink, 1.25, true)
		draw_line(Vector2(0, -2), Vector2(0, 2), ink, 1.5, true)
	else:
		draw_polyline(PackedVector2Array([Vector2(-8, 1), Vector2(-4, 1), Vector2(-1, -5),
			Vector2(2, 5), Vector2(5, -1), Vector2(9, -1)]), ink, 1.4, true)
	draw_set_transform(Vector2.ZERO)
