extends GutTest

## The music mechanics (#502) are OFF under GUT, so no battle test plays the path every player gets.
## Real autobattle fights through BattleScene with them ON, under an intense bed, a mellow bed and a forced cameo, must still end won.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
## A fight fails only when NOTHING moves for STALL_MS (a wedge); a slow one under a loaded gate keeps going up to CEILING_MS (.888 red: flat 30 s cut a won fight).
const STALL_MS := 20000
const CEILING_MS := 120000
## Real stems at the two ends of assets/audio/battle_moods.json; the premise arm checks they still are.
const INTENSE := "danger"
const MELLOW := "battle_ghost_v1"

var _guard = null
var _saved_constants: Dictionary = {}
var _saved_scale := 1.0
var _saved_persist := false


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	GameState.boss_intro_cutscene_for = ""
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_scale = Engine.time_scale
	_saved_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	MusicMechanics.reset_for_tests()
	MuseSystem.reset_for_tests()


func after_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()
	MuseSystem.reset_for_tests()
	get_tree().paused = false
	GameState.boss_intro_cutscene_for = ""
	GameState.game_constants = _saved_constants
	Engine.time_scale = _saved_scale
	AutobattleSystem._test_disable_persistence = _saved_persist
	if _guard != null:
		_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## One turbo autobattle fight with the mechanics forced ON under `stem`. Returns {ended, won, latched, cameos, ms, watchdog}.
func _fight(enemies: Array, stem: String, cameo: bool) -> Dictionary:
	MusicMechanics.enabled_override = 1
	MuseSystem.enabled_override = 1
	MusicMechanics.forced_stem = stem
	MusicMechanics.force_cameo_override = 1 if cameo else 0
	if cameo:
		MusicRhythm.tracks()
		MusicRhythm._tracks["probe"] = {"solos": [{"start": 10.0, "end": 14.0, "beats": 8, "instrument": "brass"}]}
		MusicRhythm.set_clock_for_tests(func(): return {"stem": "probe", "position_s": 2.0, "pitch_scale": 1.0, "length_s": 50.0})
	var scene = SCENE.instantiate()
	scene.encounter_enemies = enemies
	add_child_autofree(scene)
	await _frames(3)
	if scene._waiting_for_dialogue:
		scene._battle_dialogue.dismiss()
		await _frames(3)
	scene.turbo_mode = true
	for member in scene.party_members:
		member.attack = 200
		member.max_hp = 9999
		member.current_hp = 9999
	var out := {"ended": false, "won": false, "latched": "", "cameos": 0, "ms": 0, "watchdog": 0}
	var ids: Array = []
	for member in scene.party_members:
		ids.append(member.combatant_name.to_lower().replace(" ", "_"))
	scene._enable_all_autobattle()
	var t0: int = Time.get_ticks_msec()
	var last_move: int = t0
	var last_sig: String = _progress_sig(scene)
	while is_instance_valid(scene) and not scene._battle_ended:
		var now: int = Time.get_ticks_msec()
		if now - last_move >= STALL_MS or now - t0 >= CEILING_MS:
			break
		out["watchdog"] = maxi(out["watchdog"], scene._menu_wd_retries)
		await get_tree().process_frame
		if not is_instance_valid(scene):
			break
		var sig: String = _progress_sig(scene)
		if sig != last_sig:
			last_sig = sig
			last_move = Time.get_ticks_msec()
	out["ms"] = Time.get_ticks_msec() - t0
	out["stalled_ms"] = Time.get_ticks_msec() - last_move
	## begin_battle clears the latch at battle start, so a match was latched by this fight.
	out["latched"] = MusicMechanics.latched_stem()
	out["cameos"] = MusicMechanics._cameos_this_battle
	if is_instance_valid(scene):
		out["ended"] = scene._battle_ended
		var living := 0
		for foe in BattleManager.enemy_party:
			if is_instance_valid(foe) and foe.is_alive:
				living += 1
		out["won"] = living == 0
	for id in ids:
		AutobattleSystem.set_autobattle_enabled(id, false)
	return out


## What a live fight changes as it goes: the round, the battle state and every combatant's HP/MP/AP. A wedge holds all of it still.
func _progress_sig(scene) -> String:
	var parts: Array = [BattleManager.current_round, BattleManager.current_state]
	## A boss line (_line_player) holds every stat still for its whole clip (Calibrant's run past 20 s, sfx 33100/33102), so a playing voice counts as movement.
	for vp in [SoundManager._line_player, SoundManager._voice_player]:
		if vp != null and vp.playing:
			parts.append("%s@%.1f" % [vp.name, vp.get_playback_position()])
	if is_instance_valid(scene):
		parts.append(scene._battle_ended)
	for side in [BattleManager.player_party, BattleManager.enemy_party]:
		for c in side:
			if is_instance_valid(c):
				parts.append("%d/%d/%d" % [c.current_hp, c.current_mp, c.current_ap])
	return str(parts)


func _judge(r: Dictionary, label: String, stem: String) -> void:
	gut.p("%s: %s" % [label, r])
	assert_eq(r["latched"], stem, "CONTROL %s: the mechanics latched this bed's mood, so the fight ran the ON path" % label)
	assert_true(r["ended"], "%s: the fight never ended with the music mechanics on (%d ms, nothing moved for the last %d ms)" % [label, r["ms"], r.get("stalled_ms", 0)])
	assert_true(r["won"], "%s: the fight ended without every foe down" % label)
	assert_eq(r["watchdog"], 0, "%s: no turn waited on the menu watchdog" % label)


func test_the_stems_are_still_the_two_ends_of_the_mood_table() -> void:
	var moods: Dictionary = MusicMechanics.moods()
	var deadzone: float = float(MusicMechanics.balance("mood_deadzone", 0.15))
	assert_true(moods.has(INTENSE) and moods.has(MELLOW), "PREMISE: battle_moods.json still has %s and %s" % [INTENSE, MELLOW])
	if moods.has(INTENSE) and moods.has(MELLOW):
		assert_gt(float(moods[INTENSE].get("intensity", 0.0)), deadzone, "PREMISE: %s is intense" % INTENSE)
		assert_lt(float(moods[MELLOW].get("intensity", 0.0)), -deadzone, "PREMISE: %s is mellow" % MELLOW)


func test_a_fight_under_an_intense_bed_plays_out() -> void:
	_judge(await _fight(["goblin", "goblin", "goblin"], INTENSE, false), "intense", INTENSE)


func test_a_fight_under_a_mellow_bed_plays_out() -> void:
	_judge(await _fight(["goblin", "goblin", "goblin"], MELLOW, false), "mellow", MELLOW)


func test_a_boss_fight_with_a_cameo_plays_out() -> void:
	var r: Dictionary = await _fight(["cave_rat_king"], INTENSE, true)
	_judge(r, "boss + cameo", INTENSE)
	assert_gt(r["cameos"], 0, "CONTROL boss + cameo: the forced cameo was booked")
