extends SceneTree
## Writes the redesigned mountain heights and texture control map into the Drekavac Terrain3D regions.
## Inputs (raw world-sized arrays, 1024x1024 vertices, origin x=-750 z=-1125, 1.4648 m spacing):
##   height (float32), control (uint32, Terrain3D bit layout) and an edit mask (uint8).
## Only pixels inside the edit mask change; every other region pixel keeps its original value.
## Usage: godot --headless --path . --script res://.../apply_terrain.gd -- <input_dir>
const N := 1024
const MIN_REGION := Vector2i(-2, -3)
func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var hb := FileAccess.get_file_as_bytes(dir.path_join("height_new.f32"))
	var cb := FileAccess.get_file_as_bytes(dir.path_join("ctrl_new.u32"))
	var mb := FileAccess.get_file_as_bytes(dir.path_join("edit_mask.u8"))
	assert(hb.size() == N * N * 4 and cb.size() == N * N * 4 and mb.size() == N * N)
	var t := Terrain3D.new()
	t.vertex_spacing = 1.4648438
	root.add_child(t)
	t.data_directory = "res://DrekavacTerrainData"
	await process_frame
	await process_frame
	var rs: int = t.region_size
	var changed := 0
	for loc: Vector2i in t.data.get_region_locations():
		var ox := (loc.x - MIN_REGION.x) * rs
		var oz := (loc.y - MIN_REGION.y) * rs
		var any := false
		for z in rs:
			var row := (oz + z) * N + ox
			for x in rs:
				if mb[row + x] != 0:
					any = true
					break
			if any: break
		if not any: continue
		var region: Terrain3DRegion = t.data.get_region(loc)
		var hm: Image = region.get_height_map()
		var cm: Image = region.get_control_map()
		var hd := hm.get_data()
		var cd := cm.get_data()
		for z in rs:
			for x in rs:
				var wi := (oz + z) * N + ox + x
				if mb[wi] == 0: continue
				var ri := (z * rs + x) * 4
				for k in 4:
					hd[ri + k] = hb[wi * 4 + k]
					cd[ri + k] = cb[wi * 4 + k]
		hm.set_data(rs, rs, false, Image.FORMAT_RF, hd)
		cm.set_data(rs, rs, false, Image.FORMAT_RF, cd)
		region.set_height_map(hm)
		region.set_control_map(cm)
		region.calc_height_range()
		region.set_modified(true)
		region.set_edited(true)
		changed += 1
		print("region ", loc, " updated")
	t.data.update_maps()
	t.data.save_directory("res://DrekavacTerrainData")
	print("APPLY DONE regions=", changed)
	quit()
