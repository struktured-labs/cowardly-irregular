extends GutTest

## A queued item's premise is what it mends: an Ether at a full-HP mage with no MP was held or sent to the lowest-HP ally.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _bm: Node = null
var _guard = null


func before_each() -> void:
	_bm = Engine.get_main_loop().root.get_node_or_null("BattleManager")
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	if _bm:
		_bm.pending_actions.clear()


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func _make(cname: String, hp: int, mp: int) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = cname
	c.max_hp = 500
	c.max_mp = 100
	c.attack = 10
	c.defense = 10
	c.magic = 10
	c.speed = 10
	c.current_ap = 2
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = mp
	c.is_alive = hp > 0
	return c


func _stage(party: Array) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for member in party:
		_bm.player_party.append(member)
	_bm.enemy_party.append(_make("Slime", 200, 0))


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_not_null(_bm, "BattleManager autoload required")
	assert_true(_bm.has_method("_execute_item") and _bm.has_method("smart_heal_target"), "live's item executor and its heal rule")
	assert_true(ItemSystem.get_item("ether").get("effects", {}).has("heal_mp"), "CONTROL: an Ether mends MP only")
	assert_true(ItemSystem.get_item("antidote").get("effects", {}).has("cure_status"), "CONTROL: an Antidote mends a status only")


func test_an_ether_at_a_full_hp_mage_with_no_mp_restores_them() -> void:
	var cleric := _make("Cleric", 500, 100)
	var mage := _make("Mage", 500, 0)
	var rogue := _make("Rogue", 200, 100)
	cleric.add_item("ether", 1)
	_stage([cleric, mage, rogue])
	_bm._execute_item(cleric, "ether", [mage])
	assert_gt(mage.current_mp, 0, "the Ether's premise is MP, and the mage has none")
	assert_eq(rogue.current_hp, 200, "the hurt Rogue is not where an Ether goes")


func test_an_antidote_at_a_full_hp_poisoned_ally_cures_them() -> void:
	var cleric := _make("Cleric", 500, 100)
	var fighter := _make("Fighter", 500, 100)
	fighter.add_status("poison", 3)
	cleric.add_item("antidote", 1)
	_stage([cleric, fighter])
	_bm._execute_item(cleric, "antidote", [fighter])
	assert_false(fighter.has_status("poison"), "the Antidote's premise is the poison, not missing HP")


func test_an_ether_at_a_full_mp_ally_goes_to_the_one_lowest_on_mp() -> void:
	var cleric := _make("Cleric", 500, 100)
	var topped := _make("Topped", 500, 100)
	var hurt := _make("Hurt", 100, 100)
	var drained := _make("Drained", 500, 20)
	cleric.add_item("ether", 1)
	_stage([cleric, topped, hurt, drained])
	_bm._execute_item(cleric, "ether", [topped])
	assert_gt(drained.current_mp, 20, "redirected to the ally lowest on MP")
	assert_eq(hurt.current_hp, 100, "not to the ally lowest on HP, whose MP is full")


func test_control_a_potion_at_a_full_hp_ally_still_goes_to_the_hurt_one() -> void:
	var cleric := _make("Cleric", 500, 100)
	var topped := _make("Topped", 500, 100)
	var hurt := _make("Hurt", 100, 100)
	cleric.add_item("potion", 1)
	_stage([cleric, topped, hurt])
	_bm._execute_item(cleric, "potion", [topped])
	assert_gt(hurt.current_hp, 100, "CONTROL: an HP item keeps the HP rule")


func test_an_ether_with_everyone_at_full_mp_holds_and_keeps_the_item() -> void:
	var cleric := _make("Cleric", 500, 100)
	var hurt := _make("Hurt", 100, 100)
	cleric.add_item("ether", 1)
	_stage([cleric, hurt])
	_bm._execute_item(cleric, "ether", [hurt])
	assert_eq(cleric.get_item_count("ether"), 1, "nobody needs MP, so the Ether holds and stays in the bag")
	assert_eq(hurt.current_hp, 100, "and an Ether heals no HP")
