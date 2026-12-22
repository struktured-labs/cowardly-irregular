extends SceneTree
## Run in a scratch project so the packer never boots the game or its autoloads.
## Keep the logical frame and a transparent gutter for the Advance outline.
const GUTTER := 12

func _initialize() -> void:
	var source := OS.get_cmdline_user_args()[0]
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(source + "/data/sprite_manifest.json"))
	var total := 0
	for job in manifest.sheets:
		var spec: Dictionary = manifest.sheets[job]
		var size := Vector2i(spec.get("frame_width", 0), spec.get("frame_height", 0))
		if size.x < 128 or size.y < 128:
			continue
		var folder: String = spec.path.trim_prefix("res://")
		if folder.ends_with("_sdxl") or folder.ends_with("_artist"):
			continue
		DirAccess.make_dir_recursive_absolute("res://tv_frames/" + folder)
		for anim in spec.animations:
			# Keep idle and walk intact for portrait and field pixel readers.
			if anim in ["idle", "walk"]:
				continue
			var path := folder + "/" + str(anim) + ".png"
			if not FileAccess.file_exists(source + "/" + path):
				continue
			if not pack_strip(source + "/" + path, "res://tv_frames/" + path + ".res", size):
				push_error("Cannot pack " + path)
				quit(1)
				return
			total += 1
	print("Packed ", total, " base party strips")
	quit(0 if total > 0 else 1)


func pack_strip(path: String, dest: String, size: Vector2i) -> bool:
	var sheet := Image.load_from_file(path)
	if not sheet or sheet.get_height() != size.y or sheet.get_width() % size.x != 0:
		return false
	var frames := SpriteFrames.new()
	for i in range(sheet.get_width() / size.x):
		var cell := sheet.get_region(Rect2i(Vector2i(i * size.x, 0), size))
		var used := cell.get_used_rect()
		var crop := used.grow(GUTTER).intersection(Rect2i(Vector2i.ZERO, size))
		var frame := AtlasTexture.new()
		frame.atlas = ImageTexture.create_from_image(cell.get_region(crop))
		frame.region = Rect2(Vector2.ZERO, crop.size)
		frame.margin = Rect2(crop.position, size - crop.size)
		frame.set_meta("figure_rect", Rect2(used))
		frames.add_frame(&"default", frame)
	if ResourceSaver.save(frames, dest, ResourceSaver.FLAG_COMPRESS) != OK:
		return false
	var check := ResourceLoader.load(dest, "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
	if not check or check.get_frame_count(&"default") != frames.get_frame_count(&"default"):
		return false
	for i in check.get_frame_count(&"default"):
		var frame := check.get_frame_texture(&"default", i) as AtlasTexture
		if not frame or frame.get_size() != Vector2(size) or not frame.atlas.get_image():
			return false
		var offset := Vector2i(frame.margin.position) + Vector2i(i * size.x, 0)
		var original := sheet.get_region(Rect2i(offset, Vector2i(frame.region.size)))
		if frame.atlas.get_image().get_data() != original.get_data():
			return false
	return true
