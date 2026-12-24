extends Light3D
## Makes a streetlight stutter like a failing sodium lamp.

@export var base_energy := 2.8
@export var dead := false

var _random := RandomNumberGenerator.new()
var _timer := 0.0
var _burst := 0.0


func _ready() -> void:
	_random.seed = hash(get_path())
	_timer = _random.randf_range(1.0, 6.0)
	if dead:
		light_energy = 0.0
	# A lamp that gets this script while it is already in the level is not processing yet.
	set_process(not dead)


func _process(delta: float) -> void:
	_timer -= delta
	if _burst > 0.0:
		_burst -= delta
		light_energy = base_energy * (0.0 if _random.randf() < 0.55 else _random.randf_range(0.3, 1.0))
		if _burst <= 0.0:
			light_energy = base_energy
	elif _timer <= 0.0:
		_burst = _random.randf_range(0.15, 0.7)
		_timer = _random.randf_range(3.0, 11.0)
