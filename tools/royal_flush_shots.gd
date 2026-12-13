extends SceneTree

## The Rat King's Royal Flush (t337u) in a REAL battle, recorded by tools/royal_flush_shots.sh with --write-movie:
## the boss at 45% HP takes his CHARGE turn (glow, gathering rot, gurgle, telegraph line and bark), then RELEASES the
## spell through the live BattleScene presentation and the live BattleManager damage path on the whole party.
## Args: --speed=<engine time_scale, default 0.5>.

func _init() -> void:
	var speed := 0.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--speed="):
			speed = float(a.get_slice("=", 1))
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs == null:
		print("[FLUSHSHOT] FAIL: no GameState")
		quit(1)
		return
	if "debug_log_enabled" in gs:
		gs.debug_log_enabled = false
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in (hints.HINTS.keys() if hints and ("HINTS" in hints) else []):
		gs.game_constants["tutorial_" + str(id)] = true
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	# The party struktured beat him with was about level 8 (t337u steering): level them so the numbers are his fight's.
	for c in gl.party:
		c.job_level = 8
		c.recalculate_stats()
		c.current_hp = c.max_hp
		c.current_mp = c.max_mp
	await gl._start_battle_async(["cave_rat_king"], true)
	var scene: Node = _find(root)
	if scene == null:
		print("[FLUSHSHOT] FAIL: no BattleScene")
		quit(1)
		return
	if scene._battle_dialogue != null and scene._waiting_for_dialogue:
		scene._battle_dialogue._finish_dialogue()
	for i in 8:
		await process_frame
	var bm = root.get_node("BattleManager")
	var boss = null
	var field: Array = scene.test_enemies if "test_enemies" in scene else bm.enemy_party
	for e in field:
		if is_instance_valid(e) and str(e.get_meta("monster_type", "")) == "cave_rat_king":
			boss = e
	await create_timer(0.8, true, false, true).timeout
	if boss == null:
		print("[FLUSHSHOT] FAIL: no boss")
		quit(1)
		return
	scene.set_terrain(gl.boss_terrain_for(["cave_rat_king"]))
	scene._set_battle_time_scale(speed)
	boss.current_hp = int(boss.max_hp * 0.45)
	bm.current_state = bm.BattleState.PROCESSING_ACTION
	bm.current_combatant = boss
	if scene._command_menu:
		scene._command_menu.close_win98_menu()
	await create_timer(0.5, true, false, true).timeout
	for m in bm.player_party:
		print("[FLUSHSHOT] before %s hp %d/%d mdef %d" % [m.combatant_name, m.current_hp, m.max_hp, m.magic_defense])
	# CHARGE turn: exactly what the live decision emits and executes.
	boss.set_meta("_ult", {"phase": "charging", "uses": 0, "turns": 1, "ready_turn": 0})
	bm.boss_charge_changed.emit(boss, true)
	bm._execute_boss_charge(boss, "royal_flush")
	print("[FLUSHSHOT] charge")
	await create_timer(2.6 * speed, true, false, true).timeout
	# RELEASE turn.
	if scene._command_menu:
		scene._command_menu.close_win98_menu()
	var pick: Dictionary = bm._ultimate_action(boss, bm.player_party.filter(func(m): return m.is_alive), false)
	print("[FLUSHSHOT] release pick %s" % str(pick.get("ability_id", pick.get("type", ""))))
	var targets: Array = pick.get("targets", [])
	scene._on_action_executing(boss, {"type": "ability", "ability_id": "royal_flush", "targets": targets})
	await bm._execute_ability(boss, "royal_flush", targets)
	var total: float = 0.55 + float(scene.sequence_total("sig_cave_rat_king_flush")) + 1.0
	await create_timer(total / maxf(Engine.time_scale, 0.01) + 0.8, true, false, true).timeout
	for m in bm.player_party:
		print("[FLUSHSHOT] after %s hp %d/%d poisoned=%s" % [m.combatant_name, m.current_hp, m.max_hp, str(m.has_status("poison"))])
	print("[FLUSHSHOT] done")
	quit(0)


func _find(n: Node) -> Node:
	if n.get_script() and str(n.get_script().resource_path).ends_with("BattleScene.gd"):
		return n
	for c in n.get_children():
		var f := _find(c)
		if f:
			return f
	return null
