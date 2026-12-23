extends SceneTree

## Real battle screenshots of the Muse cameo. Run via tools/muse_cameo_shots.sh (sandboxed). -> tmp/muse_cameo/<name>.png
## Args: [label] [monster ids...]; default "slimes slime bat goblin". An x2.0 among them sets Text Size.
## Uses each Muse's own sheet; one without a sheet is drawn as a stand-in blob, and its [MUSE-SHOT] line says so.

const OUT := "res://tmp/muse_cameo"
var _label := "slimes"


func _init() -> void:
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var foes: Array = Array(args.slice(1)) if args.size() > 1 else ["slime", "bat", "goblin"]
	_label = args[0] if args.size() > 0 else _label
	var text := 1.0
	for f in foes.duplicate():
		if str(f).begins_with("x"):
			text = float(str(f).substr(1))
			foes.erase(f)
	var gs = root.get_node_or_null("GameState")
	gs.text_size_scale = text
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in hints.HINTS.keys():
		gs.game_constants["tutorial_" + str(id)] = true
	DirAccess.make_dir_recursive_absolute(OUT)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	gl._close_title_screen()
	await process_frame
	gl._create_party()
	await gl._start_battle_async(foes, true)
	var scene := _find(root)
	if scene == null:
		print("[MUSE-SHOT] FAIL: no BattleScene")
		quit(1)
		return
	for i in 150:
		await process_frame
	print("[MUSE-SHOT] party=%d foes=%d" % [scene.party_sprite_nodes.size(), scene.enemy_sprite_nodes.size()])
	var talk = scene._battle_dialogue
	for i in 40:
		if is_instance_valid(talk) and talk.visible:
			talk.hide()
		await process_frame
	Engine.time_scale = BattleSpeed.DEFAULT_BATTLE_SPEED
	for id in ["dolce", "brava", "glissy", "basso"]:
		await _shoot(scene, id, "")
	var party: Array = root.get_node("BattleManager").player_party
	if not is_instance_valid(scene.active_win98_menu) and not party.is_empty():
		scene._show_win98_command_menu(party[0])
	for i in 20:
		await process_frame
	print("[MUSE-SHOT] menu %s" % scene._open_menu_rect())
	for id in ["dolce", "glissy"]:
		await _shoot(scene, id, "_menu")
	var menu = scene.active_win98_menu
	if is_instance_valid(menu):
		for i in menu.menu_items.size():
			if str(menu.menu_items[i].get("id", "")) == "ability_menu":
				menu._open_submenu(i, menu.menu_items[i])
		for i in 30:
			await process_frame
		print("[MUSE-SHOT] with submenu %s" % scene._open_menu_rect())
		await _shoot(scene, "glissy", "_submenu")
	quit(0)


## A script error in _init leaves the engine running; this ends the run instead of holding the box.
var _began := Time.get_ticks_msec()

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _began > 150000:
		print("[MUSE-SHOT] FAIL: took over 150 s")
		return true
	return false


func _shoot(scene: Node, id: String, tag: String) -> void:
	var cameo_script = load("res://src/battle/MuseCameo.gd")
	var standin: bool = cameo_script.frames_for(id) == null
	if standin:
		cameo_script._frames[id] = cameo_script.cut(_blob(), {"animations": {"idle": {"start": 0, "end": 1}, "play": {"start": 2, "end": 3}}})
	scene._muse_cameos.clear()
	var touched: Array = scene.party_members if id in ["dolce", "brava"] else scene.test_enemies
	scene._on_muse_answered(id, touched)
	var m: Node2D = null
	for c in scene.get_children():
		if c.get_script() == cameo_script and not c.is_queued_for_deletion():
			m = c
	if m == null:
		print("[MUSE-SHOT] FAIL: %s did not appear" % id)
		return
	m.set_process(false)
	for at in [0.25, 1.2, 2.2]:
		while is_instance_valid(m) and m.t < at and m.t + 0.05 < m.total():
			m.advance(0.05)
		await process_frame
		await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%s%s_%d.png" % [OUT, _label, id, tag, int(at * 100)])
	print("[MUSE-SHOT] SCREEN %s%s body=%s facing=%.0f standin=%s" % [id, tag, m.body_rect(), m._facing, standin])
	m.queue_free()
	for c in scene.get_children():
		if c is PanelContainer and str(c.name).begins_with("MusicCameoBanner"):
			c.queue_free()
	await process_frame


func _blob() -> Texture2D:
	var img := Image.create(512, 128, false, Image.FORMAT_RGBA8)
	for i in 4:
		for y in 128:
			for x in 128:
				var d := Vector2((x - 64) / 34.0, (y - 82 - (i % 2) * 4) / 44.0).length()
				if d < 1.0:
					img.set_pixel(i * 128 + x, y, Color(0.35, 0.75, 0.7) if d < 0.9 else Color(0.08, 0.1, 0.15))
				if absi(x - 92) < 14 and absi(y - 78) < 7:
					img.set_pixel(i * 128 + x, y, Color(0.95, 0.8, 0.3))
	return ImageTexture.create_from_image(img)


func _find(node: Node) -> Node:
	if node.has_method("_on_muse_answered"):
		return node
	for child in node.get_children():
		var hit := _find(child)
		if hit:
			return hit
	return null
