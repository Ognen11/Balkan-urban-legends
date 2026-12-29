extends SceneTree
## Pictures for the inventory of the items whose look is made in Godot (shaders, scenes), on a clear background.
## The other items come from item_icons.py. See README.md in this folder. Needs a window, not --headless.

const SIDE := 512
## scene, part of it (or ""), turn in degrees, how much of the picture it fills
const ITEMS := {
	"drekavac_cross": ["res://Items/metal_cross.tscn", "", Vector3(0, 0, 12), 0.94],
	"flashlight": ["res://Models/Flashlight/hand_flashlight.glb", "", Vector3(20, 65, -35), 0.94],
	"baba_roga_eye": ["res://Items/baba_roga_eye_model.tscn", "", Vector3(0, 0, 0), 0.62],
	"drekavac_blood": ["res://Models/DrekavacCamp/drekavacoldbigruin/quest_items/drekavac_blood_vial.tscn", "Model", Vector3(0, 0, -16), 0.88],
	"patient_list": ["res://Models/Buildings/Hospital/PatientPieces/torn_list.tscn", "", Vector3(90, 0, 6), 0.9],
	"family_pipe": ["res://KarakundzulaVillage/Items/family_pipe.tscn", "", Vector3(0, 0, 15), 0.92],
	"red_scarf": ["res://KarakundzulaVillage/Items/red_scarf.tscn", "", Vector3(60, 0, 0), 0.9],
	"church_bell": ["res://KarakundzulaVillage/Items/church_bell.tscn", "", Vector3(0, 0, -15), 0.92],
	"wooden_horse": ["res://KarakundzulaVillage/Items/wooden_horse.tscn", "", Vector3(0, 20, 0), 0.9],
}


func _initialize() -> void:
	_draw_all()


func _draw_all() -> void:
	await process_frame
	var view := SubViewport.new()
	view.size = Vector2i(SIDE, SIDE)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var surroundings := WorldEnvironment.new()
	surroundings.environment = Environment.new()
	surroundings.environment.background_mode = Environment.BG_COLOR
	surroundings.environment.background_color = Color.TRANSPARENT
	surroundings.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surroundings.environment.ambient_light_color = Color("b9bccb")
	surroundings.environment.ambient_light_energy = 0.35
	surroundings.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	view.add_child(surroundings)
	_light(view, Vector3(-4, 4, 4.5), Color("ffcf9e"), 1.5)
	_light(view, Vector3(4, 1, 4), Color("bfd2ff"), 0.5)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	camera.position.z = 10.0
	view.add_child(camera)
	for item: String in ITEMS:
		var entry: Array = ITEMS[item]
		var scene: Node = load(entry[0]).instantiate()
		var model: Node3D = scene
		if entry[1] != "":
			model = scene.get_node(entry[1])
			scene.remove_child(model)
			scene.free()
		var turn := Node3D.new()
		turn.rotation_order = EULER_ORDER_ZXY  # spin, then tilt, then roll
		turn.rotation_degrees = entry[2]
		var fit := Node3D.new()
		view.add_child(fit)
		fit.add_child(turn)
		turn.add_child(model)
		var box := AABB()
		var first := true
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false) + ([model] if model is MeshInstance3D else []):
			if not mesh.is_visible_in_tree():
				continue
			var part := mesh.global_transform * mesh.get_aabb()
			box = part if first else box.merge(part)
			first = false
		var size: float = entry[3] / maxf(box.size.x, box.size.y)
		fit.scale = Vector3.ONE * size
		fit.position = -box.get_center() * size
		for frame in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		picture.convert(Image.FORMAT_RGBA8)
		picture.save_png("res://Items/Icons/%s.png" % item)
		print(item, " ", box.size)
		fit.free()
	quit()


func _light(view: Node, from: Vector3, color: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	view.add_child(light)
	light.look_at_from_position(from, Vector3.ZERO)
