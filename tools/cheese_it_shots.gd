extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")

## Offscreen proof of Cheese It!: the Rat King announces the move and a wall of four
## cave rats scrambles in between the party and the king. Run through tools/cheese_it_shots.sh.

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
	_dismiss_dialogue(root)
	await create_timer(0.6, true, false, true).timeout
	_dismiss_dialogue(root)
	_hide_menus(root)

	var bm = root.get_node_or_null("/root/BattleManager")
	if bm == null:
		bm = root.get_node_or_null("BattleManager")
	if bm == null:
		print("[SHOT] FAIL: no BattleManager")
		quit(1)
		return
	var field: Array = []
	if "test_enemies" in scene:
		field = scene.test_enemies
	if field.is_empty():
		field = bm.enemy_party
	var roster: Array = []
	var king = null
	for e in field:
		if not is_instance_valid(e):
			continue
		var mid := str(e.get_meta("monster_type", ""))
		roster.append("%s/%s/hp=%s" % [e.combatant_name, mid, str(e.current_hp)])
		if mid == "cave_rat_king" or str(e.combatant_name).contains("Rat King"):
			king = e
	print("[SHOT] field %s" % str(roster))
	if king == null:
		print("[SHOT] FAIL: no Rat King on the field")
		quit(1)
		return

	# Before the wall, so the stills show the king alone then the scramble.
	var before_ok := ShotGuard.save_or_refuse(
		root.get_viewport().get_texture().get_image(),
		ProjectSettings.globalize_path(OUT + "/before.png")
	)
	king.current_mp = maxi(king.current_mp, 10)
	bm._execute_ability(king, "cheese_it", [king])
	_hide_menus(root)

	var ok := before_ok
	for f in 16:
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
	print("[SHOT] wall_minions %d · king_legal %s · frames ok %s" % [wall, str(king_legal), str(ok)])
	quit(0 if ok and wall == 4 and not king_legal else 1)


func _find(n: Node) -> Node:
	if n.get_script() and str(n.get_script().resource_path).ends_with("BattleScene.gd"):
		return n
	for c in n.get_children():
		var r := _find(c)
		if r:
			return r
	return null


func _hide_menus(n: Node) -> void:
	for c in n.get_children():
		if c is Control and (c.name.contains("Menu") or c.name.contains("Command")):
			c.visible = false
		_hide_menus(c)


func _dismiss_dialogue(n: Node) -> void:
	for c in n.get_children():
		var nm := str(c.name)
		if c is Control and (nm.contains("Dialogue") or nm.contains("Bark") or nm.contains("Intro")):
			c.visible = false
		_dismiss_dialogue(c)
