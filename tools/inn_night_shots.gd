extends SceneTree

## Frames of the inn night (InnRestSequence over the inn room), shown the way the game shows them, at fixed points of
## the night so a before/after is the same frame. xvfb + opengl3, not --headless. Run through tools/inn_night_shots.sh,
## which sandboxes user://. --out=<dir> --prefix=<name> --gif_frames=N (N > 0 also writes seq_000.. for a GIF) --beds=fighter,cleric,mage,rogue.

const ROOM := "res://assets/sprites/backgrounds/inn_interior.png"
## beds = mid-hold, cross = mid-fade, night = shortly after the window goes out (see InnRestSequence).
const KEYS := {"dim": -1.0, "dusk": 0.03, "beds": 0.18, "cross": 0.44, "night": 0.62, "late": 0.66, "dawn": 0.86, "morning": 1.0}


func _init() -> void:
	var out_dir := "res://tmp/inn_night_shots"
	var prefix := "shot"
	var gif_frames := 0
	## Who sleeps in the beds shot (no GameLoop here): a comma list of job ids, "" for an empty bed.
	var beds := "fighter,cleric,mage,rogue"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
		elif a.begins_with("--prefix="):
			prefix = a.get_slice("=", 1)
		elif a.begins_with("--beds="):
			beds = a.get_slice("=", 1)
		elif a.begins_with("--gif_frames="):
			gif_frames = int(a.get_slice("=", 1))
	out_dir = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	var room := TextureRect.new()
	room.texture = load(ROOM)
	room.set_anchors_preset(Control.PRESET_FULL_RECT)
	room.size = Vector2(1280, 720)
	room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(room)
	## Loaded at run time: autoload names do not exist yet when a -s script compiles.
	## The sequence's own nodes, posed by hand: _run() would time the night on the clock and the ditty.
	var seq = load("res://src/cutscene/InnRestSequence.gd").new()
	root.add_child(seq)
	await process_frame
	seq.restored_lines = PackedStringArray(["HP + MP RESTORED"])
	seq._build_readout()
	if "bed_jobs" in seq:
		seq.bed_jobs = Array(beds.split(",", true))
		seq._fill_beds()
	for key in KEYS:
		var p: float = KEYS[key]
		if p < 0.0:
			seq._rect.modulate.a = 0.6
			seq._sky.modulate.a = 0.0
			seq._readout.modulate.a = 0.0
		else:
			seq._rect.modulate.a = 1.0
			seq._sky.modulate.a = 1.0
			seq._show_night(p, p * 5.7)
		await _save("%s/%s_%s.png" % [out_dir, prefix, key])
	for i in gif_frames:
		var t := float(i) / float(maxi(1, gif_frames - 1))
		## 0-10%: the room dims; 10-90%: the night; 90-100%: the room comes back.
		if t < 0.1:
			seq._rect.modulate.a = t / 0.1
			seq._sky.modulate.a = 0.0
			seq._readout.modulate.a = 0.0
		elif t <= 0.9:
			var p := (t - 0.1) / 0.8
			seq._rect.modulate.a = 1.0
			seq._sky.modulate.a = minf(1.0, p * 8.0)
			seq._show_night(p, p * 5.7)
		else:
			var k := (t - 0.9) / 0.1
			seq._show_night(1.0, 5.7)
			seq._rect.modulate.a = 1.0 - k
			seq._sky.modulate.a = 1.0 - k
			seq._readout.modulate.a = 1.0 - k
		await _save("%s/%s_seq_%03d.png" % [out_dir, prefix, i])
	print("[shot] done")
	quit(0)


func _save(path: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("[shot] SCREEN saved %s (%dx%d) err=%d" % [path, img.get_width(), img.get_height(), err])
