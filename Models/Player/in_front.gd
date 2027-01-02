extends RefCounted
## Draws what the player holds in front of the room, so a wall, a table or a door frame close by never cuts
## through it. Only the depth changes, not where or how big it looks. Two things that have to hide each other
## (a hand and what it holds) need the same scale.

const NEAR := 0.25

static var _materials: Dictionary[String, BaseMaterial3D] = {}


## Gives the meshes of `root` such materials and returns them. `user` keeps them apart from those of others.
static func apply(root: Node, user := "", scale := NEAR) -> Array[BaseMaterial3D]:
	var used: Array[BaseMaterial3D] = []
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.append(root)
	for part: MeshInstance3D in parts:
		if part.material_override is BaseMaterial3D:
			part.material_override = _version_of(part.material_override, user, scale, used)
		elif part.mesh and not part.material_override:
			for surface in part.mesh.get_surface_count():
				var source := part.get_active_material(surface)
				if source is BaseMaterial3D:
					part.set_surface_override_material(surface, _version_of(source, user, scale, used))
	return used


## Makes the materials for later, so that the first time they are needed doesn't stutter.
static func prepare(parts: Array, user: String) -> void:
	for part: MeshInstance3D in parts:
		if part.mesh:
			for surface in part.mesh.get_surface_count():
				if part.get_active_material(surface) is BaseMaterial3D:
					_version_of(part.get_active_material(surface), user, 1.0, [])


static func _version_of(source: BaseMaterial3D, user: String, scale: float, used: Array[BaseMaterial3D]) -> BaseMaterial3D:
	var material := source
	if not source.has_meta(&"in_front"):
		var key := "%d %s" % [source.get_instance_id(), user]
		if not _materials.has(key):
			material = source.duplicate()
			material.use_z_clip_scale = true
			material.set_meta(&"in_front", source)
			_materials[key] = material
		material = _materials[key]
	material.z_clip_scale = scale
	if not used.has(material):
		used.append(material)
	return material


static func set_scale(materials: Array[BaseMaterial3D], scale: float) -> void:
	for material in materials:
		material.z_clip_scale = scale
