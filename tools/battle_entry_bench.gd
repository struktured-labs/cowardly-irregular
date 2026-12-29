extends SceneTree

## Times the way from an encounter to a battle you can act in, through the real GameLoop. Run through tools/battle_entry_bench.sh.
## Args: --map=overworld|whispering_cave --foes=slime,bat --fights=3 --walk=2.5 --tv (hold the party like the TV) --shots=<dir>
## Prints one BENCH line a fight: covered = field hidden, built = battle in the tree, open = transition over, all in ms from the touch.

var _args := {}
var _frames: Array[float] = []
var _last_us := 0
var _shot_dir := ""
var _shots_left := 0
var _shot_every := 0.0
var _shot_n := 0
var _t0 := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var gs = root.get_node_or_null("GameState")
	gs.debug_log_enabled = false
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in hints.HINTS.keys():
		gs.game_constants["tutorial_" + str(id)] = true
	AudioServer.set_bus_mute(0, true)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 30:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	if _args.has("tv") and DirAccess.dir_exists_absolute("res://tv_frames"):
		load("res://src/battle/sprites/HybridSpriteLoader.gd").packs_root = "res://tv_frames/"
	if _args.has("tv") and gl.has_method("_get_battle_preloader"):
		gl._get_battle_preloader().keeps_party = true
	gl._cutscene_cooldown = true
	gl._current_map_id = str(_args.get("map", "overworld"))
	await gl._start_exploration()
	var dbg = root.get_node_or_null("DebugLogOverlay")
	if dbg and dbg.has_method("set_enabled"):
		dbg.set_enabled(false)
	var foes := Array(str(_args.get("foes", "slime,bat")).split(","))
	_shot_dir = str(_args.get("shots", ""))
	for n in int(_args.get("fights", "3")):
		await create_timer(float(_args.get("walk", "2.5"))).timeout
		await _fight(gl, foes, n)
		gl._cutscene_cooldown = true
		load("res://src/battle/BattleManager.gd")
		var bm = root.get_node("BattleManager")
		bm.current_state = bm.BattleState.INACTIVE
		bm.set("_wd_armed", false)
		if bm.battle_ended.is_connected(gl._on_battle_ended):
			bm.battle_ended.disconnect(gl._on_battle_ended)
		await gl._start_exploration(true)
	quit(0)


func _fight(gl: Node, foes: Array, n: int) -> void:
	var bt = root.get_node("BattleTransition")
	var marks := {}
	var covered := func(): marks["covered"] = _ms()
	if bt.has_signal("field_covered"):
		bt.field_covered.connect(covered, CONNECT_ONE_SHOT)
	_t0 = Time.get_ticks_usec()
	_last_us = _t0
	_frames.clear()
	_shot_n = 0
	var typed: Array = []
	for f in foes:
		typed.append(f)
	gl._on_exploration_battle_triggered(typed, str(_args.get("terrain", "")))
	while _ms() < 30000.0:
		await process_frame
		var now := Time.get_ticks_usec()
		_frames.append(float(now - _last_us) / 1000.0)
		_last_us = now
		if not marks.has("built") and gl.current_scene != null and is_instance_valid(gl.current_scene) \
				and str(gl.current_scene.name).begins_with("BattleScene"):
			marks["built"] = _ms()
		if marks.has("built") and not bt._is_transitioning:
			marks["open"] = _ms()
			break
		if _shot_dir != "":
			await _shot(n)
	if _args.has("linger"):
		await create_timer(float(_args["linger"])).timeout
	var worst := 0.0
	var over50 := 0.0
	for f in _frames:
		worst = maxf(worst, f)
		if f > 50.0:
			over50 += f
	print("BENCH fight=%d covered=%d built=%d open=%d worst_frame=%d frozen_over_50ms=%d frames=%d" % [n,
		int(marks.get("covered", -1)), int(marks.get("built", -1)), int(marks.get("open", -1)), int(worst), int(over50), _frames.size()])


func _ms() -> float:
	return float(Time.get_ticks_usec() - _t0) / 1000.0


func _shot(n: int) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_jpg("%s/f%d_%04d_%05d.jpg" % [_shot_dir, n, _shot_n, int(_ms())], 0.85)
	_shot_n += 1
