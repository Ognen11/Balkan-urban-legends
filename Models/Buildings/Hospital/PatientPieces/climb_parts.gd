extends RefCounted
## Climb.glb holds the ladder, the hatch, a stretch of railing and the wheelchair in one file. This hands out one of them.
const MODEL := preload("res://Models/Buildings/Hospital/PatientPieces/Climb.glb")
static var _meshes := {}


static func part(title: String, pose := Transform3D.IDENTITY) -> MeshInstance3D:
	if _meshes.is_empty():
		var model := MODEL.instantiate()
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(mesh.name)] = mesh.mesh
		model.free()
	var made := MeshInstance3D.new()
	made.name = title
	made.mesh = _meshes[title]
	made.transform = pose
	return made
