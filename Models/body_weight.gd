extends RefCounted
## Gives a walking monster weight: it has to swing its body round before it can set off at full speed, and it
## gathers and loses speed over a few steps. It always closes in on the point it was given, so it never circles
## a waypoint. The Drekavac has his own version of this in drekavac_ai.gd.

const MOST_CURVE := 0.55

## How fast it turns at most (radians per second), and how quickly it gets there.
var turn_limit := 4.5
var turn_gain := 26.0
## How quickly it gains and loses speed, in m/s².
var gain := 7.0
var braking := 10.0
## Share of the speed that is left while it still faces the other way.
var facing_away := 0.10

var speed := 0.0
var turn_rate := 0.0


## Where the body faces after this tick, turning from `facing` toward `wanted`.
func turn(facing: float, wanted: float, delta: float) -> float:
	var off := angle_difference(facing, wanted)
	# Slow down early enough to stop on the mark instead of swinging past it.
	var rate := clampf(off * 7.0, -turn_limit, turn_limit)
	turn_rate = move_toward(turn_rate, rate, turn_gain * delta)
	if absf(off) < 0.01 and absf(turn_rate) < 0.2:
		turn_rate = 0.0
		return wanted
	return facing + turn_rate * delta


## The speed for this tick on the way to `cruise`, for a body that is `off` radians away from where it is going.
func pace(cruise: float, off: float, delta: float) -> float:
	var free := lerpf(1.0, facing_away, smoothstep(deg_to_rad(30.0), deg_to_rad(100.0), absf(off)))
	var wanted := cruise * free
	speed = move_toward(speed, wanted, (gain if wanted > speed else braking) * delta)
	return speed


## The way it steps when it should go `way` but faces `facing` (both as angles): a little toward where its chest
## points, so it walks a curve instead of sliding sideways.
func lead(facing: float, way: float) -> float:
	return way - clampf(angle_difference(facing, way), -MOST_CURVE, MOST_CURVE)


func stop() -> void:
	speed = 0.0
