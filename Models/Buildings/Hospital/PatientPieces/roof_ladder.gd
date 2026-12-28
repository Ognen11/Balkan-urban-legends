extends Area3D
## The ladder between the tenth floor and the roof. Interact to climb it, from either end.
## Stands on the floor in front of the wall behind it (towards -z).
const Parts := preload("res://Models/Buildings/Hospital/PatientPieces/climb_parts.gd")
const STEP := preload("res://SFX/Footsteps/stone.res")
const RUNG := 0.28
## Where the feet go: in front of the ladder, against it, out of the hatch, and clear of it on the roof.
const ROUTE: Array[Vector3] = [Vector3(0, 0, 0.95), Vector3(0, 0.1, 0.5), Vector3(0, 3.35, 0.5), Vector3(0, 3.0, 1.62)]
const TIMES: Array[float] = [0.45, 2.9, 0.75]

var climber: CharacterBody3D
var _up := true
var _time := 0.0
var _start: Vector3
var _rung := 0


func _ready() -> void:
	add_child(Parts.part("Ladder"))
	set_physics_process(false)


func interaction_prompt(key_label: String) -> String:
	var player := get_viewport().get_camera_3d()
	return "%s  Climb %s the ladder" % [key_label, "down" if player and _is_above(player.global_position) else "up"]


## The way up has no thing of its own to light: the glow goes on the ladder alone, not on what lies near it.
func glow_parts() -> Array:
	return [get_node(^"Ladder")]


func interact(player: CharacterBody3D) -> void:
	if climber or not player.begin_capture(self, false):
		return
	player.capture_light.hide()
	climber = player
	_up = not _is_above(player.global_position)
	_start = to_local(player.global_position - Vector3.UP)
	_time = 0.0
	_rung = 0
	set_physics_process(true)


func _is_above(point: Vector3) -> bool:
	return to_local(point).y > 3.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(climber) or climber.captor != self:
		climber = null
		set_physics_process(false)
		return
	_time += delta
	var stops := ROUTE.duplicate()
	var times := TIMES.duplicate()
	if not _up:
		stops.reverse()
		times.reverse()
	stops[0] = _start
	var left := _time
	var leg := 0
	while leg < times.size() and left >= times[leg]:
		left -= times[leg]
		leg += 1
	if leg == times.size():
		climber.follow_capture(to_global(stops[-1]), climber.camera.global_position - climber.camera.global_basis.z, delta)
		climber.velocity = Vector3.ZERO
		climber.end_capture()
		climber = null
		set_physics_process(false)
		return
	var along: float = left / times[leg]
	var feet: Vector3 = stops[leg].lerp(stops[leg + 1], along if leg == 1 else smoothstep(0.0, 1.0, along))
	var wall := feet + Vector3(0, 1.3, -2.0)
	if leg == 1:
		# Hand over hand: the body rises in pulls and sways from side to side.
		feet.y += 0.05 * sin(feet.y / RUNG * TAU)
		feet.x += 0.03 * sin(feet.y / RUNG * PI)
		wall.y += 2.2 if _up else -0.7  # up at the door
		if int(feet.y / RUNG) != _rung:
			_rung = int(feet.y / RUNG)
			if _rung % 2 == 0:
				get_tree().call_group(&"world_audio", &"play_at", STEP, to_global(feet), &"SFX", -8.0, 14.0, 1.35)
	elif leg == 2 and _up:
		wall = feet + Vector3(0, 1.2, 4.0)
	climber.follow_capture(to_global(feet), to_global(wall), delta)
