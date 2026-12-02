extends StaticBody3D

signal instrument_broken

const IMPACT := preload("res://SFX/BabaRogaSFX/potion_glass.mp3")

@onready var cabinet: Node3D = $Cabinet
@onready var horn: Node3D = $Cabinet/Horn
@onready var disc: Node3D = $Cabinet/Disc
@onready var fragments: Node3D = $Fragments
var broken := false


func strike_instrument(shape: int) -> void:
	if shape_owner_get_owner(shape_find_owner(shape)) == $InstrumentCollision:
		break_apart()


func break_apart(animate := true) -> void:
	if broken:
		return
	broken = true
	$InstrumentCollision.set_deferred("disabled", true)
	fragments.show()
	var burst := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	burst.tween_property(horn, "rotation_degrees", Vector3(66, 28, -73), 0.45)
	burst.tween_property(horn, "position", Vector3(0.29, 0.15, 0.08), 0.45)
	burst.tween_property(cabinet, "rotation_degrees", Vector3(-11, 18, 14), 0.27)
	burst.tween_property(disc, "rotation_degrees", Vector3(-36, 21, -23), 0.34)
	burst.tween_property(disc, "position", Vector3(-0.22, 0.16, 0.13), 0.40)
	for fragment: Node3D in fragments.get_children():
		var radial := (fragment.position - Vector3.UP * fragment.position.y).normalized()
		var landing := fragment.position + radial * 0.56
		landing.y = 0.045
		burst.tween_property(fragment, "position", fragment.position + radial * 0.19 + Vector3.UP * 0.19, 0.15)
		burst.tween_property(fragment, "position", landing, 0.46).set_delay(0.15)
		burst.tween_property(fragment, "rotation_degrees", fragment.rotation_degrees + Vector3(150, -170, 120), 0.61)
	if animate:
		get_tree().call_group("world_audio", "play_at", IMPACT, global_position + Vector3.UP, &"SFX", -6.0, 15.0, 0.83)
	else:
		burst.custom_step(0.62)
	instrument_broken.emit()

