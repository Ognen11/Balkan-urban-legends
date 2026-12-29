@tool
extends EditorScript
## Mountain render-distance optimisation (Dec 16 2026). Original scene and meshes are in
## C:/Games/Balkan_Urban_Legends/Backups/mountain_perf_2026-12-16/.
##
## The mountain's rocks and small plants were stored in MultiMesh chunks up to ~150 m wide, with
## no draw distance in the editor (and none at all for cliffs/bedrock in game) and shadows on
## thousands of 8k-triangle pebbles (~70 M triangles in view). Godot measures draw distance and
## picks mesh LOD per chunk, from the chunk's centre, so big chunks can't be culled or LOD'ed.
## This re-splits each group into small cells, gives every cell a draw distance (scaled at runtime
## by "Small detail distance" via mountain_ritual.gd), turns shadows off for pebbles/gravel, and
## generates LODs for the two shrub meshes that had none. Close up nothing changes (full-detail
## LOD 0); far away things use lower LODs and then disappear.

const SCENE := "res://Models/DrekavacCamp/drekavacmountainritual/scenes/DrekavacMountainRitual.tscn"
const SHRUB_MESHES := ["res://Models/polyhaven/shrub_02/shrub_b.res", "res://Models/polyhaven/shrub_02/shrub_d.res"]

# group path: [cell size m (0 = keep chunks), draw distance m, shadows (true/false/null = keep)]
const RULES := {
	"RockFormations/SmallRocks": [24.0, 45.0, false],
	"RockFormations/Gravel": [16.0, 30.0, false],
	"RockFormations/LargeBoulders": [48.0, 150.0, null],
	"RockFormations/LargeCliffs": [64.0, 300.0, null],
	"RockFormations/ExposedBedrock": [64.0, 300.0, null],
	"Vegetation/Shrubs": [0.0, 80.0, null],
	"Vegetation/Moss": [24.0, 50.0, null],
	"Vegetation/DeadBranches": [24.0, 50.0, null],
	"Vegetation/DeadVegetation": [24.0, 55.0, null],
	"Vegetation/ExposedRoots": [24.0, 60.0, null],
	"Vegetation/Stumps": [32.0, 80.0, null],
	"Vegetation/FallenTrees": [48.0, 100.0, null],
}

func _apply(mmi: GeometryInstance3D, rule: Array) -> void:
	mmi.visibility_range_end = rule[1]
	mmi.visibility_range_end_margin = rule[1] * 0.1
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if rule[2] != null:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if rule[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _stride(mm: MultiMesh) -> int:
	return 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)

func _rechunk(group: Node3D, rule: Array, owner_root: Node) -> Vector2i:
	var cell: float = rule[0]
	var buckets := {}   # key -> {template, mm_template, cells: {Vector2i: PackedFloat32Array}}
	var old: Array[Node] = []
	for child in group.get_children():
		var src := child as MultiMeshInstance3D
		if src == null or src.multimesh == null or src.get_child_count() > 0:
			continue
		var mm := src.multimesh
		var key := [mm.mesh, src.material_override, mm.use_colors, mm.use_custom_data]
		var b: Dictionary = buckets.get_or_add(str(key), {"template": src, "mm": mm, "cells": {}})
		var stride := _stride(mm)
		var buf := mm.buffer
		for i in mm.instance_count:
			var o := i * stride
			var t := Transform3D(Basis(Vector3(buf[o], buf[o + 4], buf[o + 8]), Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
				Vector3(buf[o + 2], buf[o + 6], buf[o + 10])), Vector3(buf[o + 3], buf[o + 7], buf[o + 11]))
			t = src.transform * t
			var c := Vector2i(floori(t.origin.x / cell), floori(t.origin.z / cell))
			var data: Array = b.cells.get_or_add(c, [])
			var extra := PackedFloat32Array()
			for k in range(12, stride):
				extra.append(buf[o + k])
			data.append([t, extra])
		old.append(src)
	var made := 0
	for bk in buckets:
		var b: Dictionary = buckets[bk]
		var template: MultiMeshInstance3D = b.template
		var src_mm: MultiMesh = b.mm
		var aabb: AABB = src_mm.mesh.get_aabb()
		for c: Vector2i in b.cells:
			var items: Array = b.cells[c]
			var center := Vector3.ZERO
			for it in items:
				center += it[0].origin
			center /= items.size()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = src_mm.use_colors
			mm.use_custom_data = src_mm.use_custom_data
			mm.mesh = src_mm.mesh
			mm.instance_count = items.size()
			var stride := _stride(mm)
			var buf := PackedFloat32Array()
			buf.resize(items.size() * stride)
			var box := AABB()
			for i in items.size():
				var t: Transform3D = items[i][0]
				t.origin -= center
				var o := i * stride
				var bs := t.basis
				buf[o] = bs.x.x; buf[o + 1] = bs.y.x; buf[o + 2] = bs.z.x; buf[o + 3] = t.origin.x
				buf[o + 4] = bs.x.y; buf[o + 5] = bs.y.y; buf[o + 6] = bs.z.y; buf[o + 7] = t.origin.y
				buf[o + 8] = bs.x.z; buf[o + 9] = bs.y.z; buf[o + 10] = bs.z.z; buf[o + 11] = t.origin.z
				var extra: PackedFloat32Array = items[i][1]
				for k in extra.size():
					buf[o + 12 + k] = extra[k]
				var ib := t * aabb
				box = ib if i == 0 else box.merge(ib)
			mm.buffer = buf
			mm.custom_aabb = box.grow(0.5)
			var node := template.duplicate(0) as MultiMeshInstance3D
			for ch in node.get_children():
				node.remove_child(ch)
				ch.free()
			node.multimesh = mm
			node.transform = Transform3D(Basis(), center)
			node.name = "%s_%d_%d" % [String(template.name).rstrip("-_0123456789"), c.x, c.y]
			_apply(node, rule)
			group.add_child(node, true)
			node.owner = owner_root
			made += 1
	for n in old:
		group.remove_child(n)
		n.free()
	return Vector2i(old.size(), made)

func _add_lods(path: String) -> void:
	var mesh := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE) as ArrayMesh
	if mesh == null:
		print("[mtn] lod: cannot load ", path)
		return
	var has_lods := false
	for s in mesh.get_surface_count():
		if not (RenderingServer.mesh_get_surface(mesh.get_rid(), s).get("lods", []) as Array).is_empty():
			has_lods = true
	if has_lods:
		print("[mtn] lod: already has LODs ", path)
		return
	var im := ImporterMesh.new()
	for s in mesh.get_surface_count():
		im.add_surface(mesh.surface_get_primitive_type(s), mesh.surface_get_arrays(s), [], {}, mesh.surface_get_material(s), mesh.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	var out := im.get_mesh()
	out.take_over_path(path)
	var err := ResourceSaver.save(out, path)
	print("[mtn] lod: %s -> %d lods, save=%s" % [path.get_file(), (RenderingServer.mesh_get_surface(out.get_rid(), 0).get("lods", []) as Array).size(), error_string(err)])

func _run() -> void:
	for p in SHRUB_MESHES:
		_add_lods(p)
	var packed := ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var root := packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	for path in RULES:
		var group := root.get_node_or_null(path) as Node3D
		if group == null:
			print("[mtn] missing group ", path)
			continue
		var rule: Array = RULES[path]
		if rule[0] > 0.0:
			var r := _rechunk(group, rule, root)
			print("[mtn] %s: %d chunks -> %d cells of %d m, draw distance %d m" % [path, r.x, r.y, rule[0], rule[1]])
		else:
			var n := 0
			for gi in group.find_children("*", "GeometryInstance3D", true, false):
				_apply(gi, rule)
				n += 1
			print("[mtn] %s: %d nodes, draw distance %d m" % [path, n, rule[1]])
	var out := PackedScene.new()
	var err := out.pack(root)
	if err == OK:
		err = ResourceSaver.save(out, SCENE)
	print("[mtn] saved scene: ", error_string(err))
	root.free()
	print("[mtn] done")
