extends SceneTree

## A real slime battle, the song wound to just before its solos, one Muse booked: she waits, lands, rests, hands over, leaves.
## Run via tools/muse_solo_shots.sh (sandboxed). -> tmp/muse_solo/<seconds of the song>.png. An x2.0 argument sets Text Size.

const OUT := "res://tmp/muse_solo"
const SONG := "battle_slime"
const FROM := 26.3
## Before she comes, landing, playing, resting between her two, her second, the hand-over, the guitar, and after.
const AT := [26.6, 27.45, 28.6, 31.0, 32.9, 34.0, 34.6, 37.0, 40.6]

var _began := Time.get_ticks_msec()
var _zero := 0


func _init() -> void:
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("x"):
			gs.text_size_scale = float(str(a).substr(1))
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
	await gl._start_battle_async(["slime", "slime"], true)
	var scene := _find(root)
	if scene == null:
		print("[SOLO-SHOT] FAIL: no BattleScene")
		quit(1)
		return
	for i in 150:
		await process_frame
	Engine.time_scale = BattleSpeed.DEFAULT_BATTLE_SPEED
	_zero = Time.get_ticks_msec()
	load("res://src/battle/MusicRhythm.gd").set_clock_for_tests(func() -> Dictionary: return {"stem": SONG, "position_s": _song(), "pitch_scale": 1.0, "length_s": 51.0})
	var bm = root.get_node("BattleManager")
	var cameo = load("res://src/battle/MuseCameo.gd")
	bm._booked_how = ""
	bm.muse_answered.connect(func(id, _t): print("[SOLO-SHOT] %s lands at %.2f" % [id, _song()]))
	bm._book_muse("cameo")
	for at in AT:
		while _song() < at:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%05.2f.png" % [OUT, at])
		var on: Array = scene.get_children().filter(func(c): return c.get_script() == cameo and not c.is_queued_for_deletion())
		print("[SOLO-SHOT] SCREEN %.2f (asked %.2f) on stage: %s" % [_song(), at, on.map(func(m): return "%s %s/%s at %s" % [m.muse_id, m.beat(m.t)[0], m.figure.animation, m.body_rect()])])
	quit(0)


func _song() -> float:
	return FROM + (Time.get_ticks_msec() - _zero) / 1000.0


## A script error in _init leaves the engine running; this ends the run instead of holding the box.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _began > 150000:
		print("[SOLO-SHOT] FAIL: took over 150 s")
		return true
	return false


func _find(node: Node) -> Node:
	if node.has_method("_on_muse_answered"):
		return node
	for child in node.get_children():
		var hit := _find(child)
		if hit:
			return hit
	return null
