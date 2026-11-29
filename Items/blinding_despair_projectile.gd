extends Node3D

const SPEED := 17.0
const LIFETIME := 3.0
const GRAVITY := Vector3(0.0, -8.0, 0.0)

var velocity := Vector3.ZERO
var age := 0.0
var thrower: CharacterBody3D


func launch(origin: Vector3, direction: Vector3, player: CharacterBody3D) -> void:
	global_position = origin
	velocity = direction.normalized() * SPEED + Vector3.UP * 0.42
	thrower = player
	$Bottle.rotation_degrees.z = -45.0
	set_physics_process(true)


func _ready() -> void:
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	age += delta
	if age >= LIFETIME:
		queue_free()
		return
	var start := global_position
	var end := start + velocity * delta + GRAVITY * (0.5 * delta * delta)
	var query := PhysicsRayQueryParameters3D.create(start, end, 1)
	if is_instance_valid(thrower):
		query.exclude = [thrower.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit.position
		_shatter(hit.collider)
		return
	global_position = end
	velocity += GRAVITY * delta
	$Bottle.rotate_x(delta * 11.0)


func _shatter(collider: Node) -> void:
	set_physics_process(false)
	$Bottle.hide()
	$Burst.emitting = true
	$ImpactLight.show()
	var flash := create_tween()
	flash.tween_property($ImpactLight, "light_energy", 0.0, 0.32)
	if collider.is_in_group("baba_roga") and collider.apply_blinding_despair():
		if is_instance_valid(thrower):
			thrower.show_interaction_message("Baba Roga is blinded. Hold the high flashlight beam on her.")
	await get_tree().create_timer(0.95).timeout
	queue_free()
