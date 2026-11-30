extends Node3D

const Arm := preload("res://Models/Player/Emotes/first_person_arm.gd")
const PAGE_SIZE := Vector2(0.62, 0.517)
const LOWERED := Vector3(0.03, -0.51, -0.79)
const READING := Vector3(0, -0.04, -0.71)
const PAPER_GRIP := [
	Vector3(0.48, 0.56, 0.36),
	Vector3(0.44, 0.64, 0.37),
	Vector3(0.41, 0.67, 0.37),
	Vector3(0.35, 0.55, 0.32),
	Vector3(0.48, 0.36, 0.21),
]

var page: SubViewport
var wrists: Array[Node3D] = []
var sleeves: Array[MeshInstance3D] = []


func _ready() -> void:
	position = LOWERED
	set_process(false)
	page = SubViewport.new()
	page.name = "Page"
	page.size = Vector2i(960, 800)
	page.disable_3d = true
	page.world_2d = World2D.new()
	page.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(page)

	var parchment := QuadMesh.new()
	parchment.size = PAGE_SIZE
	var print_material := _material(Color.WHITE)
	print_material.albedo_texture = page.get_texture()
	_add_mesh(parchment, print_material, Vector3.ZERO)

	var paper := CylinderMesh.new()
	paper.top_radius = 0.024
	paper.bottom_radius = 0.024
	paper.height = PAGE_SIZE.x + 0.025
	for y in [-PAGE_SIZE.y * 0.5, PAGE_SIZE.y * 0.5]:
		var roll := _add_mesh(paper, _material(Color("#bc9668")), Vector3(0, y, 0.004))
		roll.rotation.z = PI * 0.5

	for side in [-1.0, 1.0]:
		var wrist := Node3D.new()
		add_child(wrist)
		wrist.position = Vector3(side * 0.371, -0.30, -0.016)
		wrist.rotation_degrees = Vector3(-5, side * 11, side * 35)
		Arm.bend_fingers(Arm.add_anatomy(wrist, side > 0.0), PAPER_GRIP, -0.64)
		wrists.append(wrist)
		sleeves.append(Arm.add_sleeve(self))

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.02, 0.22, 0.48)
	fill.light_color = Color(0.84, 0.89, 1.0)
	fill.light_energy = 0.42
	fill.light_cull_mask = Arm.VIEWMODEL_LAYER
	fill.omni_range = 1.15
	add_child(fill)


func set_displayed(displayed: bool) -> void:
	if displayed:
		owner.inventory_menu.refresh_held_document()
	if visible == displayed:
		return
	visible = displayed
	page.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if displayed else SubViewport.UPDATE_DISABLED
	set_process(displayed)


func _process(delta: float) -> void:
	var reading := smoothstep(deg_to_rad(19.0), deg_to_rad(53.0), -owner.head.rotation.x)
	var blend := 1.0 - exp(-14.0 * delta)
	position = position.lerp(LOWERED.lerp(READING, reading), blend)
	rotation.x = lerpf(rotation.x, lerpf(-0.48, 0.0, reading), blend)
	for index in wrists.size():
		var wrist := wrists[index]
		var side := signf(wrist.position.x)
		var elbow := to_local(get_parent().to_global(Vector3(side * 0.32, -0.62, -0.21)))
		Arm.aim_sleeve(sleeves[index], wrist.position, elbow, wrist.basis.x)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _add_mesh(mesh: Mesh, material: Material, location: Vector3) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.material_override = material
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.position = location
	add_child(model)
	return model
