extends Node3D
## The binding circle in the sanctuary floor (mesh: ForgottenSanctuary/BindingCircle, radius 4.68 m).
## When all three guardians are awake the blood that reached the rim runs round the carved rings
## and down the spokes, a low mist gathers and the circle becomes a trap: BindingZone is checked by
## the BossEncounterManager every frame and binds the creature the moment it stands inside.

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const SND_GRIND := preload(ROOT + "audio/rt_stone_grind_heavy.wav")

## Ring grooves cut by scripts/blender/mr_circle.py: [mid radius, width, liquid height]
const RINGS := [[4.365, 0.15, 0.606], [2.70, 0.14, 0.606], [0.93, 0.12, 0.608]]
const SPOKE_INNER := 1.0
const SPOKE_OUTER := 2.62
const SPOKE_Y := 0.609

@export var radius := 4.25
@export var zone_height := 3.0

var active := false
var _ribbons: Array[MeshInstance3D] = []  # [outer L, outer R, middle L, middle R, inner L, inner R, spokes...]
var _light: OmniLight3D
var _mist: FogVolume
var _dust: GPUParticles3D


func _ready() -> void:
	add_to_group(&"ritual_binding_circle")
	_build()


## Ground-plane test used to validate that the creature really stands inside the circle.
func contains(point: Vector3) -> bool:
	var local := to_local(point)
	return Vector2(local.x, local.z).length() <= radius and local.y > -1.0 and local.y < zone_height


func centre_position() -> Vector3:
	return to_global(Vector3(0.0, 0.62, 0.0))


func activate() -> void:
	if active:
		return
	active = true
	RitualFX.play(self, SND_GRIND, centre_position(), &"SFX", 2.0, 80.0)
	RitualFX.shake(self, 1.6, 0.012)
	_dust.restart()
	_dust.emitting = true
	var t := create_tween()
	# the rim fills from the altar side round to the far side, then the middle ring, the spokes, the centre
	t.tween_method(_set_group.bind([0, 1]), 0.0, 1.0, 2.6).set_trans(Tween.TRANS_SINE)
	t.tween_method(_set_group.bind([2, 3]), 0.0, 1.0, 1.8)
	t.tween_method(_set_group.bind(range(6, _ribbons.size())), 0.0, 1.0, 1.4)
	t.tween_method(_set_group.bind([4, 5]), 0.0, 1.0, 1.0)
	var t2 := create_tween().set_parallel()
	t2.tween_property(_light, "light_energy", 0.4, 6.0)
	t2.tween_property(_mist.material, "density", 0.05, 8.0)
	for r in _ribbons:
		var m := r.material_override as ShaderMaterial
		t2.tween_method(func(v: float) -> void: m.set_shader_parameter(&"glow", v), 0.0, 0.25, 7.0)


func restore_active(spent: bool) -> void:
	active = true
	_set_group(1.0, range(_ribbons.size()))
	_light.light_energy = 0.0 if spent else 0.4
	(_mist.material as FogMaterial).density = 0.0 if spent else 0.05
	if spent:
		set_spent()
	else:
		for r in _ribbons:
			(r.material_override as ShaderMaterial).set_shader_parameter(&"glow", 0.25)


## The trap closes: every groove burns, the mist rises around the rim.
func close(duration: float) -> void:
	var t := create_tween().set_parallel()
	for r in _ribbons:
		var m := r.material_override as ShaderMaterial
		t.tween_method(func(v: float) -> void: m.set_shader_parameter(&"glow", v), 0.25, 1.6, duration)
		t.tween_method(func(v: float) -> void: m.set_shader_parameter(&"pulse_pos", v), -0.2, 1.2, duration * 0.6)
	t.tween_property(_light, "light_energy", 1.2, duration)
	t.tween_property(_mist.material, "density", 0.12, duration)
	_dust.restart()
	_dust.emitting = true


## Final pulse: one bright beat through the stone, then the light drains away.
func pulse() -> void:
	var t := create_tween()
	t.tween_property(_light, "light_energy", 6.0, 0.08)
	t.tween_property(_light, "light_energy", 0.3, 1.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	for r in _ribbons:
		var m := r.material_override as ShaderMaterial
		var tt := create_tween()
		tt.tween_method(func(v: float) -> void: m.set_shader_parameter(&"glow", v), 4.0, 0.4, 2.2).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_dust.restart()
	_dust.emitting = true


func set_spent() -> void:
	active = false
	create_tween().tween_property(_light, "light_energy", 0.0, 5.0)
	create_tween().tween_property(_mist.material, "density", 0.0, 12.0)
	for r in _ribbons:
		var m := r.material_override as ShaderMaterial
		m.set_shader_parameter(&"pulse_pos", -1.0)
		create_tween().tween_method(func(v: float) -> void: m.set_shader_parameter(&"glow", v), m.get_shader_parameter(&"glow"), 0.0, 4.0)
		create_tween().tween_method(func(v: float) -> void: m.set_shader_parameter(&"dried", v), 0.0, 1.0, 25.0)


func _set_group(v: float, indices: Array) -> void:
	for i in indices:
		if i < _ribbons.size():
			(_ribbons[i].material_override as ShaderMaterial).set_shader_parameter(&"fill", v)


func _build() -> void:
	var fx := get_node_or_null("ActivationEffects") as Node3D
	if not fx:
		fx = Node3D.new()
		fx.name = "ActivationEffects"
		add_child(fx)
	for ring: Array in RINGS:
		var r: float = ring[0]
		for side in [1.0, -1.0]:
			var pts := PackedVector3Array()
			var steps := maxi(12, int(r * 14.0))
			for k in steps + 1:
				var a: float = side * PI * k / steps
				pts.append(Vector3(sin(a) * r, ring[2], -cos(a) * r))
			_ribbons.append(RitualFX.ribbon_node(fx, "Ring%.1f_%s" % [r, "L" if side > 0 else "R"], pts, ring[1]))
	for k in 6:
		var a := TAU * k / 6.0 + PI / 6.0
		var dir := Vector3(sin(a), 0.0, -cos(a))
		var pts := PackedVector3Array()
		for s in 6:
			var rr := lerpf(SPOKE_OUTER, SPOKE_INNER, s / 5.0)
			pts.append(dir * rr + Vector3.UP * SPOKE_Y)
		_ribbons.append(RitualFX.ribbon_node(fx, "Spoke%d" % k, pts, 0.06 if k % 2 == 0 else 0.04))
	_light = OmniLight3D.new()
	_light.name = "CircleLight"
	_light.position = Vector3(0, 1.4, 0)
	_light.light_color = Color(0.6, 0.08, 0.05)
	_light.light_intensity_lumens = 12000.0
	_light.light_energy = 0.0
	_light.omni_range = 9.0
	_light.shadow_enabled = false
	fx.add_child(_light)
	_mist = FogVolume.new()
	_mist.name = "BindingMist"
	_mist.size = Vector3(11.0, 1.6, 11.0)
	_mist.position = Vector3(0, 0.9, 0)
	_mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var fog := FogMaterial.new()
	fog.density = 0.0
	fog.albedo = Color(0.32, 0.27, 0.26)
	fog.height_falloff = 1.5
	fog.edge_fade = 0.6
	_mist.material = fog
	fx.add_child(_mist)
	_dust = GPUParticles3D.new()
	_dust.name = "RimDust"
	_dust.one_shot = true
	_dust.amount = 96
	_dust.lifetime = 2.6
	_dust.explosiveness = 0.7
	_dust.position = Vector3(0, 0.7, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 4.5
	pm.emission_ring_inner_radius = 4.1
	pm.emission_ring_height = 0.1
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0, -0.15, 0)
	pm.damping_min = 0.5
	pm.damping_max = 0.9
	pm.scale_min = 1.0
	pm.scale_max = 2.4
	pm.color = Color(0.55, 0.5, 0.45, 0.6)
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0))
	fade.add_point(Vector2(0.2, 1))
	fade.add_point(Vector2(1, 0))
	var ft := CurveTexture.new()
	ft.curve = fade
	pm.alpha_curve = ft
	_dust.process_material = pm
	_dust.draw_pass_1 = load("res://Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_quad.tres")
	_dust.emitting = false
	fx.add_child(_dust)
