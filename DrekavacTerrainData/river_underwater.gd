@tool
extends MeshInstance3D

@export var underwater_color := Color(0.025,0.16,0.18)
@export_range(0.01,1.0,0.01) var underwater_density := 0.075

var rows := {}
var row_positions: Array[float] = []
var submerged_camera: Camera3D
var original_environment: Environment
var underwater_environment: Environment
var player_submerged := false
@onready var player := get_node_or_null("../CharacterBody3D") as CharacterBody3D


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
	_rebuild_channel()


func _rebuild_channel() -> void:
	# Derive the water volume from the mesh so width and height edits remain supported.
	rows.clear()
	row_positions.clear()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vertex in vertices:
		var z := vertex.z
		if not rows.has(z):
			rows[z] = Vector3(vertex.x,vertex.x,vertex.y)
			row_positions.append(z)
		var row: Vector3 = rows[z]
		rows[z] = Vector3(minf(row.x,vertex.x),maxf(row.y,vertex.x),vertex.y)
	row_positions.sort()


func contains_camera(camera: Camera3D, was_submerged := false) -> bool:
	var margin := 0.04 if was_submerged else -0.04
	return is_in_water(camera.global_position, margin)


func is_in_water(world_position: Vector3, surface_margin := 0.0) -> bool:
	var point := to_local(world_position)
	var row := _row_at(point.z)
	return point.x >= row.x and point.x <= row.y and point.y < row.z + surface_margin


func is_over_channel(world_position: Vector3, bank_margin := 0.0) -> bool:
	var point := to_local(world_position)
	var row := _row_at(point.z)
	return point.x >= row.x - bank_margin and point.x <= row.y + bank_margin


func bank_side(world_position: Vector3) -> int:
	var point := to_local(world_position)
	var row := _row_at(point.z)
	if not row.is_finite():
		return 0
	if point.x < row.x:
		return -1
	return 1 if point.x > row.y else 0


func _row_at(z: float) -> Vector3:
	if row_positions.size() < 2 or z < row_positions.front() or z > row_positions.back():
		return Vector3.INF
	var index := clampi(row_positions.bsearch(z)-1,0,row_positions.size()-2)
	var first := row_positions[index]
	var second := row_positions[index+1]
	var start: Vector3 = rows[first]
	return start.lerp(rows[second], inverse_lerp(first, second, z))


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var inside := camera and is_visible_in_tree() and contains_camera(camera, camera == submerged_camera)
	if submerged_camera and (camera != submerged_camera or not inside):
		_restore_camera()
	if inside and not submerged_camera:
		submerged_camera = camera
		original_environment = camera.environment
		var above := original_environment if original_environment else get_world_3d().environment
		underwater_environment = above.duplicate() if above else Environment.new()
		underwater_environment.fog_enabled = true
		underwater_environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		underwater_environment.fog_light_color = underwater_color
		underwater_environment.fog_light_energy = 0.8
		underwater_environment.fog_density = underwater_density
		underwater_environment.fog_sky_affect = 0.35
		underwater_environment.volumetric_fog_enabled = false
		underwater_environment.sdfgi_enabled = false
		underwater_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		underwater_environment.ambient_light_color = Color(0.12,0.30,0.33)
		underwater_environment.ambient_light_energy = 0.7
		camera.environment = underwater_environment
	if is_instance_valid(player):
		var player_camera: Camera3D = player.camera
		player_submerged = is_visible_in_tree() and contains_camera(player_camera, player_submerged)
		player.update_underwater(delta, player_submerged)


func _restore_camera() -> void:
	if is_instance_valid(submerged_camera):
		submerged_camera.environment = original_environment
	submerged_camera = null
	original_environment = null
	underwater_environment = null


func _exit_tree() -> void:
	_restore_camera()
