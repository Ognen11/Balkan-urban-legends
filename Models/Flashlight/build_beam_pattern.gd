extends SceneTree
## Makes beam_pattern.png, what the flashlight throws: a bright middle, an uneven ring round it, and a soft edge.
## godot --headless --path . -s res://Models/Flashlight/build_beam_pattern.gd, then run --import.


func _initialize() -> void:
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var dirt := FastNoiseLite.new()
	dirt.frequency = 0.02
	for y in 256:
		for x in 256:
			var d := Vector2(x - 127.5, y - 127.5).length() / 127.5
			var v := 0.22 * smoothstep(1.0, 0.72, d) + 0.20 * smoothstep(0.62, 0.50, d) + 0.58 * exp(-d * d * 14.0)
			v += 0.06 * exp(-pow((d - 0.56) * 22.0, 2.0))
			v *= 1.0 + dirt.get_noise_2d(x, y) * 0.28
			image.set_pixel(x, y, Color(v, v * lerpf(0.97, 0.90, d), v * lerpf(0.92, 0.76, d)))
	image.save_png("res://Models/Flashlight/beam_pattern.png")
	quit()
