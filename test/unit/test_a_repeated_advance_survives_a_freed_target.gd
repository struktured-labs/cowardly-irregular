extends GutTest

## struktured's play log 2026-11-29 19:46: on a NEW battle's first turn, Y-repeat re-queued the
## Rogue's last Advance from the PREVIOUS fight. Its sub-attacks still named that fight's Goblins,
## long freed, and `_execute_attack(attacker, target: Combatant)` rejected the freed object at the
## call: "argument 2 (previously freed) is not a subclass of the expected argument class". The
## SCRIPT ERROR killed the Advance coroutine and the battle sat in PROCESSING_ACTION until the
## watchdog. Twice in one session. Two fixes: the repeat retargets an Advance's sub-attacks the way
## it already retargeted a single attack, and _execute_attack takes the target untyped so a freed
## body from ANY path reaches _retarget_enemy instead of erroring at the call.

var _saved: Dictionary = {}


func before_each() -> void:
	var bm = BattleManager
	_saved = {"player_party": bm.player_party.duplicate(), "enemies": bm.enemy_party.duplicate(),
		"pending": bm.pending_actions.duplicate(), "prev": bm.previous_round_actions.duplicate(true)}


func after_each() -> void:
	var bm = BattleManager
	bm.player_party.assign(_saved["player_party"].filter(func(x): return is_instance_valid(x)))
	bm.enemy_party.assign(_saved["enemies"].filter(func(x): return is_instance_valid(x)))
	bm.pending_actions.assign(_saved["pending"])
	bm.previous_round_actions = _saved["prev"]


func _c(n: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 100, "max_mp": 20, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(c)
	c.inventory = {}
	return c


func _freed_goblin() -> Combatant:
	var g := Combatant.new()
	g.initialize({"name": "Goblin", "max_hp": 10, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	g.free()
	return g


func test_a_repeated_advance_retargets_freed_sub_attacks() -> void:
	var bm = BattleManager
	var rogue := _c("Rogue")
	var foe := _c("Rat")
	bm.player_party.assign([rogue] as Array[Combatant])
	bm.enemy_party.assign([foe] as Array[Combatant])
	bm.pending_actions.clear()
	var gone := _freed_goblin()
	bm.previous_round_actions = {"rogue": [{"type": "advance", "actions": [
		{"type": "attack", "target": gone}, {"type": "attack", "target": gone}]}]}
	bm._queue_repeated_action(rogue)
	var queued: Dictionary = bm.pending_actions.back() if bm.pending_actions.size() > 0 else {}
	assert_eq(str(queued.get("type", "")), "advance", "CONTROL: the Advance itself is kept")
	var subs: Array = queued.get("actions", [])
	assert_eq(subs.size(), 2)
	for s in subs:
		assert_true(is_instance_valid(s.get("target")), "a sub-attack must not keep last fight's freed body")
		assert_eq(s.get("target"), foe, "it moves to this fight's living foe")


func test_a_living_sub_attack_target_is_left_alone() -> void:
	var bm = BattleManager
	var rogue := _c("Rogue")
	var a := _c("RatA")
	var b := _c("RatB")
	bm.player_party.assign([rogue] as Array[Combatant])
	bm.enemy_party.assign([a, b] as Array[Combatant])
	bm.pending_actions.clear()
	bm.previous_round_actions = {"rogue": [{"type": "advance", "actions": [{"type": "attack", "target": b}]}]}
	bm._queue_repeated_action(rogue)
	var subs: Array = bm.pending_actions.back().get("actions", [])
	assert_eq(subs[0].get("target"), b, "CONTROL: a target still standing in this fight keeps its aim")


func test_execute_attack_takes_the_target_untyped() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	assert_true(src.contains("func _execute_attack(attacker: Combatant, target) -> void:"),
		"a typed Combatant parameter rejects a freed body at the call, before _retarget_enemy can catch it")


func test_execute_attack_on_a_freed_target_retargets_instead_of_erroring() -> void:
	var bm = BattleManager
	var rogue := _c("Rogue")
	var foe := _c("Rat")
	bm.player_party.assign([rogue] as Array[Combatant])
	bm.enemy_party.assign([foe] as Array[Combatant])
	rogue.current_ap = 2
	var hp0: int = foe.current_hp
	bm._execute_attack(rogue, _freed_goblin())
	assert_eq(rogue.current_ap, 1, "the swing ran (AP spent) rather than dying at the call")
	assert_true(foe.current_hp <= hp0, "and it was aimed at the living foe")
