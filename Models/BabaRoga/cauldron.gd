@tool
extends StaticBody3D

const BUBBLE_COUNT := 12
const STEW_SURFACE := 1.24

@onready var hearth_light: OmniLight3D = $HearthLight

var bubbles: Array[MeshInstance3D] = []
var cycles: Array[Vector2] = []


func _ready() -> void:
	for mesh in $Model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			if material:
				material.vertex_color_use_as_albedo = true
	if Engine.is_editor_hint():
		set_process(false)
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 2137
	var bubble_mesh := SphereMesh.new()
	bubble_mesh.radius = 1.0
	bubble_mesh.height = 2.0
	bubble_mesh.rings = 6
	bubble_mesh.radial_segments = 10
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.55, 0.37, 0.13)
	skin.roughness = 0.29
	bubble_mesh.material = skin

	for i in BUBBLE_COUNT:
		var bubble := MeshInstance3D.new()
		bubble.mesh = bubble_mesh
		bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bubble.hide()
		add_child(bubble)
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(0.1, 0.71)
		bubble.position = Vector3(cos(angle) * radius, STEW_SURFACE, sin(angle) * radius)
		bubbles.append(bubble)
		cycles.append(Vector2(rng.randf_range(0.9, 2.6), rng.randf()))


func _process(_delta: float) -> void:
	var time := Time.get_ticks_msec() * 0.001
	hearth_light.light_energy = 1.65 + sin(time * 8.3) * 0.23 + sin(time * 17.4) * 0.16
	for i in bubbles.size():
		var cycle := cycles[i]
		var phase := fposmod(time / cycle.x + cycle.y, 1.0)
		var bubble := bubbles[i]
		bubble.visible = phase < 0.34
		if bubble.visible:
			var grow := smoothstep(0.0, 0.24, phase)
			var pop := 1.0 - smoothstep(0.24, 0.34, phase)
			var radius := (0.017 + cycle.y * 0.027) * grow * pop
			bubble.scale = Vector3(radius, radius * 0.67, radius)
			bubble.position.y = STEW_SURFACE - radius * 0.15
