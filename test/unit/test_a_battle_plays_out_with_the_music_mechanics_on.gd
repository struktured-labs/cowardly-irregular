extends GutTest

## The music mechanics (#502) are OFF under GUT, so no battle test plays the path every player gets.
## Real autobattle fights through BattleScene with them ON, under an intense bed, a mellow bed and a forced cameo, must still end won.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const CAP_MS := 30000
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


## One turbo autobattle fight with the mechanics forced ON under `stem`. Returns {ended, won, mood_rounds, cameos, ms, watchdog}.
func _fight(enemies: Array, stem: String, cameo: bool) -> Dictionary:
	MusicMechanics.enabled_override = 1
	MuseSystem.enabled_override = 1
	MusicMechanics.forced_stem = stem
	MusicMechanics.force_cameo_override = 1 if cameo else 0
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
	var out := {"ended": false, "won": false, "mood_rounds": 0, "cameos": 0, "ms": 0, "watchdog": 0}
	var count_mood := func(text: String) -> void:
		if text.contains("Music: "):
			out["mood_rounds"] += 1
	BattleManager.battle_log_message.connect(count_mood)
	var ids: Array = []
	for member in scene.party_members:
		ids.append(member.combatant_name.to_lower().replace(" ", "_"))
	scene._enable_all_autobattle()
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < CAP_MS and is_instance_valid(scene) and not scene._battle_ended:
		out["watchdog"] = maxi(out["watchdog"], scene._menu_wd_retries)
		await get_tree().process_frame
	out["ms"] = Time.get_ticks_msec() - t0
	if BattleManager.battle_log_message.is_connected(count_mood):
		BattleManager.battle_log_message.disconnect(count_mood)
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


func _judge(r: Dictionary, label: String) -> void:
	gut.p("%s: %s" % [label, r])
	assert_gt(r["mood_rounds"], 0, "CONTROL %s: the mechanics latched a mood, so this fight ran the ON path" % label)
	assert_true(r["ended"], "%s: the fight never ended with the music mechanics on (%d ms)" % [label, r["ms"]])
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
	_judge(await _fight(["goblin", "goblin", "goblin"], INTENSE, false), "intense")


func test_a_fight_under_a_mellow_bed_plays_out() -> void:
	_judge(await _fight(["goblin", "goblin", "goblin"], MELLOW, false), "mellow")


func test_a_boss_fight_with_a_cameo_plays_out() -> void:
	var r: Dictionary = await _fight(["cave_rat_king"], INTENSE, true)
	_judge(r, "boss + cameo")
	assert_gt(r["cameos"], 0, "CONTROL boss + cameo: the forced cameo appeared")
