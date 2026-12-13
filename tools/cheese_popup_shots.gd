extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")

## Offscreen clip of the Cheese It! wedge popping over the Rat King.
## Run through tools/cheese_popup_shots.sh.

const OUT := "res://tmp/cheese_popup"


func _init() -> void:
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs == null:
		print("[SHOT] FAIL: no GameState")
		quit(1)
		return
	gs.current_world = 1
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in (hints.HINTS.keys() if hints and ("HINTS" in hints) else []):
		gs.game_constants["tutorial_" + str(id)] = true
	DirAccess.make_dir_recursive_absolute(OUT)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	await gl._start_battle_async(["cave_rat_king"], true)
	var scene: Node = _find(root)
	if scene == null:
		print("[SHOT] FAIL: no BattleScene")
		quit(1)
		return
	_finish_intro(scene)
	for i in 8:
		await process_frame
	_hide_menus(root)
	await process_frame
	_hide_menus(root)

	var bm = root.get_node_or_null("/root/BattleManager")
	if bm == null:
		bm = root.get_node_or_null("BattleManager")
	if bm == null:
		print("[SHOT] FAIL: no BattleManager")
		quit(1)
		return
	var field: Array = scene.test_enemies if "test_enemies" in scene else bm.enemy_party
	var king = null
	for e in field:
		if not is_instance_valid(e):
			continue
		var mid := str(e.get_meta("monster_type", ""))
		if mid == "cave_rat_king" or str(e.combatant_name).contains("Rat King"):
			king = e
	if king == null:
		print("[SHOT] FAIL: no Rat King on the field")
		quit(1)
		return

	king.current_mp = maxi(king.current_mp, 10)
	# Wall-clock capture: create_timer honor of ignore_time_scale is unreliable here, so
	# pace frames with Time.get_ticks_msec and keep the battle at 1x so the wall scrambles naturally.
	Engine.time_scale = 1.0
	bm._execute_ability(king, "cheese_it", [king])
	_hide_menus(root)

	var ok := true
	var t0: int = Time.get_ticks_msec()
	for f in 32:
		var due: int = t0 + f * 50
		while Time.get_ticks_msec() < due:
			await process_frame
		_hide_menus(root)
		ok = ShotGuard.save_or_refuse(
			root.get_viewport().get_texture().get_image(),
			ProjectSettings.globalize_path(OUT + "/seq_%02d.png" % f)
		) and ok
		var popup = scene.get_node_or_null("UI/CheeseItPopup")
		print("[SHOT] frame %02d popup=%s elapsed_ms=%d" % [f, "yes" if popup != null and is_instance_valid(popup) else "no", Time.get_ticks_msec() - t0])

	if ok:
		print("[SHOT] OK wrote 32 frames to %s" % OUT)
		quit(0)
	else:
		print("[SHOT] FAIL: a frame was refused")
		quit(1)


func _finish_intro(scene: Node) -> void:
	if scene._battle_dialogue != null and scene._waiting_for_dialogue:
		scene._battle_dialogue._finish_dialogue()
	elif scene._battle_dialogue != null:
		scene._battle_dialogue.visible = false
		if scene._battle_dialogue.has_method("_finish_dialogue"):
			scene._battle_dialogue.visible = false
	_hide_named(scene, ["Dialogue", "Intro", "Bark", "Speech"])


func _hide_named(n: Node, needles: Array) -> void:
	for c in n.get_children():
		var nm := str(c.name)
		for needle in needles:
			if c is Control and nm.contains(str(needle)):
				c.visible = false
		_hide_named(c, needles)


func _find(n: Node) -> Node:
	if n.get_script() and str(n.get_script().resource_path).ends_with("BattleScene.gd"):
		return n
	for c in n.get_children():
		var r := _find(c)
		if r:
			return r
	return null


func _hide_menus(n: Node) -> void:
	var scene := _find(n) if n == root else null
	if scene:
		if scene.has_method("set_command_menu_visible"):
			scene.set_command_menu_visible(false)
		if scene._command_menu != null and scene._command_menu.has_method("close_win98_menu"):
			scene._command_menu.close_win98_menu()
		if "action_menu_panel" in scene and scene.action_menu_panel:
			scene.action_menu_panel.visible = false
		if "active_win98_menu" in scene and scene.active_win98_menu and is_instance_valid(scene.active_win98_menu):
			scene.active_win98_menu.visible = false
		var bubble_script = load("res://src/battle/BattleSpeechBubble.gd")
		if bubble_script:
			for e in bubble_script._live.duplicate():
				var b = e.get("bubble") if e is Dictionary else e
				if b and is_instance_valid(b):
					b.visible = false
					b.queue_free()
			bubble_script._live.clear()
	_hide_ui_walk(n)


func _hide_ui_walk(n: Node) -> void:
	for c in n.get_children():
		if c is Control:
			var nm := str(c.name)
			if nm.contains("Menu") or nm.contains("Command") or nm.contains("Win98") \
					or nm.contains("Bark") or nm.contains("Speech") or nm.contains("Balloon") \
					or nm.contains("Thought"):
				c.visible = false
		_hide_ui_walk(c)
