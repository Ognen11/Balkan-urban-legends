extends Node3D
## Editor helper: renders review shots of the baked bus station lot on its own.
##   godot --path . res://tests/render_bus_lot.tscn -- --out=C:/path/prefix
## Writes <prefix>_wide.png, <prefix>_kiosk.png, <prefix>_shelter.png and quits.

const LOT := "res://Models/SerbianDancingLady/Landmarks/BusStationLot.tscn"
const SHOTS := {
	"wide": [Vector3(-15.5, 3.6, 5.5), Vector3(-4.0, 1.0, -3.0)],
	"kiosk": [Vector3(-11.2, 2.0, 2.6), Vector3(-9.0, 1.4, -2.4)],
	"shelter": [Vector3(2.2, 2.0, 3.6), Vector3(0.0, 1.5, -3.0)],
}


func _ready() -> void:
	var out := "user://bus_lot"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	get_window().size = Vector2i(1600, 900)
	var lot: Node3D = load(LOT).instantiate()
	add_child(lot)
	lot.transform = Transform3D.IDENTITY
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.16, 0.16, 0.15)
	ground.material_override = gm
	add_child(ground)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.34, 0.37)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.64)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(0.85, 0.88, 1.0)
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 62
	add_child(cam)
	cam.make_current()
	for key in SHOTS:
		cam.look_at_from_position(SHOTS[key][0], SHOTS[key][1])
		for i in 12:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%s.png" % [out, key])
		print("SHOT ", key)
	get_tree().quit()
