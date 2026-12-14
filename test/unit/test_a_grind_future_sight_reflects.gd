extends GutTest

## Future Sight (time_phantom) gives live a reflect; the grind had no arm, so it stored an unread "counter_next_action" status and a physical swing landed (cowir-main 34052).

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _res
var _guard = null
var _saved_corruption: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_res = ResolverScript.new()


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))
	if _guard != null:
		_guard.restore()


func _body(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 900, "max_mp": 200, "attack": 40, "defense": 40, "magic": 40, "magic_defense": 40, "speed": 40})
	add_child_autofree(c)
	c.current_mp = 200
	c.learned_abilities.append("future_sight")
	return c


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_eq(str(JobSystem.get_ability("future_sight").get("effect", "")), "counter_next_action", "CONTROL: Future Sight still routes to counter_next_action")
	assert_true(_res.has_method("_resolve_ability"), "the grind's ability resolver")


func test_a_grind_future_sight_reflects_like_live() -> void:
	var phantom := _body("Phantom")
	var hero := _body("Hero")
	_res._player_party = [hero]
	_res._enemy_party = [phantom]
	assert_false(phantom.has_status("reflect"), "CONTROL: no reflect before the cast")
	_res._resolve_ability(phantom, "future_sight", [phantom])
	assert_true(phantom.has_status("reflect"), "the grind's Future Sight reflects as live's does")
	assert_false(phantom.has_status("counter_next_action"), "and stores no status nothing reads")


func test_the_grind_and_live_leave_the_same_reflect() -> void:
	var live := _body("Live")
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	BattleManager.enemy_party.append(live)
	BattleManager._execute_ability(live, "future_sight", [live])
	var grind := _body("Grind")
	_res._player_party = []
	_res._enemy_party = [grind]
	_res._resolve_ability(grind, "future_sight", [grind])
	assert_true(live.has_status("reflect"), "CONTROL: live's Future Sight reflected")
	assert_eq(int(grind.status_durations.get("reflect", -1)), int(live.status_durations.get("reflect", -2)), "one cast leaves the same reflect duration on both engines")
