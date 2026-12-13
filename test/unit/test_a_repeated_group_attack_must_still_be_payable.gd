extends GutTest

## struktured 2026-12-05: pressed Y at the start of a NEW battle (everyone at 1 AP) and the previous
## battle's Limit Break launched. Repeat re-queued the saved "group" action with last battle's
## participant list and never re-checked the pool's AP, so execution's spend_ap(4) put the whole party
## into Advance debt. Repeat must hold a group strike to the same gates as the command menu.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _bm: Node = null
var _bm_guard = null


func before_each() -> void:
	_bm = Engine.get_main_loop().root.get_node_or_null("BattleManager")
	_bm_guard = BattleStateGuard.new()
	_bm_guard.snapshot()
	if _bm:
		_bm.turbo_mode = true
		_bm.is_autobattle_enabled = false


func after_each() -> void:
	if _bm_guard != null:
		_bm_guard.restore()


func _make(cname: String, ap: int) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = cname
	c.max_hp = 500
	c.current_hp = 500
	c.max_mp = 30
	c.current_mp = 30
	c.attack = 10
	c.defense = 80
	c.magic = 10
	c.speed = 10
	c.current_ap = ap
	c.is_alive = true
	add_child_autofree(c)
	return c


## Rogue (front of the line) remembers a group strike from "last battle"; the rest remember nothing.
func _stage(group_type: String, aps: Array) -> Array:
	var names := ["Rogue", "Mage", "Bard"]
	var party: Array = []
	for i in names.size():
		party.append(_make(names[i], int(aps[i])))
	var foe := _make("Slime", 0)
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	_bm.all_combatants.clear()
	_bm.selection_order.clear()
	_bm.pending_actions.clear()
	_bm.execution_order.clear()
	_bm.previous_round_actions.clear()
	for member in party:
		_bm.player_party.append(member)
		_bm.all_combatants.append(member)
		_bm.selection_order.append(member)
		if AutobattleSystem:
			AutobattleSystem.set_autobattle_enabled(_bm._get_character_id(member), false)
	_bm.enemy_party.append(foe)
	_bm.all_combatants.append(foe)
	_bm.selection_order.append(foe)
	_bm.selection_index = 0
	_bm.current_combatant = party[0]
	_bm.current_state = _bm.BattleState.PLAYER_SELECTING
	_bm.volatility = VolatilitySystem.new()
	_bm.volatility.reset_battle()
	_bm.previous_round_actions["rogue"] = [{
		"type": "group", "group_type": group_type, "formation_id": "",
		"participants": [], "speed": 1.0,
	}]
	return party


func _types_for(who: Combatant) -> Array:
	var out: Array = []
	for a in _bm.pending_actions:
		if a.get("combatant") == who:
			out.append(str(a.get("type", "")))
	return out


func test_limit_break_repeat_with_a_fresh_battle_ap_is_refused() -> void:
	if _bm == null:
		return
	var party := _stage("limit_break", [1, 1, 1])
	assert_true(_bm.repeat_previous_actions(), "the press itself is accepted")
	assert_false("group" in _types_for(party[0]), "a Limit Break the party cannot pay for must not be queued")
	assert_eq(_types_for(party[0]), ["attack"], "the member swings instead")
	for m in party:
		assert_gte(m.current_ap, 0, "%s must not be pushed into AP debt" % m.combatant_name)


func test_limit_break_repeat_is_refused_when_a_later_member_is_short() -> void:
	if _bm == null:
		return
	var party := _stage("limit_break", [4, 4, 2])
	assert_true(_bm.repeat_previous_actions())
	assert_false("group" in _types_for(party[0]), "one participant under 4 AP blocks the repeated Limit Break")


func test_all_out_attack_repeat_with_no_ap_is_refused() -> void:
	if _bm == null:
		return
	var party := _stage("all_out_attack", [1, 0, 1])
	assert_true(_bm.repeat_previous_actions())
	assert_false("group" in _types_for(party[0]), "Mage holds 0 AP, so the pool cannot pay All-Out Attack's 1 AP")


func test_a_payable_limit_break_repeat_still_goes_and_pools_the_live_party() -> void:
	if _bm == null:
		return
	var party := _stage("limit_break", [4, 4, 4])
	assert_true(_bm.repeat_previous_actions())
	assert_eq(_types_for(party[0]), ["group"], "CONTROL: a payable group strike repeats as before")
	var group: Dictionary = {}
	for a in _bm.pending_actions:
		if a.get("type", "") == "group":
			group = a
	var pool: Array = group.get("participants", [])
	assert_eq(pool.size(), 3, "the pool is rebuilt from the live party")
	assert_true(party[1] in pool and party[2] in pool)
	assert_eq(_types_for(party[1]), [], "a pooled member takes no second action")
	assert_eq(_types_for(party[2]), [], "a pooled member takes no second action")


func test_a_formation_repeat_with_the_wrong_jobs_is_refused() -> void:
	if _bm == null:
		return
	var party := _stage("formation", [4, 4, 4])
	_bm.previous_round_actions["rogue"][0]["formation_id"] = "four_heroes"
	assert_true(_bm.repeat_previous_actions())
	assert_false("group" in _types_for(party[0]), "this party has no jobs, so Four Heroes cannot form")


func test_a_formation_repeat_on_cooldown_is_refused() -> void:
	if _bm == null:
		return
	var party := _stage("formation", [4, 4, 4])
	_bm.previous_round_actions["rogue"][0]["formation_id"] = "four_heroes"
	_bm.current_round = 1
	_bm._formation_last_round = 1
	assert_gt(_bm.formation_cooldown_remaining(), 0, "CONTROL: the formation is cooling down")
	assert_true(_bm.repeat_previous_actions())
	assert_false("group" in _types_for(party[0]))
