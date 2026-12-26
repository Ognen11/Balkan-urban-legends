extends Node3D
## A flat snowy yard for trying the Karakundzula: open tests/karakundzula_ride.tscn and press F6.
## The church (north) and the hearth (east) are plain stand-ins until the village has real ones.

@onready var player: CharacterBody3D = $Player
@onready var monster: CharacterBody3D = $Yard/Karakundzula


func _enter_tree() -> void:
	# Never the real saves.
	AdventureInventory._checkpoint_store.directory = "user://karakundzula_ride_%d" % OS.get_process_id()
	var snow := _material(Color(0.62, 0.68, 0.78))
	var wood := _material(Color(0.16, 0.12, 0.09))
	var stone := _material(Color(0.33, 0.33, 0.36))
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), snow)
	# church: three walls, open to the south
	_box(Vector3(-3, 2, -24), Vector3(0.4, 4, 8), stone)
	_box(Vector3(3, 2, -24), Vector3(0.4, 4, 8), stone)
	_box(Vector3(0, 2.5, -28), Vector3(6.4, 5, 0.4), stone)
	_box(Vector3(0, 2.6, -27.7), Vector3(0.18, 2.0, 0.1), wood)
	_box(Vector3(0, 3.0, -27.7), Vector3(1.1, 0.18, 0.1), wood)
	_refuge(Vector3(0, 1.5, -24), Vector3(5.6, 3, 7.6), Color(1.0, 0.72, 0.4))
	# hearth: a corner of a house with a fire in it
	_box(Vector3(24, 1.5, 0), Vector3(0.4, 3, 7), wood)
	_box(Vector3(21, 1.5, -3.5), Vector3(6, 3, 0.4), wood)
	_box(Vector3(23.2, 0.3, 0), Vector3(1, 0.6, 1.4), stone)
	_refuge(Vector3(21.2, 1.5, 0), Vector3(5, 3, 6), Color(1.0, 0.42, 0.13))
	for at in [Vector3(-9, 1.5, -8), Vector3(8, 1.5, -12), Vector3(-12, 1.5, 9), Vector3(11, 1.5, 13)]:
		_box(at, Vector3(4, 3, 3), wood)


func _ready() -> void:
	monster.mounted.connect(func(_carrier: CharacterBody3D) -> void:
		player.set_objective_text("Shake it off your back", -1.0, "Reach the church or a lit hearth"))
	monster.shaken_off.connect(func(_carrier: CharacterBody3D) -> void:
		player.set_objective_text("Stay near the light"))
	$Yard.bake_navigation_mesh(false)


func _box(at: Vector3, size: Vector3, material: Material) -> void:
	var box := StaticBody3D.new()
	box.position = at
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = material
	box.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	box.add_child(shape)
	$Yard.add_child(box)


func _refuge(at: Vector3, size: Vector3, color: Color) -> void:
	var area := Area3D.new()
	area.add_to_group("karakundzula_refuge")
	area.position = at
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	area.add_child(shape)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 3.0
	light.omni_range = 13.0
	light.shadow_enabled = true
	area.add_child(light)
	add_child(area)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material
