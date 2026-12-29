extends Node
## Steps 7-11 of the kill: the creature rises for its last, distorted cry; the cross and altar give
## the final binding pulse; it collapses, blackens and crumbles into smoke and ash until nothing of
## it is left. The creature node is freed - the level's only Drekavac is gone for good.

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const DISSOLVE := preload(ROOT + "shaders/mr_creature_dissolve.gdshader")
const DEATH_CRY := preload(ROOT + "audio/rt_death_cry.wav")
const PULSE := preload(ROOT + "audio/rt_binding_pulse.wav")
const ASH := preload(ROOT + "audio/rt_ash_hiss.wav")
const SMOKE_TEX := preload(ROOT + "textures/rt_smoke_puff.png")
const ASH_TEX := preload(ROOT + "textures/rt_ash_flake.png")

@export var circle_path: NodePath = ^"../../BindingCircle"
@export var altar_path: NodePath = ^"../../AltarRitual"
@export var binding_path: NodePath = ^"../BindingSequence"

@onready var circle: Node3D = get_node(circle_path)
@onready var altar: Node3D = get_node(altar_path)

var _materials: Array[ShaderMaterial] = []


func play(c: CharacterBody3D) -> void:
	var tree := get_tree()
	var rig: RitualCinematic = get_node(binding_path).rig
	var centre: Vector3 = circle.centre_position()
	# 7. it rises and gives its final cry (its own scream, slowed, with the child's cry inside it)
	c.set("scream_sound_enabled", false)
	c.scream()
	RitualFX.play(self, DEATH_CRY, centre + Vector3.UP * 2.0, &"Voice/Monster", 6.0, 220.0)
	if rig:
		var closer: Vector3 = rig.camera.global_position.lerp(centre + Vector3.UP * 1.6, 0.22)
		rig.look(centre + Vector3.UP * 2.0, 2.6, closer, 50.0)
	await tree.create_timer(2.5, false).timeout
	# 8. the cross and the altar close the circuit: one pulse through stone and blood
	circle.pulse()
	altar.cross_glow(3.0, 0.1).tween_property(altar.cross_light, "light_energy", 0.6, 2.5)
	RitualFX.play(self, PULSE, centre + Vector3.UP, &"SFX", 6.0, 160.0)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.9, 0.78)
	flash.light_intensity_lumens = 60000.0
	flash.omni_range = 28.0
	flash.light_energy = 0.0
	flash.top_level = true
	add_child(flash)
	flash.global_position = centre + Vector3.UP * 2.0
	var ft := create_tween()
	ft.tween_property(flash, "light_energy", 1.0, 0.06)
	ft.tween_property(flash, "light_energy", 0.0, 1.1).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	ft.tween_callback(flash.queue_free)
	if rig:
		rig.shake(1.3, 0.055)
	_burst_dust(centre)
	await tree.create_timer(0.7, false).timeout
	# 9. it collapses onto its side
	c._set_rage_eyes(false)
	var anim: AnimationPlayer = c.animation_player
	if anim:
		c.is_screaming = false
		c.is_walking = false
		anim.speed_scale = 0.6
		anim.play("Idle", 0.35)
	var fall := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(c, "rotation:z", deg_to_rad(78.0), 1.3)
	fall.tween_property(c, "global_position:y", c.global_position.y - 0.28, 1.3)
	await fall.finished
	if anim:
		anim.speed_scale = 0.0
	RitualFX.shake(self, 0.4, 0.01)
	await tree.create_timer(0.8, false).timeout
	# 10. black smoke and ash: the body chars, then crumbles away
	_apply_dissolve(c)
	RitualFX.play(self, ASH, c.global_position + Vector3.UP * 0.5, &"SFX", 0.0, 40.0)
	var smoke := _smoke(c.global_position)
	var ash := _ash(c.global_position)
	var burn := create_tween()
	burn.tween_method(_set_char, 0.0, 1.0, 2.2)
	burn.tween_method(_set_dissolve, 0.0, 1.0, 6.5).set_trans(Tween.TRANS_SINE)
	if rig:
		rig.look(c.global_position + Vector3.UP * 0.4, 3.0, null, 46.0)
	await burn.finished
	# 11. nothing remains
	smoke.emitting = false
	ash.emitting = false
	c.queue_free()
	print("[Ritual] the Drekavac is destroyed")
	await tree.create_timer(2.5, false).timeout
	if rig:
		await rig.release(2.2)


func _apply_dissolve(c: CharacterBody3D) -> void:
	var base_y := c.global_position.y
	for node in c.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.mesh:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			var m := ShaderMaterial.new()
			m.shader = DISSOLVE
			m.set_shader_parameter(&"top_y", base_y + 1.6)
			m.set_shader_parameter(&"bottom_y", base_y - 0.3)
			if src is BaseMaterial3D:
				var b := src as BaseMaterial3D
				m.set_shader_parameter(&"albedo_color", b.albedo_color)
				if b.albedo_texture:
					m.set_shader_parameter(&"albedo_texture", b.albedo_texture)
					m.set_shader_parameter(&"use_albedo_texture", true)
				if b.normal_enabled and b.normal_texture:
					m.set_shader_parameter(&"normal_texture", b.normal_texture)
					m.set_shader_parameter(&"use_normal_texture", true)
					m.set_shader_parameter(&"normal_scale", b.normal_scale)
				if b.roughness_texture:
					m.set_shader_parameter(&"roughness_texture", b.roughness_texture)
					m.set_shader_parameter(&"use_roughness_texture", true)
					var ch := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.333, 0.333, 0.333, 0)]
					m.set_shader_parameter(&"roughness_channel", ch[clampi(b.roughness_texture_channel, 0, 4)])
				m.set_shader_parameter(&"roughness", b.roughness)
				m.set_shader_parameter(&"metallic", b.metallic)
				if b.emission_enabled:
					m.set_shader_parameter(&"emission_color", b.emission * b.emission_energy_multiplier * 0.0)
			mi.set_surface_override_material(s, m)
			_materials.append(m)


func _set_char(v: float) -> void:
	for m in _materials:
		m.set_shader_parameter(&"char_amount", v)


func _set_dissolve(v: float) -> void:
	for m in _materials:
		m.set_shader_parameter(&"dissolve", v)


func _sprite_material(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = tex
	mat.albedo_color = tint
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.roughness = 1.0
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.5
	return mat


func _curve_texture(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p: Vector2 in points:
		curve.add_point(p)
	var ct := CurveTexture.new()
	ct.curve = curve
	return ct


func _smoke(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "DeathSmoke"
	p.amount = 70
	p.lifetime = 4.5
	p.top_level = true
	p.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 10, 10))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.0, 0.35, 0.6)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0.15, 0.25, 0.05)
	pm.damping_min = 0.2
	pm.damping_max = 0.5
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_min = 1.2
	pm.scale_max = 2.4
	pm.scale_curve = _curve_texture([Vector2(0, 0.35), Vector2(1, 1)])
	pm.alpha_curve = _curve_texture([Vector2(0, 0), Vector2(0.15, 0.85), Vector2(1, 0)])
	pm.color = Color(0.08, 0.07, 0.07, 0.75)
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	quad.material = _sprite_material(SMOKE_TEX, Color(1, 1, 1, 1))
	p.draw_pass_1 = quad
	add_child(p)
	p.global_position = at + Vector3.UP * 0.4
	p.emitting = true
	get_tree().create_timer(16.0, false).timeout.connect(p.queue_free)
	return p


func _ash(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "DeathAsh"
	p.amount = 140
	p.lifetime = 4.0
	p.top_level = true
	p.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 10, 10))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.0, 0.4, 0.5)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0.2, 0.35, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.8
	pm.turbulence_noise_scale = 2.5
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -120.0
	pm.angular_velocity_max = 120.0
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.alpha_curve = _curve_texture([Vector2(0, 0), Vector2(0.1, 1), Vector2(0.8, 0.8), Vector2(1, 0)])
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	quad.material = _sprite_material(ASH_TEX, Color(1, 1, 1, 1))
	p.draw_pass_1 = quad
	add_child(p)
	p.global_position = at + Vector3.UP * 0.35
	p.emitting = true
	get_tree().create_timer(14.0, false).timeout.connect(p.queue_free)
	return p


func _burst_dust(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = 120
	p.lifetime = 2.4
	p.explosiveness = 0.95
	p.top_level = true
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 1.2
	pm.emission_ring_inner_radius = 0.6
	pm.emission_ring_height = 0.1
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 180.0
	pm.flatness = 0.8
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 7.5
	pm.damping_min = 3.0
	pm.damping_max = 5.0
	pm.gravity = Vector3(0, -0.2, 0)
	pm.scale_min = 1.5
	pm.scale_max = 3.0
	pm.color = Color(0.5, 0.46, 0.42, 0.55)
	pm.alpha_curve = _curve_texture([Vector2(0, 0), Vector2(0.1, 1), Vector2(1, 0)])
	p.process_material = pm
	p.draw_pass_1 = load("res://Models/DrekavacCamp/drekavacoldbigruin/particles/pr_dust_quad.tres")
	add_child(p)
	p.global_position = at + Vector3.UP * 0.25
	p.emitting = true
	get_tree().create_timer(4.0, false).timeout.connect(p.queue_free)
