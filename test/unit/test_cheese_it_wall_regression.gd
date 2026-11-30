extends GutTest

## Cheese It! (struktured 2026-11-29): the Rat King summons a wall of four cave rats.
## While any of those wall rats live, the king cannot be targeted or hit. The wall is
## recast only after every wall minion is down — never stacked, never topped up.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")

var _bm = null
var _spawned: Array = []
var _log: Array = []


func before_each() -> void:
	_bm = BattleManagerScript.new()
	add_child_autofree(_bm)
	_spawned = []
	_log = []
	_bm.monster_summoned.connect(func(mtype, _summoner): _spawned.append(str(mtype)))
	_bm.battle_log_message.connect(func(msg): _log.append(str(msg)))


func after_each() -> void:
	if _bm != null and is_instance_valid(_bm):
		_bm.player_party.clear()
		_bm.enemy_party.clear()


func _abilities() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))
	assert_not_null(parsed, "CONTROL: abilities.json parses")
	return (parsed as Dictionary).get("abilities", parsed)


func _monsters() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	assert_not_null(parsed, "CONTROL: monsters.json parses")
	return (parsed as Dictionary).get("monsters", parsed)


func _king() -> Combatant:
	var data: Dictionary = _monsters().get("cave_rat_king", {})
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat King"
	c.max_mp = 999
	c.current_mp = 999
	c.max_hp = 2321
	c.current_hp = 2321
	c.attack = 149
	c.defense = 100
	c.job = {"id": "cave_rat_king", "abilities": (data.get("abilities", []) as Array).duplicate()}
	c.set_meta("monster_type", "cave_rat_king")
	return c


func _hero() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Hero"
	c.max_hp = 9999
	c.current_hp = 9999
	c.attack = 40
	c.defense = 20
	return c


func _wall_rat(owner: Combatant, idx: int) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat %s" % ["A", "B", "C", "D"][idx]
	c.max_hp = 69
	c.current_hp = 69
	c.set_meta("monster_type", "cave_rat")
	c.set_meta("cheese_wall", true)
	c.set_meta("cheese_wall_for", owner)
	c.set_meta("cheese_wall_index", idx)
	return c


func _stand_the_wall(king: Combatant, count: int = 4) -> Array:
	var rats: Array = []
	for i in count:
		var rat := _wall_rat(king, i)
		_bm.enemy_party.append(rat)
		rats.append(rat)
	return rats


func _kill(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


func test_the_authored_move_is_named_cheese_it() -> void:
	var ab: Dictionary = _abilities().get("cheese_it", {})
	assert_eq(str(ab.get("name", "")), "Cheese It!")
	assert_eq(str(ab.get("type", "")), "summon")
	assert_eq(str(ab.get("summon_id", "")), "cave_rat")
	assert_eq(int(ab.get("summon_count", 0)), 4)
	assert_true(bool(ab.get("covers_caster", false)), "covers_caster is the wall flag the runtime reads")
	var kit: Array = _monsters().get("cave_rat_king", {}).get("abilities", [])
	assert_true(kit.has("cheese_it"), "the Rat King must have the move in his kit")


func test_cheese_it_spawns_four_cave_rats_and_names_the_move() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned, ["cave_rat", "cave_rat", "cave_rat", "cave_rat"],
		"Cheese It! must put four cave rats on the field")
	var joined := "".join(_log)
	assert_string_contains(joined, "uses [color=aqua]Cheese It![/color]",
		"the move name must reach the battle log the way other enemy skills do")
	assert_string_contains(joined, "A wall of four rats scrambles into place",
		"the authored flavour line must also reach the player")


func test_the_rat_king_is_not_a_legal_target_while_any_wall_rat_lives() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var rats: Array = _stand_the_wall(king, 4)
	assert_true(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party))
	var legal: Array = DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party)
	assert_eq(legal.size(), 4, "only the four wall rats are legal")
	assert_false(legal.has(king), "the king must not be a legal target while the wall stands")
	assert_eq(_bm._retarget_enemy(hero, king), rats[0],
		"a hit queued on the king must retarget to a wall rat")
	# All-enemy hits land on the minions, never the covered king.
	var fireball := {"target_type": "all_enemies"}
	var landed: Array = DamageRules.landing_targets(fireball, [king], _bm.enemy_party)
	assert_false(landed.has(king), "an all-enemy hit must not include the covered king")
	assert_eq(landed.size(), 4, "it must still hit every wall rat")
	# One minion left is still a wall.
	for i in 3:
		_kill(rats[i])
	assert_true(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party),
		"a single remaining wall rat still hides the king")
	assert_false(DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party).has(king))


func test_the_rat_king_becomes_legal_when_the_wall_is_down() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var rats: Array = _stand_the_wall(king, 4)
	for rat in rats:
		_kill(rat)
	assert_false(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party))
	var legal: Array = DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party)
	assert_eq(legal, [king], "once every wall rat is down, the king is the only living legal target")
	assert_eq(_bm._retarget_enemy(hero, king), king)


func test_cheese_it_does_not_stack_or_refresh_a_standing_wall() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	_stand_the_wall(king, 4)
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 0, "a standing wall must not grow past four or be topped up")
	assert_string_contains("".join(_log), "the wall already stands")
	# A partial wall is also not refreshed — clearing it is the only way it comes back.
	_spawned.clear()
	_log.clear()
	_kill(_bm.enemy_party[1])
	_kill(_bm.enemy_party[2])
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 0, "two rats still standing means the wall is not gone")


func test_cheese_it_can_be_used_again_once_the_wall_is_gone() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	var rats: Array = _stand_the_wall(king, 4)
	for rat in rats:
		_kill(rat)
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned, ["cave_rat", "cave_rat", "cave_rat", "cave_rat"],
		"after the wall is gone, a fresh wall of four may be summoned")


func test_an_ordinary_swarm_rat_does_not_hide_the_king() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var swarm := Combatant.new()
	autofree(swarm)
	swarm.combatant_name = "Cave Rat"
	swarm.max_hp = 69
	swarm.current_hp = 69
	swarm.set_meta("monster_type", "cave_rat")
	_bm.enemy_party.append(swarm)
	assert_false(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party),
		"rat_swarm allies are not a Cheese It! wall")
	assert_true(DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party).has(king))


func test_the_ai_picks_cheese_it_when_the_wall_is_down_and_not_when_it_stands() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var open: Dictionary = _bm._make_ai_decision(king, [king], [hero], true)
	assert_eq(str(open.get("ability_id", "")), "cheese_it",
		"with no wall and room on the field, the Rat King must open with Cheese It!")
	_stand_the_wall(king, 4)
	var while_up: Dictionary = _bm._maybe_cheese_it_action(king)
	assert_true(while_up.is_empty(), "the AI must not recast while any wall rat lives")
	for i in 200:
		var action: Dictionary = _bm._make_ai_decision(king, [king], [hero], true)
		assert_ne(str(action.get("ability_id", "")), "cheese_it",
			"a tank utility roll must not waste a turn recasting a standing wall")


func test_royal_spite_is_unchanged_and_still_answers_a_hit() -> void:
	var monsters := _monsters()
	var king_row: Dictionary = monsters.get("cave_rat_king", {})
	assert_eq(king_row.get("counter_abilities", []), ["royal_spite"],
		"Royal Spite stays the Rat King's only counter")
	assert_eq(int(king_row.get("stats", {}).get("max_hp", 0)), 2321, "Rat King HP was not retuned")
	assert_eq(int(king_row.get("stats", {}).get("attack", 0)), 149, "Rat King attack was not retuned")
	var spite: Dictionary = _abilities().get("royal_spite", {})
	var counter: Dictionary = _abilities().get("counter", {})
	for key in ["type", "damage_multiplier", "target_type", "mp_cost", "trigger"]:
		assert_eq(spite.get(key), counter.get(key), "Royal Spite still matches Counter's %s" % key)
	var king := _king()
	var hero := _hero()
	_bm.enemy_party.append(king)
	_bm.player_party.append(hero)
	var started: Array = []
	_bm.monster_counter_started.connect(func(_m, _t, ability_id): started.append(str(ability_id)))
	for _i in range(200):
		_bm._trigger_monster_counter(king, hero)
		if started.size() >= 1:
			break
	assert_gte(started.size(), 1, "Royal Spite must still fire when the king is hit with no wall")
	assert_eq(started[0], "royal_spite")
