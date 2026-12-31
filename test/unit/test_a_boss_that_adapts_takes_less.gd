extends GutTest

## Playtest 2026-12-26: Pyrroth said "adapts — now resistant to ice!" and the next ice spell still did 1,694. He was weak to ice, and weakness is read before resistance.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
var _guard
var _said: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_said = []
	BattleManager.battle_log_message.connect(_hear)


func after_each() -> void:
	BattleManager.battle_log_message.disconnect(_hear)
	_guard.restore()


func _hear(line: String) -> void:
	_said.append(line)


func _foe(id: String) -> Combatant:
	var row: Dictionary = EncounterSystem.monster_database[id]
	var c := Combatant.new()
	c.initialize({"name": str(row["name"]), "max_hp": 99999, "max_mp": 50, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	c.set_meta("monster_type", id)
	for w in row.get("weaknesses", []):
		c.elemental_weaknesses.append(str(w))
	for r in row.get("resistances", []):
		c.elemental_resistances.append(str(r))
	add_child_autofree(c)
	return c


func _threshold(id: String) -> int:
	return maxi(1, int(EncounterSystem.monster_database[id].get("adaptation_speed", BattleManager._LEARNS_FROM_THRESHOLD)))


## Every enemy that adapts, against each element it is weak to and one it is indifferent to: less damage after, and the words say which.
func test_whoever_adapts_takes_less_and_says_so_truly() -> void:
	var judged := {"weak": 0, "plain": 0}
	for id in EncounterSystem.monster_database:
		var row: Dictionary = EncounterSystem.monster_database[id]
		if not ("all" in row.get("learns_from", []) or "abilities" in row.get("learns_from", [])):
			continue
		for element in ["fire", "ice", "lightning", "holy", "dark"]:
			var foe := _foe(id)
			var before: float = foe.calculate_elemental_modifier(element)
			if before < 1.0:
				continue
			_said.clear()
			for i in _threshold(id) - 1:
				BattleManager._maybe_apply_elemental_adaptation(foe, element)
			assert_eq(foe.calculate_elemental_modifier(element), before, "CONTROL %s/%s: one hit short, nothing changes" % [id, element])
			BattleManager._maybe_apply_elemental_adaptation(foe, element)
			assert_true(foe.has_meta("_learned_adaptation"), "CONTROL %s adapted to %s" % [id, element])
			var after: float = foe.calculate_elemental_modifier(element)
			assert_lt(after, before, "%s adapts to %s and takes less" % [id, element])
			var line: String = " ".join(PackedStringArray(_said))
			assert_eq("now resistant to %s" % element in line, after < 1.0, "%s says resistant only when it is: '%s'" % [id, line])
			assert_eq("no longer weak to %s" % element in line, before > 1.0, "%s says its weakness closed when it had one: '%s'" % [id, line])
			judged["weak" if before > 1.0 else "plain"] += 1
	assert_gt(judged["weak"], 5, "CONTROL: weaknesses were judged")
	assert_gt(judged["plain"], 5, "CONTROL: indifferent elements were judged")


## Mordaine announces her old weakness is RESISTED at half health; that holds even if she adapted it away first.
func test_mordaine_resists_what_she_says_after_adapting() -> void:
	var swap: Dictionary = EncounterSystem.monster_database["chancellor_mordaine"]["calibrant_recalibrate_swap"]
	var out: String = str(swap["weakness_out"])
	var foe := _foe("chancellor_mordaine")
	assert_gt(foe.calculate_elemental_modifier(out), 1.0, "CONTROL: she starts weak to %s" % out)
	for i in _threshold("chancellor_mordaine"):
		BattleManager._maybe_apply_elemental_adaptation(foe, out)
	assert_eq(foe.calculate_elemental_modifier(out), 1.0, "CONTROL: she adapted it away")
	foe.current_hp = int(foe.max_hp / 2.0) - 1
	BattleManager.enemy_party.assign([foe])
	BattleManager._maybe_trigger_mordaine_recalibrate()
	assert_true(foe.has_meta("_calibrant_recalibrated"), "CONTROL: she recalibrated")
	assert_lt(foe.calculate_elemental_modifier(out), 1.0, "%s is resisted, as she says" % out)


func _hit(foe: Combatant, element: String, times: int = 3) -> String:
	_said.clear()
	for i in times:
		BattleManager._maybe_apply_elemental_adaptation(foe, element)
	return " ".join(PackedStringArray(_said))


## Pyrroth, one test per kind (cowir-main 39616).
func test_a_weakness_becomes_normal() -> void:
	var foe := _foe("fire_dragon")
	assert_eq(foe.calculate_elemental_modifier("ice"), 1.5, "CONTROL: he is weak to ice")
	assert_string_contains(_hit(foe, "ice"), "no longer weak to ice")
	assert_eq(foe.calculate_elemental_modifier("ice"), 1.0, "ice hits him as anything else does")


func test_a_normal_element_becomes_resisted() -> void:
	var foe := _foe("fire_dragon")
	assert_eq(foe.calculate_elemental_modifier("lightning"), 1.0, "CONTROL: lightning is nothing to him")
	assert_string_contains(_hit(foe, "lightning"), "now resistant to lightning")
	assert_eq(foe.calculate_elemental_modifier("lightning"), 0.5, "now it is halved")


func test_an_element_already_resisted_says_nothing() -> void:
	var foe := _foe("fire_dragon")
	assert_eq(foe.calculate_elemental_modifier("fire"), 0.5, "CONTROL: he resists fire")
	assert_eq(_hit(foe, "fire"), "", "nothing changed, so nothing is said")
	assert_eq(foe.calculate_elemental_modifier("fire"), 0.5, "and nothing did change")
	assert_eq(foe.elemental_resistances.count("fire"), 1, "it is not listed twice")


## Pyrroth usually learns near half health, where Inferno Rage rebuilds him.
func test_what_he_learned_outlives_a_phase_change() -> void:
	var face: Dictionary = EncounterSystem.monster_database["fire_dragon"]["phase_faces"][0]
	var before := _foe("fire_dragon")
	_hit(before, "ice")
	BattleManager._apply_boss_face(before, face)
	assert_eq(str(before.get_meta("_face_signature", "")), str(face["signature"]), "CONTROL: the phase changed")
	assert_eq(before.calculate_elemental_modifier("ice"), 1.0, "his closed weakness stays closed")
	assert_eq(_hit(before, "ice"), "", "and he does not learn a second time")
	var after := _foe("fire_dragon")
	BattleManager._apply_boss_face(after, face)
	assert_string_contains(_hit(after, "ice"), "no longer weak to ice", "learning after the change works too")
	assert_eq(after.calculate_elemental_modifier("ice"), 1.0)


## A face that lists its own weaknesses writes over what was learned, and the line already said would turn false.
func test_no_enemy_that_adapts_has_a_phase_that_forgets() -> void:
	var with_faces := 0
	for id in EncounterSystem.monster_database:
		var row: Dictionary = EncounterSystem.monster_database[id]
		if (row.get("learns_from", []) as Array).is_empty():
			continue
		for face in row.get("phase_faces", []):
			with_faces += 1
			assert_false(face.has("weaknesses") or face.has("resistances"), "%s, face '%s': carry over what it learned first" % [id, face.get("name", "")])
	assert_gt(with_faces, 0, "CONTROL: an enemy that adapts and changes phase was judged")


func test_grind_magic_closes_the_same_weakness_without_speaking_into_live_battle() -> void:
	var grind := preload("res://src/autogrind/HeadlessBattleResolver.gd").new()
	var caster := _foe("slime")
	var boss := _foe("shadow_dragon")
	var live := _foe("shadow_dragon")
	grind._player_party = [caster]
	grind._enemy_party = [boss]
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.5)
	boss.add_status("barrier", 1)
	grind._resolve_ability(caster, "fire", [boss], true)
	assert_false(boss.has_meta("_learns_element_counts"), "a blocked cast cannot teach the dragon")
	for hit in _threshold("shadow_dragon"):
		_said.clear()
		var hp := boss.current_hp
		grind._resolve_ability(caster, "fire", [boss], true)
		assert_lt(boss.current_hp, hp, "the cast hit")
		assert_eq(_said, [], "the simulation stays off the live battle log")
		BattleManager._maybe_apply_elemental_adaptation(live, "fire")
		assert_eq(boss.calculate_elemental_modifier("fire"), live.calculate_elemental_modifier("fire"),
			"same fire modifier after hit %d" % (hit + 1))
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.0)
	assert_true(boss.is_weak_to("holy"), "switching elements still pays")
