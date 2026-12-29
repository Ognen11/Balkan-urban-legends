extends Area3D
## One of the three guardian pillars (Eye, Hand, Heart). A carved keystone sits in the niche of
## the pillar; holding Interact pushes it into the stone. When it locks, the carved symbol above
## smoulders like an ember inside the groove and blood runs along the floor towards the circle.
## The RitualManager decides whether the order was right (Eye -> Hand -> Heart).

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const SND_SCRAPE := preload(ROOT + "audio/rt_keystone_scrape_loop.wav")
const SND_RETURN := preload("res://Models/DrekavacCamp/drekavacoldbigruin/audio/pr_stone_return.wav")
const CHANNEL_ALBEDO := preload(ROOT + "textures/rt_blood_channel_albedo.png")
const CHANNEL_EMISSION := preload(ROOT + "textures/rt_blood_channel_emission.png")

@export var symbol: StringName = &"eye"
@export var display_name := "Eye"
## The pillar instance inside ForgottenSanctuary/RitualPillars this mechanism belongs to.
@export var pillar_path: NodePath
@export var circle_path: NodePath = ^"../../BindingCircle"
@export var mechanism_sound: AudioStream
@export var symbol_albedo: Texture2D
@export var symbol_emission: Texture2D
## Pillar-local centre and size of the carved symbol (from scripts/blender/mr_pillars.py).
@export var symbol_centre_y := 2.75
@export var symbol_size := 0.9
## Pillar-local niche below the symbol where the keystone sits.
@export var niche_y := 1.25
@export var niche_z := 0.45
@export var hold_time := 2.8
@export var glow_energy := 2.6

var is_awake := false
var keystone: MeshInstance3D
var _rest_z := 0.0
var _pressed_z := 0.0
var _albedo_decal: Decal
var _glow_decal: Decal
var _light: OmniLight3D
var _floor: Decal
var _floor_start := Vector3.ZERO
var _floor_dir := Vector3.FORWARD
var _floor_length := 1.0
var _scrape: AudioStreamPlayer3D
var _move: Tween
var _glow_tween: Tween
var _spent := false


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"ritual_pillar")
	collision_layer = 128
	collision_mask = 0
	monitoring = false
	var pillar := get_node_or_null(pillar_path) as Node3D
	if pillar:
		global_transform = pillar.global_transform
	_rest_z = niche_z + 0.07
	_pressed_z = niche_z - 0.05
	_build()


func _manager() -> Node:
	return get_tree().get_first_node_in_group(&"ritual_manager")


func interaction_prompt(key_label: String) -> String:
	var n := display_name.to_lower()
	if _spent:
		return "The %s is still. Whatever lived in the stone is gone." % n
	if is_awake:
		return "The %s is awake. Its carving smoulders." % n
	if not RitualState.get_flag(RitualState.BLOOD_POURED):
		return "A carved stone is set into a niche beneath the %s. It will not move." % n
	var m := _manager()
	if m and not m.pillars_awake():
		return "The stone will not move. The %s waits for the creature to come near." % n
	return "Hold %s  Push the stone of the %s" % [key_label, display_name]


func interact(player: CharacterBody3D) -> void:
	var m := _manager()
	if _spent or is_awake or not m:
		return
	if not RitualState.get_flag(RitualState.BLOOD_POURED):
		player.show_interaction_message("The keystone is fixed fast. The %s sleeps." % display_name.to_lower())
		return
	if not m.pillars_awake():
		player.show_interaction_message("The %s is cold. The guardians wake only when the creature is near." % display_name)
		return
	m.channel.begin(self, player, hold_time, "Waking the %s" % display_name, keystone, 2.7)


func on_channel_progress(p: float) -> void:
	if is_awake:
		return
	if _move:
		_move.kill()
	keystone.position.z = lerpf(_rest_z, _pressed_z, p * 0.85)
	if p > 0.0 and p < 1.0 and not _scrape.playing:
		_scrape.play()
	_scrape.pitch_scale = 0.9 + 0.2 * p


func on_channel_paused() -> void:
	_scrape.stop()


func on_channel_completed(_player: CharacterBody3D) -> void:
	_scrape.stop()
	_manager().on_pillar_activated(self)


# ---------------------------------------------------------------- states driven by the manager
func lock_in() -> void:
	is_awake = true
	_tween_key(_pressed_z, 0.25)
	RitualFX.play(self, mechanism_sound, keystone.global_position, &"SFX", 0.0, 55.0)
	_dust(keystone.global_position, 22)
	_set_glow(1.0, 2.2)
	_grow_floor(3.2)


func reject() -> void:
	_scrape.stop()
	_tween_key(_rest_z, 0.6)
	_dust(keystone.global_position, 14)


func release() -> void:
	var was_awake := is_awake
	is_awake = false
	_tween_key(_rest_z, 0.8)
	if was_awake:
		RitualFX.play(self, SND_RETURN, keystone.global_position, &"SFX", -6.0, 30.0)
		_set_glow(0.0, 0.9)
		var t := create_tween()
		t.tween_property(_floor, "modulate:a", 0.0, 1.4)
		t.parallel().tween_property(_floor, "emission_energy", 0.0, 1.0)


func restore(awake: bool) -> void:
	is_awake = awake
	keystone.position.z = _pressed_z if awake else _rest_z
	_set_glow(1.0 if awake else 0.0, 0.0)
	_set_floor(1.0 if awake else 0.0)
	_floor.modulate.a = 1.0 if awake else 0.0


## The binding: the carving flares and dust shakes loose from the whole pillar.
func flare(duration: float) -> void:
	if _glow_tween:
		_glow_tween.kill()
	_glow_tween = create_tween()
	_glow_tween.tween_method(_apply_glow, 1.0, 2.6, duration * 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_glow_tween.tween_method(_apply_glow, 2.6, 1.2, duration * 0.7)
	RitualFX.play(self, mechanism_sound, global_position + Vector3.UP * symbol_centre_y, &"SFX", -4.0, 60.0, 0.8)
	_dust(to_global(Vector3(0, symbol_centre_y, niche_z + 0.1)), 30)
	create_tween().tween_property(_floor, "emission_energy", 2.0, duration * 0.5)


func set_spent() -> void:
	_spent = true
	_set_glow(0.0, 6.0)
	create_tween().tween_property(_floor, "emission_energy", 0.0, 8.0)


# ---------------------------------------------------------------- internals
func _tween_key(z: float, duration: float) -> void:
	if _move:
		_move.kill()
	_move = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move.tween_property(keystone, "position:z", z, duration)


func _set_glow(target: float, duration: float) -> void:
	if _glow_tween:
		_glow_tween.kill()
	if duration <= 0.0:
		_apply_glow(target)
		return
	var current := _glow_decal.emission_energy / glow_energy if glow_energy > 0.0 else 0.0
	_glow_tween = create_tween()
	_glow_tween.tween_method(_apply_glow, current, target, duration).set_trans(Tween.TRANS_SINE)


func _apply_glow(v: float) -> void:
	_glow_decal.emission_energy = glow_energy * v
	_glow_decal.modulate.a = clampf(v, 0.0, 1.0)
	_albedo_decal.modulate.a = clampf(v * 1.2, 0.0, 1.0)
	_light.light_energy = 0.45 * v
	_light.visible = v > 0.01


func _grow_floor(duration: float) -> void:
	_floor.modulate.a = 1.0
	create_tween().tween_method(_set_floor, 0.0, 1.0, duration).set_trans(Tween.TRANS_SINE)


func _set_floor(v: float) -> void:
	var length := _floor_length * maxf(v, 0.01)
	_floor.size.x = length
	_floor.global_position = _floor_start + _floor_dir * length * 0.5
	_floor.emission_energy = 0.4 * v


func _dust(at: Vector3, amount: int) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 1.8
	p.explosiveness = 0.85
	p.process_material = load("res://Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_burst.tres")
	p.draw_pass_1 = load("res://Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_quad.tres")
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)


func _build() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.55, 0.42)
	shape.shape = box
	shape.position = Vector3(0.0, niche_y, niche_z + 0.24)
	add_child(shape)
	keystone = MeshInstance3D.new()
	keystone.name = "Keystone"
	keystone.mesh = RitualFX.keystone_mesh(Vector3(0.2, 0.155, 0.22))
	keystone.material_override = RitualFX.stone_material()
	keystone.position = Vector3(0.0, niche_y, _rest_z)
	add_child(keystone)
	# the same sign, small and soot-dark, on the face of the keystone
	var mark := Decal.new()
	mark.name = "KeystoneMark"
	mark.texture_albedo = symbol_albedo
	mark.size = Vector3(0.13, 0.08, 0.13)
	mark.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.11))
	mark.modulate = Color(1, 1, 1, 0.9)
	mark.cull_mask = 1
	keystone.add_child(mark)
	var face := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, symbol_centre_y, 0.47))
	_albedo_decal = Decal.new()
	_albedo_decal.name = "SymbolSoot"
	_albedo_decal.texture_albedo = symbol_albedo
	_albedo_decal.size = Vector3(symbol_size, 0.5, symbol_size)
	_albedo_decal.transform = face
	_albedo_decal.modulate = Color(1, 1, 1, 0)
	_albedo_decal.cull_mask = 1
	add_child(_albedo_decal)
	_glow_decal = Decal.new()
	_glow_decal.name = "SymbolEmber"
	_glow_decal.texture_albedo = symbol_albedo
	_glow_decal.texture_emission = symbol_emission
	_glow_decal.albedo_mix = 0.0
	_glow_decal.size = Vector3(symbol_size, 0.5, symbol_size)
	_glow_decal.transform = face
	_glow_decal.emission_energy = 0.0
	_glow_decal.modulate = Color(1, 1, 1, 0)
	_glow_decal.cull_mask = 1
	add_child(_glow_decal)
	_light = OmniLight3D.new()
	_light.name = "EmberLight"
	_light.position = Vector3(0.0, symbol_centre_y, 0.95)
	_light.light_color = Color(0.75, 0.16, 0.06)
	_light.light_intensity_lumens = 2500.0
	_light.light_energy = 0.0
	_light.omni_range = 3.2
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	# floor channel from the foot of the pillar to the rim of the binding circle
	var circle := get_node_or_null(circle_path) as Node3D
	var centre := circle.global_position if circle else global_position
	var foot := global_position
	var dir := centre - foot
	dir.y = 0.0
	var dist := dir.length()
	dir = dir / maxf(dist, 0.001)
	_floor_start = foot + dir * 1.15 + Vector3.UP * 0.2
	_floor_dir = dir
	_floor_length = maxf(0.5, dist - 1.15 - 4.75)
	_floor = RitualFX.decal(self, "FloorChannel", CHANNEL_ALBEDO, CHANNEL_EMISSION, Vector3(0.01, 1.2, 0.36), Transform3D.IDENTITY)
	_floor.top_level = true
	_floor.global_transform = Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), _floor_start)
	_scrape = RitualFX.make_player(self, SND_SCRAPE, &"SFX", -10.0, 18.0)
	_scrape.position = Vector3(0, niche_y, niche_z + 0.2)
