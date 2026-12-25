extends SceneTree

## Real battle screenshots + panel rects for battle-log overlap work. Run via tools/battle_log_layout_shots.sh (sandboxed).
## Args: <label> [x<text scale>] [round=<N>, speech hidden] [monster ids...]  -> tmp/battle_log_layout/<label>.png and a [RECT] line per panel.

const OUT := "res://tmp/battle_log_layout"
const PANELS := ["EnemyStatusPanel", "BattleLogPanel", "BattleLogStrip", "InputHintBar", "CTBTimeline", "PartyStatusPanel", "PartyPanel", "APPanel", "SpeedPanel"]


func _init() -> void:
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var label: String = args[0] if args.size() > 0 else "shot"
	var ids: Array = []
	var text_scale := 1.0
	var at_round := 0
	for i in range(1, args.size()):
		if str(args[i]).begins_with("x"):
			text_scale = float(str(args[i]).substr(1))
		elif str(args[i]).begins_with("round="):
			at_round = int(str(args[i]).trim_prefix("round="))
		else:
			ids.append(str(args[i]))
	if ids.is_empty():
		ids = ["slime", "bat", "goblin"]
	var gs = root.get_node_or_null("GameState")
	if gs and "debug_log_enabled" in gs:
		gs.debug_log_enabled = false
	var hints = load("res://src/ui/TutorialHints.gd")
	if gs and hints and ("HINTS" in hints):
		for id in hints.HINTS.keys():
			gs.game_constants["tutorial_" + str(id)] = true
	if gs and "text_size_scale" in gs:
		gs.text_size_scale = text_scale
	DirAccess.make_dir_recursive_absolute(OUT)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	await gl._start_battle_async(ids, true)
	var scene := _find(root)
	if scene == null:
		print("[SHOT] FAIL: no BattleScene")
		quit(1)
		return
	var dbg = root.get_node_or_null("DebugLogOverlay")
	if dbg and dbg.has_method("set_enabled"):
		dbg.set_enabled(false)
	for i in 120:
		await process_frame
	# A few log lines so the log has something to show.
	var bm = root.get_node_or_null("BattleManager")
	for line in ["[color=#ff8a7a]Goblin[/color] attacks Fighter for [color=yellow]12[/color] damage!", "Cleric uses [color=#7fd4ff]Cure[/color]! Fighter recovers [color=lime]28[/color] HP.",
			"Rogue attacks [color=#ff8a7a]Slime[/color] for [color=yellow]38[/color] damage! [color=orange]CRITICAL![/color]"]:
		scene._on_battle_log_message(line)
	for i in 10:
		await process_frame
	await create_timer(0.6).timeout
	if at_round > 0:
		# A later round with no speech over it: the opening dialogue dims every panel.
		if scene._battle_dialogue != null and is_instance_valid(scene._battle_dialogue):
			scene._battle_dialogue.visible = false
		bm.current_round = at_round
		scene._update_ui()
		for i in 6:
			await process_frame
	_report(scene, label)
	await _save("%s/%s.png" % [OUT, label])
	# Worst case: the turn-order card at its full five rows (selection order = whole field).
	var order: Array = []
	for c in bm.player_party:
		order.append(c)
	for c in bm.enemy_party:
		order.append(c)
	bm.selection_order.assign(order)
	bm.selection_index = 0
	scene._ui_manager._update_turn_order_strip()
	for i in 6:
		await process_frame
	scene._reposition_battle_log_panel_now()
	for i in 3:
		await process_frame
	_report(scene, label + "_5rows")
	await _save("%s/%s_5rows.png" % [OUT, label])
	# Attacks playing: no menu, a round he chose himself.
	var strip = scene._log_strip
	strip.is_choosing = func() -> bool: return false
	strip._hands_off = false
	strip._menu_seen_msec = -100000
	var menu = scene.active_win98_menu
	if menu != null and is_instance_valid(menu):
		menu.visible = false
	scene._on_battle_log_message("[color=#ff8a7a]Cave Rat King[/color] calls on every rat in the castle at once and they arrive in alphabetical order, which takes a while and costs the party dearly")
	for i in 6:
		await process_frame
	_report(scene, label + "_attack")
	await _save("%s/%s_attack.png" % [OUT, label])
	# One per formation, three lines up.
	for f in scene.PartyFormation.size():
		scene.current_formation = f
		scene._place_party(false)
		for i in 4:
			await process_frame
		await _save("%s/%s_form%d.png" % [OUT, label, f])
	# Everyone on Auto: the hint bar must stay.
	strip._hands_off = true
	for i in 6:
		await process_frame
	_report(scene, label + "_auto")
	await _save("%s/%s_auto.png" % [OUT, label])
	quit(0)


func _report(scene: Node, tag: String) -> void:
	var rects := {}
	for pname in PANELS:
		var c = scene.get_node_or_null("UI/" + pname)
		if c is Control and c.visible:
			var r: Rect2 = c.get_global_rect()
			rects[pname] = r
			print("[RECT] %s %s x=%.0f y=%.0f w=%.0f h=%.0f bottom=%.0f" % [tag, pname, r.position.x, r.position.y, r.size.x, r.size.y, r.end.y])
		else:
			print("[RECT] %s %s (absent/hidden)" % [tag, pname])
	var names := rects.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			if (rects[names[i]] as Rect2).intersects(rects[names[j]]):
				print("[RECT] %s OVERLAP %s x %s" % [tag, names[i], names[j]])


func _save(path: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] SCREEN %s %dx%d" % [path, img.get_width(), img.get_height()])


func _find(node: Node) -> Node:
	if node.has_method("_on_advance_queue_changed"):
		return node
	for child in node.get_children():
		var hit := _find(child)
		if hit:
			return hit
	return null
