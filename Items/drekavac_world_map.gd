extends Control

const SURVEY := preload("res://Items/drekavac_world_map.png")
## The survey covers the playable area (WorldBounds) plus a strip of the impassable forest around it.
const WORLD_ORIGIN := Vector2(-651.0, -1070.0)
const WORLD_WIDTH := 1290.0
const INK := Color("#302c21")
const PAPER := Color("#f0dcaf")
const RED := Color("#882e24")
const LANDMARKS := {
	"Campside/stone_fire_pit_1k": "Old village",
	"DeadTreeTrunkExample": "Log crossing",
	"NorthLogCrossing": "North log crossing",
	"PalaceRuins": "Abandoned palace",
}
const LABEL_OFFSETS := {
	"Old village": Vector2(14, -19),
	"Log crossing": Vector2(16, 8),
	"North log crossing": Vector2(16, -30),
	"Abandoned palace": Vector2(16, -34),
}

var player: Node3D
var landmarks: Dictionary = {}
## Optional markers placed in the level (group "map_marker", Marker3D with meta "label").
## A marker with meta "hidden" = true is only drawn once AdventureInventory.world_flags has its
## "reveal_flag" set, e.g. the Forgotten Sanctuary on the mountain (revealed later by quests).
const MOUNTAIN_LABEL_OFFSETS := {
	"Forgotten sanctuary": Vector2(14, 6),
	"Hermit's shelter": Vector2(14, 8),
}


func refresh(level: Node, viewer: Node3D) -> void:
	player = viewer
	landmarks.clear()
	for path: String in LANDMARKS:
		var point := level.get_node_or_null(path) as Node3D
		if point:
			landmarks[LANDMARKS[path]] = point.global_position
	for marker in level.get_tree().get_nodes_in_group(&"map_marker"):
		var m := marker as Node3D
		if not m or not m.has_meta(&"label") or not level.is_ancestor_of(m):
			continue
		if m.get_meta(&"hidden", false) and not AdventureInventory.world_flags.get(m.get_meta(&"reveal_flag", ""), false):
			continue
		landmarks[String(m.get_meta(&"label"))] = m.global_position
	queue_redraw()


func _draw() -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	draw_texture_rect(SURVEY, bounds, false)
	draw_rect(bounds, INK, false, 2.0)
	var north := Vector2(size.x - 38.0, 46.0)
	_arrow(north, Vector2.UP, INK)
	draw_string(ThemeDB.fallback_font, north + Vector2(-7, -17), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, INK)
	var scale_start := Vector2(23.0, size.y - 25.0)
	var scale_end := scale_start + Vector2(size.x * 250.0 / WORLD_WIDTH, 0.0)
	draw_line(scale_start, scale_end, INK, 2.0, true)
	for end: Vector2 in [scale_start, scale_end]:
		draw_line(end - Vector2(0, 5), end + Vector2(0, 5), INK, 2.0, true)
	draw_string(ThemeDB.fallback_font, scale_start - Vector2(0, 9), "250 m", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, INK)
	for label: String in landmarks:
		var pin := _plot(landmarks[label])
		var label_offset: Vector2 = LABEL_OFFSETS.get(label, MOUNTAIN_LABEL_OFFSETS.get(label, Vector2(-126, 12)))
		draw_circle(pin, 5.0, INK, true, -1.0, true)
		_label_pin(label, pin, label_offset)
	if is_instance_valid(player):
		var direction := -player.global_basis.z
		var point := _plot(player.global_position)
		_arrow(Vector2(clampf(point.x, 13, size.x - 13), clampf(point.y, 13, size.y - 13)),
			Vector2(direction.x, direction.z).normalized(), RED)


func _plot(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.z) - WORLD_ORIGIN) / WORLD_WIDTH * size


func _arrow(point: Vector2, facing: Vector2, tint: Color) -> void:
	var side := facing.orthogonal()
	var tip := point + facing * 12.0
	var tail := point - facing * 8.0
	var shape := PackedVector2Array([tip, tail + side * 7.0, point - facing * 3.0, tail - side * 7.0])
	draw_colored_polygon(shape, tint)
	draw_polyline(PackedVector2Array([shape[0], shape[1], shape[2], shape[3], shape[0]]), PAPER, 1.5, true)


func _label_pin(label: String, point: Vector2, offset: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17).x + 14.0
	var origin := point + offset
	origin.x = clampf(origin.x, 6.0, size.x - width - 6.0)
	origin.y = clampf(origin.y, 6.0, size.y - 30.0)
	draw_line(point, Vector2(clampf(point.x, origin.x, origin.x + width), origin.y + 12.0), INK, 1.3, true)
	draw_rect(Rect2(origin, Vector2(width, 24.0)), PAPER)
	draw_string(font, origin + Vector2(7, 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 17, INK)
