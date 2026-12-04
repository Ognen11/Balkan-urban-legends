extends RefCounted

const INTERACTION_MASK := 129

var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	_ray.collision_mask = INTERACTION_MASK
	_ray.collide_with_areas = true


func exclude(body: RID) -> void:
	_ray.exclude = [body]


func target(camera: Camera3D, distance: float) -> Node:
	_ray.from = camera.global_position
	_ray.to = _ray.from - camera.global_basis.z * distance
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(_ray)
	var collider := hit.get("collider") as Node
	if collider and collider.is_in_group(&"pickup"):
		return collider
	while collider:
		if collider.is_in_group(&"interactable") or collider.is_in_group(&"interactable_door"):
			return collider
		collider = collider.get_parent()
	return null
