extends MeshInstance3D

@export var underwater_color := Color(0.025,0.16,0.18)
@export_range(0.01,1.0,0.01) var underwater_density := 0.16

var rows := {}
var row_positions: Array[float] = []
var submerged_camera: Camera3D
var original_environment: Environment
var underwater_environment: Environment


func _ready() -> void:
	# Derive the water volume from the mesh so width and height edits remain supported.
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vertex in vertices:
		var z := vertex.z
		if not rows.has(z):
			rows[z] = Vector3(vertex.x,vertex.x,vertex.y)
			row_positions.append(z)
		var row: Vector3 = rows[z]
		rows[z] = Vector3(minf(row.x,vertex.x),maxf(row.y,vertex.x),vertex.y)
	row_positions.sort()


func contains_camera(camera: Camera3D) -> bool:
	var point := to_local(camera.global_position)
	if row_positions.size() < 2 or point.z < row_positions.front() or point.z > row_positions.back():
		return false
	var index := clampi(row_positions.bsearch(point.z)-1,0,row_positions.size()-2)
	var first := row_positions[index]
	var second := row_positions[index+1]
	var row: Vector3 = rows[first].lerp(rows[second],inverse_lerp(first,second,point.z))
	var margin := 0.04 if camera == submerged_camera else -0.04
	return point.x >= row.x and point.x <= row.y and point.y < row.z+margin


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var inside := camera and is_visible_in_tree() and contains_camera(camera)
	if submerged_camera and (camera != submerged_camera or not inside):
		_restore_camera()
	if inside and not submerged_camera:
		submerged_camera = camera
		original_environment = camera.environment
		var above := original_environment if original_environment else get_world_3d().environment
		underwater_environment = above.duplicate() if above else Environment.new()
		underwater_environment.fog_enabled = true
		underwater_environment.fog_light_color = underwater_color
		underwater_environment.fog_light_energy = 0.8
		underwater_environment.fog_density = underwater_density
		underwater_environment.fog_sky_affect = 1.0
		underwater_environment.volumetric_fog_enabled = false
		underwater_environment.sdfgi_enabled = false
		underwater_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		underwater_environment.ambient_light_color = Color(0.12,0.30,0.33)
		underwater_environment.ambient_light_energy = 0.7
		camera.environment = underwater_environment


func _restore_camera() -> void:
	if is_instance_valid(submerged_camera):
		submerged_camera.environment = original_environment
	submerged_camera = null
	original_environment = null
	underwater_environment = null


func _exit_tree() -> void:
	_restore_camera()
