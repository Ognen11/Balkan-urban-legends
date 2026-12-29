extends SceneTree
## Turns the raw data written by gen_guardian_stone.py into the guardian meshes (with LODs).
## godot --headless --path <project> --script res://.../build_guardian_meshes.gd -- <raw folder>

const ROOT := "res://Models/DrekavacCamp/drekavacoldbigruin/"
const MESHES := {
	"PR_MechFrame": "pr_guardian_frame",
	"PR_MechPanel_Eye": "pr_sym_eye",
	"PR_MechPanel_Hand": "pr_sym_hand",
	"PR_MechPanel_Heart": "pr_sym_heart",
}


func _init() -> void:
	var raw: String = OS.get_cmdline_user_args()[0]
	for mesh_name: String in MESHES:
		var file := FileAccess.open(raw.path_join(mesh_name + ".bin"), FileAccess.READ)
		var count := file.get_32()
		var index_count := file.get_32()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vec3(file, count)
		arrays[Mesh.ARRAY_NORMAL] = _vec3(file, count)
		var tangents := _vec3(file, count)
		var packed := PackedFloat32Array()
		packed.resize(count * 4)
		for i in count:
			packed[i * 4] = tangents[i].x
			packed[i * 4 + 1] = tangents[i].y
			packed[i * 4 + 2] = tangents[i].z
			packed[i * 4 + 3] = 1.0
		arrays[Mesh.ARRAY_TANGENT] = packed
		arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(count * 8).to_vector2_array()
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(index_count * 4).to_int32_array()
		var importer := ImporterMesh.new()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, load(ROOT + "materials/%s.tres" % MESHES[mesh_name]), "stone")
		importer.generate_lods(25.0, 60.0, [])
		var mesh := importer.get_mesh()
		mesh.resource_name = mesh_name
		var target := ROOT + "models/meshes/%s.res" % mesh_name
		print(mesh_name, " ", index_count / 3, " tris, ", importer.get_surface_lod_count(0), " LODs, saved: ", error_string(ResourceSaver.save(mesh, target, ResourceSaver.FLAG_COMPRESS)))
	quit()


func _vec3(file: FileAccess, count: int) -> PackedVector3Array:
	return file.get_buffer(count * 12).to_vector3_array()
