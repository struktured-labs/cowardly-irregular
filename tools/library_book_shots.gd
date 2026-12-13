extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")
## A library field guide being read, in the real Harmonia library with the real ReadableProp.
##   tools/library_book_shots.sh [--book=<id>] [--page=<n>]
## Writes tmp/library_book/<id>_p<n>.png (the open book) and tmp/library_book/room.png (the room).


func _init() -> void:
	var book_id := "battle_advance_defer"
	var page := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--book="):
			book_id = a.get_slice("=", 1)
		elif a.begins_with("--page="):
			page = int(a.get_slice("=", 1))
	await process_frame
	await process_frame
	var scene: Node = (load("res://src/maps/interiors/HarmoniaLibraryInterior.gd") as GDScript).new()
	root.add_child(scene)
	for i in 6:
		await process_frame
	var prop: Node = scene.npcs.get_node_or_null("Guide_" + book_id)
	if prop == null:
		print("[SHOT] FAIL: no Guide_%s in the room" % book_id)
		quit(1)
		return
	if "player" in scene and scene.player != null:
		scene.player.position = prop.position + Vector2(0, 28)
		if "camera" in scene and scene.camera != null:
			scene.camera.reset_smoothing()
	for i in 12:
		await process_frame
	DirAccess.make_dir_recursive_absolute("res://tmp/library_book")
	var room := root.get_texture().get_image()
	var ok: bool = ShotGuard.save_or_refuse(room, "res://tmp/library_book/room.png")
	prop.interact(scene.player)
	for i in page:
		prop._page += 1
		prop._render_page()
	for i in 10:
		await process_frame
	var img := root.get_texture().get_image()
	var out := "res://tmp/library_book/%s_p%d.png" % [book_id, page + 1]
	ok = ShotGuard.save_or_refuse(img, out) and ok
	print("[SCREEN] wrote ", out, " ", img.get_size(), " ok=", ok)
	quit(0 if ok else 1)
