extends RefCounted
## A chapter checkpoint has two slots. Only the older slot is overwritten.

const VERSION := 1
const MAX_BYTES := 8 * 1024 * 1024
const MAX_PHOTO_SIDE := 2048
const CHAPTERS := {
	"res://baba_roga.tscn": "baba_roga",
	"res://Drekavac.tscn": "drekavac",
	"res://SerbianDancingLady.tscn": "serbian_dancing_lady",
}
const SLOT_COUNT := 15

var directory := "user://"


func load_chapter(chapter: String) -> Dictionary:
	var newest := _newest(chapter)
	return newest.get("state", {})


func save_chapter(chapter: String, snapshot: Dictionary) -> Error:
	if not CHAPTERS.has(chapter):
		return ERR_INVALID_PARAMETER
	var state := snapshot.duplicate(true)
	if state.get("slots") is not Array:
		return ERR_INVALID_DATA
	for entry: Dictionary in state["slots"]:
		entry.erase("source")
		var photo := entry.get("photo") as Texture2D
		entry.erase("photo")
		if photo:
			var image := photo.get_image()
			if not image or image.is_empty() or image.get_width() > MAX_PHOTO_SIDE or image.get_height() > MAX_PHOTO_SIDE:
				return ERR_INVALID_DATA
			entry["photo_png"] = image.save_png_to_buffer()
	if not _valid_state(state):
		return ERR_INVALID_DATA
	var previous := _newest(chapter)
	var slot := 1 - int(previous.get("slot", 1))
	var payload := {"version": VERSION, "sequence": int(previous.get("sequence", 0)) + 1, "state": state}
	var bytes := var_to_bytes(payload)
	if bytes.size() + 32 > MAX_BYTES:
		return ERR_OUT_OF_MEMORY
	var file := FileAccess.open(_path(chapter, slot), FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var written := file.store_buffer(_digest(bytes)) and file.store_buffer(bytes)
	file.flush()
	var result := file.get_error()
	file.close()
	return result if written else ERR_FILE_CANT_WRITE


func _newest(chapter: String) -> Dictionary:
	if not CHAPTERS.has(chapter):
		return {}
	var first := _read(_path(chapter, 0))
	var second := _read(_path(chapter, 1))
	if not second.is_empty() and int(second["sequence"]) >= int(first.get("sequence", 0)):
		second["slot"] = 1
		return second
	if not first.is_empty():
		first["slot"] = 0
	return first


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}
	var length := file.get_length()
	if length < 36 or length > MAX_BYTES:
		return {}
	var digest := file.get_buffer(32)
	var bytes := file.get_buffer(length - 32)
	if bytes.size() != length - 32 or digest != _digest(bytes):
		return {}
	var payload: Variant = bytes_to_var(bytes)
	if payload is not Dictionary or payload.get("version") != VERSION:
		return {}
	if payload.get("sequence") is not int or payload["sequence"] < 1 or payload["sequence"] >= 0x7FFFFFFF:
		return {}
	var state: Variant = payload.get("state")
	if state is not Dictionary or not _valid_state(state):
		return {}
	for entry: Dictionary in state["slots"]:
		if entry.has("photo_png"):
			var image := Image.new()
			if image.load_png_from_buffer(entry["photo_png"]) != OK:
				return {}
			entry["photo"] = ImageTexture.create_from_image(image)
			entry.erase("photo_png")
		if not entry.is_empty():
			entry["source"] = null
	return payload


func _valid_state(state: Dictionary) -> bool:
	var entries: Variant = state.get("slots")
	if entries is not Array or entries.size() != SLOT_COUNT:
		return false
	for entry: Variant in entries:
		if entry is not Dictionary or not _valid_item(entry):
			return false
	for field in ["collected", "quests", "unlocked_doors"]:
		var flags: Variant = state.get(field)
		if flags is not Dictionary or flags.size() > 1024:
			return false
		for key: Variant in flags:
			if not _text(key, 512) or flags[key] != true:
				return false
	for field in ["has_flashlight", "blinded", "defeated"]:
		if state.get(field) is not bool:
			return false
	if state.get("has_headlamp", false) is not bool:
		return false
	var equipped: Variant = state.get("equipped")
	var charge: Variant = state.get("charge")
	var drop: Variant = state.get("drop_position")
	return (equipped is int and equipped >= -1 and equipped < SLOT_COUNT
		and (equipped == -1 or not entries[equipped].is_empty())
		and (charge is float or charge is int) and is_finite(charge) and charge >= 0.0 and charge <= 100.0
		and drop is Vector3 and drop.is_finite())


func _valid_item(entry: Dictionary) -> bool:
	if entry.is_empty():
		return true
	var count: Variant = entry.get("count")
	if not _text(entry.get("id"), 96) or not _text(entry.get("name"), 160) or not _text(entry.get("key"), 512):
		return false
	if count is not int or count < 1 or count > 1000 or entry.has("source") or entry.has("photo"):
		return false
	var png: Variant = entry.get("photo_png")
	if StringName(entry["id"]) != &"baba_roga_photo":
		return png == null
	if png is not PackedByteArray or png.size() < 24:
		return false
	# Validate the PNG dimensions before decoding a save from disk.
	for offset: int in [16, 20]:
		var side := (int(png[offset]) << 24) | (int(png[offset + 1]) << 16) | (int(png[offset + 2]) << 8) | int(png[offset + 3])
		if side < 1 or side > MAX_PHOTO_SIDE:
			return false
	return true


func _text(value: Variant, max_length: int) -> bool:
	return (value is String or value is StringName) and str(value).length() <= max_length


func _path(chapter: String, slot: int) -> String:
	return directory.path_join("checkpoint_%s_%d.save" % [CHAPTERS[chapter], slot])


func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()
