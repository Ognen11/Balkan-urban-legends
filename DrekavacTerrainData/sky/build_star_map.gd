extends SceneTree
## Bakes star_catalogue.txt into star_map.res, the lookup texture of night_sky.gdshader.
## Run: godot --headless --path . --script res://DrekavacTerrainData/sky/build_star_map.gd
##
## The sky is a cube of 6 faces with CELLS x CELLS cells each. A cell lists the stars that can touch it
## (up to SLOTS, brightest first), so the shader reads a few texels per pixel instead of 8,800 stars.
## Texel: xyz = direction (x = RA 0h, y = north pole, z = RA 6h), w = magnitude step (0-1023) + colour (0-0.99).

const CELLS := 48  # keep in step with night_sky.gdshader
const SLOTS := 8

func _init() -> void:
	var folder: String = (get_script() as Script).resource_path.get_base_dir()
	var lists := []
	lists.resize(6 * CELLS * CELLS)
	for i in lists.size():
		lists[i] = []
	var stars := 0
	for line in FileAccess.get_file_as_string(folder + "/star_catalogue.txt").split("\n", false):
		if line.begins_with("#"):
			continue
		var p := line.split_floats(" ")
		var ra := deg_to_rad(p[1])
		var de := deg_to_rad(p[2])
		var dir := Vector3(cos(de) * cos(ra), sin(de), cos(de) * sin(ra))
		var packed := floorf(clampf((p[0] + 2.0) / 9.0, 0.0, 1.0) * 1023.0) + clampf((p[3] + 0.4) / 2.4, 0.0, 0.99)
		# how far the drawn star reaches, so it is never cut off at the edge of a cell
		var reach := deg_to_rad(0.42 if p[0] > 2.5 else 1.0)
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		var above := side.cross(dir)
		var cells := {_cell(dir): true}
		for ring: float in [0.5, 1.0]:
			for k in 16:
				var a := TAU * k / 16.0
				cells[_cell((dir + (side * cos(a) + above * sin(a)) * tan(reach * ring)).normalized())] = true
		for c: int in cells:
			lists[c].append(Color(dir.x, dir.y, dir.z, packed))
		stars += 1
	var image := Image.create_empty(6 * CELLS, CELLS * SLOTS, false, Image.FORMAT_RGBAF)
	image.fill(Color(0, 0, 0, -1))
	var dropped := 0
	for i in lists.size():
		dropped += maxi(lists[i].size() - SLOTS, 0)
		for s in mini(lists[i].size(), SLOTS):
			image.set_pixel(i / CELLS, (i % CELLS) * SLOTS + s, lists[i][s])
	print("stars %d, cut from full cells %d, saved: %s" % [stars, dropped, error_string(ResourceSaver.save(ImageTexture.create_from_image(image), folder + "/star_map.res", ResourceSaver.FLAG_COMPRESS))])
	quit()


## Index = (face * CELLS + column) * CELLS + row. Same layout as in the shader.
func _cell(d: Vector3) -> int:
	var a := d.abs()
	var face: int
	var uv: Vector2
	if a.x >= a.y and a.x >= a.z:
		face = 0 if d.x > 0.0 else 1
		uv = Vector2(d.y, d.z) / a.x
	elif a.y >= a.z:
		face = 2 if d.y > 0.0 else 3
		uv = Vector2(d.x, d.z) / a.y
	else:
		face = 4 if d.z > 0.0 else 5
		uv = Vector2(d.x, d.y) / a.z
	var column := clampi(int((atan(uv.x) / (PI * 0.5) + 0.5) * CELLS), 0, CELLS - 1)
	var row := clampi(int((atan(uv.y) / (PI * 0.5) + 0.5) * CELLS), 0, CELLS - 1)
	return (face * CELLS + column) * CELLS + row
