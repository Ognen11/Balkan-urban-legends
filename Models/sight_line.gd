extends RefCounted

var _ray := PhysicsRayQueryParameters3D.new()


func is_clear(actor: CollisionObject3D, observed: CollisionObject3D,
		origin: Vector3, endpoint: Vector3, mask: int = 0xffffffff) -> bool:
	_ray.from = origin
	_ray.to = endpoint
	_ray.collision_mask = mask
	_ray.exclude = [actor.get_rid(), observed.get_rid()]
	return actor.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
