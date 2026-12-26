extends Node3D
## Hangs almost still. From time to time a gust sets him swinging, and he settles again like a pendulum.

const PULL := 3.6  ## 9.8 over the 2.7 m from the branch to his middle, so one swing takes about 3.3 seconds
const DRAG := 0.45
const TWIST_PULL := 0.5
const TWIST_DRAG := 0.3
const GUST_SECONDS := 1.4

@export var calm_seconds := Vector2(12.0, 22.0)  ## how long from one gust to the next
@export var gust_strength := 0.26

var tilt := Vector2.ZERO
var tilt_speed := Vector2.ZERO
var twist := 0.0
var twist_speed := 0.0
var gust := Vector2.ZERO
var gust_twist := 0.0
var gust_left := 0.0
var calm_left := 3.0

@onready var body: Node3D = $Model/Body


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	calm_left -= delta
	if calm_left <= 0.0:
		calm_left = randf_range(calm_seconds.x, calm_seconds.y)
		gust_left = GUST_SECONDS
		gust = Vector2.from_angle(randf() * TAU) * gust_strength * randf_range(0.7, 1.0)
		gust_twist = randf_range(0.08, 0.16) * (1.0 if randf() < 0.5 else -1.0)
	var push := 0.0
	if gust_left > 0.0:
		gust_left -= delta
		push = sin(PI * clampf(gust_left / GUST_SECONDS, 0.0, 1.0))
	tilt_speed += (gust * push - tilt * PULL - tilt_speed * DRAG) * delta
	tilt += tilt_speed * delta
	twist_speed += (gust_twist * push - twist * TWIST_PULL - twist_speed * TWIST_DRAG) * delta
	twist += twist_speed * delta
	body.rotation = Vector3(tilt.x, twist, tilt.y)
