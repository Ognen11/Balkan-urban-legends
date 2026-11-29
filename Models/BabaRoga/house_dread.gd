extends Node3D

@export_group("Rocking Chair")
@export var rocking_rate := 1.35
@export var rocking_angle := 0.065

@export var rocking: Node3D
var rest_angle := 0.0
var clock := 0.0
var previous_occlusion := false


func _ready() -> void:
	previous_occlusion = get_viewport().use_occlusion_culling
	if rocking:
		rest_angle = rocking.rotation.x


func _exit_tree() -> void:
	var viewport := get_viewport()
	if viewport:
		viewport.use_occlusion_culling = previous_occlusion


func animate_dressing(delta: float, nearby: bool) -> void:
	var camera := get_viewport().get_camera_3d()
	var use_culling := previous_occlusion or (camera != null and camera.global_position.distance_squared_to(to_global(Vector3(10, 2, 4))) < 31.0 * 31.0)
	if get_viewport().use_occlusion_culling != use_culling:
		get_viewport().use_occlusion_culling = use_culling
	if nearby and rocking:
		clock += delta
		rocking.rotation.x = rest_angle + sin(clock * rocking_rate) * rocking_angle
