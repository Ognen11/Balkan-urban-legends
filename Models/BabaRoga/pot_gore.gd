extends Node3D
## The blood of Baba Roga's pot cutscene. The Blender file holds the player's body as a Core plus,
## for each limb, a Whole joint and a Torn one with flesh and bone in the wound. A tear swaps them.

const VICTIM := preload("res://Models/Player/Caretaker.glb")
const BloodSkin := preload("res://Models/BabaRoga/blood_skin.gdshader")
const BloodPool := preload("res://Models/BabaRoga/blood_pool.gdshader")

const FPS := 24.0
## Same order as the wound numbers painted on the body in Blender: [limb, bone, frame it tears at].
const TEARS := [
	["LegL", "upperleg01.L", 74], ["ArmR", "upperarm01.R", 117], ["LegR", "upperleg01.R", 158],
	["ArmL", "upperarm01.L", 201], ["Head", "neck02", 244],
]
const CORD_FRAMES := 6
const BLOOD := Color(0.42, 0.006, 0.008)
const FLOOR_SPOT := Vector3(-0.36, 0.0, -1.7)

var body: Skeleton3D
var torn := 0
var _parts := {}
var _skins: Array[ShaderMaterial] = []
var _witch_skins: Array[ShaderMaterial] = []
var _reveal := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _cords: Array = []
var _stumps: Array = []
var _broth: ShaderMaterial
var _broth_amount := 0.0
var _broth_goal := 0.0
var _pool: ShaderMaterial
var _pool_amount := 0.0


func setup(stage: Node, witch: Node3D, stew_height: float) -> void:
	body = stage.get_node("CaretakerRoot/Caretaker_Rig/Skeleton3D")
	_dress(_original_materials())
	for tear: Array in TEARS:
		_part("Torn_" + tear[0]).hide()
		_part("Cord_" + tear[0]).hide()
	for mesh: MeshInstance3D in witch.find_children("*", "MeshInstance3D", true, false):
		var skin := _blood_skin(true)
		mesh.material_overlay = skin
		_witch_skins.append(skin)
	_broth = _spill(0.80, Vector3(0.0, stew_height + 0.006, 0.0))
	_broth.set_shader_parameter("swirl", 1.0)
	_pool = _spill(0.95, FLOOR_SPOT + Vector3.UP * 0.012)


func _part(named: String) -> MeshInstance3D:
	if not _parts.has(named):
		_parts[named] = body.find_child(named, true, false)
	return _parts[named]


func _original_materials() -> Dictionary:
	var found := {}
	var original := VICTIM.instantiate()
	for mesh: MeshInstance3D in original.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface)
			if material:
				found[material.resource_name] = material
	original.free()
	return found


func _dress(originals: Dictionary) -> void:
	var flesh := StandardMaterial3D.new()
	flesh.vertex_color_use_as_albedo = true
	flesh.roughness = 0.16
	flesh.metallic_specular = 0.75
	flesh.cull_mode = BaseMaterial3D.CULL_DISABLED
	flesh.clearcoat_enabled = true
	flesh.clearcoat_roughness = 0.12
	var bone := flesh.duplicate() as StandardMaterial3D
	bone.roughness = 0.34
	bone.clearcoat = 0.4
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var called := mesh.mesh.surface_get_material(surface).resource_name
			if called.begins_with("Gore_"):
				mesh.set_surface_override_material(surface, flesh if called == "Gore_Flesh" else bone)
				continue
			# A torn sleeve is seen from the inside too.
			var worn := (originals[called] as BaseMaterial3D).duplicate() as BaseMaterial3D
			worn.vertex_color_use_as_albedo = false
			worn.cull_mode = BaseMaterial3D.CULL_DISABLED
			var skin := _blood_skin(false)
			worn.next_pass = skin
			_skins.append(skin)
			mesh.set_surface_override_material(surface, worn)


func _blood_skin(splashed: bool) -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = BloodSkin
	skin.set_shader_parameter("splashed", splashed)
	return skin


func _spill(radius: float, at: Vector3) -> ShaderMaterial:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var spill := ShaderMaterial.new()
	spill.shader = BloodPool
	plane.material = spill
	var pool := MeshInstance3D.new()
	pool.mesh = plane
	pool.position = at
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)
	return spill


## Runs everything that is due at `time`, in order. Returns the limb that tore just now, or "".
func advance(time: float, delta: float) -> String:
	var happened := ""
	if torn < TEARS.size() and time >= TEARS[torn][2] / FPS:
		happened = TEARS[torn][0]
		_tear(TEARS[torn])
		torn += 1
	for cord: Array in _cords.duplicate():
		if time >= cord[0]:
			cord[1].hide()
			_cords.erase(cord)
	for i in torn:
		_reveal[i] = move_toward(_reveal[i], 1.0, delta * 1.4)
	for skin in _skins:
		skin.set_shader_parameter("reveal", _reveal)
	for skin in _witch_skins:
		skin.set_shader_parameter("amount", _reveal[0] * 0.16 + _reveal[1] * 0.12 + _reveal[2] * 0.10 + _reveal[3] * 0.08 + _reveal[4] * 0.20)
	_broth_amount = move_toward(_broth_amount, _broth_goal, delta * 0.22)
	_broth.set_shader_parameter("amount", _broth_amount)
	if torn > 0:
		_pool_amount = move_toward(_pool_amount, 0.95, delta * 0.075 * mini(torn, 3))
		_pool.set_shader_parameter("amount", _pool_amount)
	return happened


## A piece went into the stew.
func stain_broth() -> void:
	_broth_goal = minf(1.0, _broth_goal + 0.21)


func stop_bleeding() -> void:
	for stump in _stumps:
		if is_instance_valid(stump):
			stump.emitting = false


func _bone(named: String) -> int:
	var found := body.find_bone(named)
	return found if found >= 0 else body.find_bone(named.replace(".", "_"))


func _tear(tear: Array) -> void:
	_part("Whole_" + tear[0]).hide()
	_part("Torn_" + tear[0]).show()
	var cord := _part("Cord_" + tear[0])
	cord.show()
	_cords.append([(tear[2] + CORD_FRAMES) / FPS, cord])
	var limb := _bone(tear[1])
	var rest := body.get_bone_rest(limb)
	var out := rest.basis.y.normalized()
	# One mount in the body where the limb was, one on the end of the limb itself.
	var stump := _mount(body.get_bone_parent(limb), rest.origin, out)
	var end := _mount(limb, Vector3.ZERO, Vector3.DOWN)
	var big := 1.6 if tear[0] == "Head" else 1.0
	_burst(stump, 620 * big, 3.4 * big, 0.55)
	_burst(end, 240, 2.4, 0.8)
	_mist(stump, big)
	_stumps.append(_pour(stump, 520 if tear[0] == "Head" else 300, 3.2 if tear[0] == "Head" else 1.5, 7.0))
	_pour(end, 110, 0.6, 1.6)
	_chunks(stump)


## A node on `bone` whose -Z points along `out`, so blood leaves the wound the right way.
func _mount(bone: int, at: Vector3, out: Vector3) -> Node3D:
	var holder := BoneAttachment3D.new()
	body.add_child(holder)
	holder.bone_idx = bone
	var mount := Node3D.new()
	holder.add_child(mount)
	mount.transform = Transform3D(Basis.looking_at(out, Vector3.RIGHT if absf(out.y) > 0.9 else Vector3.UP), at)
	return mount


func _drops(parent: Node3D, amount: float, life: float, speed: float, spread: float) -> CPUParticles3D:
	var drops := CPUParticles3D.new()
	var streak := SphereMesh.new()
	streak.radius = 0.0062
	streak.height = 0.050
	streak.radial_segments = 6
	streak.rings = 3
	var wet := StandardMaterial3D.new()
	wet.albedo_color = BLOOD
	wet.roughness = 0.08
	wet.metallic_specular = 0.8
	streak.material = wet
	drops.mesh = streak
	drops.amount = maxi(1, int(amount))
	drops.lifetime = life
	drops.local_coords = false
	drops.particle_flag_align_y = true
	drops.direction = Vector3.FORWARD
	drops.spread = spread
	drops.initial_velocity_min = speed * 0.25
	drops.initial_velocity_max = speed
	drops.gravity = Vector3.DOWN * 9.8
	drops.scale_amount_min = 0.35
	drops.scale_amount_max = 1.7
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.045
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.finished.connect(drops.queue_free)
	parent.add_child(drops)
	return drops


func _burst(parent: Node3D, amount: float, speed: float, life: float) -> void:
	var drops := _drops(parent, amount, life + 0.35, speed, 48.0)
	drops.explosiveness = 0.86
	drops.one_shot = true
	drops.emitting = true


func _pour(parent: Node3D, amount: float, speed: float, seconds: float) -> CPUParticles3D:
	var drops := _drops(parent, amount, 0.75, speed, 16.0)
	drops.randomness = 0.8
	var running_dry := drops.create_tween()
	running_dry.tween_interval(seconds)
	running_dry.tween_callback(drops.set_emitting.bind(false))
	return drops


## Lumps that fall out of the wound.
func _chunks(parent: Node3D) -> void:
	var lumps := _drops(parent, 14, 1.0, 2.2, 42.0)
	var lump := SphereMesh.new()
	lump.radius = 0.017
	lump.height = 0.026
	lump.radial_segments = 7
	lump.rings = 4
	var meat := StandardMaterial3D.new()
	meat.albedo_color = Color(0.36, 0.035, 0.03)
	meat.roughness = 0.2
	lump.material = meat
	lumps.mesh = lump
	lumps.explosiveness = 0.95
	lumps.one_shot = true
	lumps.emitting = true


func _mist(parent: Node3D, size: float) -> void:
	var mist := _drops(parent, 16, 0.55, 1.5, 60.0)
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 0.34 * size
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	soft.gradient = fade
	var haze := StandardMaterial3D.new()
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	haze.albedo_color = Color(0.32, 0.01, 0.01, 0.55)
	haze.albedo_texture = soft
	haze.vertex_color_use_as_albedo = true
	puff.material = haze
	mist.mesh = puff
	mist.particle_flag_align_y = false
	mist.gravity = Vector3.DOWN * 1.6
	mist.explosiveness = 0.9
	var thin := Gradient.new()
	thin.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mist.color_ramp = thin
	mist.one_shot = true
	mist.emitting = true
