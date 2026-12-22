extends GutTest

## In LUDICROUS mode the dashboard is full-screen. Pausing showed a toast and nothing else: every number froze, including the
## clock (refresh runs per battle), so once the toast faded a paused grind looked exactly like a hung one. The watched-mode
## overlay already said "|| PAUSED — Press X to Resume"; the dashboard now says it too.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")

var _ag: Dictionary
var _bm = BattleStateGuard.new()
var _prof: Dictionary
var _gl: Node
var _pool: Array[String] = []
const _GRIND_POOL: Array[String] = ["slime", "bat"]


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	_bm.snapshot()
	_prof = ABProfiles.snapshot(AutobattleSystem)
	_pool.assign(EncounterSystem.current_enemy_pool)
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	if _gl and is_instance_valid(_gl) and _gl._is_autogrinding:
		_gl._stop_autogrind("test cleanup")
	InputLockManager.pop_all()
	if AutogrindSystem.is_grinding:
		AutogrindSystem.stop_autogrind("test teardown")
	Engine.time_scale = 1.0
	randomize()  # undo the test's fixed seed for whatever runs next
	AutogrindState.restore(_ag)
	_bm.restore()
	ABProfiles.restore(AutobattleSystem, _prof)
	EncounterSystem.current_enemy_pool.assign(_pool)
	SoundManager.stop_music()


func _dashboard() -> Control:
	var d: Control = load("res://src/ui/autogrind/AutogrindDashboard.gd").new()
	add_child_autofree(d)
	return d


func test_the_dashboard_shows_and_clears_paused() -> void:
	var d := _dashboard()
	await wait_frames(2)
	assert_false(d._paused_label.visible, "CONTROL: a running dashboard must not say paused")
	d.set_paused(true)
	assert_true(d._paused_label.visible, "a paused dashboard must say so")
	assert_string_contains(d._paused_label.text, "PAUSED", "in words")
	assert_string_contains(d._paused_label.text, AutogrindInputHelper.hint_for("pause"), "naming the button its own footer and input use")
	d.set_paused(false)
	assert_false(d._paused_label.visible, "and clear it on resume")


func test_a_real_fast_grind_pause_reaches_the_dashboard() -> void:
	_gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(_gl)
	var explore := Node.new()
	add_child_autofree(explore)
	_gl._exploration_scene = explore
	_gl._current_map_id = "overworld"
	_gl.current_state = _gl.LoopState.EXPLORATION
	_gl._create_party()
	## DETERMINISM: random fast battles sometimes ended in "Party defeated" within 4 frames, tearing the dashboard down
	## before the CONTROL below (flaky in the full suite). A fixed seed plus an unkillable party keeps the grind running,
	## so this test checks the pause, not the dice. Nothing about the dashboard or the pause path is stubbed.
	seed(193764)
	## The stats alone were NOT unkillable: a fast grind levels the party in two battles, and a level-up's recalculate_stats
	## rebuilds max_hp and defense from the job, so the third battle was fought by a mortal L2 party (.791 gate: "Party defeated").
	## At the level cap nothing levels, so nothing recalculates, and the written stats hold for the whole grind.
	for m in _gl.party:
		m.job_level = 99
		m.job_exp = 0
		m.max_hp = 999999
		m.current_hp = 999999
		m.defense = 99999
		m.magic_defense = 99999
		m.attack = 99999
		m.magic = 99999
	## Every stop a grind can take, pinned here: it passed alone and red in a sweep (cowir-main 21385), because a rule,
	## a battle cap or corruption left by an earlier file stopped this grind inside its first 4 frames and freed the dashboard.
	AutogrindSystem.interrupt_rules["hp_threshold"] = 0.0
	AutogrindSystem.interrupt_rules["party_death"] = false
	AutogrindSystem.interrupt_rules["item_depleted"] = false
	## A random meta-boss, an Adaptive Slime, stalled a weak party for 50 rounds and "Battle timed out" stopped the grind just after
	## the resume (.929 sweep). The switch, not meta_boss_spawn_chance: that is zeroed at the start and raised by every win.
	AutogrindSystem.meta_bosses_enabled = false
	## The party's hits end each fight in a round, so there are many; the cap must be out of reach.
	AutogrindSystem.interrupt_rules["max_battles"] = 1000000
	AutogrindSystem.interrupt_rules["corruption_limit"] = 4.5
	AutogrindSystem.meta_corruption_level = 0.0
	AutogrindSystem.battles_completed = 0
	## The grind draws the pool it stands in: a dungeon test left Fire Cave's L14 pool, and 50 rounds could not kill one (.826).
	EncounterSystem.set_enemy_pool(_GRIND_POOL)
	assert_eq(EncounterSystem.current_enemy_pool, _GRIND_POOL, "CONTROL: the grind fights the pool this arm set, not one an earlier file left")
	assert_true(AutogrindSystem.set_autogrind_rules([]), "CONTROL: an empty rule list is a valid one, so no rule of an earlier file can stop this grind")
	_gl._start_autogrind({"ludicrous_speed": true, "auto_advance": false})
	await wait_frames(4)
	assert_true(_gl._autogrind_dashboard != null and is_instance_valid(_gl._autogrind_dashboard),
		"CONTROL: fast mode must show the dashboard (grinding=%s, corruption=%.2f, rules=%d)"
		% [_gl._is_autogrinding, AutogrindSystem.meta_corruption_level, AutogrindSystem.get_autogrind_rules().size()])
	for m in _gl.party:
		assert_eq(m.max_hp, 999999, "CONTROL: %s is still the unkillable fixture after the grind's first battles (a level-up would have rebuilt it)" % m.combatant_name)
	_gl._toggle_autogrind_pause()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and not _gl._autogrind_controller.is_paused():
		await wait_frames(2)
	await wait_frames(2)
	assert_true(_gl._autogrind_controller.is_paused(), "CONTROL: the grind must actually pause")
	assert_true(_gl._is_autogrinding, "CONTROL: the grind must still be running (no defeat) when the pause is checked")
	if not _dashboard_is_up("when the pause is checked"):
		return
	assert_true(_gl._autogrind_dashboard._paused_label.visible, "the dashboard must show the pause, or it reads as hung")
	_gl._toggle_autogrind_pause()
	await wait_frames(2)
	if not _dashboard_is_up("after the resume"):
		return
	assert_false(_gl._autogrind_dashboard._paused_label.visible, "and clear it when the grind resumes")


## A dashboard that vanished mid-arm must red by name: reading its label aborts the body, and GUT counts that as a pass (.929 sweep).
func _dashboard_is_up(at: String) -> bool:
	var up: bool = _gl._autogrind_dashboard != null and is_instance_valid(_gl._autogrind_dashboard)
	assert_true(up, "the dashboard is gone %s (grinding=%s, corruption=%.2f)" % [at, _gl._is_autogrinding, AutogrindSystem.meta_corruption_level])
	return up
