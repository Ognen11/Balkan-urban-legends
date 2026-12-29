extends Area3D
## The central altar of the Forgotten Sanctuary. Two deliberate actions happen here:
##  1. the village cross is set into the cross-shaped recess of the headstone (it stays there),
##  2. the Blood of a Dead Drekavac is poured into the basin; it runs through the carved channels
##     and the Last Cry is released.
## Uses the player's normal interaction ray (group "interactable") and the ritual hold-to-interact.

signal cross_set
signal blood_released

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const METAL_CROSS := preload("res://Items/metal_cross.tscn")
const LitFlames := preload("res://Models/DrekavacCamp/lit_flames.gd")
const VIAL_GLASS := preload("res://Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_d.res")
const VIAL_LIQUID := preload("res://Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_content_e.res")
const VIAL_CORK := preload("res://Models/DrekavacCamp/drekavacoldbigruin/models/meshes/chem_bottle_clear_d_cork.res")
const GLASS_MAT := preload("res://Models/DrekavacCamp/drekavacoldbigruin/materials/pr_glass_vial.tres")
const BLOOD_MAT := preload("res://Models/DrekavacCamp/drekavacoldbigruin/materials/pr_drekavac_blood.tres")
const SND_CROSS := preload(ROOT + "audio/rt_cross_seat.wav")
const SND_UNCORK := preload(ROOT + "audio/rt_uncork.wav")
const SND_POUR := preload(ROOT + "audio/rt_pour.wav")
const SND_SCRAPE := preload(ROOT + "audio/rt_keystone_scrape_loop.wav")
const CHANNEL_ALBEDO := preload(ROOT + "textures/rt_blood_channel_albedo.png")
const CHANNEL_EMISSION := preload(ROOT + "textures/rt_blood_channel_emission.png")

## Altar-local positions measured from the carving (scripts/blender/mr_altar.py, Godot axes).
## The altar was lowered: this node moved down by the same amount as the slab (0.595 m), so everything
## measured on the slab and the headstone still fits. Only what lies on the floor has its own height.
const RECESS := Vector3(0.0, 1.655, -0.452)  # cross origin: crossbar on the recess bar (y 1.70), back on the recess floor
const BASIN_CENTRE := Vector3(0.0, 1.40, 0.1)
const BASIN_RADII := Vector3(0.34, 0.17, 0.26)
const FILL_LOW := 1.255
const FILL_HIGH := 1.343
const CHANNEL_Y := 1.333
const CHANNELS := [
	[Vector3(0, 0, 0.33), Vector3(0, 0, 0.9)],
	[Vector3(-0.3, 0, 0.12), Vector3(-1.4, 0, 0.2)],
	[Vector3(0.3, 0, 0.12), Vector3(1.4, 0, 0.2)],
	[Vector3(-0.2, 0, 0.28), Vector3(-0.85, 0, 0.9)],
	[Vector3(0.2, 0, 0.28), Vector3(0.85, 0, 0.9)],
]
const FLOOR_CHANNEL_START := 0.80   # altar-local z (front of the altar; the plinth is sunk into the dais)
const FLOOR_CHANNEL_END := 4.95     # altar-local z (rim of the binding circle)
const FLOOR_Y := 0.495              # altar-local y between the dais and the platform floor (the decal reaches both)

@export var candle_paths: Array[NodePath] = [^"../../Decorations/AltarCandles0", ^"../../Decorations/AltarCandles1", ^"../../Decorations/AltarCandles2"]
@export var summoning_path: NodePath = ^"../Cinematics/SummoningSequence"
@export var cross_hold_time := 2.2
@export var pour_hold_time := 3.2

var placed_cross: Node3D
var cross_light: OmniLight3D
var blood_light: OmniLight3D
var _manager: Node
var _cross_preview: Node3D
var _vial_pivot: Node3D
var _vial_cork: Node3D
var _uncorked := false
var _basin: MeshInstance3D
var _channels: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _floor_channel: Decal
var _stream: GPUParticles3D
var _scrape: AudioStreamPlayer3D
var _candles: Array[Node3D] = []
var _busy := false
var _spent := false


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"ritual_altar")
	collision_layer = 128
	collision_mask = 0
	monitoring = false
	_manager = get_tree().get_first_node_in_group(&"ritual_manager")
	_build_visuals()
	if RitualState.get_flag(RitualState.CROSS_PLACED):
		_seat_cross(false)
	if RitualState.get_flag(RitualState.BLOOD_POURED):
		_fill_instant()


func manager() -> Node:
	if not is_instance_valid(_manager):
		_manager = get_tree().get_first_node_in_group(&"ritual_manager")
	return _manager


func cross_world_position() -> Vector3:
	return to_global(RECESS)


# ---------------------------------------------------------------- interaction
func interaction_prompt(key_label: String) -> String:
	if _busy:
		return ""
	if _spent:
		return "The altar is cold. The blood in the channels has dried black."
	if not RitualState.get_flag(RitualState.CROSS_PLACED):
		if RitualState.has_cross():
			return "Hold %s  Set the cross into the carved recess" % key_label
		return "A cross-shaped recess is cut into the headstone. Something is meant to rest here."
	if not RitualState.get_flag(RitualState.BLOOD_POURED):
		if RitualState.has_blood():
			return "Hold %s  Pour the Blood of a Dead Drekavac into the basin" % key_label
		return "The basin is dry. Old stains run along the channels."
	return "The blood creeps through the channels towards the circle."


func interact(player: CharacterBody3D) -> void:
	if _busy or _spent:
		return
	var channel: Node = manager().channel
	if not RitualState.get_flag(RitualState.CROSS_PLACED):
		if not RitualState.has_cross():
			player.show_interaction_message("The recess is shaped like a small cross. The carvings around it match the back of the village cross.")
			return
		channel.begin(self, player, cross_hold_time, "Setting the cross into the stone", self, 3.0)
	elif not RitualState.get_flag(RitualState.BLOOD_POURED):
		if not RitualState.has_blood():
			player.show_interaction_message("The basin waits for something. The alchemist wrote of blood that remembers.")
			return
		channel.begin(self, player, pour_hold_time, "Pouring the blood", self, 3.0)


func on_channel_progress(p: float) -> void:
	if not RitualState.get_flag(RitualState.CROSS_PLACED):
		_preview_cross(p)
	else:
		_preview_pour(p)


func on_channel_paused() -> void:
	if not RitualState.get_flag(RitualState.CROSS_PLACED):
		_preview_cross(manager().channel.progress_of(self) * 0.6)
	else:
		_preview_pour(manager().channel.progress_of(self))
	if _scrape:
		_scrape.stop()


func on_channel_completed(player: CharacterBody3D) -> void:
	if not RitualState.get_flag(RitualState.CROSS_PLACED):
		_complete_cross(player)
	elif not RitualState.get_flag(RitualState.BLOOD_POURED):
		_complete_pour(player)


# ---------------------------------------------------------------- cross
func _preview_cross(p: float) -> void:
	if not is_instance_valid(_cross_preview):
		_cross_preview = METAL_CROSS.instantiate()
		_cross_preview.name = "CrossBeingPlaced"
		add_child(_cross_preview)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var start := to_local(player.get("camera").global_position + (-player.get("camera").global_basis.z * 0.45) + Vector3.DOWN * 0.18) if player else RECESS + Vector3(0, 0, 0.8)
	var e := ease(clampf(p, 0.0, 1.0), -1.8)
	_cross_preview.visible = p > 0.01
	_cross_preview.position = start.lerp(RECESS + Vector3(0, 0, 0.05 * (1.0 - e)), e)
	_cross_preview.rotation = Vector3(0, lerpf(0.6, 0.0, e), lerpf(-0.4, 0.0, e))


func _complete_cross(player: CharacterBody3D) -> void:
	var slot := AdventureInventory.find(RitualState.CROSS_ITEM)
	if slot < 0:
		return
	_busy = true
	if AdventureInventory.equipped_slot == slot:
		AdventureInventory.equipped_slot = -1
	AdventureInventory.consume(slot)
	player._refresh_inventory()
	_seat_cross(true)
	player.show_interaction_message("The cross sinks into the recess as if the stone had been waiting for it.")
	manager().on_cross_placed()
	cross_set.emit()
	await get_tree().create_timer(1.0, false).timeout
	_busy = false


func _seat_cross(animated: bool) -> void:
	if is_instance_valid(_cross_preview):
		_cross_preview.queue_free()
	if not is_instance_valid(placed_cross):
		placed_cross = METAL_CROSS.instantiate()
		placed_cross.name = "PlacedCross"
		add_child(placed_cross)
	placed_cross.position = RECESS + (Vector3(0, 0, 0.04) if animated else Vector3.ZERO)
	placed_cross.rotation = Vector3.ZERO
	if animated:
		var t := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(placed_cross, "position", RECESS, 0.35)
		RitualFX.play(self, SND_CROSS, to_global(RECESS), &"SFX", -2.0, 30.0)
		_dust_puff(to_global(RECESS))
	_light_candles(animated)


func _light_candles(animated: bool) -> void:
	if not _candles.is_empty():
		return
	for i in candle_paths.size():
		var cluster := get_node_or_null(candle_paths[i]) as MeshInstance3D
		if not cluster:
			continue
		var glow := Vector2(2.4, 4.5) if i == 1 else Vector2.ZERO
		var flames: Array[Node3D] = LitFlames.add_flames(cluster, &"mr_candle_stubs", glow)
		for k in flames.size():
			var flame := flames[k]
			_candles.append(flame)
			if animated:
				var full := flame.scale
				flame.scale = Vector3.ONE * 0.01
				var t := create_tween()
				t.tween_interval(0.9 + i * 0.7 + k * 0.13)
				t.tween_property(flame, "scale", full, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- blood
func _preview_pour(p: float) -> void:
	_vial_pivot.visible = p > 0.01
	# the vial is lifted over the basin, uncorked, then tipped further the longer the key is held
	var lift := clampf(p / 0.25, 0.0, 1.0)
	_vial_pivot.position = Vector3(0.0, lerpf(1.45, 1.66, lift), lerpf(0.55, 0.3, lift))
	if p > 0.22 and not _uncorked:
		_uncorked = true
		RitualFX.play(self, SND_UNCORK, _vial_pivot.global_position, &"SFX", -6.0, 10.0)
		var t := create_tween()
		t.tween_property(_vial_cork, "position", _vial_cork.position + Vector3(0.05, 0.06, 0.0), 0.2)
		t.tween_callback(_vial_cork.hide)
	var tilt := clampf((p - 0.3) / 0.7, 0.0, 1.0)
	_vial_pivot.rotation.x = -lerpf(0.0, 1.95, ease(tilt, -1.6))
	var pouring := tilt > 0.45
	_stream.emitting = pouring
	if pouring:
		_set_fill(lerpf(0.0, 0.25, (tilt - 0.45) / 0.55))


func _complete_pour(player: CharacterBody3D) -> void:
	var slot := AdventureInventory.find(RitualState.BLOOD_ITEM)
	if slot < 0:
		return
	_busy = true
	# the vial is consumed only now, together with the saved flag (see manager.on_blood_poured)
	if AdventureInventory.equipped_slot == slot:
		AdventureInventory.equipped_slot = -1
	AdventureInventory.consume(slot)
	player._refresh_inventory()
	manager().on_blood_poured()
	blood_released.emit()
	RitualFX.play(self, SND_POUR, to_global(BASIN_CENTRE), &"SFX", -3.0, 14.0)
	_stream.emitting = true
	var t := create_tween()
	t.tween_method(_set_fill, 0.25, 1.0, 2.4)
	t.tween_callback(func() -> void: _stream.emitting = false)
	t.tween_property(_vial_pivot, "rotation:x", 0.0, 0.6)
	t.parallel().tween_property(_vial_pivot, "position:y", 1.5, 0.6)
	t.tween_property(_vial_pivot, "scale", Vector3.ONE * 0.001, 0.4)
	t.tween_callback(_vial_pivot.hide)
	await get_tree().create_timer(2.0, false).timeout
	# the blood finds the channels, then the floor groove towards the circle
	_flow_channels(3.0)
	var summoning := get_node_or_null(summoning_path)
	if summoning:
		summoning.play(self)
	await get_tree().create_timer(3.0, false).timeout
	_grow_floor_channel(4.0)
	_busy = false


func _set_fill(v: float) -> void:
	var y := lerpf(FILL_LOW, FILL_HIGH, clampf(v, 0.0, 1.0))
	var k := sqrt(maxf(0.0, 1.0 - pow((y - BASIN_CENTRE.y) / BASIN_RADII.y, 2.0))) * 0.97
	_basin.visible = v > 0.001
	_basin.position = Vector3(BASIN_CENTRE.x, y, BASIN_CENTRE.z)
	_basin.scale = Vector3(maxf(0.01, BASIN_RADII.x * k), 1.0, maxf(0.01, BASIN_RADII.z * k))


func _flow_channels(duration: float) -> void:
	var t := create_tween().set_parallel()
	for i in _channels.size():
		var m := _channels[i].material_override as ShaderMaterial
		t.tween_method(func(v: float) -> void: m.set_shader_parameter(&"fill", v), 0.0, 1.0, duration * (0.7 + 0.1 * i)).set_delay(0.15 * i)
	var rm := _ring.material_override as ShaderMaterial
	t.tween_method(func(v: float) -> void: rm.set_shader_parameter(&"fill", v), 0.0, 1.0, duration)
	t.tween_property(blood_light, "light_energy", 0.5, duration)


func _grow_floor_channel(duration: float) -> void:
	_floor_channel.modulate.a = 1.0
	var t := create_tween()
	t.tween_method(_set_floor_channel, 0.0, 1.0, duration).set_trans(Tween.TRANS_SINE)


func _set_floor_channel(v: float) -> void:
	var length := (FLOOR_CHANNEL_END - FLOOR_CHANNEL_START) * maxf(v, 0.01)
	_floor_channel.size.x = length
	_floor_channel.position = Vector3(0.0, FLOOR_Y, FLOOR_CHANNEL_START + length * 0.5)
	_floor_channel.emission_energy = 0.35 * v


func _fill_instant() -> void:
	_set_fill(1.0)
	for c in _channels:
		(c.material_override as ShaderMaterial).set_shader_parameter(&"fill", 1.0)
	(_ring.material_override as ShaderMaterial).set_shader_parameter(&"fill", 1.0)
	_floor_channel.modulate.a = 1.0
	_set_floor_channel(1.0)
	blood_light.light_energy = 0.5


## Final binding: blood glows and a pulse runs down every channel towards the circle.
func flare(strength: float, duration: float) -> void:
	var t := create_tween().set_parallel()
	for mi in _channels + [_ring, _basin]:
		var m := mi.material_override as ShaderMaterial
		t.tween_method(func(v: float) -> void: m.set_shader_parameter(&"glow", v), 0.0, strength, duration)
		t.tween_method(func(v: float) -> void: m.set_shader_parameter(&"pulse_pos", v), -0.2, 1.2, duration)
	t.tween_property(blood_light, "light_energy", 1.4, duration)
	t.tween_property(_floor_channel, "emission_energy", 2.2, duration)


func cross_glow(energy: float, duration: float) -> Tween:
	var t := create_tween()
	t.tween_property(cross_light, "light_energy", energy, duration).set_trans(Tween.TRANS_SINE)
	return t


## After the creature is gone the blood dries and the light leaves the stone.
func set_spent() -> void:
	_spent = true
	for mi in _channels + [_ring, _basin]:
		var m := mi.material_override as ShaderMaterial
		m.set_shader_parameter(&"glow", 0.0)
		m.set_shader_parameter(&"pulse_pos", -1.0)
		create_tween().tween_method(func(v: float) -> void: m.set_shader_parameter(&"dried", v), 0.0, 1.0, 20.0)
	create_tween().tween_property(blood_light, "light_energy", 0.0, 6.0)
	create_tween().tween_property(cross_light, "light_energy", 0.0, 8.0)
	create_tween().tween_property(_floor_channel, "emission_energy", 0.0, 10.0)


# ---------------------------------------------------------------- set-up
func _build_visuals() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.8, 1.3, 1.9)
	shape.shape = box
	shape.position = Vector3(0.0, 1.65, 0.05)
	add_child(shape)
	var socket := get_node_or_null("CrossSocket") as Node3D
	if socket:
		socket.position = RECESS
	# basin surface: a flat disc scaled to the ellipsoid cross-section at the current level
	_basin = MeshInstance3D.new()
	_basin.name = "BasinBlood"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.012
	disc.radial_segments = 40
	disc.rings = 1
	_basin.mesh = disc
	var basin_mat := RitualFX.blood_material(1.0)
	_basin.material_override = basin_mat
	_basin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_basin.visible = false
	var basin_root := get_node_or_null("BloodBasin") as Node3D
	if not basin_root:
		basin_root = self
	basin_root.add_child(_basin)
	var channels_root := get_node_or_null("BloodChannels") as Node3D
	if not channels_root:
		channels_root = Node3D.new()
		channels_root.name = "BloodChannels"
		add_child(channels_root)
	for i in CHANNELS.size():
		var seg: Array = CHANNELS[i]
		var pts := PackedVector3Array()
		for k in 9:
			var p: Vector3 = (seg[0] as Vector3).lerp(seg[1], k / 8.0)
			p.y = CHANNEL_Y
			pts.append(p)
		_channels.append(RitualFX.ribbon_node(channels_root, "Channel%d" % i, pts, 0.05))
	_ring = RitualFX.ribbon_node(channels_root, "RingGroove", RitualFX.ellipse_points(Vector3(BASIN_CENTRE.x, 1.352, BASIN_CENTRE.z), 0.455, 0.364, 56, PI), 0.045, true)
	_floor_channel = RitualFX.decal(channels_root, "FloorChannel", CHANNEL_ALBEDO, CHANNEL_EMISSION, Vector3(0.01, 1.0, 0.42),
		Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, FLOOR_Y, FLOOR_CHANNEL_START)))
	var fx := get_node_or_null("RitualEffects") as Node3D
	if not fx:
		fx = Node3D.new()
		fx.name = "RitualEffects"
		add_child(fx)
	blood_light = OmniLight3D.new()
	blood_light.name = "BloodLight"
	blood_light.position = Vector3(0, 1.55, 0.15)
	blood_light.light_color = Color(0.62, 0.07, 0.04)
	blood_light.light_energy = 0.0
	blood_light.light_intensity_lumens = 9000.0
	blood_light.omni_range = 4.5
	blood_light.shadow_enabled = false
	fx.add_child(blood_light)
	cross_light = OmniLight3D.new()
	cross_light.name = "CrossLight"
	cross_light.position = RECESS + Vector3(0, 0.05, 0.35)
	cross_light.light_color = Color(1.0, 0.86, 0.66)
	cross_light.light_energy = 0.0
	cross_light.light_intensity_lumens = 14000.0
	cross_light.omni_range = 6.0
	cross_light.shadow_enabled = true
	fx.add_child(cross_light)
	# the vial (same meshes and materials as the palace pickup)
	_vial_pivot = Node3D.new()
	_vial_pivot.name = "VialInHand"
	_vial_pivot.visible = false
	fx.add_child(_vial_pivot)
	var vial := Node3D.new()
	vial.scale = Vector3.ONE * 1.5
	vial.position = Vector3(0, -0.08, 0)
	_vial_pivot.add_child(vial)
	for entry in [[VIAL_LIQUID, BLOOD_MAT, Vector3(0.95, 1.75, 0.95)], [VIAL_GLASS, GLASS_MAT, Vector3.ONE], [VIAL_CORK, null, Vector3.ONE]]:
		var mi := MeshInstance3D.new()
		mi.mesh = entry[0]
		if entry[1]:
			mi.set_surface_override_material(0, entry[1])
		mi.scale = entry[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vial.add_child(mi)
		if entry[0] == VIAL_CORK:
			_vial_cork = mi
	_stream = GPUParticles3D.new()
	_stream.name = "PourStream"
	_stream.amount = 90
	_stream.lifetime = 0.45
	_stream.emitting = false
	_stream.local_coords = false
	_stream.position = Vector3(0, 0.22, 0)
	vial.add_child(_stream)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 4.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.45
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	_stream.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.008
	drop.height = 0.026
	drop.radial_segments = 6
	drop.rings = 3
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.2, 0.01, 0.014)
	drop_mat.roughness = 0.1
	drop.material = drop_mat
	_stream.draw_pass_1 = drop
	_scrape = RitualFX.make_player(self, SND_SCRAPE, &"SFX", -14.0, 12.0)


func _dust_puff(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = 18
	p.lifetime = 1.6
	p.explosiveness = 0.9
	p.process_material = load("res://Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_burst.tres")
	p.draw_pass_1 = load("res://Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_quad.tres")
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(3.0, false).timeout.connect(p.queue_free)
