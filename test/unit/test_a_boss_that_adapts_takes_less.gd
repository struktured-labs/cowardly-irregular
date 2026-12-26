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
