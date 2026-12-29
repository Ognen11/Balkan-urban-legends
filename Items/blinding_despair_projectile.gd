extends Node3D

const SHATTER := preload("res://SFX/BabaRogaSFX/potion_glass.mp3")

@export_group("Throw")
@export var throw_speed := 17.0
@export var launch_lift := 0.42
@export var gravity := Vector3(0.0, -8.0, 0.0)
@export var flight_lifetime := 3.0
@export var aim_cone_degrees := 8.0
@export var aim_assist_range := 14.0
@export_range(0.0, 1.0) var aim_strength := 0.35
@export var direct_radius := 0.61
@export var preview_time_step := 0.065

@export_group("Splash")
@export var splash_radius := 2.5
@export var vapor_lifetime := 2.6
@export var splash_poll_interval := 0.10
@export var full_strength_radius := 0.30
@export_range(0.0, 1.0) var edge_strength := 0.26
@export_range(0.0, 1.0) var lingering_strength := 0.72

@onready var splash: Area3D = $Splash
@onready var burst: CPUParticles3D = $Burst
@onready var vapor: CPUParticles3D = $Vapor
@onready var bottle: Node3D = $Bottle
@onready var impact_light: OmniLight3D = $ImpactLight
var velocity := Vector3.ZERO
var age := 0.0
var thrower: CharacterBody3D
var witch: CharacterBody3D
var landed := false
var best_dose := 0.0
var first_sample := true
var sample_left := 0.0


func initial_velocity(player: CharacterBody3D, origin: Vector3, direction: Vector3) -> Vector3:
	var target := player.get_tree().get_first_node_in_group("baba_roga") as CharacterBody3D
	if is_instance_valid(target):
		var aim := target.global_position + Vector3.UP * 1.08 - origin
		var distance := aim.length()
		if distance <= aim_assist_range and direction.dot(aim.normalized()) >= cos(deg_to_rad(aim_cone_degrees)):
			var ray := PhysicsRayQueryParameters3D.create(origin, origin + aim, 1, [player.get_rid(), target.get_rid()])
			if player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				var flight := distance / throw_speed
				var corrected := aim - gravity * (flight * flight * 0.5) - Vector3.UP * launch_lift * flight
				direction = direction.slerp(corrected.normalized(), aim_strength)
	return direction.normalized() * throw_speed + Vector3.UP * launch_lift


func preview(player: CharacterBody3D, origin: Vector3, direction: Vector3, steps: int) -> PackedVector3Array:
	var points := PackedVector3Array([origin])
	var aim := initial_velocity(player, origin, direction)
	var space := player.get_world_3d().direct_space_state
	for step in range(1, steps + 1):
		var time := preview_time_step * step
		var point := origin + aim * time + gravity * (0.5 * time * time)
		var ray := PhysicsRayQueryParameters3D.create(points[-1], point, 1, player.aim_exclusions())
		var hit := space.intersect_ray(ray)
		points.append(hit.get("position", point))
		if not hit.is_empty():
			break
	return points


func launch(origin: Vector3, direction: Vector3, player: CharacterBody3D) -> void:
	global_position = origin
	thrower = player
	witch = get_tree().get_first_node_in_group("baba_roga") as CharacterBody3D
	velocity = initial_velocity(player, origin, direction)
	bottle.rotation_degrees.z = -45.0
	set_physics_process(true)


func _ready() -> void:
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	age += delta
	if landed:
		sample_left -= delta
		if sample_left <= 0.0:
			sample_left = splash_poll_interval
			_sample_splash(false)
		if age >= vapor_lifetime:
			queue_free()
		return
	var start := global_position
	var end := start + velocity * delta + gravity * (0.5 * delta * delta)
	var exclude: Array[RID] = []
	if is_instance_valid(thrower):
		exclude.append_array(thrower.aim_exclusions())
	var ray := PhysicsRayQueryParameters3D.create(start, end, 1, exclude)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var stop: Vector3 = hit.get("position", end)
	# The expanded target is tested only along the unobstructed part of the sweep.
	if is_instance_valid(witch) and witch.is_in_group("baba_roga"):
		var center := witch.global_position + Vector3.UP * 1.05
		var near := Geometry3D.get_closest_point_to_segment(center, start, stop)
		if near.distance_squared_to(center) <= direct_radius * direct_radius:
			var cover := PhysicsRayQueryParameters3D.create(near, center, 1, exclude + [witch.get_rid()])
			cover.hit_from_inside = true
			if get_world_3d().direct_space_state.intersect_ray(cover).is_empty():
				global_position = near
				_shatter(true)
				return
	if not hit.is_empty():
		global_position = stop + Vector3(hit.normal) * 0.035
		_shatter(hit.collider == witch)
		return
	global_position = end
	velocity += gravity * delta
	bottle.rotate_x(delta * 11.0)
	if age >= flight_lifetime:
		# A throw out of bounds still gives a spatial cue at its last valid position.
		_shatter(false)


func _shatter(direct: bool) -> void:
	if landed:
		return
	landed = true
	age = 0.0
	var radius_shape := SphereShape3D.new()
	radius_shape.radius = splash_radius
	$Splash/Radius.shape = radius_shape
	splash.set_deferred("monitoring", true)
	splash.body_entered.connect(_on_body_entered)
	bottle.hide()
	burst.emitting = true
	vapor.emission_sphere_radius = splash_radius * 0.45
	vapor.lifetime = maxf(0.1, vapor_lifetime)
	vapor.emitting = true
	impact_light.show()
	create_tween().tween_property(impact_light, "light_energy", 0.0, 0.32)
	get_tree().call_group("world_audio", "play_at", SHATTER, global_position, &"SFX", -8.0, 23.0)
	get_tree().call_group("world_audio", "play_effect_at", &"hiss", global_position, &"SFX", -17.0, 15.0)
	get_tree().call_group("world_audio", "report_noise", global_position, 23.0)
	_sample_splash(direct)


func _on_body_entered(body: Node3D) -> void:
	if body == witch:
		_sample_splash(false)


func _sample_splash(direct: bool) -> void:
	var impact_sample := first_sample
	first_sample = false
	if not is_instance_valid(witch) or not witch.is_in_group("baba_roga"):
		return
	var base := witch.global_position
	var closest := Vector3(base.x, clampf(global_position.y, base.y + 0.28, base.y + 1.77), base.z)
	var distance := global_position.distance_to(closest)
	if not direct:
		if distance > splash_radius:
			return
		var exclude: Array[RID] = [witch.get_rid()]
		if is_instance_valid(thrower):
			exclude.append_array(thrower.aim_exclusions())
		var query := PhysicsRayQueryParameters3D.create(global_position, closest, 1, exclude)
		query.hit_from_inside = true
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return
	var core := clampf(full_strength_radius, 0.0, maxf(0.0, splash_radius - 0.01))
	var dose := 1.0 if direct else lerpf(1.0, edge_strength, smoothstep(core, splash_radius, distance))
	if not impact_sample:
		dose *= lingering_strength
	if dose <= best_dose + 0.035:
		return
	best_dose = dose
	if not witch.apply_blinding_despair(dose):
		return
	if is_instance_valid(thrower):
		if AdventureInventory.baba_roga_blinded:
			thrower.show_interaction_message("Baba Roga is blinded. Hold the high flashlight beam on her.")
		else:
			thrower.show_interaction_message("The splash dazed her. Use the high beam before she recovers.")
