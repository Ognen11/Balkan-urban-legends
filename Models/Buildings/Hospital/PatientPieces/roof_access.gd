extends Node3D
## The hospital's roof: the open hatch over the ladder, the railing, the light, and what keeps players from
## walking off it. Sits at the hospital's own origin.
const Parts := preload("res://Models/Buildings/Hospital/PatientPieces/climb_parts.gd")
const ROOF := 30.0
const HOLE := Rect2(2.75, -8.0, 0.9, 0.9)

## The piece of roof that the hole is cut in.
@export var tile: MeshInstance3D
var _front := CollisionShape3D.new()


func _ready() -> void:
	var middle := HOLE.get_center()
	add_child(Parts.part("Curb", Transform3D(Basis.IDENTITY, Vector3(middle.x, ROOF, middle.y))))
	add_child(Parts.part("Lid", Transform3D(Basis(Vector3.UP, -PI / 2.0) * Basis(Vector3.RIGHT, deg_to_rad(-112.0)), Vector3(HOLE.end.x + 0.08, ROOF + 0.30, middle.y))))
	for index in 8:
		add_child(Parts.part("Rail", Transform3D(Basis.from_scale(Vector3(0.983, 1, 1)), Vector3(-10.32 + 2.95 * index, ROOF, -13.8))))
	for side: float in [-11.8, 11.8]:
		for index in 4:
			add_child(Parts.part("Rail", Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis.from_scale(Vector3(1.1, 1, 1)), Vector3(side, ROOF, -12.15 + 3.3 * index))))
	# The red hospital sign shines up over the front edge; the rest is moonlight.
	for side: float in [-5.5, 5.5]:
		_light(Vector3(side, ROOF + 1.1, 0.8), Color(1.0, 0.10, 0.06), 9.0, 10.0)
	_light(Vector3(middle.x - 4.0, ROOF + 6.5, -7.0), Color(0.50, 0.62, 0.90), 40.0, 18.0)
	var solid := StaticBody3D.new()
	add_child(solid)
	for box: AABB in [
		AABB(Vector3(-12, ROOF, -14.1), Vector3(24, 3, 0.25)), AABB(Vector3(-12, ROOF, -14), Vector3(0.25, 3, 14)),
		AABB(Vector3(11.75, ROOF, -14), Vector3(0.25, 3, 14)), AABB(Vector3(2.69, ROOF, -8.06), Vector3(1.5, 0.6, 1.02)),
	]:
		_block(solid, box, CollisionShape3D.new())
	# Nobody steps off the open front by accident, but she still throws people over it.
	_block(solid, AABB(Vector3(-12, ROOF, -0.15), Vector3(24, 3, 0.15)), _front)
	_cut_hole()


func _physics_process(_delta: float) -> void:
	_front.disabled = get_tree().get_nodes_in_group(&"player").any(func(player: Node) -> bool:
		return player is CharacterBody3D and (is_instance_valid(player.captor) or player._roof_fall))


func _block(solid: StaticBody3D, box: AABB, shape: CollisionShape3D) -> void:
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size
	shape.position = box.get_center()
	solid.add_child(shape)


func _light(at: Vector3, colour: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = reach
	light.light_specular = 0.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 40.0
	add_child(light)


func _cut_hole() -> void:
	var box := tile.transform * tile.get_aabb()
	var whole := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	for part: Rect2 in [
		Rect2(whole.position, Vector2(HOLE.position.x - whole.position.x, whole.size.y)),
		Rect2(HOLE.end.x, whole.position.y, whole.end.x - HOLE.end.x, whole.size.y),
		Rect2(HOLE.position.x, whole.position.y, HOLE.size.x, HOLE.position.y - whole.position.y),
		Rect2(HOLE.position.x, HOLE.end.y, HOLE.size.x, whole.end.y - HOLE.end.y),
	]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var corners := [part.position, Vector2(part.end.x, part.position.y), part.end, Vector2(part.position.x, part.end.y)]
		for index: int in [0, 1, 2, 0, 2, 3]:
			tool.set_normal(Vector3.UP)
			tool.set_uv((corners[index] - whole.position) / whole.size)
			tool.add_vertex(Vector3(corners[index].x, box.position.y, corners[index].y))
		tool.generate_tangents()
		var sheet := MeshInstance3D.new()
		sheet.mesh = tool.commit()
		sheet.set_surface_override_material(0, tile.get_active_material(0))
		# The roof's children are being set up right now, so it takes them in afterwards.
		add_child(sheet)
	tile.hide()
