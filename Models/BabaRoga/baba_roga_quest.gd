extends Node3D
## Keeps the Baba Roga chapter readable and fair: the objective on screen, checkpoints, and cover in
## the two places that had none (the ground floor and the long trail to the campsite).

const ChapterCheckpoint = preload("res://Items/chapter_checkpoint.gd")
const Crate := preload("res://Models/Hiding/photo_crate.tscn")
const Cabinet := preload("res://Models/Hiding/clothing_cabinet.tscn")
const PHOTO_SIDE := 512
## Where a retry can start, after the summit: the campsite trail, the trail above the yard, and the
## path up to the ritual hollow. Only the ground position and facing matter here.
const ANCHORS := [
	[Vector3(-35.0, 0.0, 9.0), 0.0],
	[Vector3(-38.0, 0.0, -29.0), 0.0],
	[Vector3(-106.5, 0.0, -17.6), 0.45],
]
const TRAIL_CRATES := [
	[Vector3(-41.2, 0.0, -20.5), 1.2],
	[Vector3(-32.4, 0.0, 1.5), -1.3],
]
## In the house's own space, against the front wall of the parlor.
const PARLOR_CABINET := Vector3(7.75, 0.75, 7.18)
const HINTS := {
	&"lighter": "Hint: Look around the campsite below the hill",
	&"salt_jar": "Hint: She keeps her jars down in the cellar",
	&"cake_note": "Hint: The birthday cake is upstairs",
	&"baba_roga_photo": "Hint: She stirs her pot in the cellar. Hide in the crate and take her picture",
}

var _level: Node3D
var _player: CharacterBody3D
var _checkpoint: ChapterCheckpoint
var _recesses: Array[Node] = []
var _tick := 0.0


func setup(level: Node3D, player: CharacterBody3D) -> void:
	_level = level
	_player = player
	_add_cover()
	var anchors: Array[Transform3D] = [player.global_transform]
	for anchor: Array in ANCHORS:
		var point := _on_terrain(anchor[0]) + Vector3.UP * 1.06
		anchors.append(Transform3D(Basis(Vector3.UP, anchor[1]), point))
	_checkpoint = ChapterCheckpoint.new()
	_checkpoint.name = "ChapterCheckpoint"
	add_child(_checkpoint)
	_checkpoint.setup(player, "baba_roga", anchors)
	var socket := level.get_node_or_null(^"MountainEyeSocket")
	if socket:
		_recesses = socket.recesses
	for recess in _recesses:
		_restore_offering(recess)
		recess.placed.connect(_on_offering_placed.bind(recess))
	AdventureInventory.item_added.connect(_on_item_added)


func resumed() -> bool:
	return _checkpoint.resumed


func _on_terrain(point: Vector3) -> Vector3:
	var terrain := _level.get_node_or_null(^"Terrain3D") as Terrain3D
	var height := terrain.data.get_height(point) if terrain else NAN
	return Vector3(point.x, height if is_finite(height) else point.y, point.z)


func _add_cover() -> void:
	for index in TRAIL_CRATES.size():
		var crate := Crate.instantiate() as Node3D
		crate.name = "TrailCrate%d" % (index + 1)
		add_child(crate)
		crate.global_position = _on_terrain(TRAIL_CRATES[index][0]) - Vector3.UP * 0.04
		crate.rotation.y = TRAIL_CRATES[index][1]
	var cabinet := Cabinet.instantiate() as Node3D
	cabinet.name = "ParlorCabinet"
	add_child(cabinet)
	cabinet.global_position = _level.house.to_global(PARLOR_CABINET)
	cabinet.rotation.y = PI


func _on_item_added(item: StringName) -> void:
	if item in [&"flashlight", &"field_scroll", &"house_key", &"baba_roga_eye"] or AdventureInventory.SCROLL_QUESTS.has(item):
		_checkpoint.request()


func _on_offering_placed(recess: Node) -> void:
	var record: Variant = true
	var photo: Texture2D = recess.placed_photo() if recess.item_id == AdventureInventory.PHOTO_QUEST else null
	if photo:
		var image := photo.get_image()
		var shrink := minf(1.0, float(PHOTO_SIDE) / maxi(image.get_width(), image.get_height()))
		if image.is_compressed():
			image.decompress()
		image.resize(maxi(1, int(image.get_width() * shrink)), maxi(1, int(image.get_height() * shrink)))
		record = image.save_jpg_to_buffer(0.85)
	_checkpoint.mark("offering/%s" % recess.name, record)
	_checkpoint.request()


func _restore_offering(recess: Node) -> void:
	var record: Variant = _checkpoint.marked("offering/%s" % recess.name)
	if record is PackedByteArray:
		var image := Image.new()
		recess.restore(ImageTexture.create_from_image(image) if image.load_jpg_from_buffer(record) == OK else null)
	elif record:
		recess.restore()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.4
		_update_objective()


func _update_objective() -> void:
	if not _player.has_inventory_item(&"flashlight"):
		_player.set_objective_text("Open the chest", -1.0, "Hint: Your flashlight is inside")
		return
	var found := 0
	var next := &""
	for quest: StringName in HINTS:
		if AdventureInventory.quest_complete(quest):
			found += 1
		elif next.is_empty():
			next = quest
	if not next.is_empty():
		var hint: String = HINTS[next]
		if next != &"lighter" and _level.front_door.locked:
			hint = "Hint: Her door is locked. Search the well in the yard"
			if AdventureInventory.find(&"house_key") >= 0:
				hint = "Hint: Use the key on her front door"
		_player.set_objective_text("Offerings found: %d/%d" % [found, HINTS.size()], float(found) / HINTS.size(), hint)
		return
	var placed := 0
	for recess in _recesses:
		placed += int(recess.filled)
	if placed < _recesses.size():
		_player.set_objective_text("Offerings placed: %d/%d" % [placed, _recesses.size()], float(placed) / _recesses.size(),
			"Hint: The ritual site is marked on your scroll")
	else:
		_player.set_objective_text("Enter the ritual hollow")
