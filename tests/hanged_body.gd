extends SceneTree
## The hanging body on Baba Roga's trail hangs still, swings from time to time and settles again.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7)
	var hanged: Node3D = load("res://Models/BabaRoga/HangedBody/hanged_body.tscn").instantiate()
	root.add_child(hanged)
	hanged.set_process(false)
	var widest := 0.0
	var still := 0.0
	const STEP := 1.0 / 60.0
	const MINUTES := 10
	for frame in MINUTES * 3600:
		hanged._process(STEP)
		var angle := rad_to_deg(hanged.tilt.length())
		widest = maxf(widest, angle)
		if angle < 1.0:
			still += STEP
	var share := still / (MINUTES * 60.0)
	print("HANGED BODY: widest swing %.1f degrees, still %d%% of the time" % [widest, share * 100])
	var passed := widest > 2.5 and widest < 8.0 and share > 0.4 and share < 0.95
	print("HANGED BODY: ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
