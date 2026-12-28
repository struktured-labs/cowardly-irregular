extends SceneTree

## A real battle, its song wound to just before the first solos, one Muse booked: she waits, lands, plays, hands over, leaves.
## tools/muse_solo_shots.sh [song stem] [foe...] [x2.0 for Text Size], sandboxed; bare it is the slime song. -> tmp/muse_solo/<stem>/<seconds of the song>.png

const OUT := "res://tmp/muse_solo"
## Around each act: before she comes, just landed, halfway, and after her last note.
const BEFORE_S := 0.7
const LANDED_S := 0.1
const AFTER_S := 1.5

var _song_stem := "battle_slime"
var _foes: Array = []
var _from := 0.0
var _began := Time.get_ticks_msec()
var _zero := 0


func _init() -> void:
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("x") and str(a).substr(1).is_valid_float():
			gs.text_size_scale = float(str(a).substr(1))
		elif str(a).begins_with("battle_") or str(a).begins_with("boss_"):
			_song_stem = str(a)
		else:
			_foes.append(str(a))
	if _foes.is_empty():
		_foes = ["slime", "slime"]
	var rhythm = load("res://src/battle/MusicRhythm.gd")
	var acts: Array = rhythm.acts_ahead(_song_stem, 0.0)
	if acts.is_empty():
		print("[SOLO-SHOT] FAIL: '%s' has no solo any Muse holds the instrument for" % _song_stem)
		quit(1)
		return
	var ats: Array = []
	for act in acts:
		ats.append_array([act["entry"] - BEFORE_S, act["start"] + LANDED_S, (act["start"] + act["end"]) * 0.5])
	ats.append(acts[-1]["end"] + AFTER_S)
	ats.sort()
	_from = maxf(0.0, ats[0] - 0.4)
	print("[SOLO-SHOT] %s against %s: %s" % [_song_stem, _foes, acts.map(func(a): return "%s %.2f-%.2f" % [a["instrument"], a["start"], a["end"]])])
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in hints.HINTS.keys():
		gs.game_constants["tutorial_" + str(id)] = true
	var out := "%s/%s" % [OUT, _song_stem]
	DirAccess.make_dir_recursive_absolute(out)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	gl._close_title_screen()
	await process_frame
	gl._create_party()
	await gl._start_battle_async(_foes, true)
	await _through_the_opening(_song_stem)
	var scene := _find(root)
	if scene == null:
		print("[SOLO-SHOT] FAIL: no BattleScene")
		quit(1)
		return
	for i in 150:
		await process_frame
	Engine.time_scale = BattleSpeed.DEFAULT_BATTLE_SPEED
	_zero = Time.get_ticks_msec()
	var length: float = float(rhythm.tracks()[_song_stem].get("length_s", 60.0))
	rhythm.set_clock_for_tests(func() -> Dictionary: return {"stem": _song_stem, "position_s": _song(), "pitch_scale": 1.0, "length_s": length})
	var bm = root.get_node("BattleManager")
	var cameo = load("res://src/battle/MuseCameo.gd")
	bm._booked_how = ""
	bm.muse_answered.connect(func(id, _t): print("[SOLO-SHOT] %s lands at %.2f" % [id, _song()]))
	bm._book_muse("cameo")
	for at in ats:
		while _song() < at:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s/%06.2f.png" % [out, at])
		var on: Array = scene.get_children().filter(func(c): return c.get_script() == cameo and not c.is_queued_for_deletion())
		print("[SOLO-SHOT] SCREEN %.2f (asked %.2f) on stage: %s" % [_song(), at, on.map(func(m): return "%s %s/%s at %s" % [m.muse_id, m.beat(m.t)[0], m.figure.animation, m.body_rect()])])
	quit(0)


## A boss speaks before the first round and its song starts after that: press on until it plays, never into the command menu.
func _through_the_opening(stem: String) -> void:
	var until := Time.get_ticks_msec() + 40000
	while root.get_node("SoundManager").playing_track_stem() != stem and Time.get_ticks_msec() < until:
		for down in [true, false]:
			var press := InputEventAction.new()
			press.action = "ui_accept"
			press.pressed = down
			Input.parse_input_event(press)
			await process_frame
		for i in 12:
			await process_frame


func _song() -> float:
	return _from + (Time.get_ticks_msec() - _zero) / 1000.0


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
