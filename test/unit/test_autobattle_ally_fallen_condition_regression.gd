extends GutTest

## `ally_fallen` — N allies down, so "if two have fallen, revive" is expressible without
## inverting ally_count and knowing the party size.


var _abs: Node = null
var _bm: Node = null
var _p_backup: Array = []
var _e_backup: Array = []


func before_each() -> void:
	_abs = get_node_or_null("/root/AutobattleSystem")
	if _abs:
		_abs._test_disable_persistence = true
	_bm = get_node_or_null("/root/BattleManager")
	if _bm:
		_p_backup = _bm.player_party.duplicate()
		_e_backup = _bm.enemy_party.duplicate()


func after_each() -> void:
	if _bm:
		_bm.player_party.clear()
		_bm.enemy_party.clear()
		for c in _p_backup:
			_bm.player_party.append(c)
		for c in _e_backup:
			_bm.enemy_party.append(c)


func _member(cname: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({
		"name": cname, "max_hp": 400, "max_mp": 80,
		"attack": 20, "defense": 30, "magic": 30, "speed": 12
	})
	add_child_autofree(c)
	return c


func _register(party: Array) -> void:
	assert_not_null(_bm, "BattleManager autoload required")
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for c in party:
		_bm.player_party.append(c)


func test_ally_fallen_counts_downed_allies() -> void:
	var cleric := _member("Cleric")
	var mage := _member("Mage")
	var fighter := _member("Fighter")
	_register([cleric, mage, fighter])
	var cond := {"type": "ally_fallen", "op": ">=", "value": 1}
	assert_false(_abs._evaluate_grid_condition(cleric, cond),
		"control: nobody down — allies fallen >= 1 must be false")
	mage.is_alive = false
	assert_true(_abs._evaluate_grid_condition(cleric, cond),
		"one ally down must satisfy fallen >= 1")
	assert_false(_abs._evaluate_grid_condition(cleric, {"type": "ally_fallen", "op": ">=", "value": 2}),
		"one ally down must not satisfy fallen >= 2")
	fighter.is_alive = false
	assert_true(_abs._evaluate_grid_condition(cleric, {"type": "ally_fallen", "op": ">=", "value": 2}),
		"two down must satisfy fallen >= 2")


func test_ally_fallen_does_not_count_a_fallen_enemy() -> void:
	var cleric := _member("Cleric")
	var foe := _member("Foe")
	foe.is_alive = false
	assert_not_null(_bm, "BattleManager autoload required")
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	_bm.player_party.append(cleric)
	_bm.enemy_party.append(foe)
	assert_false(_abs._evaluate_grid_condition(cleric, {"type": "ally_fallen", "op": ">=", "value": 1}),
		"a downed enemy is not an ally")


func test_the_validator_accepts_ally_fallen_with_a_count() -> void:
	var rule := {
		"conditions": [{"type": "ally_fallen", "op": ">=", "value": 2}],
		"actions": [{"type": "ability", "id": "raise", "target": "dead_ally"}],
	}
	var errors: Array = _abs.validate_rule(rule)
	assert_eq(errors.size(), 0, "ally_fallen >= 2 must validate — got %s" % str(errors))


func test_the_grammar_and_followup_ring_offer_ally_fallen() -> void:
	assert_true(AutobattleSystem.CONDITION_TYPES.has("ally_fallen"),
		"Allies Fallen must be a condition type the editor can offer")
	var ed := load("res://src/ui/autobattle/AutobattleGridEditor.gd")
	assert_eq(ed.FALLEN_COUNT_RING, [1, 2, 3])
	assert_eq(ed.HP_PERCENT_RING, [25, 50, 75])
	assert_true(ed.HP_PERCENT_FOLLOWUP.has("hp_percent"))
	assert_true(ed.HP_PERCENT_FOLLOWUP.has("enemy_hp_percent"))
	assert_true(ed.HP_PERCENT_FOLLOWUP.has("ally_hp_percent"))
	assert_true(ed.STATUS_FOLLOWUP.has("has_status"))
	assert_true(ed.STATUS_FOLLOWUP.has("ally_has_status"))
