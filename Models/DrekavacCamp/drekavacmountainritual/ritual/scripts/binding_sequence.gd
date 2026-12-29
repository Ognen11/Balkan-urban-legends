extends Node
## Steps 1-6 of the kill: the circle closes round the creature, drags it to the centre, it tries to
## break out three times, the cross in the altar begins to shine, the blood runs hot through every
## channel, the three guardians answer and the pressure builds. DeathSequence continues from here.

const ROOT := "res://Models/DrekavacCamp/drekavacmountainritual/ritual/"
const RISER := preload(ROOT + "audio/rt_riser.wav")
const CROSS_SEAT := preload(ROOT + "audio/rt_cross_seat.wav")

@export var circle_path: NodePath = ^"../../BindingCircle"
@export var altar_path: NodePath = ^"../../AltarRitual"
@export var boss_path: NodePath = ^"../../Gameplay/BossEncounterManager"
@export var audio_path: NodePath = ^"../../Audio/DrekavacAudio"

var rig: RitualCinematic

@onready var circle: Node3D = get_node(circle_path)
@onready var altar: Node3D = get_node(altar_path)


func play(c: CharacterBody3D) -> void:
	var tree := get_tree()
	var boss := get_node(boss_path)
	var voice := get_node_or_null(audio_path)
	rig = RitualCinematic.take(self)
	c.set("director_kinematic", true)
	c.set("director_motion", Vector3.ZERO)
	c._set_rage_eyes(true)
	var centre: Vector3 = circle.centre_position()
	# 1. the circle closes on it: movement restricted, dragged to the centre
	circle.close(3.5)
	rig.create_tween().tween_property(rig.camera, "fov", 62.0, 2.0).set_trans(Tween.TRANS_SINE)
	var start := c.global_position
	var drag := create_tween()
	drag.tween_method(func(v: float) -> void:
		var e := ease(v, 0.4)
		c.global_position = start.lerp(Vector3(centre.x, centre.y - 0.02, centre.z), e)
		_struggle(c, 0.9 * (1.0 - v) + 0.9), 0.0, 1.0, 2.2)
	rig.track(c, 2.3, Vector3.UP * 0.8)
	await drag.finished
	# 2. three attempts to break out of the circle, each thrown back
	for i in 3:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		c.rotation.y = atan2(-dir.x, -dir.z)
		c.begin_strike(0.16)
		c.pin_move(&"")
		c.set_pace(0.0)
		await tree.create_timer(0.16, false).timeout
		c.release_strike()
		c.set_pace(0.0)
		var lunge := create_tween()
		lunge.tween_property(c, "global_position", centre + dir * (0.8 + 0.25 * i), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lunge.tween_callback(func() -> void:
			rig.shake(0.35, 0.02)
			RitualFX.play(self, CROSS_SEAT, centre + dir * 1.0 + Vector3.UP, &"SFX", -8.0, 25.0, 0.6))
		lunge.tween_property(c, "global_position", Vector3(centre.x, centre.y - 0.02, centre.z), 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		await lunge.finished
		c.cancel_strike()
		_struggle(c, 0.9)
		if voice:
			voice.growl(2.0 + i)
		await tree.create_timer(0.35, false).timeout
	# 3. the cross begins to give off a pale light
	altar.cross_glow(1.3, 2.6)
	RitualFX.play(self, RISER, centre + Vector3.UP * 2.0, &"SFX", 0.0, 80.0)
	await tree.create_timer(0.8, false).timeout
	# 4. the blood runs hot through the altar channels and the floor towards the circle
	altar.flare(1.6, 3.2)
	await tree.create_timer(1.6, false).timeout
	# 5. the guardians answer, in their order
	var manager := tree.get_first_node_in_group(&"ritual_manager")
	for p in manager.pillars:
		p.flare(2.4)
		await tree.create_timer(0.45, false).timeout
	# 6. pressure builds; the creature is held in place, shaking
	var hold := create_tween()
	hold.tween_method(func(v: float) -> void:
		c.global_position = Vector3(centre.x, centre.y - 0.02, centre.z) + Vector3(sin(v * 91.0), 0.0, cos(v * 77.0)) * 0.04 * v
		_struggle(c, 0.8 + v * 0.8), 0.0, 1.0, 2.6)
	rig.track(c, 2.6, Vector3.UP * 0.9)
	await hold.finished
	c.pin_move(&"")
	boss.finish()


## The circle burns him as the cross does: he reels, arms before his face, and cannot leave the spot.
func _struggle(c: CharacterBody3D, rate: float) -> void:
	if c.animation_player and not c.is_screaming:
		c.pin_move(&"Recoil", rate)
