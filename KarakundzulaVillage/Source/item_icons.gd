extends SceneTree
## Photographs the four things for the inventory: godot --path . -s res://KarakundzulaVillage/Source/item_icons.gd (needs a window)

const HOME := "res://KarakundzulaVillage/Items/"
const VIEWS := {"family_pipe": Vector3(0.15, 0.55, 1), "red_scarf": Vector3(0.3, 0.75, 1), "wooden_horse": Vector3(0.35, 0.25, 1), "church_bell": Vector3(0.2, 0.25, 1)}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for thing: String in VIEWS:
		var view := SubViewport.new()
		view.size = Vector2i(256, 256)
		view.transparent_bg = true
		view.own_world_3d = true
		view.msaa_3d = Viewport.MSAA_8X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		var model: Node3D = load(HOME + thing + ".tscn").instantiate()
		view.add_child(model)
		var world := WorldEnvironment.new()
		world.environment = Environment.new()
		world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		world.environment.ambient_light_color = Color.WHITE
		world.environment.ambient_light_energy = 0.9
		view.add_child(world)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, 35, 0)
		sun.light_energy = 1.8
		view.add_child(sun)
		var box: AABB = model.get_node("Mesh").mesh.get_aabb()
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = maxf(box.size.x, box.size.y * 1.05) * 1.12
		view.add_child(camera)
		camera.look_at_from_position(box.get_center() + VIEWS[thing].normalized(), box.get_center())
		for i in 6:
			await process_frame
		view.get_texture().get_image().save_png(HOME + thing + "_icon.png")
		view.queue_free()
	quit()
