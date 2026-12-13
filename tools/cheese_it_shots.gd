extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")

## Offscreen proof of Cheese It!: the Rat King steps back and a wall of four cave rats
## scrambles into the grass he left. Run through tools/cheese_it_shots.sh.

const OUT := "res://tmp/cheese_it"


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
	# Dismiss the intro properly so this looks like a real turn, not the stairs text over Round 0.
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
	var roster: Array = []
	var king = null
	for e in field:
		if not is_instance_valid(e):
			continue
		var mid := str(e.get_meta("monster_type", ""))
		roster.append("%s/%s/hp=%s" % [e.combatant_name, mid, str(e.current_hp)])
		if mid == "cave_rat_king" or str(e.combatant_name).contains("Rat King"):
			king = e
	print("[SHOT] field %s · dialogue_waiting %s" % [str(roster), str(scene._waiting_for_dialogue)])
	if king == null:
		print("[SHOT] FAIL: no Rat King on the field")
		quit(1)
		return

	var king_sprite: Node2D = scene._get_combatant_sprite(king)
	var origin_x := 0.0
	if king_sprite:
		origin_x = king_sprite.get_meta("home_position", king_sprite.position).x

	var ok := ShotGuard.save_or_refuse(
		root.get_viewport().get_texture().get_image(),
		ProjectSettings.globalize_path(OUT + "/before.png")
	)
	king.current_mp = maxi(king.current_mp, 10)
	bm._execute_ability(king, "cheese_it", [king])
	_hide_menus(root)

	for f in 18:
		await create_timer(0.08, true, false, true).timeout
		_hide_menus(root)
		ok = ShotGuard.save_or_refuse(
			root.get_viewport().get_texture().get_image(),
			ProjectSettings.globalize_path(OUT + "/seq_%02d.png" % f)
		) and ok

	var wall: int = 0
	for e in bm.enemy_party:
		if is_instance_valid(e) and e.is_alive and bool(e.get_meta("cheese_wall", false)):
			wall += 1
	var legal: Array = DamageRules.legal_hostile_targets(bm.enemy_party, bm.enemy_party)
	var king_legal := legal.has(king)
	ok = ShotGuard.save_or_refuse(
		root.get_viewport().get_texture().get_image(),
		ProjectSettings.globalize_path(OUT + "/wall.png")
	) and ok
	var names_wave1: Array = _wall_names(bm)

	var backed_x := origin_x
	var origin_kept := false
	if king_sprite:
		backed_x = king_sprite.get_meta("home_position", king_sprite.position).x
		origin_kept = king_sprite.has_meta("cheese_wall_origin_home")

	# Optional: wall down, king walks home.
	for e in bm.enemy_party.duplicate():
		if is_instance_valid(e) and bool(e.get_meta("cheese_wall", false)):
			e.current_hp = 0
			e.is_alive = false
			if e.died.get_connections().size() >= 0:
				e.died.emit()
	await create_timer(0.45, true, false, true).timeout
	_hide_menus(root)
	ok = ShotGuard.save_or_refuse(
		root.get_viewport().get_texture().get_image(),
		ProjectSettings.globalize_path(OUT + "/returned.png")
	) and ok
	var home_again := false
	var returned_x := backed_x
	if king_sprite:
		returned_x = king_sprite.get_meta("home_position", king_sprite.position).x
		home_again = not king_sprite.has_meta("cheese_wall_origin_home")

	if scene.has_method("_update_ui"):
		scene._update_ui()
	_hide_menus(root)
	var panel_after_first: Array = _panel_names(scene)
	print("[SHOT] panel_after_first_clear %s · wave1_names %s" % [str(panel_after_first), str(names_wave1)])

	# Second Cheese It! after the post-clear cooldown, then clear that wall too.
	if king.has_meta("cheese_it_ready_round"):
		bm.current_round = int(king.get_meta("cheese_it_ready_round"))
	else:
		bm.current_round = bm.current_round + 2
	king.current_mp = maxi(king.current_mp, 10)
	bm._execute_ability(king, "cheese_it", [king])
	_hide_menus(root)
	for _f in 16:
		await create_timer(0.08, true, false, true).timeout
		_hide_menus(root)
	ok = ShotGuard.save_or_refuse(
		root.get_viewport().get_texture().get_image(),
		ProjectSettings.globalize_path(OUT + "/wall2.png")
	) and ok
	var names_wave2: Array = _wall_names(bm)
	var wall2: int = 0
	for e in bm.enemy_party:
		if is_instance_valid(e) and e.is_alive and bool(e.get_meta("cheese_wall", false)):
			wall2 += 1
	for e in bm.enemy_party.duplicate():
		if is_instance_valid(e) and bool(e.get_meta("cheese_wall", false)) and e.is_alive:
			e.current_hp = 0
			e.is_alive = false
			e.died.emit()
	await create_timer(0.45, true, false, true).timeout
	if scene.has_method("_update_ui"):
		scene._update_ui()
	_hide_menus(root)
	ok = ShotGuard.save_or_refuse(
		root.get_viewport().get_texture().get_image(),
		ProjectSettings.globalize_path(OUT + "/panel_after_two_walls.png")
	) and ok
	var panel_final: Array = _panel_names(scene)
	var unique_ok := _names_unique(names_wave1) and _names_unique(names_wave2)
	var panel_ok := panel_final == ["Cave Rat King"] or (panel_final.size() == 1 and str(panel_final[0]).contains("Rat King"))
	print("[SHOT] wall_minions %d · wall2 %d · king_legal %s · origin_x %.1f backed_x %.1f returned_x %.1f origin_kept %s home_again %s · wave1 %s wave2 %s · panel_final %s · unique %s panel_ok %s · frames ok %s" % [
		wall, wall2, str(king_legal), origin_x, backed_x, returned_x, str(origin_kept), str(home_again),
		str(names_wave1), str(names_wave2), str(panel_final), str(unique_ok), str(panel_ok), str(ok)
	])
	quit(0 if ok and wall == 4 and wall2 == 4 and not king_legal and origin_kept and home_again and backed_x < origin_x - 1.0 and unique_ok and panel_ok else 1)


func _wall_names(bm) -> Array:
	var names: Array = []
	for e in bm.enemy_party:
		if is_instance_valid(e) and bool(e.get_meta("cheese_wall", false)):
			# include the wave just summoned (alive); skip already-dead from a prior wave
			if e.is_alive:
				names.append(str(e.combatant_name))
	return names


func _panel_names(scene: Node) -> Array:
	var names: Array = []
	if scene and scene._ui_manager:
		for e in scene._ui_manager._panel_enemies():
			names.append(str(e.combatant_name))
	return names


func _names_unique(names: Array) -> bool:
	var seen: Dictionary = {}
	for n in names:
		if seen.has(n):
			return false
		seen[n] = true
	return not names.is_empty()


func _finish_intro(scene: Node) -> void:
	if scene._battle_dialogue != null and scene._waiting_for_dialogue:
		scene._battle_dialogue._finish_dialogue()
	elif scene._battle_dialogue != null:
		scene._battle_dialogue.visible = false
		if scene._battle_dialogue.has_method("_finish_dialogue"):
			# Already visible leftover lines: still emit so the box hides.
			scene._battle_dialogue.visible = false
	# Hide any leftover spoken-line bar by name, as a backstop.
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
		# Root Win98 menus can refuse force_close; hide the node itself for the proof shots.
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
			if nm.contains("Menu") or nm.contains("Command") or nm.contains("Win98") 					or nm.contains("Bark") or nm.contains("Speech") or nm.contains("Balloon") 					or nm.contains("Thought"):
				c.visible = false
		_hide_ui_walk(c)
