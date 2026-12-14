extends GutTest

## A monster's Taunt says "forcing them to target you next turn", but nothing read a taunt on a hero; a taunted hero now turns on the taunter, live and in a grind.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _guard = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	BattleManager.pending_actions.clear()


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func _body(who: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": hp, "max_mp": 200, "attack": 40, "defense": 5, "magic": 40, "speed": 10})
	add_child_autofree(c)
	c.current_mp = 200
	c.current_ap = 4
	return c


## [hero, goblin, crow], staged live: the Crow is the one that taunts.
func _stage() -> Array:
	var hero := _body("Hero", 900)
	var goblin := _body("Goblin", 99999)
	var crow := _body("Crow", 99999)
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	BattleManager.player_party.append(hero)
	BattleManager.enemy_party.append(goblin)
	BattleManager.enemy_party.append(crow)
	return [hero, goblin, crow]


## The Crow casts its real Taunt on the hero, through the live support executor.
func _taunt(crow: Combatant, hero: Combatant) -> void:
	if not crow.learned_abilities.has("taunt"):
		crow.learned_abilities.append("taunt")
	BattleManager._execute_ability(crow, "taunt", [hero])


## Five swings at the Goblin, so one miss cannot decide an arm.
func _swings(hero: Combatant, at: Combatant) -> void:
	for i in 5:
		hero.current_ap = 4
		BattleManager._execute_attack(hero, at)


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(BattleManager.has_method("_execute_attack") and BattleManager.has_method("_execute_ability") and BattleManager.has_method("_find_taunter"), "live's swing, ability and taunt reader")
	assert_eq(str(JobSystem.get_ability("taunt").get("effect", "")), "taunt", "CONTROL: the monster Taunt applies a taunt")
	var f := _stage()
	_taunt(f[2], f[0])
	assert_eq(BattleManager._find_taunter(f[0], [f[1], f[2]]), f[2], "CONTROL: the Crow's Taunt left the hero taunted by the Crow")


func test_a_taunted_heros_swing_turns_on_the_taunter() -> void:
	var f := _stage()
	_taunt(f[2], f[0])
	_swings(f[0], f[1])
	assert_eq(f[1].current_hp, 99999, "the Goblin the hero aimed at is not hit")
	assert_lt(f[2].current_hp, 99999, "the Crow that taunted is (%d)" % f[2].current_hp)


func test_a_taunted_heros_spell_turns_on_the_taunter() -> void:
	var f := _stage()
	f[0].learned_abilities.append("fire")
	_taunt(f[2], f[0])
	BattleManager._execute_ability(f[0], "fire", [f[1]])
	assert_eq(f[1].current_hp, 99999, "the Fire aimed at the Goblin does not land there")
	assert_lt(f[2].current_hp, 99999, "it lands on the Crow (%d)" % f[2].current_hp)


func test_a_fallen_taunter_frees_the_hero() -> void:
	var f := _stage()
	_taunt(f[2], f[0])
	f[2].current_hp = 0
	f[2].is_alive = false
	_swings(f[0], f[1])
	assert_lt(f[1].current_hp, 99999, "with the Crow down, the swing reaches the Goblin it was aimed at")


func test_control_an_untaunted_heros_swing_keeps_its_aim() -> void:
	var f := _stage()
	_swings(f[0], f[1])
	assert_lt(f[1].current_hp, 99999, "CONTROL: an untaunted swing reaches the Goblin")
	assert_eq(f[2].current_hp, 99999, "CONTROL: and leaves the Crow alone")


func test_a_taunted_hero_in_a_grind_turns_on_the_taunter() -> void:
	var res = ResolverScript.new()
	var hero := _body("Hero", 900)
	var goblin := _body("Goblin", 99999)
	var crow := _body("Crow", 99999)
	res._player_party = [hero]
	res._enemy_party = [goblin, crow]
	res._resolve_ability(crow, "taunt", [hero], true)
	assert_eq(res._find_taunter(hero, [goblin, crow]), crow, "CONTROL: the grind's Taunt left the hero taunted by the Crow")
	for i in 5:
		res._execute_action({"type": "attack", "combatant": hero, "target": goblin})
	assert_eq(goblin.current_hp, 99999, "in a grind the Goblin the hero aimed at is not hit")
	assert_lt(crow.current_hp, 99999, "the Crow that taunted is (%d)" % crow.current_hp)


func test_control_an_untaunted_hero_in_a_grind_keeps_its_aim() -> void:
	var res = ResolverScript.new()
	var hero := _body("Hero", 900)
	var goblin := _body("Goblin", 99999)
	var crow := _body("Crow", 99999)
	res._player_party = [hero]
	res._enemy_party = [goblin, crow]
	for i in 5:
		res._execute_action({"type": "attack", "combatant": hero, "target": goblin})
	assert_lt(goblin.current_hp, 99999, "CONTROL: an untaunted grind swing reaches the Goblin")
	assert_eq(crow.current_hp, 99999, "CONTROL: and leaves the Crow alone")
