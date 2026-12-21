extends Node
## Editor helper: generates the town landmarks and street dressing from
## town_landmarks.gd / town_dressing.gd and saves them as ordinary scenes in
## res://Models/SerbianDancingLady/Landmarks/. Run with:
##   godot --path . res://tests/bake_town.tscn
## Existing baked lots are replaced; edit the saved scenes freely afterwards.

const TownLandmarks = preload("res://Models/SerbianDancingLady/town_landmarks.gd")
const TownDressing = preload("res://Models/SerbianDancingLady/town_dressing.gd")
const OUT := "res://Models/SerbianDancingLady/Landmarks/"
const LOTS := ["ChurchLot", "DanceSquareLot", "MarketLot", "BusStationLot", "RoadMarkings", "StreetDetail"]


func _ready() -> void:
	var level: Node3D = load("res://SerbianDancingLady.tscn").instantiate()
	add_child(level)
	for lot_name in LOTS:
		var old := level.get_node_or_null(lot_name)
		if old:
			level.remove_child(old)
			old.free()
	for i in 20:
		await get_tree().process_frame
	var landmarks := TownLandmarks.new()
	landmarks.name = "Gen"
	level.add_child(landmarks)
	landmarks.populate(level)
	for child in landmarks.get_children():
		_save(child, child.name)
	# visible-mesh copies, so wall props are pressed onto what the player sees
	var probe := _visual_probe(level)
	# let the physics server register the new lots so the dressing can test props against them
	for i in 3:
		await get_tree().physics_frame
	var dressing := TownDressing.new()
	dressing.visual_mask = TownDressing.VISUAL_LAYER
	dressing.name = "GenDressing"
	level.add_child(dressing)
	dressing.populate(level)
	var detail := Node3D.new()
	detail.name = "StreetDetail"
	level.add_child(detail)
	for child in dressing.get_children():
		dressing.remove_child(child)
		detail.add_child(child)
	probe.queue_free()
	_save(detail, "StreetDetail")
	print("BAKED")
	get_tree().quit()


func _save(node: Node, scene_name: String) -> void:
	var root := node
	_own(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("pack failed for %s: %d" % [scene_name, err])
		return
	err = ResourceSaver.save(packed, OUT + scene_name + ".tscn")
	print("SAVED ", scene_name, " ", err)


func _own(node: Node, root: Node) -> void:
	for child in node.get_children():
		if child.has_meta(&"keep_instance"):
			# imported models stay linked to their file instead of being copied into the scene
			child.remove_meta(&"keep_instance")
			child.owner = root
			continue
		if child.scene_file_path != "":
			child.scene_file_path = ""
		child.owner = root
		_own(child, root)


## One static body per top-level node of the level holding trimesh copies of its visible
## meshes on TownDressing.VISUAL_LAYER. Removed again before StreetDetail is saved.
func _visual_probe(level: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "VisualProbe"
	add_child(holder)
	var shapes := {}
	for top in level.get_children():
		if not top is Node3D or top.name in ["CharacterBody3D", "CharacterBody3D2", "Terrain3D"]:
			continue
		var body := StaticBody3D.new()
		body.collision_layer = TownDressing.VISUAL_LAYER
		body.collision_mask = 0
		holder.add_child(body)
		var sources: Array = top.find_children("*", "GeometryInstance3D", true, false)
		if top is GeometryInstance3D:
			sources.append(top)
		for gi: GeometryInstance3D in sources:
			if not gi.is_visible_in_tree():
				continue
			var mesh: Mesh = null
			var xforms: Array[Transform3D] = []
			if gi is MeshInstance3D and (gi as MeshInstance3D).skin == null:
				mesh = (gi as MeshInstance3D).mesh
				xforms.append(gi.global_transform)
			elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
				var mm := (gi as MultiMeshInstance3D).multimesh
				mesh = mm.mesh
				if mm.instance_count > 3000:
					continue
				for i in mm.instance_count:
					xforms.append(gi.global_transform * mm.get_instance_transform(i))
			if mesh == null:
				continue
			if not shapes.has(mesh):
				var faces := mesh.get_faces()
				var shape: ConcavePolygonShape3D = null
				if not faces.is_empty():
					shape = ConcavePolygonShape3D.new()
					shape.backface_collision = true
					shape.set_faces(faces)
				shapes[mesh] = shape
			if shapes[mesh] == null:
				continue
			for xf in xforms:
				var cs := CollisionShape3D.new()
				cs.shape = shapes[mesh]
				cs.transform = xf
				body.add_child(cs)
	return holder

