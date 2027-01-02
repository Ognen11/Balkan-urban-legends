extends Node3D
## Handwritten notes along the route. Each one tells a piece of her story and one true thing about
## how she behaves, so reading them is worth the stop.

const Readable = preload("res://Models/DrekavacCamp/drekavacoldbigruin/scripts/palace_readable.gd")
const INTERIOR_LAYER := 1 << 17
const HOSPITAL_LAYER := 1 << 18
const PAPER_SIZE := Vector2(0.21, 0.29)

## at: where the paper touches its surface. out: the way it faces. up: the top edge of the page.
const NOTES := [
	{
		"name": "WaiterNote", "title": "Pinned by the door", "object": "the waiter's note",
		"at": Vector3(-25.2, 1.5, 52.22), "out": Vector3.FORWARD, "up": Vector3.UP, "layer": INTERIOR_LAYER,
		"text": "To whoever has the late shift.\n\nWhen you hear a record playing out in the street, stay in here and leave the lamps on. Eleven years I have worked these tables and she has never once come through our door. The motel is the same. I don't know why. I don't ask.\n\nOne gramophone sounds like any other. But when the song starts to drag and go sour, that is not a gramophone. That is her walking.\n\nIf you are caught outside, get into a car and keep still.\n\nMira",
	},
	{
		"name": "ShopLedger", "title": "Shop ledger", "object": "the ledger page",
		"at": Vector3(-76.8675, 1.113, 21.5625), "out": Vector3.UP, "up": Vector3.LEFT, "layer": INTERIOR_LAYER,
		"text": "Saturday. Nine bottles of plum brandy for the wedding. Paid in full by the bride herself. She was dancing while I counted the change.\n\nShe has put a gramophone in every flat that would take one. She wants the whole town to dance to the same song tonight, even the ones who were not invited.\n\nMonday. Six bottles came back unopened.\n\nThursday. Nobody has come to collect the gramophones. Nobody winds them.\n\nThey are still playing.",
	},
	{
		"name": "NightLog", "title": "Night nurse's log", "object": "the night log",
		"at": Vector3(-28.467, 1.1905, -46.0975), "out": Vector3.UP, "up": Vector3.FORWARD, "layer": HOSPITAL_LAYER,
		"text": "01:10  The new patient is at the window again. He says a woman is dancing in the car park.\n\n01:16  I looked. There is a woman dancing in the car park.\n\n01:24  He won't stop watching her. He says it only hurts a little to watch, and that it is much worse to turn around.\n\n01:25  He turned around to call me.\n\n01:26  The room is empty. The window is locked from the inside.\n\nHis name was on the patient list. Somebody has torn it in four. One piece went to the bathroom downstairs, to the mirror. One is upstairs with the girl we could not save. I am not going to look for the others.",
	},
	{
		"name": "BandLetter", "title": "Letter on the kafana wall", "object": "the letter",
		"at": Vector3(-15.0, 1.5, -79.33), "out": Vector3.BACK, "up": Vector3.UP, "layer": 1,
		"text": "We played the slow one twice, because the groom was late. Then we played it again, because he was not coming.\n\nShe never stopped. The guests went home and she danced. We put our instruments away and she danced, and the song kept going without us.\n\nI have thought about it every night since. We were not playing for her any more. All those gramophones were.\n\nIf somebody broke them, every last one, I think she would have to dance for herself. And then somebody could finally look at her and see who she was.\n\nForgive us. We should have stayed.",
	},
]


func populate(_city: Node3D) -> void:
	var paper := _paper_material()
	for entry: Dictionary in NOTES:
		var note := StaticBody3D.new()
		note.set_script(Readable)
		note.name = entry["name"]
		note.title = entry["title"]
		note.text = entry["text"]
		note.object_name = entry["object"]
		add_child(note)
		var out: Vector3 = entry["out"]
		var up: Vector3 = entry["up"]
		note.global_transform = Transform3D(Basis(up.cross(out), up, out), entry["at"] + out * 0.004)
		var sheet := MeshInstance3D.new()
		var page := QuadMesh.new()
		page.size = PAPER_SIZE
		page.material = paper
		sheet.mesh = page
		sheet.layers = entry["layer"]
		sheet.rotation.z = 0.06
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		note.add_child(sheet)
		var reach := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.34, 0.40, 0.05)
		reach.shape = box
		note.add_child(reach)


## A yellowed page with uneven lines of handwriting.
func _paper_material() -> StandardMaterial3D:
	var random := RandomNumberGenerator.new()
	random.seed = 1974
	var image := Image.create(128, 176, false, Image.FORMAT_RGB8)
	image.fill(Color(0.80, 0.74, 0.60))
	for y in 176:
		for x in 128:
			var stain := 0.05 * sin(x * 0.05 + 1.0) * sin(y * 0.04) + random.randf_range(-0.02, 0.02)
			image.set_pixel(x, y, Color(0.80 + stain, 0.74 + stain, 0.60 + stain * 1.3))
	for line in 13:
		var x := 14
		var last := 114 if line % 5 != 4 else random.randi_range(40, 80)
		while x < last:
			var word := random.randi_range(6, 20)
			for column in mini(word, last - x):
				var y := 18 + line * 11 + roundi(sin((x + column) * 1.3) * 1.4 + random.randf_range(-0.8, 0.8))
				image.set_pixel(x + column, y, Color(0.16, 0.15, 0.22))
				image.set_pixel(x + column, y + 1, Color(0.30, 0.28, 0.33))
			x += word + 5
	image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Just enough to catch the eye in an unlit room.
	material.emission_enabled = true
	material.emission_texture = material.albedo_texture
	material.emission_energy_multiplier = 0.10
	return material
