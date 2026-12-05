extends SceneTree
## Village treasure chest, closed then opened, in situ: tmp/screens/chest_<village>_<art>_<state>.png (+ _zoom 4x crop).
## --village=harmonia --art=old|new. "old" erases the chest prop_art keys so the shared objects/chest_*.png draws.
## Run under xvfb-run with XDG_DATA_HOME sandboxed (tools/shot_sandbox.sh).
const VillageProp = preload("res://src/exploration/VillageProp.gd")

func _init() -> void:
	var village := "harmonia"
	var art := "new"
	var idx := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--village="): village = a.get_slice("=", 1)
		elif a.begins_with("--art="): art = a.get_slice("=", 1)
		elif a.begins_with("--chest="): idx = int(a.get_slice("=", 1))
	await process_frame
	await process_frame
	if art == "old":
		var m: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))
		var sec: Dictionary = (m as Dictionary).get("prop_art", {}).duplicate()
		for k in sec.keys():
			if str(k).begins_with("chest_"):
				sec.erase(k)
		VillageProp.prop_art_override = sec
	var stem := ""
	for part in village.split("_"):
		stem += part.capitalize()
	var scene: Node = null
	for path in ["res://src/maps/villages/%sVillage.tscn" % stem, "res://src/maps/villages/%s.tscn" % stem,
			"res://src/maps/villages/%sVillage.gd" % stem, "res://src/maps/villages/%s.gd" % stem]:
		if ResourceLoader.exists(path):
			var res = load(path)
			scene = res.instantiate() if res is PackedScene else res.new()
			break
	if scene == null:
		quit(2); return
	root.add_child(scene)
	await process_frame
	var chests: Array = []
	_collect(scene, chests)
	print("[CHEST] found ", chests.size())
	if chests.is_empty():
		quit(3); return
	var c: Node2D = chests[min(idx, chests.size() - 1)]
	var gs = root.get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("set_weather"):
		gs.set_weather("clear", 1.0e9)
	if "lighting" in scene and scene.lighting != null:
		scene.lighting.phase_override = 0.30
	if "player" in scene and scene.player != null:
		scene.player.position = c.global_position + Vector2(0, 40)
		if "camera" in scene and scene.camera != null:
			scene.camera.reset_smoothing()
	for state in ["closed", "open"]:
		if state == "open":
			c._is_opened = true
			c.sprite.texture = load(c._chest_art("open"))
		print("[CHEST] art=", c._chest_art(state), " tex=", c.sprite.texture.get_size())
		for i in range(10):
			await process_frame
		var img := root.get_texture().get_image()
		var out := "res://tmp/screens/chest_%s_%s_%s" % [village, art, state]
		DirAccess.make_dir_recursive_absolute("res://tmp/screens")
		img.save_png(out + ".png")
		# 4x crop around the chest via the canvas transform
		var xf: Transform2D = root.get_viewport().get_canvas_transform() if false else c.get_global_transform_with_canvas()
		var p: Vector2 = xf.origin
		var r := Rect2i(Vector2i(p) - Vector2i(48, 48), Vector2i(96, 96))
		r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var crop := img.get_region(r)
		crop.resize(crop.get_width() * 4, crop.get_height() * 4, Image.INTERPOLATE_NEAREST)
		crop.save_png(out + "_zoom.png")
		print("[SCREEN] wrote ", out, " chest_at=", p)
	quit(0)

func _collect(n: Node, out: Array) -> void:
	if n.has_method("_chest_art") and not (n.get_script().resource_path.ends_with("MimicChest.gd")):
		out.append(n)
	for ch in n.get_children():
		_collect(ch, out)
