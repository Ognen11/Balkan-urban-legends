extends SceneTree
## Puts the village together: terrain, houses, trees, lights and snowfall, saved as village.tscn.
## godot --path . --windowed --resolution 320x180 --position 5000,5000 -s res://KarakundzulaVillage/Source/build_village.gd -- <folder with height.bin, control.bin, layout.json>
## It needs a window: without one Godot forgets where the fences stand. Run village_layout.py, build_village_models.py and build_houses.gd first. Overwrites the generated files.

const HOME := "res://KarakundzulaVillage/"
const G := "res://Textures/ground/"
const SNOW_TILE := 0.28
## Where the chimney stands on each kind of house, right over the hearth.
const CHIMNEYS := {"cabin_a": Vector2(0.24, -1.0), "cabin_b": Vector2(-0.24, -1.0), "stone": Vector2(-3.18, -0.5)}

var town: Node3D
var mats := {}
var meshes := {}
var trunks := PackedVector3Array()
var undersides := {}  # mesh: its lowest points


func _initialize() -> void:
	await process_frame  # Terrain3D needs a running tree
	var from: String = OS.get_cmdline_user_args()[0]
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from + "/layout.json"))
	var boxes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HOME + "Source/collision.json"))
	town = Node3D.new()
	town.name = "KarakundzulaVillage"
	get_root().add_child(town)
	_materials()
	_meshes()
	_terrain(from, layout)
	_houses(layout, boxes)
	_fences(layout, boxes)
	_add(town, load(HOME + "graveyard.tscn").instantiate(), "Graveyard")
	_forest_floor(layout)
	_snowfall()
	var prints: Node3D = load(HOME + "footprints.gd").new()
	prints.print_mesh = _print_mesh()
	_add(town, prints, "Footprints")
	prints.terrain = town.get_node("Terrain3D")
	town.set_script(load(HOME + "village.gd"))  # last, so it does not start here
	town.trunks = trunks
	town.road = PackedVector3Array(layout.road.map(func(p: Array) -> Vector3: return Vector3(p[0], p[1], p[2])))
	var scene := PackedScene.new()
	scene.pack(town)
	print("SAVED ", error_string(ResourceSaver.save(scene, HOME + "village.tscn")))
	_preview(layout)
	town.free()
	quit()


func _add(parent: Node, child: Node, label: String) -> Node:
	child.name = label
	parent.add_child(child, true)
	child.owner = town
	return child


func _keep(resource: Resource, path: String) -> Resource:
	ResourceSaver.save(resource, HOME + path)
	resource.take_over_path(HOME + path)
	return resource


# ---------- surfaces ----------
func _surface(folder: String, id: String, tint: Color, depth := 0.0, normal := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var path := "res://Textures/%s/%s_%%s_1k.jpg" % [folder, id]
	m.albedo_texture = load(path % "diff")
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = true
	m.normal_enabled = true
	m.normal_scale = normal
	m.normal_texture = load(path % "nor_gl")
	if ResourceLoader.exists(path % "arm"):
		m.roughness_texture = load(path % "arm")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.ao_enabled = true
		m.ao_texture = load(path % "arm")
		m.ao_light_affect = 0.4
	m.metallic_specular = 0.25
	if depth > 0.0:
		m.heightmap_enabled = true
		m.heightmap_scale = depth
		m.heightmap_deep_parallax = false
		m.heightmap_texture = load(path % "disp")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _materials() -> void:
	mats.Logs = _surface("wood", "wood_trunk_wall", Color(1.6, 1.5, 1.42), 0.0, 1.3)
	mats.Boards = _surface("wood", "old_planks_02", Color(0.95, 0.9, 0.86), 0.0, 1.2)
	for paint: Array in [["Blue", Color(0.30, 0.47, 0.72)], ["Green", Color(0.30, 0.52, 0.36)], ["Red", Color(0.72, 0.22, 0.17)]]:
		mats[paint[0]] = _surface("wood", "old_planks_02", paint[1], 0.0, 1.2)
	mats.Stone = _surface("walls", "broken_wall", Color(1.0, 1.0, 1.0), 2.0, 1.4)
	mats.Plaster = _surface("walls", "white_rough_plaster", Color(0.95, 0.92, 0.86), 0.0, 1.2)
	mats.Shingles = _surface("roof", "roof_slates_02", Color(0.62, 0.58, 0.55), 0.0, 1.5)
	mats.Hay = _surface("roof", "reed_roof_04", Color(0.95, 0.82, 0.6), 0.0, 1.4)
	mats.Hay.roughness = 1.0
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.09, 0.085, 0.08)
	iron.metallic = 0.7
	iron.roughness = 0.6
	mats.Iron = iron
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.012, 0.014, 0.018)
	glass.roughness = 0.12
	glass.metallic_specular = 0.6
	mats.Glass = glass
	# The same snow, at the same size, as the ground around it.
	var snow := StandardMaterial3D.new()
	snow.albedo_texture = load(G + "snow_02_albedo_height.png")
	snow.normal_enabled = true
	snow.normal_texture = load(G + "snow_02_normal_roughness.png")
	snow.roughness_texture = load(G + "snow_02_normal_roughness.png")
	snow.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	snow.metallic_specular = 0.35
	snow.uv1_triplanar = true
	snow.uv1_world_triplanar = true
	snow.uv1_scale = Vector3.ONE * SNOW_TILE
	snow.vertex_color_use_as_albedo = true
	mats.Snow = snow
	var lit := ShaderMaterial.new()
	lit.shader = load(HOME + "window_glow.gdshader")
	mats.Lit = lit
	DirAccess.make_dir_recursive_absolute(HOME + "Materials")
	for key: String in mats:
		mats[key].resource_name = key
		_keep(mats[key], "Materials/%s.tres" % key.to_lower())


func _meshes() -> void:
	for file in DirAccess.get_files_at(HOME + "Models"):
		if not file.ends_with(".glb"):
			continue
		var scene: Node = load(HOME + "Models/" + file).instantiate()
		var found: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh: ArrayMesh = found.mesh.duplicate()
		if not range(mesh.get_surface_count()).all(func(i: int) -> bool: return mats.has(mesh.surface_get_material(i).resource_name.get_slice(".", 0))):
			scene.free()  # belongs to the rooms: build_houses.gd
			continue
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, mats[mesh.surface_get_material(i).resource_name.get_slice(".", 0)])
		meshes[file.get_basename()] = _keep(mesh, "Models/%s.res" % file.get_basename())
		scene.free()


# ---------- ground and forest ----------
func _terrain(from: String, layout: Dictionary) -> void:
	var assets := Terrain3DAssets.new()
	var list: Array[Terrain3DTextureAsset] = []
	for row: Array in [["snow_02", 0.7, 0.55], ["rock_face_04", 0.22, 1.0], ["snow_03", 0.5, 0.9]]:
		var t := Terrain3DTextureAsset.new()
		t.name = row[0]
		t.id = list.size()
		t.albedo_texture = load(G + row[0] + "_albedo_height.png")
		t.normal_texture = load(G + row[0] + "_normal_roughness.png")
		t.uv_scale = SNOW_TILE if list.is_empty() else row[1]
		t.normal_depth = row[2]
		t.displacement_scale = 1.0
		list.append(t)
	assets.texture_list = list
	var trees: Array[Terrain3DMeshAsset] = []
	for kind in ["a", "b", "c"]:
		var a := Terrain3DMeshAsset.new()
		a.name = "snowy_fir_" + kind
		a.id = trees.size()
		a.scene_file = _snowy_fir(kind)
		a.last_lod = 2
		a.last_shadow_lod = 2
		a.shadow_impostor = 1
		a.lod0_range = 16.0
		a.lod1_range = 40.0
		a.lod2_range = 260.0
		trees.append(a)
	assets.mesh_list = trees
	_keep(assets, "TerrainData/assets.tres")
	for file in DirAccess.get_files_at(HOME + "TerrainData"):
		if file.begins_with("terrain3d"):
			DirAccess.remove_absolute(HOME + "TerrainData/" + file)
	var terrain := Terrain3D.new()
	terrain.data_directory = HOME + "TerrainData"  # now, while it is empty: a reload later crashes
	_add(town, terrain, "Terrain3D")
	terrain.assets = assets
	terrain.material = Terrain3DMaterial.new()
	terrain.material.world_background = 0
	terrain.collision_mode = 3  # all of it, because the Karakundzula walks far from any camera
	var height := Image.create_from_data(512, 512, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes(from + "/height.bin"))
	var control := Image.create_from_data(512, 512, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes(from + "/control.bin"))
	terrain.data.import_images([height, control, null], Vector3(-256, 0, -256), 0.0, 1.0)
	var placed := [[], [], []]
	for t: Array in layout.trees:
		var foot := Vector3(t[0], 0, t[2])
		foot.y = _foot(terrain.data, foot, 0.4 * t[4]) - 0.05
		placed[int(t[5])].append(Transform3D(Basis(Vector3.UP, deg_to_rad(t[3])).scaled(Vector3.ONE * t[4]), foot))
		trunks.append(foot)
	for k in 3:
		var list_k: Array[Transform3D] = []
		list_k.assign(placed[k])
		var colors := PackedColorArray()
		colors.resize(list_k.size())
		colors.fill(Color.WHITE)
		terrain.instancer.add_transforms(k, list_k, colors)
	terrain.data.save_directory(HOME + "TerrainData")
	print("TERRAIN regions ", terrain.data.region_locations, " trees ", trunks.size())


func _snowy_fir(kind: String) -> PackedScene:
	var tree: Node3D = load("res://Models/Vegetation/FirTree01/fir_%s_lods.scn" % kind).instantiate()
	for part: MeshInstance3D in tree.find_children("*", "MeshInstance3D", true, false):
		part.mesh = part.mesh.duplicate()
		for i in part.mesh.get_surface_count():
			var old: StandardMaterial3D = part.mesh.surface_get_material(i)
			var label := old.resource_name.to_snake_case().replace(" ", "_")
			var key: String = label + ("_" + kind if "distant" in label else "")
			if not mats.has(key):
				var m := ShaderMaterial.new()
				m.shader = load(HOME + "snowy_fir.gdshader")
				m.set_shader_parameter("albedo_map", old.albedo_texture)
				m.set_shader_parameter("normal_map", old.normal_texture)
				m.set_shader_parameter("has_normal", old.normal_texture != null)
				m.set_shader_parameter("tint", old.albedo_color)
				m.set_shader_parameter("cutout", old.alpha_scissor_threshold if old.transparency else 0.0)
				m.set_shader_parameter("snow_amount", 0.92 if "twig" in label else (0.7 if "distant" in label else 0.35))
				m.set_shader_parameter("flat_card", 1.0 if "distant" in label else 0.0)
				mats[key] = _keep(m, "Materials/%s.tres" % key)
			part.mesh.surface_set_material(i, mats[key])
	var packed := PackedScene.new()
	packed.pack(tree)
	tree.free()
	return _keep(packed, "Models/fir_%s_snow.scn" % kind)


# ---------- buildings ----------
func _houses(layout: Dictionary, boxes: Dictionary) -> void:
	var homes := _add(town, Node3D.new(), "Houses")
	var things := _add(town, Node3D.new(), "Props")
	var lights := _add(town, Node3D.new(), "Lights")
	var safe := _add(town, Node3D.new(), "Refuges")
	var cabins := 0
	var opened := 0
	var open_models: Array = load(HOME + "Source/build_houses.gd").SHELLS.values()
	for h: Dictionary in layout.houses:
		var kind: String = h.kind
		if kind == "cabin":
			kind = ["cabin_a", "cabin_b"][cabins % 2]
			cabins += 1
		var where := Transform3D(Basis(Vector3.UP, deg_to_rad(h.yaw)), Vector3(h.x, h.y, h.z))
		if kind != "church":
			_lay_snow(open_models[opened] if h.lit else h.model, where)
		if kind == "church":  # you can go in there too
			var church: Node3D = load(HOME + "Houses/church.tscn").instantiate()
			church.transform = where
			_add(homes, church, "Church")
			_light_house(kind, where, lights, safe)
		elif h.lit:  # you can go in, see build_houses.gd
			opened += 1
			var home: Node3D = load(HOME + "Houses/house_%d.tscn" % opened).instantiate()
			home.transform = where
			_add(homes, home, "House%d" % opened)
			_light_house(kind, where, lights, safe)
			var top: float = meshes[open_models[opened - 1]].get_aabb().end.y  # nothing on the house is higher than its chimney
			_smoke(lights, where * Vector3(CHIMNEYS[kind].x, top - 0.35, CHIMNEYS[kind].y))
		else:
			_solid(homes, h.model, where, boxes[h.model])
	for p: Dictionary in layout.props:
		var where := Transform3D(Basis(Vector3.UP, deg_to_rad(p.yaw)), Vector3(p.x, p.y, p.z))
		var body := _solid(things, p.kind, where, boxes[p.kind])
		if p.kind == "lantern":
			var shown: MeshInstance3D = body.get_child(0)
			for i in shown.mesh.get_surface_count():
				if shown.mesh.surface_get_material(i) == mats.Glass:
					shown.set_surface_override_material(i, mats.Lit)
			_lamp(lights, where * Vector3(0.5, 1.7, 0), "LanternLight", 1.1, 6.5)


## Lays the snow banked against a house on the ground around it, which can fall away from the house. Every house has a
## model of its own, so the model itself can change.
func _lay_snow(kind: String, where: Transform3D) -> void:
	var ground: Terrain3DData = town.get_node("Terrain3D").data
	var old: ArrayMesh = load(HOME + "Models/%s.res" % kind)  # for its materials: the open ones come from build_houses.gd
	var scene: Node = load(HOME + "Models/%s.glb" % kind).instantiate()
	var fresh: ArrayMesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
	scene.free()
	var laid := ImporterMesh.new()  # makes the simpler versions for the distance again
	for i in old.get_surface_count():
		var arrays := fresh.surface_get_arrays(i)
		if old.surface_get_material(i).resource_name == "Snow":
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k in points.size():
				if arrays[Mesh.ARRAY_TEX_UV][k].is_equal_approx(Vector2(0, 1)):
					points[k].y += minf(ground.get_surface_height(where * points[k]) - where.origin.y, 0.0)
			arrays[Mesh.ARRAY_VERTEX] = points
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			tool.generate_normals()
			arrays = tool.commit_to_arrays()
		laid.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, old.surface_get_material(i), fresh.surface_get_name(i), fresh.surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	laid.generate_lods(60, 25, [])
	meshes[kind] = _keep(laid.get_mesh(), "Models/%s.res" % kind)


func _light_house(kind: String, where: Transform3D, lights: Node, safe: Node) -> void:
	# Light from the windows falls on the snow. No shadows: it starts outside the wall.
	var spots: Array = {"cabin_a": [Vector3(0.3, 2.3, 4.0)], "cabin_b": [Vector3(-0.3, 2.3, 4.0)], "stone": [Vector3(0, 3.9, 5.2), Vector3(0.9, 1.9, 4.3)],
		"church": [Vector3(4.4, 2.7, 2.0), Vector3(-4.4, 2.7, 2.0), Vector3(0, 3.0, 8.0), Vector3(0, 9.4, 7.6)]}[kind]
	for at: Vector3 in spots:
		_lamp(lights, where * at, kind.capitalize().replace(" ", "") + "Window", 1.7, 8.5)
	var mark := Marker3D.new()
	mark.position = where.origin
	mark.set_meta(&"kind", "church" if kind == "church" else "hearth")
	mark.set_meta(&"radius", 13.0 if kind == "church" else 6.5)
	_add(safe, mark, "Church" if kind == "church" else "Hearth")
	mark.add_to_group(&"karakundzula_refuge", true)


func _lamp(parent: Node, at: Vector3, label: String, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.56, 0.24)
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.3
	lamp.light_specular = 0.1
	lamp.light_volumetric_fog_energy = 4.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 90.0
	lamp.distance_fade_length = 30.0
	lamp.position = at
	_add(parent, lamp, label)


func _solid(parent: Node, kind: String, where: Transform3D, boxes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = where
	_add(parent, body, kind.capitalize().replace(" ", ""))
	var shown := MeshInstance3D.new()
	shown.mesh = meshes[kind]
	_add(body, shown, "Mesh")
	for b: Array in boxes:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(b[3], b[4], b[5])
		shape.shape = box
		shape.position = Vector3(b[0], b[1], b[2])
		_add(body, shape, "Shape")
	return body


func _fences(layout: Dictionary, boxes: Dictionary) -> void:
	var body := StaticBody3D.new()
	_add(town, body, "Fences")
	var b: Array = boxes.fence[0]
	var pieces: Array[Transform3D] = []
	for f: Array in layout.fences:
		var from := Vector3(f[0], f[1], f[2])
		var run := Vector3(f[3], f[4], f[5]) - from
		var out := run.cross(Vector3.UP).normalized()
		pieces.append(Transform3D(Basis(run / 2.0, Vector3.UP, out), from))  # sheared, so the posts stay upright on a slope
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(run.length(), b[4], b[5])
		shape.shape = box
		shape.transform = Transform3D(Basis(run.normalized(), out.cross(run).normalized(), out), from + run / 2.0 + Vector3.UP * b[1])
		_add(body, shape, "Shape")
	_many(body, meshes.fence, pieces, "Rails")
	var ends: Array[Transform3D] = []
	for p: Array in layout.posts:
		ends.append(Transform3D(Basis.IDENTITY, Vector3(p[0], p[1], p[2])))
	_many(body, meshes.fence_post, ends, "LastPosts")


func _many(parent: Node, mesh: Mesh, places: Array[Transform3D], label: String) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	_add(parent, shown, label)


# ---------- air ----------
func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = [Color.WHITE, Color(1, 1, 1, 0)]
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _flake(size: float, color: Color) -> QuadMesh:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _soft_dot()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = m
	return q


func _snowfall() -> void:
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(17, 5, 17)
	p.direction = Vector3(0.35, -1, 0.15)
	p.spread = 9.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.7
	p.scale_min = 0.5
	p.scale_max = 1.3
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 0.35
	p.turbulence_noise_scale = 3.0
	p.turbulence_influence_min = 0.02
	p.turbulence_influence_max = 0.06
	p.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT  # none falls inside the houses
	var fall := GPUParticles3D.new()
	fall.amount = 2600
	fall.lifetime = 6.5
	fall.preprocess = 6.0
	fall.local_coords = false
	fall.process_material = p
	fall.draw_pass_1 = _flake(0.05, Color(0.66, 0.70, 0.78, 0.9))
	fall.visibility_aabb = AABB(Vector3(-24, -16, -24), Vector3(48, 24, 48))
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(town, fall, "Snowfall")


func _smoke(parent: Node, at: Vector3) -> void:
	if not meshes.has("smoke"):
		var m := ShaderMaterial.new()
		m.shader = load(HOME + "chimney_smoke.gdshader")
		m.set_shader_parameter(&"frames", load(HOME + "chimney_smoke.png"))
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)  # in strips, so that the wind can bend it
		for k in 13:
			for side: float in [0.0, 1.0]:
				tool.set_uv(Vector2(side, 1.0 - k / 12.0))
				tool.add_vertex(Vector3((side - 0.5) * 5.0, k / 12.0 * 11.0, 0))
		tool.set_material(m)
		meshes.smoke = _keep(tool.commit(), "Models/chimney_smoke.res")
	var smoke := MeshInstance3D.new()
	smoke.mesh = meshes.smoke
	smoke.position = at
	smoke.custom_aabb = AABB(Vector3(-3, 0, -3), Vector3(9, 11, 7))
	smoke.visibility_range_end = 220.0
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(parent, smoke, "Smoke")


# ---------- rocks, stumps, branches, dry grass and young firs ----------
func _forest_floor(layout: Dictionary) -> void:
	var ground: Terrain3DData = town.get_node("Terrain3D").data
	var floor_ := _add(town, Node3D.new(), "ForestFloor")
	var rock := _snowed("namaqualand_boulder_02", "", 0.62, Color(0.62, 0.62, 0.66))
	var stump := _snowed("tree_stump_01", "", 0.6)
	var sticks := ["_a", "_b", "_c"].map(func(l: String) -> Mesh: return _snowed("dry_branches_medium_01", l, 0.45))
	var bale: Node = load("res://Models/polyhaven/grass_bermuda_01/bermuda_seedheads.glb").instantiate()
	var grass: ArrayMesh = bale.find_children("*", "MeshInstance3D", true, false)[0].mesh.duplicate()
	bale.free()
	grass.surface_set_material(0, load("res://Models/polyhaven/grass_bermuda_01/bermuda_grass_material.tres"))
	_keep(grass, "Models/dry_grass.res")
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var patches := FastNoiseLite.new()
	patches.seed = 3
	patches.frequency = 0.035
	var keep_off: Array = layout.houses.map(func(h: Dictionary) -> Vector2: return Vector2(h.x, h.z))
	var yard := Rect2(layout.yard.x - layout.yard.half[0], layout.yard.z - layout.yard.half[1], layout.yard.half[0] * 2, layout.yard.half[1] * 2)
	var young: Array[Array] = [[], [], []]
	var tufts := {}
	var counts := {"rocks": 0, "stumps": 0, "sticks": 0, "tufts": 0, "young firs": 0}
	for k in 34000:
		var x := dice.randf_range(-125, 105)
		var z := dice.randf_range(-95, 185)
		var thick := patches.get_noise_2d(x, z)
		if thick < 0.05 or yard.grow(1.5).has_point(Vector2(x, z)):
			continue
		var off := INF
		for p: Array in layout.road:
			off = minf(off, Vector2(p[0] - x, p[2] - z).length())
		var near := INF
		for h: Vector2 in keep_off:
			near = minf(near, h.distance_to(Vector2(x, z)))
		if off < 2.6 or near < 7.5:
			continue
		var at := Vector3(x, 0, z)
		at.y = ground.get_surface_height(at)
		var up := ground.get_normal(at)
		var spin := Basis(Vector3.UP, dice.randf() * TAU)
		var turn := Basis(Quaternion(Vector3.UP, up.slerp(Vector3.UP, 0.4))) * spin
		var flat := Basis(Quaternion(Vector3.UP, up)) * spin
		var dart := dice.randf()
		if dart < 0.02:
			var size := dice.randf_range(0.3, 1.0)
			_lay(floor_, rock, _settle(rock, Transform3D(flat.scaled(Vector3.ONE * size), at), 0.2 * size), 90.0, "Rock", size > 0.55)
			counts.rocks += 1
		elif dart < 0.026 and near > 14.0:
			_lay(floor_, stump, _settle(stump, Transform3D(turn.scaled(Vector3.ONE * dice.randf_range(0.6, 1.0)), at), 0.02), 70.0, "Stump", true)
			counts.stumps += 1
		elif dart < 0.05 and near > 13.0 and off > 6.0:
			young[dice.randi() % 3].append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * dice.randf_range(0.07, 0.2)), Vector3(x, _foot(ground, at, 0.08) - 0.02, z)))
			counts["young firs"] += 1
		elif dart < 0.08:
			var stick: Mesh = sticks[dice.randi() % 3]
			_lay(floor_, stick, _settle(stick, Transform3D(flat.scaled(Vector3.ONE * dice.randf_range(1.2, 2.2)), at) * Transform3D(Basis.IDENTITY, -stick.get_aabb().get_center()), 0.02), 45.0, "Branch", false)
			counts.sticks += 1
		elif thick > 0.16:
			var key := Vector2i(floori(x / 16.0), floori(z / 16.0))
			if not tufts.has(key):
				tufts[key] = []
			tufts[key].append(Transform3D(flat.scaled(Vector3(2.2, dice.randf_range(1.8, 3.4), 2.2)), at - up * 0.05))
			counts.tufts += 1
	for key: Vector2i in tufts:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = grass
		many.instance_count = tufts[key].size()
		for i in many.instance_count:
			many.set_instance_transform(i, tufts[key][i])
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = many
		shown.visibility_range_end = 48.0
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(floor_, shown, "DryGrass")
	for kind in 3:
		var list: Array[Transform3D] = []
		list.assign(young[kind])
		var white := PackedColorArray()
		white.resize(list.size())
		white.fill(Color.WHITE)
		town.get_node("Terrain3D").instancer.add_transforms(kind, list, white)
	ground.save_directory(HOME + "TerrainData")
	print("FLOOR ", counts)


## The lowest ground around a trunk. get_height() is only right on whole metres, get_surface_height() everywhere.
func _foot(ground: Terrain3DData, at: Vector3, radius: float) -> float:
	var low := ground.get_surface_height(at)
	for k in 8:
		low = minf(low, ground.get_surface_height(at + Vector3(radius, 0, 0).rotated(Vector3.UP, k * TAU / 8)))
	return low


## Moves a thing down or up until no side of it hangs in the air: both ends of a long one, eight sides of a round one.
func _settle(mesh: Mesh, where: Transform3D, deep: float) -> Transform3D:
	var ground: Terrain3DData = town.get_node("Terrain3D").data
	if not undersides.has(mesh):
		var low := {}
		for p in mesh.get_faces():
			var cell := Vector2i((Vector2(p.x, p.z) / 0.05).floor())
			if not low.has(cell) or p.y < low[cell].y:
				low[cell] = p
		undersides[mesh] = PackedVector3Array(low.values())
	var box := mesh.get_aabb()
	var middle := box.get_center()
	var long := box.size.z > box.size.x * 3.0
	var sides := {}
	for p: Vector3 in undersides[mesh]:
		var from := p - middle
		if long and absf(from.z) < box.size.z * 0.3:
			continue
		var side := int(from.z > 0) if long else int((atan2(from.z, from.x) + PI) / TAU * 7.999)
		var at := where * p
		sides[side] = minf(sides.get(side, INF), at.y - ground.get_surface_height(at))
	where.origin.y -= sides.values().max() + deep
	return where


## The village's own copy of a scanned model, with snow on top. label: which of the pieces in the file.
func _snowed(id: String, label: String, deep: float, tint := Color.WHITE) -> ArrayMesh:
	var scene: Node = load("res://Models/polyhaven/%s/%s_1k.gltf" % [id, id]).instantiate()
	var piece: MeshInstance3D = scene.find_children("*" + label, "MeshInstance3D", true, false)[0]
	var mesh: ArrayMesh = piece.mesh.duplicate()
	for i in mesh.get_surface_count():
		var old: BaseMaterial3D = mesh.surface_get_material(i)
		var m := ShaderMaterial.new()
		m.shader = load(HOME + "snowed.gdshader")
		m.set_shader_parameter(&"albedo_map", old.albedo_texture)
		m.set_shader_parameter(&"normal_map", old.normal_texture)
		m.set_shader_parameter(&"snow_map", load(G + "snow_02_albedo_height.png"))
		m.set_shader_parameter(&"tint", tint)
		m.set_shader_parameter(&"deep", deep)
		mesh.surface_set_material(i, m)
	scene.free()
	return _keep(mesh, "Models/snowed_%s%s.res" % [id, label])


func _lay(parent: Node, mesh: Mesh, where: Transform3D, far: float, label: String, solid: bool) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.transform = where
	shown.visibility_range_end = far
	_add(parent, shown, label)
	if solid:
		var key := label + "_solid"
		if not meshes.has(key):
			meshes[key] = mesh.create_convex_shape(true, true)
		var body := StaticBody3D.new()
		_add(shown, body, "Solid")
		var shape := CollisionShape3D.new()
		shape.shape = meshes[key]
		_add(body, shape, "Shape")


# ---------- one boot print ----------
func _print_mesh() -> Mesh:
	var m := ShaderMaterial.new()
	m.shader = load(HOME + "footprint.gdshader")
	var card := PlaneMesh.new()
	card.size = Vector2(0.30, 0.52)
	card.material = m
	return _keep(card, "Models/footprint.res")


# ---------- a scene to walk around in ----------
func _preview(layout: Dictionary) -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var night := ShaderMaterial.new()
	night.shader = load(HOME + "night_sky.gdshader")
	sky.sky_material = night
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.56, 0.68)
	env.ambient_light_energy = 0.06
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.054, 0.074)
	env.fog_light_energy = 1.0
	env.fog_density = 0.0075
	env.fog_sky_affect = 0.0
	env.fog_height = 9.0  # mist in the low ground
	env.fog_height_density = 0.025
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 1.6
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.volumetric_fog_density = 0.048  # the settings menu takes a quarter of it
	env.volumetric_fog_albedo = Color(0.8, 0.86, 1.0)
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_sky_affect = 0.0
	env.set_meta(&"lamp_fog", true)  # keeps the mist around the lamps on from Medium up
	_keep(env, "night_environment.tres")
	var scene := Node3D.new()
	scene.name = "VillagePreview"
	var put := func(node: Node, label: String) -> void:
		node.name = label
		scene.add_child(node)
		node.owner = scene
	var world := WorldEnvironment.new()
	world.environment = env
	put.call(world, "WorldEnvironment")
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-33, 128, 0)
	moon.light_color = Color(0.80, 0.87, 1.0)
	moon.light_energy = 0.11
	moon.light_specular = 0.4
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 75.0
	moon.shadow_blur = 1.4
	put.call(moon, "MoonLight")
	put.call((load(HOME + "village.tscn") as PackedScene).instantiate(), "Village")
	var player: Node3D = load("res://player.tscn").instantiate()
	var a: Array = layout.road[36]
	var b: Array = layout.road[46]
	player.position = Vector3(a[0], a[1] + 1.2, a[2])
	player.rotation.y = atan2(a[0] - b[0], a[2] - b[2])
	put.call(player, "CharacterBody3D")
	var packed := PackedScene.new()
	packed.pack(scene)
	print("PREVIEW ", error_string(ResourceSaver.save(packed, HOME + "village_preview.tscn")))
	scene.free()
