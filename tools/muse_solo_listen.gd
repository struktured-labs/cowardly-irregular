extends SceneTree

## A real fight on its own music from the first note, a Muse booked, recorded off the music bus until her solos are over (#502).
## Run via tools/muse_solo_listen.sh [<stem> <foe> [foe...]], default battle_slime against three slimes. -> tmp/muse_solo/fight.wav (music only), fight_full.wav (everything) + a [LISTEN] log; tools/check_muse_solo.py says whether the solos stepped forward on time.

const OUT := "res://tmp/muse_solo"
const SPEED := 0.375  # shown as 1.5x
const SLACK := 2.5  # past the last solo, for its ring and the song coming back

var _began := Time.get_ticks_msec()
var _cap_ms := 120000


func _init() -> void:
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var stem: String = args[0] if args.size() > 0 else "battle_slime"
	var foes: Array = Array(args.slice(1)) if args.size() > 1 else ["slime", "slime", "slime"]
	var solos: Array = (load("res://src/battle/MusicRhythm.gd").tracks().get(stem, {}) as Dictionary).get("solos", [])
	if solos.is_empty():
		print("[LISTEN] FAIL: %s has no solos in music_rhythm.json" % stem)
		quit(1)
		return
	var until := float(solos[-1]["end"]) + SLACK
	_cap_ms = int(until * 1000.0) + 60000
	var gs = root.get_node("GameState")
	var bm = root.get_node("BattleManager")
	var sm = root.get_node("SoundManager")
	for id in load("res://src/ui/TutorialHints.gd").HINTS.keys():
		gs.game_constants["tutorial_" + str(id)] = true
	DirAccess.make_dir_recursive_absolute(OUT)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	gl._close_title_screen()
	await process_frame
	gl._create_party()
	var bus := AudioServer.get_bus_index("MusicDuck")
	## Every duck slot first: a boss's first charge adds one, Godot rebuilds the whole bus for it, and a tape already on it comes back empty.
	while AudioServer.get_bus_effect_count(bus) <= sm.CHARGE_DUCK_EFFECT_SLOT:
		AudioServer.add_bus_effect(bus, AudioEffectAmplify.new())
	var tape := AudioEffectRecord.new()
	AudioServer.add_bus_effect(bus, tape)
	tape.set_recording_active(true)
	var all := AudioEffectRecord.new()  # what a player hears, hits and all
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), all)
	all.set_recording_active(true)
	await gl._start_battle_async(foes, true)
	await _through_the_opening(stem)
	var scene := _find(root)
	if scene == null or bus < 0:
		print("[LISTEN] FAIL: no battle or no music bus")
		quit(1)
		return
	if sm.playing_track_stem() != stem:
		print("[LISTEN] FAIL: %s play %s, not %s" % [str(foes), sm.playing_track_stem(), stem])
		quit(1)
		return
	bm.muse_answered.connect(func(id, touched): print("[LISTEN] LANDS %s at %.2f touched=%d" % [id, sm.playing_track_position(), touched.size()]))
	## Nobody may fall: the fight has to outlast the song, and a low party speeds the music up.
	for c in bm.player_party + bm.enemy_party:
		c.max_hp = 99999
		c.current_hp = 99999
	scene._enable_all_autobattle()
	scene._set_battle_time_scale(SPEED)
	bm._book_muse("cameo")
	print("[LISTEN] SONG %s at %.2f, stream %s" % [sm.playing_track_stem(), sm.playing_track_position(), sm._music_player.stream.get_class()])
	var last := -1
	## The song's own length from here, not from boot: a slow boot on a busy box ate the imp's 108 s solo.
	_began = Time.get_ticks_msec()
	_cap_ms = int(maxf(until - sm.playing_track_position(), 0.0) * 1000.0) + 60000
	while Time.get_ticks_msec() - _began < _cap_ms:
		await process_frame
		_hold_party(bm)
		var pos: float = sm.playing_track_position()
		if int(pos) != last:
			last = int(pos)
			var pair = sm._music_player.stream
			print("[LISTEN] %.2f round=%d speed=%.3f pitch=%.3f lifted=%.1f dB" % [pos, bm.current_round, Engine.time_scale, sm._music_player.pitch_scale, pair.get_sync_stream_volume(1) if pair is AudioStreamSynchronized else -99.0])
		if pos >= until or pos < 0.0:
			break
	tape.set_recording_active(false)
	all.set_recording_active(false)
	if all.get_recording() != null:
		all.get_recording().save_to_wav(ProjectSettings.globalize_path(OUT + "/fight_full.wav"))
	var wav: AudioStreamWAV = tape.get_recording()
	if wav == null:
		print("[LISTEN] FAIL: nothing was recorded")
		quit(1)
		return
	wav.save_to_wav(ProjectSettings.globalize_path(OUT + "/fight.wav"))
	print("[LISTEN] SAVED %.1f s, round %d, still fighting=%s" % [wav.get_length(), bm.current_round, str(is_instance_valid(scene) and scene.is_inside_tree())])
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


## A script error in _init leaves the engine running; this ends the run instead of holding the box.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() - _began > _cap_ms + 30000:
		print("[LISTEN] FAIL: took too long")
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


## A stat recalc (Umbraxis's existential_dread) resets max_hp and clamps the boost away, then a plain hit fells them and the song speeds up.
func _hold_party(bm: Node) -> void:
	for c in bm.player_party:
		if c.is_alive:
			c.max_hp = maxi(c.max_hp, 99999)
			c.current_hp = c.max_hp
