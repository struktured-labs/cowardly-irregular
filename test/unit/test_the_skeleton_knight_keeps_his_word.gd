extends GutTest

## cowir-story 39684: "I shall not strike while you defend. Guard when I wind up; advance when I am open." He struck guards, and had no wind-up at all. cowir-main 39685: the words become true, with a cap and a warning.

const KNIGHT := "fighter_skeleton_knight"
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
var _guard
var _hero: Combatant
var _knight: Combatant
var _said: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_hero = _c("Fighter", 200)
	_knight = _c("Skeleton Knight", 211)
	_knight.set_meta("monster_type", KNIGHT)
	_knight.job = {"id": KNIGHT, "abilities": (_row()["abilities"] as Array).duplicate()}
	BattleManager.player_party.assign([_hero])
	BattleManager.enemy_party.assign([_knight])
	BattleManager.execution_order.clear()
	_said = []
	BattleManager.boss_taunt.connect(_hear)


func after_each() -> void:
	BattleManager.boss_taunt.disconnect(_hear)
	BattleManager.execution_order.clear()
	_guard.restore()


func _hear(_boss, line: String) -> void:
	_said.append(line)


func _c(n: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": hp, "max_mp": 40, "attack": 40, "defense": 14, "magic": 10, "speed": 10})
	add_child_autofree(c)
	return c


func _row() -> Dictionary:
	return EncounterSystem.monster_database[KNIGHT]


func _blow() -> Dictionary:
	return {"type": "attack", "combatant": _knight, "target": _hero, "speed": 1.0}


func _heavy() -> Dictionary:
	return {"type": "ability", "combatant": _knight, "ability_id": "power_strike", "targets": [_hero], "speed": 1.0}


func test_he_holds_every_ordinary_blow_before_a_guard() -> void:
	var multi := {"type": "advance", "combatant": _knight, "actions": [{"type": "attack", "target": _hero}, {"type": "attack", "target": _hero}]}
	var bone := {"type": "ability", "combatant": _knight, "ability_id": "bone_throw", "targets": [_hero]}
	for a in [_blow(), multi, bone]:
		_hero.is_defending = false
		_knight.set_meta("_oath_held", 0)
		assert_eq(BattleManager._keep_oath(_knight, a)["type"], a["type"], "CONTROL: he strikes a hero who does not guard")
		_hero.is_defending = true
		assert_eq(BattleManager._keep_oath(_knight, a)["type"], "oath", "%s is held before a guard" % a["type"])


func test_a_defer_still_to_come_this_round_counts() -> void:
	BattleManager.execution_order.append({"type": "defer", "combatant": _hero})
	assert_eq(BattleManager._keep_oath(_knight, _blow())["type"], "oath", "he sees the Defer even when his turn comes first")


func test_the_announced_blow_lands_on_a_guard_at_half() -> void:
	_hero.is_defending = true
	assert_eq(BattleManager._keep_oath(_knight, _heavy())["type"], "ability", "the wound-up blow is never held")
	var guarded: int = BattleManager.estimate_ability_damage(_knight, _hero, JobSystem.get_ability("power_strike"))
	_hero.is_defending = false
	var open: int = BattleManager.estimate_ability_damage(_knight, _hero, JobSystem.get_ability("power_strike"))
	assert_gt(open, 10, "CONTROL: it hurts an open hero")
	assert_almost_eq(float(guarded), open * 0.5, 1.5, "a guard halves it (%d against %d)" % [guarded, open])


func test_the_heavy_blow_only_ever_follows_a_wind_up() -> void:
	seed(7)
	var beats: Array = []
	for i in 60:
		_knight.current_mp = 40
		var a: Dictionary = BattleManager._make_ai_decision(_knight, [_knight], [_hero])
		beats.append("charge" if a["type"] == "charge" else ("heavy" if str(a.get("ability_id", "")) == "power_strike" else "plain"))
	assert_gt(beats.count("charge"), 5, "CONTROL: he winds up")
	for i in range(1, beats.size()):
		assert_eq(beats[i] == "heavy", beats[i - 1] == "charge", "turn %d: a heavy blow and a wind-up always come as a pair (%s after %s)" % [i, beats[i], beats[i - 1]])


func test_the_wind_up_says_his_wind_up_line_and_nothing_else_does() -> void:
	var lines: Array = BossDialogue.get_cue_lines(KNIGHT, "charge")
	var opening: Array = BossDialogue.get_cue_lines(KNIGHT, "after_release")
	assert_eq([lines.size(), opening.size()], [3, 2], "CONTROL: his wind-up and opening lines were read")
	BattleManager._execute_boss_charge(_knight, "power_strike")
	assert_eq(_said.size(), 1, "one line for the wind-up")
	assert_true(_said[0] in lines, "and it is a wind-up line: %s" % [_said])
	for phase in [1, 2, 3]:
		for i in 40:
			var by_chance: String = BossDialogue.pick_intent(KNIGHT, phase)["taunt_line"]
			assert_false(by_chance in lines or by_chance in opening, "phase %d says it by chance: %s" % [phase, by_chance])


func test_he_waits_two_rounds_then_warns_then_strikes() -> void:
	_hero.is_defending = true
	## Two ordinary turns lie ahead of his next wind-up, so a third guard in a row can meet an ordinary blow.
	_knight.set_meta("_cadence", {"phase": "build", "count": 0, "charge_left": 0, "interrupted": false})
	assert_eq(BattleManager._keep_oath(_knight, _blow())["type"], "oath", "round 1 held")
	assert_eq(BattleManager._keep_oath(_knight, _blow())["type"], "oath", "round 2 held")
	assert_string_contains(_said[0], "I gave my word", "round 1 says why")
	assert_string_contains(_said[1], "Next round, I strike", "round 2 warns")
	var guard_turn := {"type": "ability", "combatant": _knight, "ability_id": "masterite_iron_guard", "targets": [_knight]}
	var third: Dictionary = BattleManager._keep_oath(_knight, guard_turn)
	assert_eq(third["type"], "attack", "he said he would strike, so an Iron Guard rolled for that turn gives way")
	assert_string_contains(_said[2], "You were warned", "and he says so")
	assert_eq(BattleManager._keep_oath(_knight, _blow())["type"], "oath", "then his patience starts again")


func test_no_patience_warning_in_front_of_a_wind_up() -> void:
	_hero.is_defending = true
	_knight.set_meta("_cadence", {"phase": "build", "count": int(_row()["cadence"]["every"]), "charge_left": 0, "interrupted": false})
	BattleManager._keep_oath(_knight, _blow())
	BattleManager._keep_oath(_knight, _blow())
	assert_eq(_said.size(), 2, "CONTROL: he spoke both rounds")
	assert_false(_said.any(func(l): return "Next round, I strike" in l), "the wind-up is its own warning: %s" % [_said])
	BattleManager._keep_oath(_knight, {"type": "charge", "combatant": _knight, "ability_id": "power_strike"})
	assert_eq(_said.size(), 2, "and the round he winds up, the oath adds no line")


func test_the_wind_up_shows_on_him_and_has_its_own_sound() -> void:
	var cfg: Dictionary = BattleManager._cadence_config(_knight)
	assert_eq(cfg["charge_sfx"], "beat_skeleton_knight_windup")
	assert_true(FileAccess.file_exists("res://assets/audio/sfx/beat_skeleton_knight_windup.ogg"), "the sound is there")
	var scene = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	var s := AnimatedSprite2D.new()
	s.sprite_frames = HybridSpriteLoader.load_monster_sprite_frames(KNIGHT)
	assert_true(s.sprite_frames.has_animation("charge"), "his sheet names a pose to hold")
	scene.add_child(s)
	scene.test_enemies.assign([_knight] as Array[Combatant])
	scene.enemy_sprite_nodes.assign([s])
	var home: float = s.offset.x
	scene._boss_charge_glow(_knight, true)
	await wait_seconds(0.5)
	assert_lt(s.offset.x, home - 8.0, "he leans back, away from the party")
	assert_true(s.has_meta("_charge_glow_tween"), "and glows")
	scene._boss_charge_glow(_knight, false)
	await wait_seconds(0.5)
	assert_almost_eq(s.offset.x, home, 0.5, "and stands up again when the blow comes")
	assert_eq(s.self_modulate, Color.WHITE, "with no glow left")


func test_a_foe_without_an_oath_is_untouched() -> void:
	_knight.set_meta("monster_type", "goblin")
	_hero.is_defending = true
	assert_eq(BattleManager._keep_oath(_knight, _blow())["type"], "attack", "a goblin gave no word")


## Played duel, .944 slot: the Knight's turns went attack, held, Advance x3, debt, Advance x3, debt; he never wound up once.
func test_a_boss_on_a_clock_never_takes_a_random_advance() -> void:
	_knight.current_ap = 2
	var goblin := _c("Goblin", 60)
	goblin.set_meta("monster_type", "goblin")
	goblin.current_ap = 2
	for roll in [0.0, 0.05, 0.14]:
		assert_true(BattleManager._takes_random_advance(goblin, roll), "CONTROL: a foe with no clock advances on a low roll (%.2f)" % roll)
		assert_false(BattleManager._takes_random_advance(_knight, roll), "the Knight's tempo is his promise (%.2f)" % roll)
	assert_false(BattleManager._takes_random_advance(goblin, 0.5), "CONTROL: and not on a high one")
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	assert_true("should_advance = not is_player_controlled and _takes_random_advance(combatant, randf())" in src, "the selection asks this, and nothing else")


## Played duel: "Strike the opening I leave you" came on the wind-up turn, before the blow.
func test_the_opening_is_pointed_at_after_the_blow_not_during_the_wind_up() -> void:
	BattleManager.current_state = BattleManager.BattleState.PROCESSING_ACTION
	var opening: Array = BossDialogue.get_cue_lines(KNIGHT, "after_release")
	BattleManager._speak_the_opening(_knight, {"type": "charge", "combatant": _knight, "ability_id": "power_strike"})
	assert_false(_said.any(func(l): return l in opening), "nothing about an opening while he winds up: %s" % [_said])
	BattleManager._speak_the_opening(_knight, _heavy())
	assert_true(_said.any(func(l): return l in opening), "CONTROL: after the blow he points at it: %s" % [_said])


## "Guard, then advance" was drawn by chance; it is said when a hero guarded his heavy blow and then struck him.
func test_he_names_the_rhythm_only_after_a_guard_then_a_blow() -> void:
	BattleManager.current_state = BattleManager.BattleState.PROCESSING_ACTION
	var rhythm: Array = BossDialogue.get_cue_lines(KNIGHT, "rhythm_read")
	assert_gt(rhythm.size(), 0, "CONTROL: he keeps the line")
	for phase in [1, 2, 3]:
		for i in 60:
			assert_false(BossDialogue.pick_intent(KNIGHT, phase)["taunt_line"] in rhythm, "never by chance, phase %d" % phase)
	_hero.is_defending = false
	BattleManager._speak_the_opening(_knight, _heavy())
	BattleManager._speak_to_the_blade(_hero, _knight, 30)
	assert_false(_said.any(func(l): return l in rhythm), "took the blow unguarded, then struck: no rhythm read: %s" % [_said])
	_hero.is_defending = true
	BattleManager._speak_the_opening(_knight, _heavy())
	assert_false(_said.any(func(l): return l in rhythm), "guarding alone is half of it")
	_hero.is_defending = false
	BattleManager._speak_to_the_blade(_hero, _knight, 30)
	assert_true(_last_is(rhythm), "guarded, then struck: %s" % [_said])
	var n := _said.size()
	BattleManager.current_round += 1
	BattleManager._speak_to_the_blade(_hero, _knight, 30)
	assert_false(_said.slice(n).any(func(l): return l in rhythm), "once per guarded blow")


func _last_is(pool: Array) -> bool:
	return not _said.is_empty() and _said[-1] in pool
