extends StaticBody3D

enum Step { PLACE_CAMERA, POWER_ON, CONNECT, READY, UPLOADING, COMPLETE }

## The part of the screen that the photo may fill, in metres.
const PHOTO_ROOM := Vector2(0.268, 0.145)

var _step := Step.PLACE_CAMERA
@onready var _city: Node = get_tree().get_first_node_in_group("city_level")
@onready var _status: Label3D = $Monitor/Status
@onready var _photo: Sprite3D = $Monitor/Photo


func interaction_prompt(key: String) -> String:
	if not _city or not _city.dance_photo:
		return "A photo of the Lady dancing is required"
	match _step:
		Step.PLACE_CAMERA: return "%s  Place the camera on the table" % key
		Step.POWER_ON: return "%s  Turn on the computer" % key
		Step.CONNECT: return "%s  Connect the camera with the cable" % key
		Step.READY: return "%s  Upload the photo" % key
		Step.UPLOADING: return "Uploading…"
		_: return "Photo uploaded"


func interact(player: CharacterBody3D) -> void:
	if not _city or not _city.dance_photo or player.health <= 0:
		return
	player.set_camcorder_active(false)
	match _step:
		Step.PLACE_CAMERA:
			_step = Step.POWER_ON
			$Model/CameraBody.show()
			player.show_interaction_message("Camera placed. Turn on the computer.")
		Step.POWER_ON:
			_step = Step.CONNECT
			$Monitor/PoweredScreen.show()
			_status.text = "CONNECT CAMERA"
			_status.show()
		Step.CONNECT:
			_step = Step.READY
			$Model/CableCoil.hide()
			$Model/ConnectedCable.show()
			_status.text = "READY TO UPLOAD"
		Step.READY:
			await _upload(player)
			return
		_:
			return
	player.set_objective_text("The Last Dance", -1.0, interaction_prompt(player.control_key_label(&"interact", "E")))


func _upload(player: CharacterBody3D) -> void:
	_step = Step.UPLOADING
	player.set_objective_text("The Last Dance", -1.0, "Uploading the photo…")
	_photo.texture = _city.dance_photo
	_photo.pixel_size = minf(PHOTO_ROOM.x / _photo.texture.get_width(), PHOTO_ROOM.y / _photo.texture.get_height())
	_photo.show()
	_set_progress(0.0)
	var transfer := create_tween()
	transfer.tween_method(_set_progress, 0.0, 1.0, 3.4).set_trans(Tween.TRANS_SINE)
	transfer.tween_callback(func(): _status.text = "UPLOAD COMPLETE")
	transfer.tween_interval(0.65)
	await transfer.finished
	if not is_instance_valid(player) or player.health <= 0:
		_step = Step.READY
		_photo.hide()
		_status.text = "READY TO UPLOAD"
		return
	_step = Step.COMPLETE
	Party.share_progress("last_dance")
	_city.finish_last_dance()


func _set_progress(progress: float) -> void:
	var filled := int(progress * 12.0)
	_status.text = "Uploading %d%%\n%s%s" % [roundi(progress * 100.0), "■".repeat(filled), "·".repeat(12 - filled)]
