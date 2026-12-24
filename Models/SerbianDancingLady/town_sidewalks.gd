extends RefCounted
## Lays the town's sidewalks and kerbs in worn paving that differs from block to block, in place of
## one plain concrete. Only the look changes: shapes and collision stay as they are.

const PAVING := preload("res://CityAssets/Streets/town_walk.tres")
const KERB := preload("res://CityAssets/Streets/town_kerb.tres")
## By the name of the material each one replaces.
const FRESH := {
	"Broom-finished sidewalk concrete": PAVING,
	"Cast concrete curb": KERB,
	"Foundation concrete": KERB,
}


## Runs after city_optimizer.gd, which has merged the pieces by then.
func build(city: Node3D) -> void:
	for part: GeometryInstance3D in city.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh
		if part is MultiMeshInstance3D and part.multimesh:
			mesh = part.multimesh.mesh
		elif part is MeshInstance3D:
			mesh = part.mesh
		if not mesh:
			continue
		for surface in mesh.get_surface_count():
			var old := mesh.surface_get_material(surface)
			if not old or not FRESH.has(old.resource_name):
				continue
			if mesh is PrimitiveMesh:
				mesh.material = FRESH[old.resource_name]
			else:
				mesh.surface_set_material(surface, FRESH[old.resource_name])
