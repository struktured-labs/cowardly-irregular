extends SceneTree

## Before/after frames of the after_cave castle reveal: HarmoniaVillage live, camera on the scene's own
## castle pan target ([736, -60], zoom 2), day and night, drawn sprite vs the pre-rework rect castle.
## xvfb + opengl3, not --headless. Run through tools/castle_vista_shots.sh, which sandboxes user://.

const PAN_TARGET := Vector2(736, -60)


func _init() -> void:
	var out_dir := "res://tmp/castle_vista_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
	out_dir = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	var village: Node = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	root.add_child(village)
	for _i in 10:
		await process_frame
	var cam := Camera2D.new()
	cam.position = PAN_TARGET
	cam.zoom = Vector2(2, 2)
	root.add_child(cam)
	cam.make_current()
	var vista = village.find_child("CastleVista", true, false)
	if vista == null:
		print("[shot] REFUSED: no CastleVista in the live village")
		quit(1)
		return
	vista.set_process(false)  # hold day/night where the shot puts it
	# [file, manifest key ("" = the pre-rework rect castle), night]
	for variant in [["after_day", "castle_harmonia", false], ["after_night", "castle_harmonia", true],
			["hand_day", "castle_harmonia_hand", false], ["hand_night", "castle_harmonia_hand", true],
			["before_day", "", false], ["before_night", "", true]]:
		if variant[1] == "":
			vista._castle_tex = null
		elif not vista.use_vista_art(variant[1]):
			print("[shot] REFUSED: vista art %s did not load" % variant[1])
			quit(1)
			return
		vista._night = variant[2]
		vista.queue_redraw()
		for _i in 6:
			await process_frame
		await _save("%s/%s.png" % [out_dir, variant[0]])
	quit(0)


func _save(path: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("[shot] SCREEN saved %s (%dx%d) err=%d" % [path, img.get_width(), img.get_height(), err])
