extends GutTest

## A grind Mega Potion healed only the ally its rule named, and was spent with nobody hurt; live's heals the living side once, or holds.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")

var _res
var _saved_corruption: Array = []


func before_each() -> void:
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_res = ResolverScript.new()
	_res.use_live_enemy_ladder = false


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))


func _body(who: String, hp: int, max_hp: int = 40000) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = who
	c.max_hp = max_hp
	c.max_mp = 100
	c.attack = 10
	c.defense = 10
	c.magic = 10
	c.speed = 10
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 100
	c.is_alive = hp > 0
	c.current_ap = 2
	return c


func _field(heroes: Array) -> void:
	_res._player_party = heroes
	_res._enemy_party = [_body("Foe", 500, 500)]


func _use(user: Combatant, at: Combatant, bill: int = 0) -> void:
	_res._execute_action({"type": "item", "combatant": user, "item_id": "mega_potion", "targets": [at], "ap_bill": bill})


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_res.has_method("_execute_action") and _res.has_method("_is_group_heal_item"), "the grind's executor and its all-ally heal test")
	assert_true(BattleManager.has_method("_heal_would_help"), "live's would-help test, which the grind's hold asks")
	assert_eq(int(ItemSystem.get_item("mega_potion").get("target_type", -1)), ItemSystem.TargetType.ALL_ALLIES, "CONTROL: a Mega Potion is an all-ally item")


func test_a_grind_mega_potion_naming_one_ally_heals_the_whole_party() -> void:
	var user := _body("Cleric", 100)
	var named := _body("Named", 100)
	var other := _body("Other", 100)
	user.add_item("mega_potion", 1)
	_field([user, named, other])
	_use(user, named)
	assert_gt(named.current_hp, 100, "the ally the rule named is healed")
	assert_eq(other.current_hp, named.current_hp, "and so is the rest of the party, once each, as live's does")
	assert_eq(user.current_hp, named.current_hp, "the user included")


func test_a_grind_mega_potion_naming_a_fallen_ally_still_heals_the_living() -> void:
	var user := _body("Cleric", 100)
	var fallen := _body("Fallen", 0)
	var other := _body("Other", 100)
	user.add_item("mega_potion", 1)
	_field([user, fallen, other])
	_use(user, fallen)
	assert_gt(other.current_hp, 100, "the living are healed though the named ally fell")
	assert_eq(fallen.current_hp, 0, "and the fallen one is not")


func test_a_grind_mega_potion_with_everyone_full_holds_and_keeps_the_item_and_ap() -> void:
	var user := _body("Cleric", 40000)
	var topped := _body("Topped", 40000)
	user.add_item("mega_potion", 1)
	_field([user, topped])
	_use(user, topped, 1)
	assert_eq(user.get_item_count("mega_potion"), 1, "nobody needs it, so it stays in the bag")
	assert_eq(user.current_ap, 2, "and costs no AP, as live returns before spend_ap")


func test_control_a_grind_potion_still_heals_only_its_one_ally() -> void:
	var user := _body("Cleric", 100)
	var hurt := _body("Hurt", 100)
	var other := _body("Other", 200)
	user.add_item("potion", 1)
	_field([user, hurt, other])
	_res._execute_action({"type": "item", "combatant": user, "item_id": "potion", "targets": [hurt], "ap_bill": 0})
	assert_gt(hurt.current_hp, 100, "CONTROL: a one-ally Potion heals its ally")
	assert_eq(other.current_hp, 200, "CONTROL: and nobody else")
	assert_eq(user.current_hp, 100, "CONTROL: not even the user")
