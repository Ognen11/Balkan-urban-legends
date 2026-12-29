extends SceneTree
## Editor-compatible rebuild tool for the Drekavac mountain (final chapter).
## 1. Bakes the Blender-built GLBs in models/source into mesh resources (models/meshes/*.res)
##    with the mountain materials assigned.
## 2. Builds the reusable sub-scenes (altar, three ritual pillars, binding circle, sanctuary
##    architecture, hermit shelter, forbidden entrance) and the main DrekavacMountainRitual.tscn
##    from the JSON layout data (terrain/route.json, rocks.json, veg.json, models/source/*_meta.json).
## Everything is saved as normal, editable scenes; nothing is generated at runtime.
## Usage:  godot --headless --path . --script res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/build_mountain_scene.gd

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/"
const SRC := ROOT + "models/source/"
const MESH_DIR := ROOT + "models/meshes/"
const SCENES := ROOT + "scenes/"
const PARTS := ROOT + "scenes/parts/"
const PAL := "res://Models/DrekavacCamp/drekavacoldbigruin/"
const MATS := {
	"PR_FortTrim": "mr_fort_trim", "PR_Slates": "mr_slates", "PR_FloorStone": "mr_floor_stone", "PR_Dirt": "mr_dirt",
	"PR_Beam": "mr_beam", "PR_Planks": "mr_planks", "PR_DoorPlanks": "mr_door_planks", "PR_FortWall": "mr_fort_wall",
	"PR_BrokenWall": "mr_broken_wall", "MR_AncientBlock": "mr_ancient_block", "MR_AltarStone": "mr_altar_stone",
	"MR_PillarStone": "mr_pillar_stone", "MR_CircleStone": "mr_circle_stone", "MR_Wax": "mr_wax", "MR_Root": "mr_root",
	"MR_SignBoardA": "mr_sign_board_a", "MR_SignBoardB": "mr_sign_board_b",
}
const GLBS := ["mr_altar.glb", "mr_pillar_eye.glb", "mr_pillar_hand.glb", "mr_pillar_heart.glb", "mr_binding_circle.glb",
	"mr_sanctuary.glb", "mr_shelter.glb", "mr_entrance.glb", "mr_path_structures.glb", "mr_props.glb", "mr_statue_broken.glb"]
const ROCK_MESHES := PAL + "models/meshes/"
const BIG_ROCKS := ["ph_rock_moss_set_01_rock01", "ph_rock_moss_set_01_rock03", "ph_rock_moss_set_02_rock07", "ph_rock_moss_set_02_rock09", "ph_rock_moss_set_02_rock12"]
const MID_ROCKS := ["ph_rock_moss_set_01_rock02", "ph_rock_moss_set_01_rock04", "ph_rock_moss_set_01_rock05", "ph_rock_moss_set_02_rock08", "ph_rock_moss_set_02_rock10", "ph_rock_moss_set_02_rock11"]
const SMALL_ROCKS := ["ph_rock_moss_set_01_rock06", "ph_rock_moss_set_02_rock13", "ph_rock_moss_set_02_rock11"]
const STATUE := PAL + "models/polyhaven/gothic_statue/gothic_statue_1k.gltf"

var meshes := {}
var report: Array[String] = []
var statue_material: Material
var _uid := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PARTS))
	_bake_meshes()
	var parts := _build_parts()
	_build_main(parts)
	var f := FileAccess.open(ROOT + "models/bake_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(report))
	print("BUILD DONE meshes=%d" % meshes.size())
	quit()


# ------------------------------------------------------------------ meshes
const UVFix := preload("res://Models/DrekavacCamp/drekavacmountainritual/scripts/tools/uv_stretch_fix.gd")

func _bake_meshes() -> void:
	var statue_scene := (load(STATUE) as PackedScene).instantiate()
	for mi in statue_scene.find_children("*", "MeshInstance3D", true, false):
		statue_material = (mi as MeshInstance3D).mesh.surface_get_material(0)
		ResourceSaver.save((mi as MeshInstance3D).mesh, MESH_DIR + "cc0_gothic_statue.res", ResourceSaver.FLAG_COMPRESS)
		meshes["StatueWhole"] = load(MESH_DIR + "cc0_gothic_statue.res")
	statue_scene.free()
	for glb in GLBS:
		var packed := load(SRC + glb) as PackedScene
		if not packed:
			report.append("MISSING " + glb)
			continue
		var scene := packed.instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var mesh := mi.mesh as ArrayMesh
			if not mesh:
				continue
			for i in mesh.get_surface_count():
				var current := mesh.surface_get_material(i)
				var key := current.resource_name if current else mesh.surface_get_name(i)
				if MATS.has(key):
					mesh.surface_set_material(i, load(ROOT + "materials/" + MATS[key] + ".tres"))
				elif glb == "mr_statue_broken.glb" and statue_material:
					mesh.surface_set_material(i, statue_material)
				else:
					report.append("UNMAPPED material %s on %s" % [key, mi.name])
			var mesh_name := String(mi.name)
			mesh.resource_name = mesh_name
			UVFix.fix_mesh(mesh)
			var path := MESH_DIR + "mr_" + mesh_name.to_snake_case() + ".res"
			var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
			meshes[mesh_name] = load(path)
			report.append("%s %s surfaces=%d err=%d" % [glb, mesh_name, mesh.get_surface_count(), err])
		scene.free()


## Single mesh of a CC0 glTF/GLB scene, saved once into models/meshes so MultiMeshes can share it.
func _glb_mesh(path: String, name: String) -> Mesh:
	var dst := MESH_DIR + name + ".res"
	var packed := load(path) as PackedScene
	if not packed:
		report.append("veg scene missing " + path)
		return null
	var probe := packed.instantiate()
	var mis := probe.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (mis[0] as MeshInstance3D).mesh if not mis.is_empty() else null
	probe.free()
	if mesh == null: return null
	ResourceSaver.save(mesh, dst, ResourceSaver.FLAG_COMPRESS)
	return load(dst)


## Explicit visibility range for every geometry below `root` (fades out, scaled by the
## "Small detail distance" setting at runtime through mountain_ritual.gd).
func _ranges(root: Node, distance: float) -> void:
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		g.visibility_range_end = distance
		g.visibility_range_end_margin = distance * 0.15
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Rock skin over steep terrain (built by scripts/tools/build_cliff_skin.gd): stops the terrain
## texture stretching on cliffs, the narrow passage and steep river banks.
func _cliff_skin(terrain: Node, R: Node) -> void:
	var skin := _node(terrain, "CliffSkin", R)
	skin.set_meta("info", "Triplanar rock shell over every terrain slope steeper than ~40 degrees (no stretching). Rebuild with scripts/tools/build_cliff_skin.gd after terrain edits. Collision stays on the terrain.")
	var mat: Material = load(ROOT + "materials/mr_cliff_skin.tres")
	var dir := MESH_DIR + "cliff_skin/"
	var files := DirAccess.get_files_at(dir)
	files.sort()
	for f in files:
		if not f.ends_with(".res"): continue
		var mi := MeshInstance3D.new()
		mi.name = f.get_basename()
		mi.mesh = load(dir + f)
		mi.material_override = mat
		mi.visibility_range_end = 600.0
		mi.visibility_range_end_margin = 60.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		skin.add_child(mi)
		mi.owner = R
	report.append("cliff skin tiles=%d" % skin.get_child_count())


func _mesh(name: String) -> Mesh:
	if not meshes.has(name):
		push_error("mesh missing: " + name)
		return null
	return meshes[name]


# ------------------------------------------------------------------ helpers
func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _node(parent: Node, name: String, owner: Node, type := "Node3D") -> Node3D:
	var n: Node3D = ClassDB.instantiate(type)
	n.name = name
	parent.add_child(n)
	n.owner = owner
	return n


func _marker(parent: Node, name: String, owner: Node, pos: Vector3, meta := {}) -> Marker3D:
	var m := Marker3D.new()
	m.name = name
	m.position = pos
	for k in meta:
		m.set_meta(k, meta[k])
	parent.add_child(m)
	m.owner = owner
	return m


func _mesh_node(parent: Node, name: String, owner: Node, mesh: Mesh, xform := Transform3D.IDENTITY, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.transform = xform
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.owner = owner
	return mi


func _colliders(parent: Node, name: String, owner: Node, boxes: Array, xform := Transform3D.IDENTITY) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.transform = xform
	parent.add_child(body)
	body.owner = owner
	var i := 0
	for b in boxes:
		var cs := CollisionShape3D.new()
		cs.name = "%s_%d" % [String(b.get("tag", "shape")), i]
		if b.has("cyl"):
			var cy := CylinderShape3D.new()
			cy.radius = b.r
			cy.height = maxf(0.05, b.h)
			cs.shape = cy
			cs.position = _v(b.c)
		else:
			var bx := BoxShape3D.new()
			bx.size = _v(b.s).abs().max(Vector3.ONE * 0.05)
			cs.shape = bx
			var basis := Basis(Vector3.UP, deg_to_rad(b.get("yaw", 0.0)))
			if b.has("rot"):
				var r: Array = b.rot
				basis = Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2])), EULER_ORDER_YXZ)
			cs.transform = Transform3D(basis, _v(b.c))
		body.add_child(cs)
		cs.owner = owner
		i += 1
	return body


func _frame(meta: Dictionary) -> Transform3D:
	var o: Array = meta.origin
	return Transform3D(Basis(Vector3.UP, meta.yaw), Vector3(o[0], o[1], o[2]))


func _save(root: Node, path: String) -> PackedScene:
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("pack failed " + path)
	err = ResourceSaver.save(packed, path)
	report.append("saved %s err=%d" % [path, err])
	root.free()
	return load(path)


func _instance(parent: Node, owner: Node, scene: PackedScene, name: String, xform: Transform3D) -> Node3D:
	var n := scene.instantiate() as Node3D
	n.name = name
	n.transform = xform
	parent.add_child(n)
	n.owner = owner
	return n


func _exclusion(parent: Node, owner: Node, name: String, center: Vector3, size: Vector3, yaw: float) -> void:
	var cs := CollisionShape3D.new()
	cs.name = name
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	cs.add_to_group(&"terrain_scatter_exclusion", true)
	parent.add_child(cs)
	cs.owner = owner


# ------------------------------------------------------------------ sub-scenes
func _build_parts() -> Dictionary:
	var parts := {}
	var altar_anchor: Dictionary = _json(SRC + "mr_altar_anchors.json")
	# ---- central altar ----
	var altar := Node3D.new()
	altar.name = "CentralAltar"
	_mesh_node(altar, "AltarMesh", altar, _mesh("Altar"))
	var basin := _marker(altar, "BloodBasin", altar, _v(altar_anchor.BloodBasin), {"purpose": "Pour the Blood of a Dead Drekavac here"})
	var channels := _node(altar, "BloodChannels", altar)
	for k in ["BloodChannelFront", "BloodChannelLeft", "BloodChannelRight"]:
		_marker(channels, k.trim_prefix("BloodChannel"), altar, _v(altar_anchor[k]))
	_marker(altar, "CrossSocket", altar, _v(altar_anchor.CrossSocket), {"purpose": "The village cross stands upright in this slot"})
	_marker(altar, "CarvedInscriptions", altar, Vector3(0, 0.88, 0.74), {"info": "Runic band, recessed panels with Eye, Hand and Heart reliefs"})
	var col := _colliders(altar, "Collision", altar, [
		{"c": [0, 0.2, 0], "s": [3.0, 0.4, 2.0], "tag": "plinth"},
		{"c": [0, 0.8, 0], "s": [2.45, 0.85, 1.5], "tag": "body"},
		{"c": [0, 1.24, 0], "s": [2.74, 0.24, 1.74], "tag": "slab"},
		{"c": [0, 1.7, -0.6], "s": [0.62, 0.75, 0.3], "tag": "headstone"}])
	col.collision_layer = 1
	_marker(altar, "InteractionAnchor", altar, _v(altar_anchor.InteractionAnchor), {"prompt": "altar"})
	var fx := _node(altar, "EffectsAnchors", altar)
	_marker(fx, "BloodEffect", altar, _v(altar_anchor.BloodEffect))
	_marker(fx, "CrossEffect", altar, _v(altar_anchor.CrossEffect))
	_marker(fx, "AltarAudio", altar, _v(altar_anchor.AltarAudio))
	_marker(fx, "AnimationPivot", altar, Vector3(0, 1.36, 0))
	parts["altar"] = _save(altar, PARTS + "CentralAltar.tscn")
	# ---- pillars ----
	var pa: Dictionary = _json(SRC + "mr_pillar_anchors.json")
	for spec in [["EyePillar", "EyePillar", "Eye", "Witness"], ["HandPillar", "HandPillar", "Hand", "Sacrifice"], ["HeartPillar", "HeartPillar", "Heart", "Life"]]:
		var p := Node3D.new()
		p.name = spec[0]
		p.set_meta("symbol", spec[2])
		p.set_meta("meaning", spec[3])
		var a: Dictionary = pa[spec[0]]
		_mesh_node(p, "Mesh", p, _mesh(spec[1]))
		_marker(p, "Symbol", p, _v(a.Symbol), {"symbol": spec[2]})
		var h: float = a.height
		var pc := _colliders(p, "Collision", p, [{"c": [0, 0.35, 0], "s": [1.8, 0.75, 1.8], "tag": "base"},
			{"cyl": true, "c": [0, (0.7 + h) * 0.5, 0], "r": 0.55, "h": h - 0.7, "tag": "shaft"}])
		pc.collision_layer = 1
		_marker(p, "InteractionAnchor", p, _v(a.InteractionAnchor), {"prompt": spec[2].to_lower() + "_pillar"})
		_marker(p, "EffectsAnchor", p, _v(a.EffectsAnchor))
		parts[spec[0]] = _save(p, PARTS + "RitualPillar_%s.tscn" % spec[2])
	# ---- binding circle ----
	var bc := Node3D.new()
	bc.name = "BindingCircle"
	_mesh_node(bc, "StoneFloor", bc, _mesh("BindingCircleStone"))
	_marker(bc, "CarvedSymbols", bc, Vector3(0, 0.62, 3.5), {"info": "28 runes between the outer and inner rings"})
	var rc := _node(bc, "RitualChannels", bc)
	for k in 6:
		var ang := TAU * k / 6.0 + PI / 6.0
		_marker(rc, "Spoke%d" % k, bc, Vector3(sin(ang) * 1.8, 0.62, -cos(ang) * 1.8))
	_marker(bc, "CreatureBindingAnchor", bc, Vector3(0, 0.62, 0), {"radius": 4.25})
	var bfx := _node(bc, "EffectsAnchors", bc)
	_marker(bfx, "OuterRing", bc, Vector3(0, 0.66, 4.36))
	_marker(bfx, "InnerRing", bc, Vector3(0, 0.66, 2.7))
	_marker(bfx, "Centre", bc, Vector3(0, 0.7, 0))
	var bcol := _colliders(bc, "Collision", bc, [{"cyl": true, "c": [0, 0.47, 0], "r": 4.68, "h": 0.3, "tag": "circle"}])
	parts["circle"] = _save(bc, PARTS + "BindingCircle.tscn")
	# ---- sanctuary architecture ----
	var smeta: Dictionary = _json(SRC + "mr_sanctuary_meta.json")
	var arch := Node3D.new()
	arch.name = "Architecture"
	var found := _node(arch, "StoneFoundation", arch)
	var plat := _node(arch, "CircularPlatform", arch)
	_mesh_node(plat, "PlatformStones", arch, _mesh("SanctuaryPlatform"))
	var walls := _node(arch, "OuterWalls", arch)
	_mesh_node(walls, "RuinedWallRing", arch, _mesh("SanctuaryOuterWall"))
	var arches := _node(arch, "BrokenArches", arch)
	_mesh_node(arches, "Colonnade", arch, _mesh("SanctuaryColonnade"))
	var stairs := _node(arch, "EntranceStaircase", arch)
	_mesh_node(stairs, "GateAndSteps", arch, _mesh("SanctuaryGate"))
	_node(arch, "CollapsedStructures", arch)
	var groups := {"platform": plat, "dais": plat, "channel": plat, "column": arches, "drum": arches, "gate_pier": stairs, "lintel": stairs}
	var sorted := {}
	for b in smeta.colliders:
		var tag: String = b.get("tag", "")
		var key := "walls"
		for g in groups:
			if tag.begins_with(g): key = g
		if not sorted.has(key): sorted[key] = []
		sorted[key].append(b)
	for key in sorted:
		var parent: Node = groups.get(key, walls)
		_colliders(parent, "Collision_" + key, arch, sorted[key])
	found.set_meta("info", "Rubble fill under the platform paving is part of PlatformStones; collision is the platform cylinders.")
	parts["arch"] = _save(arch, PARTS + "SanctuaryArchitecture.tscn")
	parts["smeta"] = smeta
	# ---- hermit shelter ----
	var hmeta: Dictionary = _json(SRC + "mr_shelter_meta.json")
	var sh := Node3D.new()
	sh.name = "HermitShelter"
	var base_y: float = hmeta.base
	var fnd := _node(sh, "Foundation", sh)
	var ext := _node(sh, "ExteriorWalls", sh)
	_mesh_node(ext, "StoneWalls", sh, _mesh("ShelterStone"))
	_node(sh, "InteriorWalls", sh).set_meta("info", "Single room; the fireplace mass divides the hearth corner.")
	var roof := _node(sh, "Roof", sh)
	_mesh_node(roof, "BeamsAndPlanks", sh, _mesh("ShelterRoof"))
	var doors := _node(sh, "Doors", sh)
	_marker(doors, "Doorway", sh, _v(hmeta.markers.Door))
	var wins := _node(sh, "Windows", sh)
	_marker(wins, "FrontWindow", sh, _v(hmeta.markers.Window))
	var furn := _node(sh, "Furniture", sh)
	var fy: float = hmeta.markers.ShelterFloorY
	_prop(furn, sh, PAL + "models/polyhaven/WoodenTable_01/WoodenTable_01_1k.gltf", "Table", Vector3(-0.6, fy, -0.3), 8.0)
	_prop(furn, sh, PAL + "models/polyhaven/wooden_stool_01/wooden_stool_01_1k.gltf", "Stool", Vector3(-0.4, fy, -1.2), -20.0)
	_prop(furn, sh, PAL + "models/polyhaven/wicker_basket_02/wicker_basket_02_1k.gltf", "Basket", Vector3(2.6, fy, -1.6), 40.0)
	_prop(furn, sh, PAL + "models/polyhaven/hatchet/hatchet_1k.gltf", "Hatchet", Vector3(-2.2, fy + 0.02, -1.7), 75.0, Vector3(90, 0, 0))
	var fire := _node(sh, "Fireplace", sh)
	_marker(fire, "Hearth", sh, _v(hmeta.markers.Fireplace))
	var shelves := _node(sh, "Shelves", sh)
	var st: Vector3 = _v(hmeta.markers.ShelfTop)
	_prop(shelves, sh, PAL + "models/polyhaven/book_encyclopedia_set_01/book_encyclopedia_set_01_1k.gltf", "Books", st + Vector3(-0.6, 0.02, 0), 180.0)
	_prop(shelves, sh, PAL + "models/polyhaven/ceramic_vase_01/ceramic_vase_01_1k.gltf", "Jar", st + Vector3(0.5, 0.02 - 0.48, 0), 0.0)
	_prop(shelves, sh, PAL + "models/polyhaven/metal_jug/metal_jug_1k.gltf", "Jug", st + Vector3(0.2, 0.02 - 0.96, 0), 30.0)
	var notes := _node(sh, "ResearchNotes", sh)
	_note(notes, sh, "Note_Symbols", "mr_note_symbols", Vector3(-0.75, fy + 0.79, -0.25), Vector3(-90, 12, 0))
	_note(notes, sh, "Note_Altar", "mr_note_altar", Vector3(-0.35, fy + 0.795, -0.05), Vector3(-90, -20, 0))
	_note(notes, sh, "Note_Creature", "mr_note_creature", Vector3(-1.6, fy + 1.55, 2.18), Vector3(0, 180, 3))
	var deco := _node(sh, "Decorations", sh)
	_mesh_node(deco, "WallCross", sh, _mesh("WoodCross_B"), Transform3D(Basis.from_scale(Vector3.ONE * 0.42).rotated(Vector3.UP, PI), Vector3(1.4, fy + 1.2, 2.17)), false)
	_mesh_node(deco, "CandleStubs", sh, _mesh("CandleStubs"), Transform3D(Basis.IDENTITY, Vector3(-0.9, fy + 0.77, -0.45)), false)
	_prop(deco, sh, PAL + "models/polyhaven/wooden_candlestick/wooden_candlestick_1k.gltf", "Candlestick", Vector3(-0.2, fy + 0.77, -0.55), 0.0)
	_prop(deco, sh, PAL + "models/polyhaven/vintage_oil_lamp/vintage_oil_lamp_1k.gltf", "OilLamp", st + Vector3(-1.1, 0.02 - 0.48, 0), 0.0)
	var light := _node(sh, "Lighting", sh)
	var candle := OmniLight3D.new()
	candle.name = "CandleGlow"
	candle.position = Vector3(-0.2, fy + 1.15, -0.55)
	candle.light_color = Color(1.0, 0.62, 0.32)
	candle.light_energy = 0.35
	candle.omni_range = 4.5
	candle.shadow_enabled = true
	candle.light_size = 0.05
	light.add_child(candle)
	candle.owner = sh
	var inter := _node(sh, "Interactables", sh)
	_marker(inter, "ReadSymbolsNote", sh, Vector3(-0.75, fy + 0.85, -0.25), {"note": "note_symbols"})
	_marker(inter, "ReadAltarNote", sh, Vector3(-0.35, fy + 0.85, -0.05), {"note": "note_altar"})
	_marker(inter, "ReadCreatureNote", sh, Vector3(-1.6, fy + 1.55, 2.1), {"note": "note_creature"})
	_colliders(sh, "Collision", sh, hmeta.colliders)
	var zone_parent := _node(sh, "AcousticZone", sh)
	var zone := CollisionShape3D.new()
	zone.name = "ShelterRoom"
	var zb := BoxShape3D.new()
	zb.size = Vector3(5.6, 3.2, 4.0)
	zone.shape = zb
	zone.position = Vector3(0, base_y + 1.9, 0)
	zone.set_meta(&"room", "SmallRoom")
	zone.set_meta(&"surface", "stone")
	zone.add_to_group(&"acoustic_zone", true)
	zone_parent.add_child(zone)
	zone.owner = sh
	_exclusion(fnd, sh, "ScatterExclusion", Vector3(0, base_y + 1.0, 0), Vector3(9.0, 6.0, 8.0), 0.0)
	parts["shelter"] = _save(sh, PARTS + "HermitShelter.tscn")
	parts["hmeta"] = hmeta
	# ---- forbidden entrance ----
	var emeta: Dictionary = _json(SRC + "mr_entrance_meta.json")
	var en := Node3D.new()
	en.name = "ForbiddenEntrance"
	var arch_n := _node(en, "StoneArchway", en)
	_mesh_node(arch_n, "CollapsedArch", en, _mesh("EntranceArch"))
	_colliders(arch_n, "Collision", en, emeta.colliders)
	var crosses := _node(en, "WoodenCrosses", en)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var g := func(x: float, z: float) -> float: return _ground_local(emeta, x, z)
	for spec in [[-3.2, 1.2, "WoodCross_A", 8.0], [-4.4, 3.0, "WoodCross_B", -14.0], [3.9, 0.4, "WoodCross_A", 18.0], [5.6, 6.4, "WoodCross_B", -6.0], [-5.8, 6.8, "WoodCross_A", 24.0]]:
		var pos := Vector3(spec[0], g.call(spec[0], spec[1]), spec[1])
		var bs := Basis(Vector3.UP, deg_to_rad(rng.randf_range(-40, 40))) * Basis(Vector3.FORWARD, deg_to_rad(spec[3]))
		_mesh_node(crosses, "Cross_%d" % crosses.get_child_count(), en, _mesh(spec[2]), Transform3D(bs, pos))
	var signs := _node(en, "WarningSigns", en)
	for spec in [[2.4, -2.0, "WarningSign_A", -12.0, 8.0], [-2.6, -3.2, "WarningSign_B", 20.0, -11.0]]:
		var pos := Vector3(spec[0], g.call(spec[0], spec[1]) - 0.1, spec[1])
		var bs := Basis(Vector3.UP, deg_to_rad(180.0 + spec[3])) * Basis(Vector3.FORWARD, deg_to_rad(spec[4]))
		_mesh_node(signs, String(spec[2]), en, _mesh(spec[2]), Transform3D(bs, pos))
	var markers := _node(en, "StoneMarkers", en)
	for k in emeta.markers:
		if String(k).begins_with("StoneMarker"):
			_marker(markers, k, en, _v(emeta.markers[k]))
	var edeco := _node(en, "Decorations", en)
	for spec in [[-1.2, 2.6], [1.6, 5.4]]:
		_mesh_node(edeco, "CandleStubs_%d" % edeco.get_child_count(), en, _mesh("CandleStubs"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(spec[0], g.call(spec[0], spec[1]), spec[1])), false)
	_exclusion(en, en, "ScatterExclusion", Vector3(0, 1, 3), Vector3(10.0, 6.0, 12.0), 0.0)
	parts["entrance"] = _save(en, PARTS + "ForbiddenEntrance.tscn")
	parts["emeta"] = emeta
	return parts


var _heights: PackedFloat32Array
func _height(x: float, z: float) -> float:
	if _heights.is_empty():
		_heights = FileAccess.get_file_as_bytes(ROOT + "terrain/mountain_heights_world.f32").to_float32_array()
	var fx := (x + 750.0) / 1.46484375
	var fz := (z + 1125.0) / 1.46484375
	var x0 := clampi(int(floor(fx)), 0, 1022)
	var z0 := clampi(int(floor(fz)), 0, 1022)
	var tx := clampf(fx - x0, 0, 1)
	var tz := clampf(fz - z0, 0, 1)
	var a := _heights[z0 * 1024 + x0]
	var b := _heights[z0 * 1024 + x0 + 1]
	var c := _heights[(z0 + 1) * 1024 + x0]
	var d := _heights[(z0 + 1) * 1024 + x0 + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


func _ground_local(meta: Dictionary, lx: float, lz: float) -> float:
	var w := _frame(meta) * Vector3(lx, 0, lz)
	var o: Array = meta.origin
	return _height(w.x, w.z) - o[1]


func _prop(parent: Node, owner: Node, path: String, name: String, pos: Vector3, yaw_deg: float, rot := Vector3.ZERO) -> void:
	var packed := load(path) as PackedScene
	if not packed:
		report.append("prop missing " + path)
		return
	var n := packed.instantiate() as Node3D
	n.name = name
	n.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(yaw_deg), deg_to_rad(rot.z))), pos)
	parent.add_child(n)
	n.owner = owner


func _note(parent: Node, owner: Node, name: String, mat: String, pos: Vector3, rot: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.21, 0.28)
	q.material = load(ROOT + "materials/" + mat + ".tres")
	var mi := _mesh_node(parent, name, owner, q, Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))), pos), false)


# ------------------------------------------------------------------ main scene
func _build_main(parts: Dictionary) -> void:
	var route: Dictionary = _json(ROOT + "terrain/route.json")
	var rocks: Dictionary = _json(ROOT + "terrain/rocks.json")
	var veg: Dictionary = _json(ROOT + "terrain/veg.json")
	var smeta: Dictionary = parts.smeta
	var hmeta: Dictionary = parts.hmeta
	var emeta: Dictionary = parts.emeta
	var root := Node3D.new()
	root.name = "DrekavacMountainRitual"
	root.set_script(load(ROOT + "scripts/mountain_ritual.gd"))
	var R := root
	# ---------- Terrain ----------
	var terrain := _node(R, "Terrain", R)
	terrain.set_meta("info", "The mountain is part of the shared Terrain3D world (res://DrekavacTerrainData). Heights and texture paint were rebuilt by scripts/tools/apply_terrain.gd; markers below document each landform.")
	var route_pts: Array = route.route
	var hp: Array = route.hp
	for spec in [["MountainBase", Vector3(-110, 0, -260)], ["Foothills", Vector3(-150, 0, -330)], ["MountainSlopes", Vector3(-220, 0, -480)],
			["RockyRidges", Vector3(-385, 0, -745)], ["Cliffs", Vector3(-350, 0, -705)], ["NaturalTerraces", Vector3(-239.6, 0, -397.5)], ["SummitPlateau", Vector3(-322, 0, -668)]]:
		var p: Vector3 = spec[1]
		p.y = _height(p.x, p.z)
		var n := _node(terrain, spec[0], R)
		n.position = p
	(terrain.get_node("RockyRidges") as Node3D).set_meta("summit_height", _height(-385, -745))
	_cliff_skin(terrain, R)
	# ---------- Mountain paths ----------
	var paths := _node(R, "MountainPaths", R)
	var path_meta: Dictionary = _json(SRC + "mr_path_meta.json")
	var approach := _node(paths, "ForestApproach", R)
	approach.set_meta("info", "Forest walk from the log crossing to the forbidden entrance (existing forest trail).")
	_marker(approach, "LogCrossing", R, Vector3(88, _height(88, 4), 4))
	_marker(approach, "TrailMouth", R, Vector3(-75, _height(-75, -205), -205))
	var main_path := _node(paths, "MainWindingPath", R)
	var curve := Curve3D.new()
	for i in range(0, route_pts.size(), 6):
		curve.add_point(Vector3(route_pts[i][0], hp[i] + 0.05, route_pts[i][1]))
	var path3d := Path3D.new()
	path3d.name = "RouteCurve"
	path3d.curve = curve
	main_path.add_child(path3d)
	path3d.owner = R
	main_path.set_meta("length_m", curve.get_baked_length())
	var sw := _node(paths, "Switchbacks", R)
	_switchback_markers(sw, R, route_pts, hp)
	var stairs := _node(paths, "AncientStaircases", R)
	var walls := _node(paths, "RetainingWalls", R)
	var rails := _node(paths, "WoodenRailings", R)
	_mesh_node(walls, "DrystoneWalls", R, _mesh("RetainingWalls"))
	_mesh_node(rails, "BrokenRailings", R, _mesh("Railings"), Transform3D.IDENTITY, false)
	_mesh_node(stairs, "PassageStairs", R, _mesh("PassageStairs"))
	var summit_app := _node(paths, "SummitApproach", R)
	_mesh_node(summit_app, "ApproachStairs", R, _mesh("ApproachStairs"))
	var pc_sorted := {"walls": [], "rail": [], "stairs": []}
	for b in path_meta.colliders:
		var tag: String = b.get("tag", "")
		if tag.begins_with("rail"): pc_sorted.rail.append(b)
		elif tag.begins_with("stair") or tag.begins_with("prop"): pc_sorted.stairs.append(b)
		else: pc_sorted.walls.append(b)
	_colliders(walls, "Collision", R, pc_sorted.walls)
	_colliders(rails, "Collision", R, pc_sorted.rail)
	_colliders(stairs, "Collision", R, pc_sorted.stairs)
	# ---------- Rock formations ----------
	var rf := _node(R, "RockFormations", R)
	var cliff_mat: Material = load(ROOT + "materials/mr_cliff_rock.tres")
	_rock_group(_node(rf, "LargeCliffs", R), R, _remap(rocks.big + rocks.rim, BIG_ROCKS), cliff_mat, 192.0, true, 0.0)
	_rock_group(_node(rf, "ExposedBedrock", R), R, rocks.slot, cliff_mat, 192.0, true, 0.0)
	_rock_group(_node(rf, "LargeBoulders", R), R, _remap(rocks.medium, MID_ROCKS), null, 160.0, true, 1.15)
	var small: Array = []
	var gravel: Array = []
	for r in rocks.small:
		if float(r.s) < 0.25: gravel.append(r)
		else: small.append(r)
	_rock_group(_node(rf, "SmallRocks", R), R, _remap(small, SMALL_ROCKS), null, 128.0, false, 0.0)
	_rock_group(_node(rf, "Gravel", R), R, _remap(gravel, SMALL_ROCKS), null, 128.0, false, 0.0)
	_node(rf, "RockDebris", R).set_meta("info", "Fallen blocks and rubble are part of the architecture meshes (entrance, sanctuary).")
	# ---------- Vegetation ----------
	var vg := _node(R, "Vegetation", R)
	var trees := _node(vg, "Trees", R)
	trees.set_meta("info", "Mountain firs live in the shared FirForest (DrekavacTerrainData/fir_forest.scn): re-seated onto the new terrain and thinned on rock, path and ruins by scripts/tools/reseat_mountain_firs.gd.")
	var grass := _node(vg, "Grass", R)
	grass.set_meta("info", "Grass, weeds, nettles and forest plants come from the level's ShortGrass and ForestVegetation scatter, driven by the mountain's terrain paint.")
	var ferns := _node(vg, "Ferns", R)
	_veg_group(ferns, R, veg.fern, [ROCK_MESHES + "ph_fern_02_a.res", ROCK_MESHES + "ph_fern_02_c.res"], null, 64.0)
	_ranges(ferns, 60.0)
	# meadow vegetation: tall grass clumps and shrubs on the slopes the level's ShortGrass /
	# ForestVegetation also cover near the camera (those stop at ~50 m; these carry it further)
	var clumps := _node(vg, "GrassClumps", R)
	for kind in ["seedheads", "mixed", "dry"]:
		var subset: Array = veg.get("grassclump", []).filter(func(e): return e.get("m", "") == kind)
		var mesh := _glb_mesh("res://Models/polyhaven/grass_bermuda_01/bermuda_" + kind + ".glb", "cc0_bermuda_" + kind)
		if mesh: _mm_chunks(clumps, R, mesh, subset, 48.0, load(ROOT + "materials/mr_grass_clump.tres"), false, "Grass_" + kind)
	_ranges(clumps, 58.0)
	var shrubs := _node(vg, "Shrubs", R)
	for kind in ["shrub_b", "shrub_d"]:
		var subset: Array = veg.get("shrub", []).filter(func(e): return e.get("m", "") == kind)
		_mm_chunks(shrubs, R, load("res://Models/polyhaven/shrub_02/" + kind + ".res"), subset, 80.0, null, true, kind)
	_ranges(shrubs, 95.0)
	_veg_group(_node(vg, "Moss", R), R, veg.moss, [ROCK_MESHES + "ph_mosspatch.res"], null, 96.0)
	_node(vg, "Bushes", R).set_meta("info", "Shrubs: see Vegetation/Shrubs (mountain meadows) plus ForestVegetation (Poly Haven shrub_02) near the camera.")
	_node(vg, "Weeds", R).set_meta("info", "Weeds and nettles come from ForestVegetation / ShortGrass on the mountain's soil paint.")
	var dead_mat := StandardMaterial3D.new()
	dead_mat.albedo_color = Color(0.36, 0.3, 0.22)
	dead_mat.roughness = 1.0
	_veg_group(_node(vg, "DeadVegetation", R), R, veg.deadweed, [ROCK_MESHES + "ph_weed_plant_02_a_lod0.res", ROCK_MESHES + "ph_weed_plant_02_c_lod0.res"], null, 128.0, Color(0.55, 0.45, 0.33))
	_scene_group(_node(vg, "FallenTrees", R), R, veg.log, "res://Models/Vegetation/DeadTreeTrunk/dead_tree_trunk_1k.gltf", true)
	_scene_group(_node(vg, "Stumps", R), R, veg.stump, "res://Models/polyhaven/tree_stump_01/tree_stump_01_1k.gltf", true)
	_scene_group(_node(vg, "DeadBranches", R), R, veg.branches, "res://Models/polyhaven/dry_branches_medium_01/dry_branches_medium_01_1k.gltf", false)
	var roots := _node(vg, "ExposedRoots", R)
	for k in ["Roots_A", "Roots_B", "Roots_C"]:
		var subset: Array = veg.roots.filter(func(e): return e.get("m", "") == k)
		_mm_chunks(roots, R, _mesh(k), subset, 400.0, null, false, k)
	# ---------- Forbidden entrance ----------
	var e := _instance(R, R, parts.entrance, "ForbiddenEntrance", _frame(emeta))
	# ---------- Hermit shelter ----------
	_instance(R, R, parts.shelter, "HermitShelter", _frame(hmeta))
	# ---------- Narrow passage ----------
	var nmp := _node(R, "NarrowMountainPass", R)
	var iC0: int = route.iC0
	var iC1: int = route.iC1
	var mid: int = (iC0 + iC1) / 2
	nmp.position = Vector3(route_pts[mid][0], hp[mid], route_pts[mid][1])
	var rw := _node(nmp, "RockWalls", R)
	rw.set_meta("info", "Rock walls are the carved terrain cleft lined with RockFormations/ExposedBedrock.")
	_node(nmp, "StoneStairs", R).set_meta("info", "MountainPaths/AncientStaircases/PassageStairs (173 broken steps).")
	var carved := _node(nmp, "CarvedSymbols", R)
	var wood := _node(nmp, "WoodenSupports", R)
	wood.set_meta("info", "Wedged timbers are part of MountainPaths/AncientStaircases/PassageStairs.")
	var debris := _node(nmp, "Debris", R)
	var enc := _node(nmp, "EncounterAnchors", R)
	for f in [0.0, 0.33, 0.66, 1.0]:
		var i: int = int(iC0 + (iC1 - iC0) * f)
		_marker(enc, "PassagePoint%d" % int(f * 100), R, Vector3(route_pts[i][0], hp[i], route_pts[i][1]) - nmp.position)
	_marker(enc, "StalkerAbove", R, Vector3(route_pts[mid][0] + 6.0, hp[mid] + 14.0, route_pts[mid][1]) - nmp.position, {"use": "creature silhouette on the rim"})
	_carved_decals(carved, R, route_pts, hp, iC0, iC1, nmp.position)
	var pzone := _node(nmp, "AcousticZone", R)
	_passage_zones(pzone, R, route_pts, hp, iC0, iC1, nmp.position)
	# ---------- Forgotten sanctuary ----------
	_build_sanctuary(R, parts, smeta)
	# ---------- Environmental storytelling ----------
	_storytelling(R, route_pts, hp)
	# ---------- Lighting / atmosphere / audio ----------
	_lighting_and_atmosphere(R, route_pts, hp, iC0, iC1, smeta, hmeta)
	# ---------- Navigation ----------
	_navigation(R, route_pts, hp, smeta)
	# ---------- Gameplay / map / cinematics ----------
	_gameplay_and_cinematics(R, route_pts, hp, smeta, hmeta, emeta)
	# ---------- Optimization ----------
	_optimization(R, rocks, smeta, route_pts, hp, iC0, iC1)
	# scatter exclusion along the passage and the plateau (grass / scattered rocks / plants)
	var excl := _node(R.get_node("NarrowMountainPass"), "ScatterExclusion", R)
	for i in range(iC0, iC1, 12):
		var j: int = mini(i + 12, iC1)
		var a := Vector3(route_pts[i][0], hp[i], route_pts[i][1])
		var b := Vector3(route_pts[j][0], hp[j], route_pts[j][1])
		_exclusion(excl, R, "Passage%d" % i, (a + b) * 0.5 - (excl.get_parent() as Node3D).position, Vector3(6.0, 8.0, a.distance_to(b) + 1.0), atan2(b.x - a.x, b.z - a.z))
	_save(root, SCENES + "DrekavacMountainRitual.tscn")


func _switchback_markers(parent: Node, owner: Node, pts: Array, hp: Array) -> void:
	# a hairpin is where the heading turns by more than 120 degrees within 14 m
	var last := -100
	var count := 0
	for i in range(28, pts.size() - 28, 2):
		var a := Vector2(pts[i][0] - pts[i - 28][0], pts[i][1] - pts[i - 28][1])
		var b := Vector2(pts[i + 28][0] - pts[i][0], pts[i + 28][1] - pts[i][1])
		if a.length() < 1 or b.length() < 1: continue
		if absf(a.angle_to(b)) > deg_to_rad(120) and i - last > 60:
			_marker(parent, "Hairpin%d" % count, owner, Vector3(pts[i][0], hp[i], pts[i][1]), {"rest_area": true})
			last = i
			count += 1
	parent.set_meta("hairpins", count)


func _basis_from(entry: Dictionary, scale: float) -> Basis:
	if entry.has("b"):
		var b: Array = entry.b
		return Basis(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), Vector3(b[6], b[7], b[8]))
	var up: Vector3 = _v(entry.n).normalized()
	var yaw := deg_to_rad(float(entry.yaw))
	var b := Basis(Vector3.UP, yaw)
	var axis := Vector3.UP.cross(up)
	if axis.length() > 0.001:
		b = Basis(axis.normalized(), Vector3.UP.angle_to(up)) * b
	return b.scaled(Vector3.ONE * scale)


func _mm_chunks(parent: Node, owner: Node, mesh: Mesh, entries: Array, cell: float, override: Material, shadows: bool, label: String, tint := Color(1, 1, 1)) -> Dictionary:
	var cells := {}
	for e in entries:
		var p: Vector3 = _v(e.p)
		var key := Vector2i(floori(p.x / cell), floori(p.z / cell))
		if not cells.has(key): cells[key] = []
		cells[key].append(e)
	for key in cells:
		var list: Array = cells[key]
		# Each chunk node sits at its chunk centre (visibility ranges and culling measure from it)
		# and its instances are stored relative to it. The instance data goes straight into the
		# MultiMesh buffer: set_instance_transform() is not kept when this tool runs headless
		# (the dummy renderer drops it), the buffer property is saved with the resource.
		var center := Vector3.ZERO
		for e in list: center += _v(e.p)
		center /= float(list.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = tint != Color(1, 1, 1)
		mm.mesh = mesh
		mm.instance_count = list.size()
		var stride := 16 if mm.use_colors else 12
		var buf := PackedFloat32Array()
		buf.resize(list.size() * stride)
		var mesh_aabb := mesh.get_aabb()
		var bounds := AABB()
		for k in list.size():
			var e: Dictionary = list[k]
			var t := Transform3D(_basis_from(e, float(e.s)), _v(e.p) - center)
			var o := k * stride
			buf[o] = t.basis.x.x; buf[o + 1] = t.basis.y.x; buf[o + 2] = t.basis.z.x; buf[o + 3] = t.origin.x
			buf[o + 4] = t.basis.x.y; buf[o + 5] = t.basis.y.y; buf[o + 6] = t.basis.z.y; buf[o + 7] = t.origin.y
			buf[o + 8] = t.basis.x.z; buf[o + 9] = t.basis.y.z; buf[o + 10] = t.basis.z.z; buf[o + 11] = t.origin.z
			if mm.use_colors:
				buf[o + 12] = tint.r; buf[o + 13] = tint.g; buf[o + 14] = tint.b; buf[o + 15] = tint.a
			var box := t * mesh_aabb
			bounds = box if k == 0 else bounds.merge(box)
		mm.buffer = buf
		mm.custom_aabb = bounds
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [label, key.x, key.y]
		mmi.multimesh = mm
		mmi.position = center
		if override: mmi.material_override = override
		if not shadows: mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
		mmi.owner = owner
	return cells


var _hulls := {}
## Rocks: one MultiMesh per (mesh, cell) and, when collide is set, one trimesh collision shape per
## cell built from the rocks' simplified convex hulls (few nodes, cheap static collision).
func _rock_group(parent: Node, owner: Node, entries: Array, override: Material, cell: float, collide: bool, min_collide_scale: float) -> void:
	var by_mesh := {}
	for e in entries:
		if not by_mesh.has(e.m): by_mesh[e.m] = []
		by_mesh[e.m].append(e)
	var col_cells := {}
	for m in by_mesh:
		var mesh := load(ROCK_MESHES + String(m) + ".res") as Mesh
		if not mesh:
			report.append("rock mesh missing " + String(m))
			continue
		_mm_chunks(parent, owner, mesh, by_mesh[m], cell, override, true, String(m).trim_prefix("ph_rock_moss_set_"))
		if not collide: continue
		if not _hulls.has(m):
			_hulls[m] = (mesh.create_convex_shape(true, true) as ConvexPolygonShape3D).points
		var hull_faces := _hull_faces(_hulls[m])
		for e in by_mesh[m]:
			if float(e.s) < min_collide_scale: continue
			var p: Vector3 = _v(e.p)
			var key := Vector2i(floori(p.x / cell), floori(p.z / cell))
			if not col_cells.has(key): col_cells[key] = PackedVector3Array()
			var xf := Transform3D(_basis_from(e, float(e.s)), p)
			var faces: PackedVector3Array = col_cells[key]
			for v in hull_faces: faces.append(xf * v)
			col_cells[key] = faces
	if collide and not col_cells.is_empty():
		var body := StaticBody3D.new()
		body.name = "Collision"
		parent.add_child(body)
		body.owner = owner
		for key in col_cells:
			var cs := CollisionShape3D.new()
			cs.name = "Cell_%d_%d" % [key.x, key.y]
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(col_cells[key])
			shape.backface_collision = true
			cs.shape = _external(shape, "%s_%d_%d" % [String(parent.name).to_snake_case(), key.x, key.y])
			body.add_child(cs)
			cs.owner = owner


## Heavy collision data is stored as compressed binary resources next to the scene, so the
## .tscn stays small and readable.
func _external(res: Resource, name: String) -> Resource:
	var dir := ROOT + "models/collision/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var path := dir + name + ".res"
	ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)
	return load(path)


func _remap(entries: Array, names: Array) -> Array:
	var out := []
	for e in entries:
		var d: Dictionary = e.duplicate()
		d.m = names[abs(hash(str(e.p))) % names.size()]
		out.append(d)
	return out


func _hull_faces(points: PackedVector3Array) -> PackedVector3Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = points
	var st := ConvexPolygonShape3D.new()
	st.points = points
	var dbg := st.get_debug_mesh()
	return dbg.get_faces() if dbg else PackedVector3Array()


func _veg_group(parent: Node, owner: Node, entries: Array, mesh_paths: Array, override: Material, cell: float, tint := Color(1, 1, 1)) -> void:
	var buckets := []
	for i in mesh_paths.size(): buckets.append([])
	for k in entries.size():
		buckets[k % mesh_paths.size()].append(entries[k])
	for i in mesh_paths.size():
		var mesh := load(mesh_paths[i]) as Mesh
		if not mesh:
			report.append("veg mesh missing " + String(mesh_paths[i]))
			continue
		var mat := override
		if tint != Color(1, 1, 1) and mesh.get_surface_count() > 0:
			var src := mesh.surface_get_material(0)
			if src is BaseMaterial3D:
				var dup := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				dup.albedo_color = dup.albedo_color * tint
				mat = dup
		_mm_chunks(parent, owner, mesh, buckets[i], cell, mat, false, String(mesh_paths[i]).get_file().get_basename())


func _scene_group(parent: Node, owner: Node, entries: Array, scene_path: String, collide: bool) -> void:
	var packed := load(scene_path) as PackedScene
	if not packed:
		report.append("scene missing " + scene_path)
		return
	var probe := packed.instantiate()
	var mis := probe.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty():
		probe.free()
		return
	var mesh: Mesh = (mis[0] as MeshInstance3D).mesh
	var local: Transform3D = (mis[0] as MeshInstance3D).transform
	probe.free()
	if mesh.resource_path == "" or mesh.resource_path.contains("::"):
		var mp := MESH_DIR + "cc0_" + scene_path.get_file().get_basename() + ".res"
		ResourceSaver.save(mesh, mp, ResourceSaver.FLAG_COMPRESS)
		mesh = load(mp)
	_mm_chunks(parent, owner, mesh, entries, 200.0, null, collide, scene_path.get_file().get_basename())
	if collide:
		var body := StaticBody3D.new()
		body.name = "Collision"
		parent.add_child(body)
		body.owner = owner
		var hull := _hull_faces((mesh.create_convex_shape(true, true) as ConvexPolygonShape3D).points)
		var faces := PackedVector3Array()
		for e in entries:
			var xf := Transform3D(_basis_from(e, float(e.s)), _v(e.p)) * local
			for v in hull: faces.append(xf * v)
		var cs := CollisionShape3D.new()
		cs.name = "Merged"
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		cs.shape = _external(shape, String(parent.name).to_snake_case())
		body.add_child(cs)
		cs.owner = owner


func _decal(parent: Node, owner: Node, name: String, tex: String, xform: Transform3D, size: Vector3, modulate := Color(1, 1, 1, 1), normal_tex := "") -> void:
	var d := Decal.new()
	d.name = name
	d.texture_albedo = load(tex)
	if normal_tex != "": d.texture_normal = load(normal_tex)
	d.size = size
	d.modulate = modulate
	d.transform = xform
	d.cull_mask = 1
	d.upper_fade = 0.2
	d.lower_fade = 0.3
	d.distance_fade_enabled = true
	d.distance_fade_begin = 24.0
	d.distance_fade_length = 8.0
	parent.add_child(d)
	d.owner = owner


func _carved_decals(parent: Node, owner: Node, pts: Array, hp: Array, i0: int, i1: int, origin: Vector3) -> void:
	var gen := "res://Models/DrekavacCamp/drekavacoldbigruin/textures/generated/"
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	for k in 5:
		var i: int = int(i0 + (i1 - i0) * (0.12 + 0.18 * k))
		var a := Vector3(pts[i][0], hp[i], pts[i][1])
		var b := Vector3(pts[mini(i + 4, pts.size() - 1)][0], hp[i], pts[mini(i + 4, pts.size() - 1)][1])
		var t := (b - a).normalized()
		var side := t.cross(Vector3.UP).normalized() * (1 if k % 2 == 0 else -1)
		var pos := a + side * 2.6 + Vector3.UP * rng.randf_range(1.3, 2.4)
		var basis := Basis(t, -side, t.cross(-side))   # decal -Y projects toward the rock wall
		var tex: String = [gen + "decal_sigils_charcoal_albedo.png", gen + "decal_broken_circle_mark_albedo.png", gen + "decal_claws_albedo.png"][k % 3]
		_decal(parent, owner, "Carving%d" % k, tex, Transform3D(basis, pos - origin), Vector3(1.4, 1.6, 1.4), Color(0.85, 0.82, 0.78, 0.85))


func _passage_zones(parent: Node, owner: Node, pts: Array, hp: Array, i0: int, i1: int, origin: Vector3) -> void:
	for k in 3:
		var a: int = int(i0 + (i1 - i0) * k / 3.0)
		var b: int = int(i0 + (i1 - i0) * (k + 1) / 3.0)
		var pa := Vector3(pts[a][0], hp[a], pts[a][1])
		var pb := Vector3(pts[b][0], hp[b], pts[b][1])
		var cs := CollisionShape3D.new()
		cs.name = "Passage%d" % k
		var box := BoxShape3D.new()
		box.size = Vector3(5.0, 10.0, pa.distance_to(pb) + 2.0)
		cs.shape = box
		cs.transform = Transform3D(Basis(Vector3.UP, atan2(pb.x - pa.x, pb.z - pa.z)), (pa + pb) * 0.5 + Vector3.UP * 3.0 - origin)
		cs.set_meta(&"room", "Hallway")
		cs.set_meta(&"surface", "stone")
		cs.add_to_group(&"acoustic_zone", true)
		parent.add_child(cs)
		cs.owner = owner


func _build_sanctuary(R: Node, parts: Dictionary, smeta: Dictionary) -> void:
	var fs := _node(R, "ForgottenSanctuary", R)
	fs.transform = _frame(smeta)
	var M: Dictionary = smeta.markers
	_instance(fs, R, parts.arch, "Architecture", Transform3D.IDENTITY)
	var altar_t := Transform3D(Basis.IDENTITY, _v(M.AltarOrigin))
	_instance(fs, R, parts.altar, "CentralAltar", altar_t)
	var rp := _node(fs, "RitualPillars", R)
	for k in ["EyePillar", "HandPillar", "HeartPillar"]:
		var a: Array = M[k]
		_instance(rp, R, parts[k], k, Transform3D(Basis(Vector3.UP, deg_to_rad(a[3])), Vector3(a[0], a[1], a[2])))
	_instance(fs, R, parts.circle, "BindingCircle", Transform3D.IDENTITY)
	var rng := RandomNumberGenerator.new()
	rng.seed = 919
	var g := func(x: float, z: float) -> float: return _ground_local(smeta, x, z)
	# statues: whole on a pedestal left of the gate, broken pair right of the gate, one by the cliff facing the altar
	var statues := _node(fs, "Statues", R)
	var gate_z := 27.5
	_mesh_node(statues, "PedestalLeft", R, _mesh("StatuePedestal"), Transform3D(Basis.IDENTITY, Vector3(-5.2, g.call(-5.2, gate_z + 1.5), gate_z + 1.5)))
	_mesh_node(statues, "StatueLeft", R, _mesh("StatueWhole"), Transform3D(Basis(Vector3.UP, PI * 0.95).scaled(Vector3.ONE * 1.25), Vector3(-5.2, g.call(-5.2, gate_z + 1.5) + 0.9, gate_z + 1.5)))
	_mesh_node(statues, "PedestalRight", R, _mesh("StatuePedestal"), Transform3D(Basis(Vector3.UP, 0.2), Vector3(5.2, g.call(5.2, gate_z + 1.4), gate_z + 1.4)))
	_mesh_node(statues, "StatueRightLegs", R, _mesh("StatueBroken_Lower"), Transform3D(Basis(Vector3.UP, PI * 1.05).scaled(Vector3.ONE * 1.25), Vector3(5.2, g.call(5.2, gate_z + 1.4) + 0.9, gate_z + 1.4)))
	var torso_pos := Vector3(7.1, g.call(7.1, gate_z + 3.4) - 0.95, gate_z + 3.4)
	_mesh_node(statues, "StatueRightTorso", R, _mesh("StatueBroken_Upper"), Transform3D(Basis(Vector3.UP, 1.1) * Basis(Vector3.RIGHT, deg_to_rad(-84)).scaled(Vector3.ONE * 1.25), torso_pos))
	_mesh_node(statues, "PedestalCliff", R, _mesh("StatuePedestal"), Transform3D(Basis.IDENTITY, Vector3(-14.5, g.call(-14.5, -20.0), -20.0)))
	_mesh_node(statues, "StatueCliff", R, _mesh("StatueWhole"), Transform3D(Basis(Vector3.UP, atan2(14.5, 10.5)).scaled(Vector3.ONE * 1.35), Vector3(-14.5, g.call(-14.5, -20.0) + 0.9, -20.0)))
	_colliders(statues, "Collision", R, [{"c": [-5.2, g.call(-5.2, gate_z + 1.5) + 1.6, gate_z + 1.5], "s": [1.1, 3.4, 1.1], "tag": "statue"},
		{"c": [5.2, g.call(5.2, gate_z + 1.4) + 1.0, gate_z + 1.4], "s": [1.1, 2.2, 1.1], "tag": "statue"},
		{"c": [-14.5, g.call(-14.5, -20.0) + 1.6, -20.0], "s": [1.1, 3.4, 1.1], "tag": "statue"},
		{"c": [torso_pos.x, torso_pos.y + 0.5, torso_pos.z], "s": [0.8, 0.8, 1.6], "yaw": 63.0, "tag": "torso"}])
	# grave field (east side) and crosses
	var graves := _node(fs, "GraveMarkers", R)
	var crosses := _node(fs, "AncientCrosses", R)
	var stelae := ["GraveStela_A", "GraveStela_B", "GraveStela_C"]
	var grave_boxes := []
	for k in 22:
		var x := rng.randf_range(16.5, 24.5)
		var z := rng.randf_range(-6.0, 14.0)
		var kind: String = stelae[k % 3] if k % 5 != 4 else ["StoneCross_A", "StoneCross_B"][k % 2]
		var parent := graves if kind.begins_with("Grave") else crosses
		var bs := Basis(Vector3.UP, deg_to_rad(-90 + rng.randf_range(-12, 12))) * Basis(Vector3.FORWARD, deg_to_rad(rng.randf_range(-9, 9))) * Basis(Vector3.RIGHT, deg_to_rad(rng.randf_range(-12, 6)))
		_mesh_node(parent, "%s_%d" % [kind, k], R, _mesh(kind), Transform3D(bs, Vector3(x, g.call(x, z) - 0.05, z)))
		grave_boxes.append({"c": [x, g.call(x, z) + 0.45, z], "s": [0.3, 0.9, 0.7], "yaw": -90.0, "tag": "grave"})
	for k in 4:
		var x: float = [-3.6, 3.4, -7.8, 8.6][k]
		var z: float = [31.0, 30.6, 25.0, 24.2][k]
		var bs := Basis(Vector3.UP, deg_to_rad(rng.randf_range(160, 200))) * Basis(Vector3.FORWARD, deg_to_rad(rng.randf_range(-14, 14)))
		_mesh_node(crosses, "WoodCross_%d" % k, R, _mesh(["WoodCross_A", "WoodCross_B"][k % 2]), Transform3D(bs, Vector3(x, g.call(x, z), z)))
	_colliders(graves, "Collision", R, grave_boxes)
	# rubble: fallen blocks from the outer wall + scattered stones
	var rubble := _node(fs, "Rubble", R)
	rubble.set_meta("info", "Loose blocks and fallen drums are part of OuterWalls/Colonnade meshes; boulders around the rim are RockFormations.")
	# decorations: candles, old stains, charred ground and offering slab
	var deco := _node(fs, "Decorations", R)
	var gen := "res://Models/DrekavacCamp/drekavacoldbigruin/textures/generated/"
	var altar_o: Vector3 = _v(M.AltarOrigin)
	for k in 9:
		var a := TAU * k / 9.0 + rng.randf() * 0.3
		var r := rng.randf_range(4.9, 6.0)
		_mesh_node(deco, "Candles%d" % k, R, _mesh("CandleStubs"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(sin(a) * r, 0.62, -cos(a) * r)), false)
	for k in 3:
		_mesh_node(deco, "AltarCandles%d" % k, R, _mesh("CandleStubs"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), altar_o + Vector3(-1.0 + k, 0.0, 1.35)), false)
	_mesh_node(deco, "OfferingSlab", R, _mesh("OfferingSlab"), Transform3D(Basis(Vector3.UP, 0.5), Vector3(-6.0, 0.62, 7.0)))
	_decal(deco, R, "OldBloodAltarFront", gen + "decal_blood_dried_a_albedo.png", Transform3D(Basis.IDENTITY, altar_o + Vector3(0, 0.1, 1.6)), Vector3(2.2, 1.0, 2.0), Color(0.55, 0.45, 0.42, 0.9), gen + "decal_blood_dried_a_normal.png")
	_decal(deco, R, "OldBloodChannel", gen + "decal_blood_drag_albedo.png", Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0.7, -6.0)), Vector3(4.2, 1.0, 1.2), Color(0.5, 0.42, 0.4, 0.85), gen + "decal_blood_drag_normal.png")
	_decal(deco, R, "OldBloodCircle", gen + "decal_blood_dried_b_albedo.png", Transform3D(Basis(Vector3.UP, 1.3), Vector3(1.2, 0.7, 0.8)), Vector3(2.5, 1.0, 2.5), Color(0.5, 0.42, 0.4, 0.7), gen + "decal_blood_dried_b_normal.png")
	_decal(deco, R, "CharredRing", gen + "decal_dark_oily_albedo.png", Transform3D(Basis.IDENTITY, Vector3(0, 0.7, 0)), Vector3(10.5, 1.2, 10.5), Color(0.35, 0.3, 0.28, 0.55), gen + "decal_dark_oily_normal.png")
	_decal(deco, R, "SigilsOnDais", gen + "decal_sigils_charcoal_albedo.png", Transform3D(Basis.IDENTITY, altar_o + Vector3(-2.6, 0.05, 0.8)), Vector3(1.6, 0.8, 1.6), Color(0.8, 0.78, 0.74, 0.8))
	_decal(deco, R, "ClawMarksGate", gen + "decal_claws_albedo.png", Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(-2.6, g.call(-2.6, gate_z) + 1.6, gate_z - 0.66)), Vector3(1.0, 0.6, 1.3), Color(0.9, 0.86, 0.82, 0.9), gen + "decal_claws_normal.png")
	# vegetation in the cracks of the platform and around the ruins
	var sveg := _node(fs, "Vegetation", R)
	var cracks := []
	for k in 140:
		var a := rng.randf() * TAU
		var r := rng.randf_range(5.0, 30.0)
		if r > 13.0 and r < 16.5 and absf(a - PI) < 0.3: continue
		var y: float = 0.62 if r < 14.0 else (0.3 if r < 15.5 else float(g.call(sin(a) * r, -cos(a) * r)))
		cracks.append({"p": [sin(a) * r, y, -cos(a) * r], "s": rng.randf_range(1.2, 2.6), "yaw": rng.randf() * 360.0, "n": [0, 1, 0]})
	_veg_group(sveg, R, cracks, [ROCK_MESHES + "ph_weed_plant_02_b_lod0.res", ROCK_MESHES + "ph_weed_plant_02_d_lod0.res", ROCK_MESHES + "ph_mosspatch.res"], null, 40.0, Color(0.6, 0.52, 0.4))
	# arena obstacle anchors + boss-arena boundary helpers
	var obs := _node(fs, "ArenaObstacles", R)
	for k in 9:
		var a := deg_to_rad(-64 + 16 * k)
		_marker(obs, "ColumnCover%d" % k, R, Vector3(21 * sin(a), 0.6, -21 * cos(a)), {"cover": true})
	_marker(obs, "AltarCover", R, altar_o, {"cover": true})
	for k in ["EyePillar", "HandPillar", "HeartPillar"]:
		var a: Array = M[k]
		_marker(obs, k + "Cover", R, Vector3(a[0], a[1], a[2]), {"cover": true})
	# exclusion of procedural scatter over the whole arena
	_exclusion(fs, R, "ScatterExclusion", Vector3(0, 1.0, 1.0), Vector3(60.0, 10.0, 62.0), 0.0)
	# final chapter: quest, ritual, boss and cinematics (hand-made scene, never generated - keep it instanced)
	var ritual := load("res://Models/DrekavacCamp/drekavacmountainritual/ritual/scenes/RitualSystems.tscn") as PackedScene
	if ritual:
		_instance(fs, R, ritual, "RitualSystems", Transform3D.IDENTITY)


func _storytelling(R: Node, pts: Array, hp: Array) -> void:
	var st := _node(R, "EnvironmentalStorytelling", R)
	var ab := _node(st, "AbandonedObjects", R)
	var ws := _node(st, "WarningMessages", R)
	var rs := _node(st, "ReligiousSymbols", R)
	var ai := _node(st, "AncientInscriptions", R)
	var rr := _node(st, "RitualRemnants", R)
	var gen := "res://Models/DrekavacCamp/drekavacoldbigruin/textures/generated/"
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	# along the path: crosses at hairpins, a warning sign halfway, candle stubs and scratched sigils near the top
	var marks := [[0.18, "WoodCross_B", rs], [0.33, "WarningSign_B", ws], [0.47, "WoodCross_A", rs], [0.62, "StoneCross_B", rs], [0.86, "GraveStela_A", ai]]
	for spec in marks:
		var i: int = int(pts.size() * spec[0])
		var a := Vector3(pts[i][0], hp[i], pts[i][1])
		var b := Vector3(pts[mini(i + 6, pts.size() - 1)][0], hp[i], pts[mini(i + 6, pts.size() - 1)][1])
		var side := (b - a).normalized().cross(Vector3.UP).normalized() * (1 if rng.randf() < 0.5 else -1)
		var p := a + side * 3.6
		p.y = _height(p.x, p.z) - 0.05
		var bs := Basis(Vector3.UP, atan2(-side.x, -side.z)) * Basis(Vector3.FORWARD, deg_to_rad(rng.randf_range(-10, 10)))
		_mesh_node(spec[2], "%s_%d" % [spec[1], i], R, _mesh(spec[1]), Transform3D(bs, p))
	for k in 4:
		var i: int = int(pts.size() * (0.25 + 0.17 * k))
		var p := Vector3(pts[i][0] + rng.randf_range(-2.5, 2.5), 0, pts[i][1] + rng.randf_range(-2.5, 2.5))
		var d := Vector2(p.x - pts[i][0], p.z - pts[i][1]).length()
		if d < 2.6: p.x += 2.6
		p.y = _height(p.x, p.z)
		_mesh_node(rr, "Candles%d" % k, R, _mesh("CandleStubs"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p), false)
	_prop(ab, R, "res://Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf" if ResourceLoader.exists("res://Models/DrekavacCamp/drekavacoldbigruin/models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf") else "res://Models/polyhaven/wooden_bucket_01/wooden_bucket_01_1k.gltf", "LostBucket", Vector3(pts[int(pts.size() * 0.4)][0] + 3.2, _height(pts[int(pts.size() * 0.4)][0] + 3.2, pts[int(pts.size() * 0.4)][1]), pts[int(pts.size() * 0.4)][1]), 70.0, Vector3(80, 0, 0))


func _audio_loop(parent: Node, owner: Node, name: String, stream: String, pos: Vector3, volume: float, max_dist: float, unit_size := 10.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.name = name
	a.stream = load(stream)
	a.position = pos
	a.volume_db = volume
	a.max_distance = max_dist
	a.unit_size = unit_size
	a.autoplay = true
	a.bus = &"Ambience"
	a.attenuation_filter_cutoff_hz = 6000.0
	parent.add_child(a)
	a.owner = owner


func _lighting_and_atmosphere(R: Node, pts: Array, hp: Array, iC0: int, iC1: int, smeta: Dictionary, hmeta: Dictionary) -> void:
	var L := _node(R, "Lighting", R)
	var ml := _node(L, "MountainLights", R)
	# cold moon shaft down into the passage (volumetric on High/Ultra, plain soft light elsewhere)
	var mid: int = (iC0 + iC1) / 2
	var shaft := SpotLight3D.new()
	shaft.name = "PassageMoonShaft"
	shaft.position = Vector3(pts[mid][0], hp[mid] + 22.0, pts[mid][1])
	shaft.rotation_degrees = Vector3(-82, 0, 0)
	shaft.light_color = Color(0.62, 0.72, 0.9)
	shaft.light_energy = 1.2
	shaft.spot_range = 34.0
	shaft.spot_angle = 14.0
	shaft.light_volumetric_fog_energy = 2.5
	shaft.shadow_enabled = true
	ml.add_child(shaft)
	shaft.owner = R
	var sl := _node(L, "ShelterLights", R)
	sl.set_meta("info", "The shelter's candle glow lives in HermitShelter/Lighting.")
	var sanct := _node(L, "SanctuaryLights", R)
	sanct.transform = _frame(smeta)
	var glow := OmniLight3D.new()
	glow.name = "CircleColdGlow"
	glow.position = Vector3(0, 2.5, 0)
	glow.light_color = Color(0.55, 0.66, 0.85)
	glow.light_energy = 0.18
	glow.omni_range = 16.0
	glow.shadow_enabled = false
	sanct.add_child(glow)
	glow.owner = R
	var anchors := _node(L, "RitualLightAnchors", R)
	anchors.transform = _frame(smeta)
	for k in ["EyePillar", "HandPillar", "HeartPillar"]:
		var a: Array = smeta.markers[k]
		_marker(anchors, k + "Light", R, Vector3(a[0], 3.2, a[2]))
	_marker(anchors, "AltarLight", R, _v(smeta.markers.AltarOrigin) + Vector3(0, 2.2, 0))
	_marker(anchors, "SunriseKey", R, Vector3(0, 30, 60), {"direction": "east"})
	# atmosphere
	var at := _node(R, "Atmosphere", R)
	var lf := _node(at, "LocalFog", R)
	for spec in [["PassageMist", Vector3(pts[mid][0], hp[mid] + 3.0, pts[mid][1]), Vector3(10, 7, 80), 0.6, atan2(pts[iC1][0] - pts[iC0][0], pts[iC1][1] - pts[iC0][1])],
			["SanctuaryEdgeMist", _frame(smeta) * Vector3(0, 1.5, -30), Vector3(80, 5, 30), 0.25, smeta.yaw],
			["ValleyMist", Vector3(-150, _height(-150, -470) + 4.0, -470), Vector3(90, 10, 90), 0.2, 0.3]]:
		var fv := FogVolume.new()
		fv.name = spec[0]
		fv.size = spec[2]
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fm := FogMaterial.new()
		fm.density = spec[3] * 0.08
		fm.albedo = Color(0.55, 0.6, 0.66)
		fm.height_falloff = 0.25
		fm.edge_fade = 0.6
		fv.material = fm
		fv.transform = Transform3D(Basis(Vector3.UP, spec[4]), spec[1])
		lf.add_child(fv)
		fv.owner = R
	var wind := _node(at, "WindEffects", R)
	_leaf_particles(wind, R, "RidgeLeaves", Vector3(pts[mid][0], hp[mid] + 6.0, pts[mid][1]), 40, Vector3(12, 6, 30))
	var dust := _node(at, "DustParticles", R)
	_leaf_particles(dust, R, "SanctuaryDust", _frame(smeta) * Vector3(0, 2.0, 0), 60, Vector3(30, 5, 30), true)
	var rfx := _node(at, "RitualEffectsAnchors", R)
	rfx.transform = _frame(smeta)
	_marker(rfx, "BindingCircleVFX", R, Vector3(0, 0.7, 0))
	_marker(rfx, "AltarVFX", R, _v(smeta.markers.AltarOrigin) + Vector3(0, 1.5, 0))
	_marker(rfx, "DeathVFX", R, Vector3(0, 1.2, 0))
	# audio
	var au := _node(R, "Audio", R)
	au.set_script(load(ROOT + "scripts/mountain_ambience.gd"))
	var fa := _node(au, "ForestAmbience", R)
	for k in 3:
		var i: int = int(iC0 * (0.15 + 0.35 * k))
		_audio_loop(fa, R, "ForestWind%d" % k, ROOT + "audio/mr_wind_forest_loop.wav", Vector3(pts[i][0], hp[i] + 8.0, pts[i][1]), -16.0, 70.0, 14.0)
	var mw := _node(au, "MountainWind", R)
	_audio_loop(mw, R, "RidgeWindSummit", ROOT + "audio/mr_wind_ridge_loop.wav", Vector3(-385, _height(-385, -745) + 4, -745), -8.0, 160.0, 30.0)
	_audio_loop(mw, R, "RidgeWindPlateauEdge", ROOT + "audio/mr_wind_ridge_loop.wav", _frame(smeta) * Vector3(0, 6, 40), -14.0, 70.0, 14.0)
	var rp := _node(au, "RockPassAmbience", R)
	_audio_loop(rp, R, "PassageAir", ROOT + "audio/mr_passage_air_loop.wav", Vector3(pts[mid][0], hp[mid] + 2.0, pts[mid][1]), -12.0, 50.0, 10.0)
	var sa := _node(au, "ShelterAmbience", R)
	_audio_loop(sa, R, "ShelterRoom", ROOT + "audio/mr_shelter_room_loop.wav", _frame(hmeta) * Vector3(0, hmeta.base + 1.8, 0), -18.0, 14.0, 4.0)
	var sn := _node(au, "SanctuaryAmbience", R)
	_audio_loop(sn, R, "SanctuaryDrone", ROOT + "audio/mr_sanctuary_drone_loop.wav", _frame(smeta) * Vector3(0, 2, -4), -20.0, 55.0, 12.0)
	var zone_markers := _node(au, "ZoneMarkers", R)
	_marker(zone_markers, "Passage", R, Vector3(pts[mid][0], hp[mid], pts[mid][1]))
	_marker(zone_markers, "Shelter", R, _frame(hmeta) * Vector3(0, hmeta.base, 0))
	_marker(zone_markers, "Sanctuary", R, _frame(smeta).origin)
	_marker(zone_markers, "Mountain", R, Vector3(-300, 100, -600))
	au.set("passage_marker", NodePath("ZoneMarkers/Passage"))
	au.set("shelter_marker", NodePath("ZoneMarkers/Shelter"))
	au.set("sanctuary_marker", NodePath("ZoneMarkers/Sanctuary"))
	au.set("mountain_marker", NodePath("ZoneMarkers/Mountain"))


func _leaf_particles(parent: Node, owner: Node, name: String, pos: Vector3, amount: int, box: Vector3, dust := false) -> void:
	var p := GPUParticles3D.new()
	p.name = name
	p.position = pos
	p.amount = amount
	p.lifetime = 9.0
	p.visibility_aabb = AABB(-box, box * 2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box * 0.5
	pm.direction = Vector3(1, -0.1, 0.3)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.2 if dust else 0.8
	pm.initial_velocity_max = 0.6 if dust else 2.2
	pm.gravity = Vector3(0, -0.05 if dust else -0.4, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03) if dust else Vector2(0.09, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if dust else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.7, 0.72, 0.75, 0.25) if dust else Color(0.32, 0.24, 0.14)
	if dust: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.draw_pass_1 = q
	p.process_material = pm
	p.visibility_range_end = 45.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.owner = owner


func _navigation(R: Node, pts: Array, hp: Array, smeta: Dictionary) -> void:
	var nav := _node(R, "Navigation", R)
	nav.set_meta("info", "Prepared for the future boss encounter. The current Drekavac AI steers on the terrain height and does not read these navmeshes.")
	for spec in [["ArenaNavigation", _frame(smeta).origin, 44.0], ["MountainNavigation", Vector3.ZERO, 0.0]]:
		var region := NavigationRegion3D.new()
		region.name = spec[0]
		var nm := NavigationMesh.new()
		nm.cell_size = 0.08
		nm.cell_height = 0.08
		nm.agent_height = 2.05
		nm.agent_radius = 0.45
		nm.agent_max_climb = 0.32
		nm.agent_max_slope = 42.0
		nm.region_min_size = 4.0
		var src := NavigationMeshSourceGeometryData3D.new()
		var faces := PackedVector3Array()
		if spec[0] == "ArenaNavigation":
			var o: Vector3 = spec[1]
			var r: float = spec[2]
			var step := 1.0
			var x := -r
			while x < r:
				var z := -r
				while z < r:
					var a := Vector3(o.x + x, _height(o.x + x, o.z + z), o.z + z)
					var b := Vector3(o.x + x + step, _height(o.x + x + step, o.z + z), o.z + z)
					var c := Vector3(o.x + x + step, _height(o.x + x + step, o.z + z + step), o.z + z + step)
					var d := Vector3(o.x + x, _height(o.x + x, o.z + z + step), o.z + z + step)
					faces.append_array([a, b, c, a, c, d])
					z += step
				x += step
			# raised platform and dais top surfaces in sanctuary space
			var f := _frame(smeta)
			# obstacles: every architecture collision box, the altar and the three pillars
			var obstacle_boxes: Array = smeta.colliders.duplicate()
			obstacle_boxes.append({"c": [0, 1.4, smeta.markers.AltarOrigin[2]], "s": [3.0, 2.2, 2.0], "tag": "altar"})
			for k in ["EyePillar", "HandPillar", "HeartPillar"]:
				var pa: Array = smeta.markers[k]
				obstacle_boxes.append({"c": [pa[0], 2.5, pa[2]], "s": [1.8, 5.0, 1.8], "tag": "pillar"})
			for b in obstacle_boxes:
				if b.has("cyl") and String(b.get("tag", "")).begins_with("platform"): continue
				var size: Vector3 = Vector3(b.r * 2.0, b.h, b.r * 2.0) if b.has("cyl") else _v(b.s)
				var bt := f * Transform3D(Basis(Vector3.UP, deg_to_rad(float(b.get("yaw", 0.0)))), _v(b.c))
				var bm := BoxMesh.new()
				bm.size = size
				src.add_faces(bm.get_faces(), bt)
			for ring in 24:
				var a0 := TAU * ring / 24.0
				var a1 := TAU * (ring + 1) / 24.0
				faces.append_array([f * Vector3(0, 0.62, 0), f * Vector3(sin(a0) * 14.6, 0.62, -cos(a0) * 14.6), f * Vector3(sin(a1) * 14.6, 0.62, -cos(a1) * 14.6)])
				# lower step ring (0.3 m below the top, 0.3 m above the paving outside) so agents can climb on
				var i0 := f * Vector3(sin(a0) * 14.6, 0.32, -cos(a0) * 14.6)
				var i1 := f * Vector3(sin(a1) * 14.6, 0.32, -cos(a1) * 14.6)
				var o0 := f * Vector3(sin(a0) * 15.5, 0.32, -cos(a0) * 15.5)
				var o1 := f * Vector3(sin(a1) * 15.5, 0.32, -cos(a1) * 15.5)
				faces.append_array([i0, o0, o1, i0, o1, i1])
		else:
			for i in range(0, pts.size() - 2, 2):
				var p0 := Vector2(pts[i][0], pts[i][1])
				var p1 := Vector2(pts[i + 2][0], pts[i + 2][1])
				var t := (p1 - p0).normalized()
				var n := Vector2(-t.y, t.x) * 2.2
				var a := Vector3(p0.x + n.x, hp[i], p0.y + n.y)
				var b := Vector3(p0.x - n.x, hp[i], p0.y - n.y)
				var c := Vector3(p1.x - n.x, hp[i + 2], p1.y - n.y)
				var d := Vector3(p1.x + n.x, hp[i + 2], p1.y + n.y)
				faces.append_array([a, b, c, a, c, d])
		src.add_faces(faces, Transform3D.IDENTITY)
		NavigationServer3D.bake_from_source_geometry_data(nm, src)
		region.navigation_mesh = nm
		nav.add_child(region)
		region.owner = R
		report.append("navmesh %s polygons=%d" % [spec[0], nm.get_polygon_count()])


func _gameplay_and_cinematics(R: Node, pts: Array, hp: Array, smeta: Dictionary, hmeta: Dictionary, emeta: Dictionary) -> void:
	var gp := _node(R, "GameplayAnchors", R)
	var f := _frame(smeta)
	_marker(gp, "MountainEntrance", R, Vector3(pts[0][0], hp[0], pts[0][1]))
	_marker(gp, "ShelterCheckpoint", R, _frame(hmeta) * Vector3(2.75, hmeta.markers.ShelterFloorY, -3.4), {"checkpoint": true})
	_marker(gp, "SanctuaryEntrance", R, f * _v(smeta.markers.SanctuaryEntrance))
	var spawns := _node(gp, "DrekavacSpawnPoints", R)
	for spec in [["CliffEdgeNorth", Vector3(-12, 0, -30)], ["ColonnadeEast", Vector3(22, 0, -10)], ["GateOutside", Vector3(0, 0, 40)], ["RimWest", Vector3(-30, 0, -6)]]:
		var p: Vector3 = f * spec[1]
		p.y = _height(p.x, p.z) + 0.2
		_marker(spawns, spec[0], R, p)
	var stalk := _node(gp, "DrekavacStalkingPoints", R)
	for k in 6:
		var i: int = int(pts.size() * (0.12 + 0.13 * k))
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[mini(i + 6, pts.size() - 1)][0], pts[mini(i + 6, pts.size() - 1)][1])
		var n := (b - a).normalized().orthogonal() * (14.0 if k % 2 == 0 else -16.0)
		var p := Vector3(a.x + n.x, 0, a.y + n.y)
		p.y = _height(p.x, p.z) + 0.1
		_marker(stalk, "Stalk%d" % k, R, p)
	var boundary := Area3D.new()
	boundary.name = "BossArenaBoundary"
	boundary.transform = f
	boundary.monitoring = false
	boundary.monitorable = false
	var bcs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 30.0
	cyl.height = 14.0
	bcs.shape = cyl
	bcs.position = Vector3(0, 5, 0)
	boundary.add_child(bcs)
	gp.add_child(boundary)
	boundary.owner = R
	bcs.owner = R
	_marker(gp, "RitualStartPoint", R, f * (_v(smeta.markers.AltarOrigin) + Vector3(0, 0, 1.6)))
	_marker(gp, "EndingPosition", R, f * Vector3(0, 0.62, 18.0))
	# map integration
	var mp := _node(R, "MapIntegration", R)
	for spec in [["MountainLocation", Vector3(-385, _height(-385, -745), -745), "Mountain", true], ["ShelterLocation", _frame(hmeta).origin, "Hermit's shelter", true],
			["HiddenSanctuaryLocation", f.origin, "Forgotten sanctuary", true]]:
		var m := _marker(mp, spec[0], R, spec[1], {"label": spec[2], "hidden": spec[3], "reveal_flag": "drekavac_mountain/%s_revealed" % String(spec[0]).to_snake_case()})
		m.add_to_group(&"map_marker", true)
	# cinematic anchors (cameras are disabled until used)
	var cn := _node(R, "CinematicAnchors", R)
	for spec in [["MountainRevealCamera", Vector3(60, 30, -160), Vector3(-330, 140, -650)], ["SanctuaryRevealCamera", f * Vector3(0, 4.0, 36), f * Vector3(0, 1.5, -6)],
			["DrekavacDeathCamera", f * Vector3(6, 2.2, 7), f * Vector3(0, 1.0, 0)], ["SunriseCamera", f * Vector3(-4, 3.0, 30), f * Vector3(0, 8, 400)], ["EndingCamera", f * Vector3(12, 6, 26), f * Vector3(0, 1.5, 0)]]:
		var cam := Camera3D.new()
		cam.name = spec[0]
		cam.current = false
		var pos: Vector3 = spec[1]
		var tgt: Vector3 = spec[2]
		cam.transform = Transform3D(Basis.looking_at(tgt - pos, Vector3.UP), pos)
		cam.far = 2500.0
		cn.add_child(cam)
		cam.owner = R


func _optimization(R: Node, rocks: Dictionary, smeta: Dictionary, pts: Array, hp: Array, iC0: int, iC1: int) -> void:
	var op := _node(R, "Optimization", R)
	op.set_meta("info", "Rocks and plants are pre-chunked MultiMeshes (32-96 m cells) under RockFormations/Vegetation; LODs are the imported mesh LODs; distance culling is in mountain_ritual.gd.")
	var occ := _node(op, "Occluders", R)
	# box occluders inside the biggest cliff rocks and the passage walls (hidden behind rock surfaces)
	var count := 0
	var placed: Array[Vector3] = []
	for e in rocks.big + rocks.slot + rocks.rim:
		var s: float = e.s
		if s < 5.6: continue
		var near := false
		for q in placed:
			if q.distance_to(_v(e.p)) < 14.0: near = true
		if near: continue
		placed.append(_v(e.p))
		var oi := OccluderInstance3D.new()
		oi.name = "RockOccluder%d" % count
		var bo := BoxOccluder3D.new()
		bo.size = Vector3.ONE * s * 0.55
		oi.occluder = bo
		oi.position = _v(e.p) + Vector3.UP * s * 0.25
		occ.add_child(oi)
		oi.owner = R
		count += 1
	occ.set_meta("count", count)
	var lod := _node(op, "LODManagement", R)
	lod.set_meta("info", "Small detail distance setting scales visibility ranges (see scripts/mountain_ritual.gd).")
