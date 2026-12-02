extends CanvasLayer


func present(photo: Texture2D) -> void:
	$Veil/Center/Content/Photo.texture = photo
	$Veil.modulate.a = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	create_tween().tween_property($Veil, "modulate:a", 1.0, 0.65)


func _quit() -> void:
	get_tree().quit()
