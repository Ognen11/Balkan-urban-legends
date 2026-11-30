extends Control

const RASTER_SIZE := Vector2i(448, 260)
const INK := Color("#382818")
const RED := Color("#9b2120")
const PAPER := Color("#e4cca0")

var world_bounds: Rect2
var relief: ImageTexture
var landmarks: Array[Node3D] = []


func refresh(level: Node) -> bool:
	if level == null:
		return false
	var terrain := level.get_node_or_null("Terrain3D") as Terrain3D
	var house := level.get_node_or_null("BabaRogasHouse/Door") as Node3D
	var camp := level.get_node_or_null("Campsite") as Node3D
	var ritual := level.get_node_or_null("MountainEyeSocket") as Node3D
	var other := level.get_node_or_null("OtherMountainSummit") as Node3D
	var tallest := level.get_node_or_null("TallestMountainSummit") as Node3D
	if terrain == null or house == null or camp == null or ritual == null or other == null or tallest == null:
		return false
	landmarks = [house, camp, ritual, other, tallest]
	world_bounds = Rect2(_ground_position(house.global_position), Vector2.ZERO)
	for landmark in landmarks:
		world_bounds = world_bounds.expand(_ground_position(landmark.global_position))
	world_bounds = world_bounds.grow(23.0)
	var extent := world_bounds.size
	var aspect := float(RASTER_SIZE.x) / RASTER_SIZE.y
	extent.x = maxf(extent.x, extent.y * aspect)
	extent.y = maxf(extent.y, extent.x / aspect)
	world_bounds = Rect2(world_bounds.get_center() - extent * 0.5, extent)
	relief = _sample_terrain(terrain.data)
	queue_redraw()
	return true


func world_to_map(point: Vector3) -> Vector2:
	return (_ground_position(point) - world_bounds.position) / world_bounds.size * size


func _ground_position(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _sample_terrain(data: Terrain3DData) -> ImageTexture:
	var heights := PackedFloat32Array()
	heights.resize(RASTER_SIZE.x * RASTER_SIZE.y)
	var sample_size := world_bounds.size / Vector2(RASTER_SIZE)
	for y in RASTER_SIZE.y:
		for x in RASTER_SIZE.x:
			var point := world_bounds.position + Vector2(x + 0.5, y + 0.5) * sample_size
			var height := data.get_height(Vector3(point.x, 0.0, point.y))
			heights[y * RASTER_SIZE.x + x] = height if is_finite(height) else 0.0
	var image := Image.create_empty(RASTER_SIZE.x, RASTER_SIZE.y, false, Image.FORMAT_RGB8)
	var max_height := maxf(1.0, data.get_height_range().y)
	for y in RASTER_SIZE.y:
		for x in RASTER_SIZE.x:
			var index := y * RASTER_SIZE.x + x
			var height := heights[index]
			var west := heights[index - 1] if x > 0 else height
			var north := heights[index - RASTER_SIZE.x] if y > 0 else height
			var shade := clampf(height / max_height * 0.52 + (height - west + height - north) * 0.026, 0.0, 0.76)
			if floori(height / 4.0) > 0 and (floori(height / 4.0) != floori(west / 4.0) or floori(height / 4.0) != floori(north / 4.0)):
				shade += 0.17
			image.set_pixel(x, y, PAPER.lerp(INK, shade))
	return ImageTexture.create_from_image(image)


func _draw() -> void:
	if relief == null:
		return
	var frame := Rect2(Vector2.ZERO, size)
	draw_texture_rect(relief, frame, false)
	draw_rect(frame, INK, false, 2.0)
	var house := world_to_map(landmarks[0].global_position)
	var camp := world_to_map(landmarks[1].global_position)
	var ritual := world_to_map(landmarks[2].global_position)
	var other := world_to_map(landmarks[3].global_position)
	var tallest := world_to_map(landmarks[4].global_position)
	draw_colored_polygon(PackedVector2Array([house + Vector2(-8, 1), house + Vector2(0, -7),
		house + Vector2(8, 1), house + Vector2(5, 1), house + Vector2(5, 7), house + Vector2(-5, 7), house + Vector2(-5, 1)]), INK)
	_label_pin("Baba Roga's house", house + Vector2(13, -12))
	draw_colored_polygon(PackedVector2Array([camp + Vector2(-8, 6), camp + Vector2(0, -8), camp + Vector2(8, 6)]), INK)
	_label_pin("Campsite", camp + Vector2(13, -11))
	draw_line(ritual + Vector2(-8, -8), ritual + Vector2(8, 8), RED, 4.0, true)
	draw_line(ritual + Vector2(8, -8), ritual + Vector2(-8, 8), RED, 4.0, true)
	_label_pin("Ritual site", ritual + Vector2(13, -12))
	draw_circle(tallest, 4.0, INK)
	_label_pin("Tallest mountain", tallest + Vector2(-145, -29))
	draw_circle(other, 4.0, INK)
	var leader := other + Vector2(29, 14)
	draw_line(other, leader, INK, 1.5, true)
	_label_pin("Western summit", leader)
	var north := Vector2(size.x - 30, 23)
	draw_line(north + Vector2(0, 10), north + Vector2(0, -5), INK, 1.5)
	draw_line(north + Vector2(-4, 0), north + Vector2(0, -5), INK, 1.5)
	draw_line(north + Vector2(4, 0), north + Vector2(0, -5), INK, 1.5)
	draw_string(ThemeDB.fallback_font, north + Vector2(-6, 27), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)


func _label_pin(label: String, position_on_map: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var label_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var origin := Vector2(clampf(position_on_map.x, 5.0, size.x - label_width - 17.0),
		clampf(position_on_map.y, 5.0, size.y - 28.0))
	draw_rect(Rect2(origin, Vector2(label_width + 12.0, 23.0)), Color(PAPER, 0.92))
	draw_string(font, origin + Vector2(6, 17), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
