extends SceneTree

## Each hero's PLAIN attack in a REAL battle, twice: FX: Class Attack Style OFF (before) then ON (after), so the
## class signature (data/attack_fx_profiles.json) is judged in motion against the same swing. The party's art is
## the game's own sheets, untouched; only the overlay differs between the passes.
##   tools/attack_fx_shots.sh [--jobs=fighter,cleric,rogue,mage,bard] [--assign] [--enemy=goblin] [--speed=0.375]
## --pass=before|after records one pass (the wrapper runs each in its own process so both start on the same stage).
## Prints "[ATKFX] <pass> <job> frame=<n>" at each swing so the wrapper can cut one clip per class.

func _init() -> void:
	var jobs: Array = ["fighter", "cleric", "rogue", "mage", "bard"]
	var assign := false
	var passes: Array = ["before", "after"]
	var enemy_id := "goblin"
	var speed := 0.375
	var weight := 0.35
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jobs="):
			jobs = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--enemy="):
			enemy_id = a.get_slice("=", 1)
		elif a.begins_with("--speed="):
			speed = float(a.get_slice("=", 1))
		elif a.begins_with("--pass="):
			passes = [a.get_slice("=", 1)]
		elif a == "--assign":
			assign = true
		elif a.begins_with("--weight="):
			weight = float(a.get_slice("=", 1))
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs == null:
		print("[ATKFX] FAIL: no GameState")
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
	var js = root.get_node("JobSystem")
	## The default party is already the five starters; --assign re-jobs it (for the other classes).
	if assign:
		for i in mini(jobs.size(), gl.party.size()):
			js.assign_job(gl.party[i], str(jobs[i]))
	await gl._start_battle_async([enemy_id], true)
	var scene: Node = _find(root)
	if scene == null:
		print("[ATKFX] FAIL: no BattleScene")
		quit(1)
		return
	var bm = root.get_node("BattleManager")
	var deadline := Time.get_ticks_msec() + 25000
	while bm.enemy_party.size() == 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	await create_timer(1.0, true, false, true).timeout
	var foe = bm.enemy_party[0] if bm.enemy_party.size() > 0 else null
	if foe == null:
		print("[ATKFX] FAIL: no enemy")
		quit(1)
		return
	foe.max_hp = maxi(foe.max_hp, 9999)
	foe.current_hp = foe.max_hp
	scene._set_battle_time_scale(speed)
	bm.current_state = bm.BattleState.PROCESSING_ACTION
	if scene._command_menu:
		scene._command_menu.close_win98_menu()
	await create_timer(0.5, true, false, true).timeout
	for pass_name in passes:
		gs.battle_fx_flags["class_attack_fx"] = pass_name == "after"
		for m in bm.player_party:
			var job_id: String = str(m.job.get("id", "")) if m.job is Dictionary else ""
			if not jobs.has(job_id):
				continue
			bm.current_combatant = m
			## Keep the stage clear: a later round's command menu must not cover the swing.
			bm.current_state = bm.BattleState.PROCESSING_ACTION
			if scene._command_menu:
				scene._command_menu.close_win98_menu()
			print("[ATKFX] %s %s frame=%d" % [pass_name, job_id, Engine.get_frames_drawn()])
			scene._on_action_executing(m, {"type": "attack", "target": foe})
			## A real hit's weight (no HP moves: the note is the picture's input, not the damage).
			scene._last_acting_combatant = m
			scene._note_hit_weight(foe, int(foe.max_hp * weight), false, "", 1.0)
			await create_timer(1.15 / maxf(Engine.time_scale, 0.01), true, false, true).timeout
			scene._last_acting_combatant = null
	print("[ATKFX] done frame=%d" % Engine.get_frames_drawn())
	quit(0)


func _find(n: Node) -> Node:
	if n.get_script() and str(n.get_script().resource_path).ends_with("BattleScene.gd"):
		return n
	for c in n.get_children():
		var f := _find(c)
		if f:
			return f
	return null
