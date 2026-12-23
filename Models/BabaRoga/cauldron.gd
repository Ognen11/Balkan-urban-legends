@tool
extends StaticBody3D

const BUBBLE_COUNT := 12
const STEW_SURFACE := 1.24

## The level puts the woods on this layer, so that lamps indoors can leave them out of their shadows.
## Such a lamp would otherwise redraw every tree near the house each time something moves beside it.
const WOODS_LAYER := 1 << 15

@onready var hearth_light: OmniLight3D = $HearthLight
@onready var spoon: Node3D = $StirringSpoon
@onready var spoon_handle: MeshInstance3D = $StirringSpoon/Handle
@onready var resting_ladle := $Model.find_child("Old beech ladle", true, false) as MeshInstance3D
@onready var broth_material := $Broth.get_active_material(0) as ShaderMaterial

var bubbles: Array[MeshInstance3D] = []
var cycles: Array[Vector2] = []
var stir_strength := 0.0


func _ready() -> void:
	hearth_light.shadow_caster_mask &= ~WOODS_LAYER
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


func stir_point(angle: float) -> Vector3:
	return to_global(Vector3(cos(angle) * 0.18, STEW_SURFACE - 0.025, sin(angle) * 0.18))


func stir(grip: Vector3, tip: Vector3) -> void:
	var handle_direction := tip.direction_to(grip)
	var handle_length := tip.distance_to(grip)
	spoon.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, handle_direction)), tip)
	spoon_handle.position.y = handle_length * 0.5
	spoon_handle.scale.y = handle_length
	if resting_ladle:
		resting_ladle.hide()
	spoon.show()
	stir_strength = 1.0
	var surface := to_local(tip)
	broth_material.set_shader_parameter("stir_position", Vector2(surface.x, surface.z))


func stop_stirring() -> void:
	spoon.hide()
	if resting_ladle:
		resting_ladle.show()


func _process(delta: float) -> void:
	var time := Time.get_ticks_msec() * 0.001
	hearth_light.light_energy = 1.65 + sin(time * 8.3) * 0.23 + sin(time * 17.4) * 0.16
	if stir_strength > 0.0:
		if not spoon.visible:
			stir_strength = move_toward(stir_strength, 0.0, delta * 0.75)
		broth_material.set_shader_parameter("stir_strength", stir_strength)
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
