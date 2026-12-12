extends GutTest

## A Mega Potion stacked its heal on the most hurt ally once per full or fallen slot, and autobattle's healed one ally; it heals each living ally once.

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


func _make(cname: String, hp: int, max_hp: int = 500) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = cname
	c.max_hp = max_hp
	c.max_mp = 100
	c.attack = 10
	c.defense = 10
	c.magic = 10
	c.speed = 10
	c.current_ap = 2
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 100
	c.is_alive = hp > 0
	return c


func _stage(party: Array) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for member in party:
		_bm.player_party.append(member)
	_bm.enemy_party.append(_make("Slime", 200))


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_not_null(_bm, "BattleManager autoload required")
	assert_true(_bm.has_method("_execute_item"), "live's item executor")
	assert_eq(int(ItemSystem.get_item("mega_potion").get("target_type", -1)), ItemSystem.TargetType.ALL_ALLIES, "CONTROL: a Mega Potion is an all-ally item")
	assert_true(ItemSystem.get_item("mega_potion").get("effects", {}).has("heal_hp"), "CONTROL: it heals HP")


func test_a_menu_mega_potion_heals_each_hurt_ally_once_not_once_per_full_ally() -> void:
	var cleric := _make("Cleric", 500)
	var topped := _make("Topped", 500)
	var first := _make("First", 100, 40000)
	var second := _make("Second", 100, 40000)
	cleric.add_item("mega_potion", 1)
	_stage([cleric, topped, first, second])
	_bm._execute_item(cleric, "mega_potion", [cleric, topped, first, second])
	assert_gt(second.current_hp, 100, "the second hurt ally is healed")
	assert_eq(first.current_hp, second.current_hp, "and the first gets the same one heal, not one more per full ally re-aimed onto them")
	assert_eq(cleric.get_item_count("mega_potion"), 0, "and the bag loses one")


func test_an_autobattle_mega_potion_naming_one_ally_still_reaches_the_whole_party() -> void:
	var cleric := _make("Cleric", 500)
	var hurt := _make("Hurt", 100, 40000)
	var other := _make("Other", 100, 40000)
	cleric.add_item("mega_potion", 1)
	_stage([cleric, hurt, other])
	_bm._execute_item(cleric, "mega_potion", [hurt])
	assert_gt(hurt.current_hp, 100, "the ally autobattle named is healed")
	assert_eq(other.current_hp, hurt.current_hp, "and so is the rest of the party, as an all-ally item does")


func test_a_mega_potion_with_everyone_full_holds_and_keeps_the_item() -> void:
	var cleric := _make("Cleric", 500)
	var topped := _make("Topped", 500)
	cleric.add_item("mega_potion", 1)
	_stage([cleric, topped])
	_bm._execute_item(cleric, "mega_potion", [cleric, topped])
	assert_eq(cleric.get_item_count("mega_potion"), 1, "nobody needs it, so it stays in the bag")
	assert_eq(cleric.current_ap, 2, "and costs no AP")


func test_a_fallen_allys_slot_does_not_become_a_second_heal() -> void:
	var cleric := _make("Cleric", 100, 40000)
	var hurt := _make("Hurt", 100, 40000)
	var fallen := _make("Fallen", 0, 40000)
	cleric.add_item("mega_potion", 1)
	_stage([cleric, hurt, fallen])
	_bm._execute_item(cleric, "mega_potion", [cleric, hurt, fallen])
	assert_gt(cleric.current_hp, 100, "each hurt ally gets a heal")
	assert_eq(hurt.current_hp, cleric.current_hp, "the same one heal each: the fallen slot is not re-aimed onto someone")
	assert_eq(fallen.current_hp, 0, "and a fallen ally is not healed by a Mega Potion")


func test_control_a_mega_potion_listing_each_hurt_ally_heals_each_once() -> void:
	var cleric := _make("Cleric", 100, 40000)
	var hurt := _make("Hurt", 100, 40000)
	cleric.add_item("mega_potion", 1)
	_stage([cleric, hurt])
	_bm._execute_item(cleric, "mega_potion", [cleric, hurt])
	assert_gt(cleric.current_hp, 100, "CONTROL: each hurt ally gets a heal")
	assert_eq(hurt.current_hp, cleric.current_hp, "CONTROL: the same one heal each")
	assert_eq(cleric.get_item_count("mega_potion"), 0, "CONTROL: and the bag loses one")
