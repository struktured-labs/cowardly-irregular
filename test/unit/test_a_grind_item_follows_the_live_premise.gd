extends GutTest

## A grind Potion at a full ally was spent for nothing, and an Ether, Antidote or Plume aimed wrong was skipped; live re-aims or holds.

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


func _body(who: String, hp: int, mp: int) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = who
	c.max_hp = 500
	c.max_mp = 100
	c.attack = 10
	c.defense = 10
	c.magic = 10
	c.speed = 10
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = mp
	c.is_alive = hp > 0
	c.current_ap = 2
	return c


func _field(heroes: Array) -> void:
	_res._player_party = heroes
	_res._enemy_party = [_body("Foe", 500, 0)]


func _use(user: Combatant, item_id: String, at: Combatant, bill: int = 0) -> void:
	_res._execute_action({"type": "item", "combatant": user, "item_id": item_id, "targets": [at], "ap_bill": bill})


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_res.has_method("_execute_action") and _res.has_method("_retarget_item_target"), "the grind's executor and item re-aim are driven below")
	assert_true(BattleManager.has_method("smart_heal_target") and BattleManager.has_method("_item_effects_heal"), "live's rule and its heal-item test, which the grind calls")
	assert_true(bool(ItemSystem.get_item("phoenix_down").get("effects", {}).get("revive", false)), "CONTROL: phoenix_down is the revive item")


func test_a_potion_at_a_full_ally_goes_to_the_hurt_one_not_the_bin() -> void:
	var user := _body("Cleric", 500, 100)
	var topped := _body("Topped", 500, 100)
	var hurt := _body("Hurt", 100, 100)
	user.add_item("potion", 1)
	_field([user, topped, hurt])
	_use(user, "potion", topped)
	assert_gt(hurt.current_hp, 100, "the Potion re-aimed at the ally who needs it, as live does")


func test_an_ether_at_a_full_hp_mage_with_no_mp_restores_them() -> void:
	var user := _body("Cleric", 500, 100)
	var mage := _body("Mage", 500, 0)
	user.add_item("ether", 1)
	_field([user, mage])
	_use(user, "ether", mage)
	assert_gt(mage.current_mp, 0, "an Ether's premise is MP, the same in the grind as in #661's live path")


func test_a_plume_at_an_ally_already_standing_lifts_the_one_still_down() -> void:
	var user := _body("Cleric", 500, 100)
	var up_again := _body("Up Again", 300, 100)
	var down := _body("Down", 0, 100)
	user.add_item("phoenix_down", 1)
	_field([user, up_again, down])
	_use(user, "phoenix_down", up_again)
	assert_true(down.is_alive, "the Plume re-aimed at the ally still down, as live does")


func test_a_potion_nobody_needs_holds_keeps_the_item_and_the_ap() -> void:
	var user := _body("Cleric", 500, 100)
	var topped := _body("Topped", 500, 100)
	user.add_item("potion", 1)
	_field([user, topped])
	_use(user, "potion", topped, 1)
	assert_eq(user.get_item_count("potion"), 1, "nobody needs it, so the Potion stays in the bag")
	assert_eq(user.current_ap, 2, "and costs no AP, as live returns before spend_ap")


func test_control_a_potion_at_a_hurt_ally_stays_on_them_and_pays() -> void:
	var user := _body("Cleric", 500, 100)
	var aimed := _body("Aimed", 300, 100)
	var lower := _body("Lower", 100, 100)
	user.add_item("potion", 1)
	_field([user, aimed, lower])
	_use(user, "potion", aimed, 1)
	assert_gt(aimed.current_hp, 300, "CONTROL: the premise held, so the aimed ally is healed")
	assert_eq(lower.current_hp, 100, "CONTROL: and a lower ally does not steal it")
	assert_eq(user.get_item_count("potion"), 0, "CONTROL: the Potion was spent")
	assert_eq(user.current_ap, 1, "CONTROL: and the AP was paid")
