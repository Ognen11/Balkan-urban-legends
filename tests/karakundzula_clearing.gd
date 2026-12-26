extends RefCounted
## Puts the Karakundzula and a refuge into its chapter, which has neither yet, before the party connects to it.
## Drop this once the real level has them.

const REFUGE := Vector3(-14, 0, 0)


static func fill(tree: SceneTree) -> void:
	tree.node_added.connect(func(node: Node) -> void:
		if node.scene_file_path == "res://Karakundzula.tscn":
			node.ready.connect(_fill.bind(node), CONNECT_ONE_SHOT))


static func _fill(scene: Node3D) -> void:
	var ground := NavigationMesh.new()
	ground.vertices = PackedVector3Array([Vector3(-18, 0, -18), Vector3(-18, 0, 18), Vector3(18, 0, 18), Vector3(18, 0, -18)])
	ground.add_polygon(PackedInt32Array([0, 3, 2, 1]))
	var region := NavigationRegion3D.new()
	region.navigation_mesh = ground
	scene.add_child(region)
	var refuge := Marker3D.new()
	refuge.add_to_group(&"karakundzula_refuge")
	refuge.set_meta("radius", 3.0)
	refuge.position = REFUGE
	scene.add_child(refuge)
	var monster: Node3D = load("res://Models/Karakundzula/karakundzula_monster.tscn").instantiate()
	monster.position = Vector3(10, 0.05, -10)
	scene.add_child(monster)
