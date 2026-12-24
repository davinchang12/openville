extends "res://core/phone_app.gd"
## The pictures you took with the phone's camera (core/phone_camera.gd), the newest first.


func fill() -> void:
	var files: Array[String] = phone.camera.pictures()
	if files.is_empty():
		words(Content.t("photos_none"), Style.MUTED)
	for path in files:
		var image := Image.load_from_file(path)
		if image == null or image.is_empty():
			continue
		var shown := TextureRect.new()
		shown.texture = ImageTexture.create_from_image(image)
		shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		shown.custom_minimum_size.y = (phone._glass.size.x - 2.0 * phone.EDGE + 4.0) * image.get_height() / image.get_width()
		shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_list.add_child(shown)
	pills([[Content.t("phone_camera"), func() -> void: phone._open_app("camera"), true]])
