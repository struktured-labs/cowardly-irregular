extends GutTest

## struktured 2026-11-15, six straight Rat King wipes at L6: "the counter is exponentially less likely as it hits per round".
## A monster's n-th counter in one round fires at (COUNTER_CHANCE + miss bonus) * counter_decay^n, capped at 1.
## counter_decay is 0.5 on cave_rat_king only. struktured 2026-11-30: Royal Spite must also answer spells,
## and each failed roll on the Rat King adds counter_miss_bonus 0.1 to the base until a counter fires.

const RESOLVER := preload("res://src/autogrind/HeadlessBattleResolver.gd")
const RAT_KING := "cave_rat_king"
const UNDECAYED := "optimization_itself"

var _res = null


func before_each() -> void:
	seed(20261115)
	_res = RESOLVER.new()


## HeadlessBattleResolver is RefCounted: dropping the reference frees it.
func after_each() -> void:
	_res = null


func _make(name_str: String, monster_type: String, max_mp: int = 0) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": name_str, "max_hp": 9999999, "max_mp": max_mp,
		"attack": 60, "defense": 50, "magic": 40, "speed": 100})
	add_child_autofree(c)
	c.current_hp = c.max_hp
	if monster_type != "":
		c.set_meta("monster_type", monster_type)
	return c


func _count(lines: Array, needle: String) -> int:
	var n := 0
	for line in lines:
		if needle in str(line):
			n += 1
	return n


## Counters a monster of `monster_type` throws back at `n` basic attacks landed inside ONE round.
func _counters_in_one_round(monster_type: String, n: int) -> int:
	var hero := _make("Hero", "")
	var foe := _make("Foe", monster_type)
	_res._player_party = [hero]
	_res._enemy_party = [foe]
	_res._current_round = 1
	_res._battle_log.clear()
	for i in n:
		_res._execute_action({"type": "attack", "combatant": hero, "target": foe})
	var lines := 0
	for line in _res._battle_log:
		if ("Foe answers with" in str(line)) or ("Foe counters with" in str(line)):
			lines += 1
	return lines


## `n` Ignis casts at a monster of `monster_type` in one round, through the grind's own magic executor.
func _cast_fire(monster_type: String, n: int) -> Array:
	var hero := _make("Hero", "", 99999)
	var foe := _make("Foe", monster_type)
	_res._player_party = [hero]
	_res._enemy_party = [foe]
	_res._current_round = 1
	_res._battle_log.clear()
	for i in n:
		if not foe.is_alive:
			break
		_res._resolve_ability(hero, "fire", [foe])
	return _res._battle_log.duplicate()


func _row(monster_type: String) -> Dictionary:
	return EncounterSystem.monster_database.get(monster_type, {})


func test_the_chance_halves_with_each_counter_and_resets_next_round() -> void:
	var m := Node.new()
	add_child_autofree(m)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 3), 0.4, 0.0001, "the first counter of a round keeps the base 40%")
	RESOLVER.note_counter(m, 3)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 3), 0.2, 0.0001, "the second counter in the same round is half as likely")
	RESOLVER.note_counter(m, 3)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 3), 0.1, 0.0001, "the third is a quarter")
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 4), 0.4, 0.0001, "a new round starts back at the base 40%")


func test_no_decay_authored_means_the_old_flat_chance() -> void:
	var m := Node.new()
	add_child_autofree(m)
	for i in 3:
		RESOLVER.note_counter(m, 7)
	assert_almost_eq(RESOLVER.counter_chance(1.0, m, 7), 0.4, 0.0001, "counter_decay 1.0 (the default) never decays")


func test_only_the_rat_king_authors_the_decay() -> void:
	assert_almost_eq(float(_row(RAT_KING).get("counter_decay", 1.0)), 0.5, 0.0001, "cave_rat_king carries counter_decay 0.5")
	assert_false(_row(UNDECAYED).has("counter_decay"), "the control counterer stays on the flat 40%")


func test_only_the_rat_king_authors_the_miss_bonus() -> void:
	assert_almost_eq(float(_row(RAT_KING).get("counter_miss_bonus", 0.0)), 0.1, 0.0001, "cave_rat_king carries counter_miss_bonus 0.1")
	assert_false(_row(UNDECAYED).has("counter_miss_bonus"), "the control counterer does not accumulate on a missed roll")
	for mtype in EncounterSystem.monster_database.keys():
		if str(mtype) == RAT_KING:
			continue
		var row: Dictionary = _row(str(mtype))
		assert_false(row.has("counter_miss_bonus"), "%s must not author counter_miss_bonus — Spite accumulation is the Rat King's" % mtype)


## The decay reaches a real swing: 40 hits in one round. Flat 40% averages 16 counters; with decay the Rat King still answers far fewer than the control, even once missed rolls raise the next chance.
func test_forty_swings_in_one_round_draw_few_counters_from_the_rat_king() -> void:
	var control := _counters_in_one_round(UNDECAYED, 40)
	assert_gt(control, 8, "CONTROL: an undecayed counterer answers many of 40 swings (got %d); if this is low the swing path is not countering at all" % control)
	_res = RESOLVER.new()
	var rk := _counters_in_one_round(RAT_KING, 40)
	assert_lt(rk, control, "the Rat King must still answer fewer of 40 swings than an undecayed counterer (got %d vs control %d)" % [rk, control])
	assert_lt(rk, 12, "decay still caps the Rat King well below a flat 40%% even with miss accumulation (got %d)" % rk)


## Live and the grind must read the same rule, or the measured win table describes a different boss.
func test_live_reads_the_shared_rule() -> void:
	var f := FileAccess.open("res://src/battle/BattleManager.gd", FileAccess.READ)
	var src := f.get_as_text()
	f.close()
	var i := src.find("func _trigger_monster_counter(")
	assert_gt(i, -1, "FLOOR: BattleManager._trigger_monster_counter is gone")
	var body := src.substr(i, src.find("\nfunc ", i + 10) - i)
	assert_string_contains(body, "HeadlessBattleResolver.counter_chance(", "live rolls through the shared chance")
	assert_string_contains(body, "HeadlessBattleResolver.note_counter(", "live records each counter it fires")
	assert_string_contains(body, "HeadlessBattleResolver.note_counter_miss(", "live records a missed counter roll")
	assert_string_contains(body, "\"counter_decay\"", "live reads the monster's counter_decay")
	assert_string_contains(body, "\"counter_miss_bonus\"", "live reads the monster's miss bonus")


func test_a_missed_roll_raises_the_next_chance_by_ten_points() -> void:
	var m := Node.new()
	add_child_autofree(m)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 0.4, 0.0001, "with no misses the chance stays 40%")
	RESOLVER.note_counter_miss(m, 0.1)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 0.5, 0.0001, "the first miss is 50%")
	RESOLVER.note_counter_miss(m, 0.1)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 0.6, 0.0001, "the second miss is 60%")


func test_the_miss_bonus_persists_across_rounds_until_a_counter_fires() -> void:
	var m := Node.new()
	add_child_autofree(m)
	RESOLVER.note_counter_miss(m, 0.1)
	RESOLVER.note_counter_miss(m, 0.1)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 0.6, 0.0001)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 2), 0.6, 0.0001, "the miss bonus is not per-round")
	RESOLVER.note_counter(m, 2)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 2), 0.2, 0.0001, "a fired counter resets the bonus and applies the 0.5 decay")
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 3), 0.4, 0.0001, "a new round after the reset is back at the 40% base")


func test_decay_still_applies_on_top_of_the_miss_bonus() -> void:
	var m := Node.new()
	add_child_autofree(m)
	RESOLVER.note_counter(m, 1)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 0.2, 0.0001, "first counter of the round leaves 20%")
	RESOLVER.note_counter_miss(m, 0.1)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 0.25, 0.0001, "(0.4 + 0.1) * 0.5 after one miss on the decayed roll")


func test_the_miss_bonus_caps_at_a_sure_thing() -> void:
	var m := Node.new()
	add_child_autofree(m)
	for i in 20:
		RESOLVER.note_counter_miss(m, 0.1)
	assert_almost_eq(RESOLVER.counter_chance(0.5, m, 1), 1.0, 0.0001, "chance never exceeds 100%")


func test_a_spell_hit_can_trigger_royal_spite() -> void:
	var lines := _cast_fire(RAT_KING, 80)
	var n := _count(lines, "answers with Royal Spite")
	assert_gt(_count(lines, "casts fire on"), 0, "CONTROL: Ignis has to land for the counter hook to matter: %s" % str(lines.slice(0, 8)))
	assert_gt(n, 0, "a Fire hit must be able to draw Royal Spite (got 0 in 80 casts): %s" % str(lines.slice(0, 8)))


func test_decay_applies_across_multiple_spells() -> void:
	var hero := _make("Hero", "", 99999)
	var foe := _make("Foe", RAT_KING)
	_res._player_party = [hero]
	_res._enemy_party = [foe]
	_res._current_round = 1
	_res._battle_log.clear()
	var triggered := 0
	for i in 60:
		if not foe.is_alive:
			break
		_res._resolve_ability(hero, "fire", [foe])
		var n := int(foe.get_meta("counters_this_round", 0)) if int(foe.get_meta("counter_round", -1)) == 1 else 0
		if n > triggered:
			triggered = n
			var expected: float = 0.4 * pow(0.5, triggered)
			assert_almost_eq(RESOLVER.counter_chance(0.5, foe, 1), expected, 0.0001,
				"after %d spell-triggered counter(s) the bonus resets and decay applies" % triggered)
			if triggered >= 2:
				break
	assert_gte(triggered, 1, "FLOOR: no Fire in 60 casts triggered Royal Spite")


func test_a_missed_spell_roll_accumulates_and_a_hit_resets_it() -> void:
	var hero := _make("Hero", "", 99999)
	var foe := _make("Foe", RAT_KING)
	_res._player_party = [hero]
	_res._enemy_party = [foe]
	_res._current_round = 1
	_res._battle_log.clear()
	var saw_miss := false
	var saw_hit := false
	for i in 40:
		if not foe.is_alive:
			break
		var before_n := int(foe.get_meta("counters_this_round", 0)) if int(foe.get_meta("counter_round", -1)) == 1 else 0
		var before_bonus := float(foe.get_meta("counter_miss_bonus", 0.0))
		_res._resolve_ability(hero, "fire", [foe])
		var after_n := int(foe.get_meta("counters_this_round", 0)) if int(foe.get_meta("counter_round", -1)) == 1 else 0
		var after_bonus := float(foe.get_meta("counter_miss_bonus", 0.0))
		if after_n == before_n:
			saw_miss = true
			assert_almost_eq(after_bonus, before_bonus + 0.1, 0.0001,
				"a missed Fire roll must add the authored 0.1 (before=%.2f after=%.2f)" % [before_bonus, after_bonus])
		else:
			saw_hit = true
			assert_almost_eq(after_bonus, 0.0, 0.0001, "a successful Royal Spite must clear the miss bonus")
		if saw_miss and saw_hit:
			break
	assert_true(saw_miss, "FLOOR: every Fire in 40 casts countered — need a miss to pin accumulation")
	assert_true(saw_hit, "FLOOR: no Fire in 40 casts triggered Royal Spite — need a hit to pin the reset")


func test_a_heal_on_the_rat_king_does_not_draw_royal_spite() -> void:
	var hero := _make("Hero", "", 99999)
	var foe := _make("Foe", RAT_KING)
	foe.current_hp = int(foe.max_hp / 2)
	_res._player_party = [hero]
	_res._enemy_party = [foe]
	_res._current_round = 1
	_res._battle_log.clear()
	for i in 20:
		_res._resolve_ability(hero, "cure", [foe])
	assert_eq(_count(_res._battle_log, "answers with Royal Spite"), 0,
		"healing the Rat King must not trigger Royal Spite: %s" % str(_res._battle_log.slice(0, 8)))
	assert_eq(int(foe.get_meta("counters_this_round", 0)), 0, "a heal must not count as a counter roll")
	assert_almost_eq(float(foe.get_meta("counter_miss_bonus", 0.0)), 0.0, 0.0001, "a heal must not accumulate a miss bonus")


func test_the_grind_magic_path_asks_for_a_counter() -> void:
	var f := FileAccess.open("res://src/autogrind/HeadlessBattleResolver.gd", FileAccess.READ)
	var src := f.get_as_text()
	f.close()
	var i := src.find("func _resolve_ability(")
	assert_gt(i, -1, "FLOOR: HeadlessBattleResolver._resolve_ability is gone")
	var body := src.substr(i, src.find("\nfunc ", i + 10) - i)
	assert_gt(body.count("_maybe_monster_counter("), 3,
		"the grind magic arm must ask for a counter on a landed or blocked spell (got %d calls in _resolve_ability)" % body.count("_maybe_monster_counter("))
