extends SceneTree
## The weight of the walking monsters (Models/body_weight.gd): turning round and setting off both take time,
## and neither swings past its mark.

const BodyWeight := preload("res://Models/body_weight.gd")

var _failures := 0


func _initialize() -> void:
	for setup: Array in [["a walk", 3.6, 20.0, 5.0, 2.1, 0.6, 1.6], ["a chase", 7.5, 48.0, 11.0, 5.2, 0.35, 1.1]]:
		var body := BodyWeight.new()
		body.turn_limit = setup[1]
		body.turn_gain = setup[2]
		body.gain = setup[3]
		var facing := 0.0
		var target := 3.0
		var turned := INF
		var at_speed := INF
		var past := 0.0
		var first_step := 0.0
		for tick in 180:
			var before := facing
			facing = body.turn(facing, target, 1.0 / 60.0)
			if tick == 0:
				first_step = absf(facing - before)
			past = maxf(past, facing - target)
			var speed := body.pace(setup[4], angle_difference(facing, target), 1.0 / 60.0)
			if turned == INF and absf(facing - target) < 0.1:
				turned = tick / 60.0
			if at_speed == INF and speed > setup[4] * 0.97:
				at_speed = tick / 60.0
		_check(first_step < 0.02, "%s: it does not snap round (%.4f rad in the first tick)" % [setup[0], first_step])
		_check(turned > setup[5] and turned < setup[6], "%s: turning round takes %.2f s" % [setup[0], turned])
		_check(at_speed > 0.3 and at_speed < setup[6] + 0.5, "%s: full speed after %.2f s" % [setup[0], at_speed])
		_check(past < 0.09 and is_equal_approx(facing, target), "%s: it stops on the mark (%.3f rad past it)" % [setup[0], past])
	print("Body weight: %d failures" % _failures)
	quit(_failures)


func _check(passed: bool, what: String) -> void:
	print(("  ok   " if passed else "  FAIL ") + what)
	_failures += int(not passed)
