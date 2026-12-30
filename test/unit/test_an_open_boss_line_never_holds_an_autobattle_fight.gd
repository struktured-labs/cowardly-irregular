extends GutTest

## Main 28112: a boss's low_hp and defeat lines open their panel directly (no _hold_beat_dialogue) at turbo or speed >= 1.0.
## A real Rat King fight under autobattle, with no input, must still reach its end with that panel open.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const CAP_MS := 30000
## The whole fight's bound is a hang guard only: its length rides on luck (misses, summons, a Royal Flush), and 46 test files seed the shared RNG, so the full suite replays one unlucky draw (.946 gate: 22 actions, 30 s).
const FIGHT_CAP_MS := 120000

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


func after_each() -> void:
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


## Returns {ended, won, low_hp, defeat, low_hp_panel, defeat_panel, ms, watchdog}.
func _fight(turbo: bool, speed_index: int) -> Dictionary:
	var scene = SCENE.instantiate()
	scene.encounter_enemies = ["cave_rat_king"]
	add_child_autofree(scene)
	await _frames(3)
	if scene._waiting_for_dialogue:
		scene._battle_dialogue.dismiss()
		await _frames(3)
	scene.turbo_mode = turbo
	if speed_index >= 0:
		scene._apply_battle_speed_index(speed_index)
	for member in scene.party_members:
		member.attack = 200
		member.max_hp = 9999
		member.current_hp = 9999
	for foe in BattleManager.enemy_party:
		if is_instance_valid(foe):
			foe.attack = 1
			foe.magic = 1
			## .878 pre-gate: one 200-attack blow killed him from 35% (ms 82), so he gets HP no blow can take before he speaks.
			foe.max_hp = 1000000
			foe.current_hp = int(foe.max_hp * 0.35)
	## .876 pre-gate: the line speaks only on a hit that leaves him alive under 25%, so the first surviving hit tips him there.
	var tip := func(target, _amount, _crit, _el, _mod) -> void:
		if not scene._boss_low_hp_spoken and target in BattleManager.enemy_party and target.is_alive and target.get_hp_percentage() >= 25.0:
			target.current_hp = int(target.max_hp * 0.24)
			BattleManager.damage_dealt.emit(target, 1, false, "", 1.0)
	BattleManager.damage_dealt.connect(tip)
	var ids: Array = []
	for member in scene.party_members:
		ids.append(member.combatant_name.to_lower().replace(" ", "_"))
	## The player's own Select/F6 path: it also runs the hero whose menu is already open (a raw enable left that turn to the menu watchdog).
	scene._enable_all_autobattle()
	var out := {"ended": false, "won": false, "low_hp": false, "defeat": false, "low_hp_panel": false, "defeat_panel": false, "ms": 0, "watchdog": 0}
	var t0: int = Time.get_ticks_msec()
	var t_line := 0
	while Time.get_ticks_msec() - t0 < FIGHT_CAP_MS and (t_line == 0 or Time.get_ticks_msec() - t_line < CAP_MS) \
			and is_instance_valid(scene) and not scene._battle_ended:
		if scene._boss_low_hp_spoken and t_line == 0:
			t_line = Time.get_ticks_msec()  # the claim is about the open line, so its clock starts here
		if scene._boss_low_hp_spoken and scene._battle_dialogue.visible:
			out["low_hp_panel"] = true
		## Once he has spoken, 1 HP lets the next blow end it (from here, not the tip: the flag can land after the tip's emit returns).
		if scene._boss_low_hp_spoken:
			for foe in BattleManager.enemy_party:
				if is_instance_valid(foe) and foe.is_alive and foe.current_hp > 1 and foe.has_meta("is_boss"):
					foe.current_hp = 1
		out["watchdog"] = maxi(out["watchdog"], scene._menu_wd_retries)
		await get_tree().process_frame
	out["ms"] = Time.get_ticks_msec() - t0
	out["after_line_ms"] = Time.get_ticks_msec() - t_line if t_line > 0 else -1
	if is_instance_valid(scene):
		out["ended"] = scene._battle_ended
		out["low_hp"] = scene._boss_low_hp_spoken
		out["defeat"] = scene._boss_defeat_spoken
		await _frames(2)
		out["defeat_panel"] = scene._boss_defeat_spoken and scene._battle_dialogue.visible
		var living := 0
		for foe in BattleManager.enemy_party:
			if is_instance_valid(foe) and foe.is_alive:
				living += 1
		out["won"] = living == 0
	if BattleManager.damage_dealt.is_connected(tip):
		BattleManager.damage_dealt.disconnect(tip)
	for id in ids:
		AutobattleSystem.set_autobattle_enabled(id, false)
	return out


func _judge(r: Dictionary, label: String) -> void:
	gut.p("%s: %s" % [label, r])
	assert_true(r["low_hp"], "CONTROL @%s: the Rat King's low_hp line was spoken" % label)
	assert_true(r["low_hp_panel"], "CONTROL @%s: the low_hp panel was open while the fight ran" % label)
	assert_true(r["ended"], "@%s: the autobattle fight never ended with the boss's panel up (%d ms after his line, %d in all)" % [label, r["after_line_ms"], r["ms"]])
	assert_true(r["won"], "@%s: the fight ended without the Rat King down" % label)
	assert_true(r["defeat"], "CONTROL @%s: the defeat line was staged" % label)
	assert_eq(r["watchdog"], 0, "CONTROL @%s: no turn waited on the menu watchdog, so the time measured is the fight's own" % label)


func test_a_turbo_autobattle_fight_ends_with_the_boss_panel_open() -> void:
	_judge(await _fight(true, -1), "turbo")


func test_a_speed_one_autobattle_fight_ends_with_the_boss_panel_open() -> void:
	_judge(await _fight(false, 4), "speed 1.0")
