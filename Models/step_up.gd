extends RefCounted

var obstruction := KinematicCollision3D.new()
var landing := KinematicCollision3D.new()


func climb(body: CharacterBody3D, motion: Vector3, max_height: float) -> float:
	if not body.is_on_floor() or body.velocity.y > 0.01 or motion.length_squared() < 0.000001:
		return 0.0
	if not body.test_move(body.global_transform, motion, obstruction):
		return 0.0
	if obstruction.get_normal().dot(Vector3.UP) >= cos(body.floor_max_angle):
		return 0.0
	var lift := Vector3.UP * max_height
	if body.test_move(body.global_transform, lift):
		return 0.0
	var raised := body.global_transform.translated(lift)
	if body.test_move(raised, motion):
		return 0.0
	if not body.test_move(raised.translated(motion), -lift, landing):
		return 0.0
	if landing.get_normal().dot(Vector3.UP) < cos(body.floor_max_angle):
		return 0.0
	var rise := max_height + landing.get_travel().y
	if rise < 0.018:
		return 0.0
	body.global_position.y += rise + 0.012
	return rise + 0.012
