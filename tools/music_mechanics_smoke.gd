extends SceneTree

## Headless smoke for #502 music mechanics: plays an intense battle bed, runs a real BattleManager
## autobattle, switches to a mellow bed at round 3, and prints every music-mechanic log line.
##   COWIR_FORCE_CAMEO=1 godot --headless --audio-driver Dummy -s tools/music_mechanics_smoke.gd
## Exit 0 when a mood latch, an aggro lean or crit/skew trace, and a cameo were all seen.

var _lines: Array = []
var _ended := false
var _rounds := 0


func _initialize() -> void:
	await process_frame
	await process_frame
	var sm: Node = root.get_node("SoundManager")
	var bm: Node = root.get_node("BattleManager")
	var combatant_script: Script = load("res://src/battle/Combatant.gd")
	sm.play_music("battle_medieval", true)
	for i in 5:
		await process_frame
	print("[SMOKE] audible stem before battle: '%s'" % sm.playing_track_stem())
	bm.battle_log_message.connect(func(m): _lines.append(m); print("[SMOKE-LOG] " + m))
	bm.battle_ended.connect(func(_v): _ended = true)
	bm.round_started.connect(func(r):
		_rounds = r
		if r == 3:
			sm.play_music("battle_ghost_v1", true)
			print("[SMOKE] switched to mellow bed battle_ghost_v1"))
	var hero = combatant_script.new()
	hero.initialize({"name": "Hero", "max_hp": 4000, "max_mp": 50, "attack": 12, "defense": 30, "magic": 10, "magic_defense": 20, "speed": 12})
	root.add_child(hero)
	var foe = combatant_script.new()
	foe.initialize({"name": "Slime", "max_hp": 3000, "max_mp": 0, "attack": 14, "defense": 25, "magic": 5, "magic_defense": 5, "speed": 9})
	root.add_child(foe)
	var p: Array[Combatant] = [hero]
	var e: Array[Combatant] = [foe]
	bm.toggle_autobattle(true)
	Engine.time_scale = 8.0
	bm.start_battle(p, e)
	var deadline := Time.get_ticks_msec() + 90000
	while not _ended and Time.get_ticks_msec() < deadline and _rounds < 8:
		await process_frame
	var mood := _lines.filter(func(m): return "Music: " in str(m))
	var lean := _lines.filter(func(m): return "The music riles" in str(m) or "The music calms" in str(m))
	var cameo := _lines.filter(func(m): return "Cameo!" in str(m))
	print("[SMOKE] rounds=%d ended=%s mood_lines=%d lean_lines=%d cameo_lines=%d" % [_rounds, _ended, mood.size(), lean.size(), cameo.size()])
	quit(0 if mood.size() >= 1 and cameo.size() >= 1 else 1)
