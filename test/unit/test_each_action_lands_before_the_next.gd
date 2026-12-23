extends GutTest
## struktured on the TV, 2026-12-22: "it feels like some actions happen simul and sometimes it lags then jerkily catches up".
## His log, at 4x: a Rogue's four-action Advance landed 1.38 s, 0.07 s and 1.53 s apart. An action owned 0.075 s, less than its lunge needs to
## arrive (0.17), so each one killed the last mid-approach; a counter STANCE held the stage 1.33 s; and a late frame moved every tween at once.

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const BS := preload("res://src/battle/BattleScene.gd")

## Real milliseconds a TV frame took in his battle (median 87, p90 139).
const TV_FRAME_MS := 90


## The shipped scene, its sprites and animators, writing down when each lunge makes contact.
class Watched extends "res://src/battle/BattleScene.gd":
	var contacts: Array = []
	var game_time: float = 0.0
	var biggest_step: float = 0.0
	func _start_test_battle() -> void:
		pass
	func _process(delta: float) -> void:
		game_time += delta
		biggest_step = maxf(biggest_step, delta)
	func _land_hit_weight(target_sprite: Node2D, attacker: Combatant, action: int) -> Dictionary:
		contacts.append([action, game_time])
		return super._land_hit_weight(target_sprite, attacker, action)


var _guard = null
var _scale: float = 1.0


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_scale = Engine.time_scale
	BattleManager.turbo_mode = false


func after_each() -> void:
	Engine.time_scale = _scale
	_guard.restore()


func _person(who: String, job: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 900000, "max_mp": 50, "attack": 20, "defense": 10, "magic": 10, "magic_defense": 10, "speed": 10})
	c.job = {"id": job, "name": who}
	c.current_ap = 4
	add_child_autofree(c)
	return c


## A four-hit Advance through the real manager and the real scene. Returns each action's start and its contact, in battle seconds.
func _advance(speed: float, frame_ms: int) -> Dictionary:
	var hero := _person("Fighter", "fighter")
	var foe := _person("Slime", "")
	foe.set_meta("monster_type", "slime")
	var scene = Fixture.build(Watched)
	scene.party_members.assign([hero])
	scene.test_enemies.assign([foe])
	add_child_autofree(scene)
	BattleManager.player_party.assign([hero])
	BattleManager.enemy_party.assign([foe])
	BattleManager.all_combatants.assign([hero, foe])
	BattleManager.current_state = BattleManager.BattleState.PROCESSING_ACTION
	scene._create_battle_sprites()
	await get_tree().process_frame
	Engine.time_scale = speed
	scene.biggest_step = 0.0
	var starts: Array = []
	var done := [0]
	var on_start := func(_who, act):
		if str(act.get("type", "")) == "attack":
			starts.append(scene.game_time)
	var on_done := func(_who, _act, _targets): done[0] += 1
	BattleManager.action_executing.connect(on_start)
	BattleManager.action_executed.connect(on_done)
	var actions: Array = []
	for i in 4:
		actions.append({"type": "attack", "target": foe})
	BattleManager._execute_advance(hero, {"type": "advance", "combatant": hero, "actions": actions, "full_bank": false})
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 30000 and (done[0] < 4 or scene.contacts.size() < 4):
		if frame_ms > 0:
			OS.delay_msec(frame_ms)
		if done[0] >= 4 and starts.size() == 4 and scene.game_time - float(starts[3]) > 2.0:
			break
		await get_tree().process_frame
	BattleManager.action_executing.disconnect(on_start)
	BattleManager.action_executed.disconnect(on_done)
	Engine.time_scale = 1.0
	return {"starts": starts, "contacts": scene.contacts.duplicate(true), "step": scene.biggest_step}


func _judge(speed: float, frame_ms: int) -> void:
	var label := "at speed %.2f with %d ms frames" % [speed, frame_ms]
	var r: Dictionary = await _advance(speed, frame_ms)
	var starts: Array = r["starts"]
	var contacts: Array = r["contacts"]
	assert_eq(starts.size(), 4, "FLOOR: all four actions ran %s" % label)
	assert_eq(contacts.size(), 4, "every swing lands; none is cut off by the next (%s)" % label)
	if starts.size() != 4 or contacts.size() != 4:
		return
	for i in 4:
		assert_gte(float(contacts[i][1]), float(starts[i]), "action %d lands after it starts (%s)" % [i + 1, label])
		if i < 3:
			assert_lt(float(contacts[i][1]), float(starts[i + 1]), "action %d lands before action %d starts (%s)" % [i + 1, i + 2, label])
			assert_gte(float(starts[i + 1]) - float(starts[i]), BS.BRISK_ACTION_HOLD - 0.06, "actions %d and %d are apart (%s)" % [i + 1, i + 2, label])


func test_a_4x_advance_lands_every_hit() -> void:
	await _judge(1.0, 0)


func test_a_4x_advance_lands_every_hit_on_the_tvs_frames() -> void:
	await _judge(1.0, TV_FRAME_MS)


func test_his_2x_setting_lands_every_hit_on_the_tvs_frames() -> void:
	await _judge(0.5, TV_FRAME_MS)


func test_a_late_frame_moves_the_battle_no_further_than_its_cap() -> void:
	var before := Engine.max_physics_steps_per_frame
	var r: Dictionary = await _advance(1.0, TV_FRAME_MS)
	var real := TV_FRAME_MS / 1000.0
	gut.p("a %d ms frame moved the battle %.0f ms" % [TV_FRAME_MS, float(r["step"]) * 1000.0])
	assert_gt(float(r["step"]), 0.0, "FLOOR: frames were measured")
	assert_lt(float(r["step"]), real * 0.8, "a %d ms frame moves the battle %.0f ms: it must slow the fight, not throw it forward" % [TV_FRAME_MS, float(r["step"]) * 1000.0])
	assert_eq(Engine.max_physics_steps_per_frame, BS.FRAME_STEPS_MAX, "the cap is on while a battle is in the tree")
	for c in get_children():
		if c is Watched:
			c.free()
	assert_eq(Engine.max_physics_steps_per_frame, before, "and is put back when the battle leaves")


func test_a_crits_slow_motion_does_not_change_the_pace() -> void:
	var scene = Fixture.build(Watched)
	add_child_autofree(scene)
	Engine.time_scale = 1.0
	assert_false(scene._spotlight_pace(), "4x is not a spotlight speed")
	assert_true(scene._brisk_pace(), "it is the brisk one")
	scene._hitlag_enter()
	assert_almost_eq(Engine.time_scale, scene.HITLAG_SCALE, 0.001, "FLOOR: a crit's hitlag has the engine at a crawl")
	assert_false(scene._spotlight_pace(), "still 4x: the player did not pick 0.1")
	assert_true(scene._brisk_pace(), "and still brisk")
	scene._end_hitlag()
	Engine.time_scale = 0.5
	assert_true(scene._spotlight_pace(), "CONTROL: 2x is a spotlight speed")


func test_a_stance_does_not_stop_the_fight() -> void:
	var strike: float = BS.counter_hold(0.2, true, true)
	var stance: float = BS.counter_hold(0.2, false, true)
	assert_lte(stance, BS.BRISK_ACTION_HOLD * 2.0 + 0.001, "at 4x a counter with no hit costs about one more action, not five")
	assert_gt(strike, stance, "one that strikes holds longer")
	assert_almost_eq(BS.counter_hold(0.2, true, false), 0.2 + BS.COUNTER_WINDUP_MAX + BS.HIT_KILL_HITSTOP + BS.COUNTER_SETTLE, 0.001,
		"CONTROL: a striking counter at 1x-2.5x keeps the beat Royal Spite was tuned to")
	assert_lt(BS.counter_hold(0.2, false, false), BS.counter_hold(0.2, true, false), "a stance is shorter there too")
