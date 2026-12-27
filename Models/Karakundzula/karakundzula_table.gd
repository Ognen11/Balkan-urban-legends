extends Node3D
## What the Karakundzula looks and sounds like at the Christmas table, in every player's game: it appears in a blink of
## darkness, stares at you, and burns itself to death. karakundzula.gd decides when.
##
## The times follow the clip Death in tools/blender/karakundzula_clips.py.

signal died

const DIES := 24.0
const IGNITES := 14.7
const RINGS := 9.95
const BURNT_REACH := 2.1  # metres from the arm it lights to its feet
const LEAVES_AFTER := 12.0  # metres; the chair is empty once you have gone this far
const SKIN := preload("res://Models/Karakundzula/karakundzula_skin_burning.gdshader")
## Where flames sit: from one bone's joint to another's, and how large they are.
const FLAMES := [
	[&"Forearm_R", &"Hand_R", 0.6], [&"UpperArm_R", &"Forearm_R", 0.8], [&"Clavicle_R", &"UpperArm_R", 0.9],
	[&"Hips", &"Spine", 1.0], [&"Spine", &"Chest", 1.1], [&"Chest", &"Neck", 1.1], [&"Neck", &"Head", 0.8], [&"Head", &"Head", 0.9],
	[&"Clavicle_L", &"UpperArm_L", 0.9], [&"UpperArm_L", &"Forearm_L", 0.8], [&"Forearm_L", &"Hand_L", 0.6],
]

var burning := false
var table: Node3D

var _time := 0.0
var _dead := false
var _stare: LookAtModifier3D
var _skin: ShaderMaterial
var _fur: ShaderMaterial
var _flames: Array[GPUParticles3D] = []
var _held := {}  # what a hand holds -> [bone, where it sits in the hand, where it stood]

@onready var monster: CharacterBody3D = get_parent()
@onready var skeleton: Skeleton3D = $"../Model".find_child("Skeleton3D")
@onready var glow: OmniLight3D = $Glow
@onready var fire: AudioStreamPlayer3D = $Fire
@onready var beast_scream: AudioStreamPlayer3D = $BeastScream
@onready var human_scream: AudioStreamPlayer3D = $HumanScream
@onready var bell: AudioStreamPlayer3D = $Bell


func _ready() -> void:
	set_process(false)
	_stare = LookAtModifier3D.new()
	_stare.bone_name = "Head"
	_stare.forward_axis = SkeletonModifier3D.BONE_AXIS_PLUS_Z
	_stare.primary_rotation_axis = Vector3.AXIS_Y
	_stare.use_angle_limitation = true
	_stare.symmetry_limitation = true
	_stare.primary_limit_angle = deg_to_rad(150.0)
	_stare.secondary_limit_angle = deg_to_rad(90.0)
	_stare.influence = 0.0
	_stare.active = false
	skeleton.add_child(_stare)


## The candles dip for a moment, and there it is.
func sit(at_table: Node3D) -> void:
	table = at_table
	set_process(true)
	_stare.active = true
	var lights := table.find_children("*", "Light3D", true, false).filter(func(light: Light3D) -> bool: return light.visible)
	for light: Light3D in lights:
		light.hide()
	await get_tree().create_timer(0.25, false).timeout
	for light in lights:
		if is_instance_valid(light) and table.is_burning():
			light.show()


func get_up() -> void:
	set_process(false)
	_stare.active = false
	_stare.influence = 0.0


func burn(at_table: Node3D) -> void:
	table = at_table
	burning = true
	_time = 0.0
	_stare.active = true
	set_process(true)


func _process(delta: float) -> void:
	for player: CharacterBody3D in get_tree().get_nodes_in_group(&"player"):
		if not player.online_replica:
			_stare.target_node = _stare.get_path_to(player.camera)
	if not burning:
		_stare.influence = move_toward(_stare.influence, 1.0, delta)
		return
	_time += delta
	# It looks where the clip looks, except while it burns: then at you.
	_stare.influence = move_toward(_stare.influence, 1.0 if _between(17.0, 18.2) or _between(21.2, 22.8) else 0.0, delta * 1.6)
	_hold(table.bell, &"Hand_R", _between(9.3, 10.9))
	_hold(table.candle, &"Hand_L", _between(12.45, 16.95))
	if _passes(RINGS, delta):
		bell.global_position = table.bell.global_position
		bell.play()
	if _passes(IGNITES, delta):
		_ignite()
	if _time > IGNITES:
		_spread(delta)
	if _passes(DIES, delta):
		_dead = true
		died.emit()
	if _dead and get_viewport().get_camera_3d().global_position.distance_to(monster.global_position) > LEAVES_AFTER:
		monster.model.hide()
		glow.hide()
		fire.stop()
		for flame in _flames:
			flame.emitting = false
		$Smoke.emitting = false
		set_process(false)


func _between(from: float, to: float) -> bool:
	return _time >= from and _time < to


func _passes(moment: float, delta: float) -> bool:
	return _time >= moment and _time - delta < moment


func _hold(thing: Node3D, bone: StringName, wanted: bool) -> void:
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone))
	if wanted:
		if not _held.has(thing):
			_held[thing] = [hand.affine_inverse() * thing.global_transform, thing.global_transform]
		thing.global_transform = hand * _held[thing][0]
	elif _held.has(thing):
		thing.global_transform = _held[thing][1]
		_held.erase(thing)


func _ignite() -> void:
	var body: MeshInstance3D = monster.model.find_child("KK_Body")
	var plain: StandardMaterial3D = body.mesh.surface_get_material(0)
	_skin = ShaderMaterial.new()
	_skin.shader = SKIN
	_skin.set_shader_parameter(&"albedo_map", plain.albedo_texture)
	_skin.set_shader_parameter(&"normal_map", plain.normal_texture)
	_skin.set_shader_parameter(&"orm_map", plain.roughness_texture)
	body.material_override = _skin
	var hair: MeshInstance3D = monster.model.find_child("KK_FurCards")
	_fur = hair.mesh.surface_get_material(0).duplicate()
	hair.material_override = _fur
	var from := skeleton.to_local(_bone_place(&"Forearm_R").lerp(_bone_place(&"Hand_R"), 0.6))
	for material in [_skin, _fur]:
		material.set_shader_parameter(&"fire_from", from)
	for place: Array in FLAMES:
		var flame: GPUParticles3D = $Flame.duplicate()
		flame.amount_ratio = 0.0
		flame.emitting = true
		flame.scale = Vector3.ONE * place[2]
		flame.set_meta(&"place", place)
		flame.set_meta(&"far", _between_bones(place).distance_to(skeleton.to_global(from)))
		add_child(flame)
		_flames.append(flame)
	glow.show()
	fire.play()
	beast_scream.play()


func _spread(delta: float) -> void:
	var since := _time - IGNITES
	var reach := minf(BURNT_REACH * pow(since / 8.3, 1.5), 3.5)
	for material in [_skin, _fur]:
		material.set_shader_parameter(&"fire_reach", reach)
	var left := 1.0 - 0.75 * smoothstep(DIES, DIES + 12.0, _time)  # it burns down once it is dead
	var strongest := 0.0
	for flame in _flames:
		var caught := smoothstep(-0.12, 0.2, reach - flame.get_meta(&"far"))
		flame.global_position = _between_bones(flame.get_meta(&"place"))
		flame.amount_ratio = caught * left
		strongest += caught * left
	glow.global_position = _bone_place(&"Chest") + monster.global_basis * Vector3(0, 0.25, -0.35)
	glow.light_energy = (0.3 + 0.2 * strongest) * (0.85 + 0.15 * sin(_time * 23.0) * sin(_time * 9.1))
	$Smoke.emitting = since > 1.5
	$Smoke.global_position = _bone_place(&"Head")
	fire.volume_db = lerpf(-20.0, -3.0, clampf(strongest / 6.0, 0.0, 1.0))
	# The scream starts as the monster's and ends as a person's.
	if _passes(IGNITES + 2.6, delta):
		human_scream.play()
	beast_scream.volume_db = linear_to_db(maxf(0.0001, 1.0 - smoothstep(2.4, 5.0, since)))
	human_scream.volume_db = linear_to_db(maxf(0.0001, smoothstep(2.4, 5.2, since) * (1.0 - smoothstep(DIES - IGNITES - 0.8, DIES - IGNITES, since))))


func _bone_place(bone: StringName) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func _between_bones(place: Array) -> Vector3:
	return _bone_place(place[0]).lerp(_bone_place(place[1]), 0.5)
