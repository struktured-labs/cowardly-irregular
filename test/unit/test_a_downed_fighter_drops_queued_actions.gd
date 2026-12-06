extends GutTest

## struktured 2026-12-05: the mage's Advance was still in the queue after the Rat King's
## Royal Spite counter knocked her out mid-round. A fall (counter, Reflect, status, anything)
## must drop that member's remaining queued and Advance actions so a mid-round raise cannot
## resume them. AP already spent on a swing that landed is kept; unplayed swings were never charged.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")

var _bm = null
var _executed: Array = []
var _landed: Array = []
var _pending_at_death: int = -1
var _exec_at_death: int = -1


func before_each() -> void:
	_bm = BattleManagerScript.new()
	_bm.turbo_mode = true
	add_child_autofree(_bm)
	_executed.clear()
	_landed.clear()
	_pending_at_death = -1
	_exec_at_death = -1
	_bm.action_executed.connect(func(combatant, action, _targets):
		_executed.append({"combatant": combatant, "type": str(action.get("type", "")), "action": action})
	)
	_bm.damage_dealt.connect(func(target, _amount, _crit, _element, _mod):
		_landed.append(target)
	)


func after_each() -> void:
	randomize()


func _mage() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Mira"
	c.max_hp = 80
	c.current_hp = 1
	c.max_mp = 40
	c.current_mp = 40
	c.attack = 80
	c.defense = 0
	c.magic = 40
	c.magic_defense = 10
	c.speed = 40
	c.current_ap = 3
	c.is_alive = true
	return c


func _cleric() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Bram"
	c.max_hp = 120
	c.current_hp = 120
	c.max_mp = 40
	c.current_mp = 40
	c.attack = 20
	c.defense = 20
	c.magic = 20
	c.speed = 10
	c.current_ap = 2
	c.is_alive = true
	c.add_item("phoenix_down", 1)
	return c


func _rat_king() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat King"
	c.max_hp = 5000
	c.current_hp = 5000
	c.attack = 400
	c.defense = 10
	c.magic = 10
	c.magic_defense = 10
	c.speed = 8
	c.is_alive = true
	c.set_meta("monster_type", "cave_rat_king")
	# 0.4 + a huge miss bonus clamps to 1.0, so Royal Spite always answers the first hit.
	c.set_meta("counter_miss_bonus", 10.0)
	return c


func _stage(hero: Combatant, ally: Combatant, foe: Combatant) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	_bm.all_combatants.clear()
	_bm.player_party.append(hero)
	_bm.player_party.append(ally)
	_bm.enemy_party.append(foe)
	_bm.all_combatants.append(hero)
	_bm.all_combatants.append(ally)
	_bm.all_combatants.append(foe)
	_bm.current_round = 1
	_bm.current_state = _bm.BattleState.PROCESSING_ACTION
	_bm.pending_actions.clear()
	_bm.execution_order.clear()
	hero.died.connect(_bm._on_combatant_died.bind(hero))
	ally.died.connect(_bm._on_combatant_died.bind(ally))
	foe.died.connect(_bm._on_combatant_died.bind(foe))
	# Connected after the official handler so this sees the queues post-flush.
	# Also park the battle so _execute_advance's continuation cannot start a new
	# round and clear the queues out from under the assertion.
	hero.died.connect(_capture_queues_at_death)



func _capture_queues_at_death() -> void:
	_pending_at_death = _her_actions_in(_bm.pending_actions)
	_exec_at_death = _her_actions_in(_bm.execution_order)
	_bm.current_state = _bm.BattleState.VICTORY


func _hits_on(who: Combatant, seen: Array) -> int:
	var n := 0
	for hit in seen:
		if hit == who:
			n += 1
	return n


func _mage_swings() -> int:
	var n := 0
	for row in _executed:
		if row["combatant"] == null:
			continue
		if row["combatant"].combatant_name != "Mira":
			continue
		if str(row["type"]) in ["attack", "ability", "item"]:
			n += 1
	return n


func _her_actions_in(bucket: Array) -> int:
	var n := 0
	for action in bucket:
		if action is Dictionary and action.get("combatant") != null and action.get("combatant").combatant_name == "Mira":
			n += 1
	return n


## A basic attack can miss, so retry until Royal Spite is the hit that KOs her.
func _advance_until_spite_ko() -> Dictionary:
	for s in range(1, 48):
		seed(s)
		_executed.clear()
		_landed.clear()
		var hero := _mage()
		var ally := _cleric()
		var foe := _rat_king()
		_stage(hero, ally, foe)
		# Leave a copy in the queues so a missed flush is visible after the Advance returns.
		var advance := {
			"type": "advance",
			"combatant": hero,
			"actions": [
				{"type": "attack", "target": foe},
				{"type": "attack", "target": foe},
				{"type": "attack", "target": foe},
			],
			"full_bank": false,
		}
		_bm.pending_actions.append(advance)
		_bm.execution_order.append(advance)
		var ap_before: int = hero.current_ap
		await _bm._execute_advance(hero, advance)
		if hero.is_alive:
			continue
		if _hits_on(hero, _landed) < 1:
			continue
		return {"hero": hero, "ally": ally, "foe": foe, "ap_before": ap_before}
	return {}


func test_royal_spite_ko_stops_the_rest_of_an_advance_and_flushes_the_queue() -> void:
	var found: Dictionary = await _advance_until_spite_ko()
	assert_false(found.is_empty(), "precondition: a seed must exist where Royal Spite on the first swing is the hit that KOs")
	var hero: Combatant = found["hero"]
	assert_false(hero.is_alive, "precondition: Royal Spite must KO the mage")
	assert_eq(_hits_on(hero, _landed), 1, "Royal Spite is the only hit she takes")
	assert_eq(_mage_swings(), 1, "the rest of her Advance must not execute after the counter KO")
	assert_eq(_pending_at_death, 0,
		"her Advance must not remain in pending_actions at the moment she falls")
	assert_eq(_exec_at_death, 0,
		"her Advance must not remain in execution_order at the moment she falls")
	# One swing was paid; the two that never happened were never charged.
	assert_eq(hero.current_ap, int(found["ap_before"]) - 1,
		"only the swing that happened is paid for (got %d)" % hero.current_ap)


func test_a_mid_round_revive_does_not_run_a_stale_queued_action() -> void:
	var hero := _mage()
	var ally := _cleric()
	var foe := _rat_king()
	_stage(hero, ally, foe)
	var first := {"type": "attack", "combatant": hero, "target": foe}
	var later := {"type": "attack", "combatant": hero, "target": foe}
	_bm.pending_actions.append(first)
	_bm.pending_actions.append(later)
	_bm.execution_order.append(first)
	_bm.execution_order.append(later)
	var found := false
	for s in range(1, 48):
		seed(s)
		if not hero.is_alive:
			break
		hero.current_hp = 1
		hero.is_alive = true
		_bm._execute_attack(hero, foe)
		if not hero.is_alive and _hits_on(hero, _landed) >= 1:
			found = true
			break
	assert_true(found, "precondition: Royal Spite must KO the mage on a basic attack")
	assert_false(hero.is_alive, "precondition: she is down")
	assert_eq(_her_actions_in(_bm.pending_actions), 0, "the later attack is flushed from pending_actions on the KO")
	assert_eq(_her_actions_in(_bm.execution_order), 0, "the later attack is flushed from execution_order on the KO")
	ally.add_item("phoenix_down", 1)
	hero.revive(20)
	assert_true(hero.is_alive, "a raise brings her back mid-round")
	assert_eq(_her_actions_in(_bm.pending_actions), 0, "a mid-round raise must not put the stale attack back")
	assert_eq(_her_actions_in(_bm.execution_order), 0, "a mid-round raise must not resurrect the stale attack")
	var swings_before: int = _mage_swings()
	# If a stale entry had remained, executing the queue would swing again now that she is up.
	_bm.current_state = _bm.BattleState.PROCESSING_ACTION
	if not _bm.execution_order.is_empty():
		_bm._execute_next_action()
		for i in 12:
			await _bm.get_tree().process_frame
	assert_eq(_mage_swings(), swings_before, "the stale attack must not run after she is raised")
