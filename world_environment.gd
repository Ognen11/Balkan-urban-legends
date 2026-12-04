extends WorldEnvironment

@export var degrees_per_minute: float = 1.0


func _ready() -> void:
	environment.adjustment_saturation = 0.89
	environment.fog_light_color = Color(0.52, 0.64, 0.69)


func _process(delta: float) -> void:
	var rotation := environment.sky_rotation
	rotation.y = wrapf(
		rotation.y + deg_to_rad(degrees_per_minute) * delta / 60.0,
		-PI,
		PI
	)
	environment.sky_rotation = rotation
