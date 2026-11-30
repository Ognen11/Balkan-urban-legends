extends WorldEnvironment

@export var degrees_per_minute: float = 1.0

func _process(delta: float) -> void:
	var rotation := environment.sky_rotation
	rotation.y = wrapf(
		rotation.y + deg_to_rad(degrees_per_minute) * delta / 60.0,
		-PI,
		PI
	)
	environment.sky_rotation = rotation
