extends GutTest

## struktured 2026-12-25: "I think we need to make black magic and cure magic hit the whole party like trad FF."
## One spell, one or everyone: same MP, a share of the power on each, full power if only one is left when it lands.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")
const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")
const SceneScript = preload("res://src/battle/BattleScene.gd")

const EITHER := ["cure", "cura", "fire", "fira", "blizzard", "blizzara", "thunder", "thundara", "dark_bolt", "protect", "shell", "regen", "esuna"]
const ALWAYS_ALL := ["firaga", "blizzaga", "thundaga", "chain_lightning"]
const STAYS_SINGLE := ["raise", "drain_life", "death_sentence", "power_strike", "steal"]

class QuietScene extends SceneScript:
	func _ready() -> void:
		pass

	func log_message(_message: String) -> void:
		pass

	func _update_ui() -> void:
		pass

var _bm
var _saved_corruption: Array = []
var _hits: Array = []


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_saved_corruption = GameState.corruption_effects.duplicate()
	GameState.corruption_effects.clear()
	_bm = BattleManagerScript.new()
	add_child_autofree(_bm)
	_hits.clear()
	_bm.damage_dealt.connect(func(t, amount, _crit, _elem, _mod): _hits.append([t, amount]))


func after_each() -> void:
	GameState.corruption_effects.clear()
	for e in _saved_corruption:
		GameState.corruption_effects.append(str(e))


func _body(who: String, hp: int = 40000) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 40000, "max_mp": 200, "attack": 10, "defense": 10, "magic": 60, "speed": 10})
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = c.max_mp
	c.is_alive = hp > 0
	c.job = {"id": "probe", "abilities": EITHER.duplicate()}
	return c


func _field(heroes: Array, foes: Array) -> void:
	_bm.player_party.assign(heroes)
	_bm.enemy_party.assign(foes)


func test_the_list_is_the_one_he_was_shown() -> void:
	for id in EITHER:
		assert_true(GroupCast.can_be_either(JobSystem.get_ability(id)), "%s is one or all" % id)
	for id in ALWAYS_ALL:
		assert_eq(str(JobSystem.get_ability(id).get("target_type", "")), "all_enemies", "%s still hits everyone" % id)
	for id in ALWAYS_ALL + STAYS_SINGLE:
		assert_false(GroupCast.can_be_either(JobSystem.get_ability(id)), "%s has no choice to make" % id)


func test_a_spread_never_beats_the_spell_built_for_everyone() -> void:
	var best: float = 0.0
	for id in ["fire", "fira", "blizzard", "blizzara", "thunder", "thundara", "dark_bolt"]:
		best = maxf(best, float(GroupCast.spread(JobSystem.get_ability(id))["damage_multiplier"]))
	for id in ALWAYS_ALL:
		assert_gt(float(JobSystem.get_ability(id)["damage_multiplier"]), best, "%s out-hits every spread spell" % id)


func test_fire_on_everyone_strikes_each_at_its_share_for_the_same_mp() -> void:
	var mage := _body("Mage")
	var foes: Array = [_body("A"), _body("B"), _body("C")]
	_field([mage], foes)
	seed(77)
	_bm._execute_ability(mage, "fire", [foes[0]])
	assert_eq(_hits.size(), 1, "CONTROL: one target, one hit")
	var alone: int = _hits[0][1]
	var spent: int = mage.max_mp - mage.current_mp
	assert_gt(spent, 0, "CONTROL: the cast costs MP")
	_hits.clear()
	_bm._ability_uses.clear()
	seed(77)
	_bm._execute_ability(mage, "fire", foes)
	assert_eq(_hits.map(func(h): return h[0]), foes, "every foe is struck, once each")
	assert_almost_eq(float(_hits[0][1]) / float(alone), GroupCast.ATTACK_SHARE, 0.03, "at its share: %d against %d alone" % [_hits[0][1], alone])
	assert_eq(mage.max_mp - mage.current_mp, spent * 2, "and the second cast cost what the first did")


func test_the_last_one_standing_takes_it_whole() -> void:
	var mage := _body("Mage")
	var foes: Array = [_body("A"), _body("B", 0)]
	_field([mage], foes)
	seed(77)
	_bm._execute_ability(mage, "fire", [foes[0]])
	seed(77)
	_bm._ability_uses.clear()
	_bm._execute_ability(mage, "fire", foes)
	assert_eq(_hits.size(), 2, "one hit each cast; the fallen foe takes none")
	assert_eq(_hits[1][1], _hits[0][1], "with one foe left the spell is not split")


func test_cure_on_everyone_heals_each_hurt_ally_once() -> void:
	var cleric := _body("Cleric", 100)
	var hurt := _body("Hurt", 100)
	var fine := _body("Fine")
	var fallen := _body("Fallen", 0)
	_field([cleric, hurt, fine, fallen], [_body("Foe")])
	var healed: Array = []
	_bm.healing_done.connect(func(t, n): healed.append([t, n]))
	var whole: int = _bm.heal_cast_amount(cleric, JobSystem.get_ability("cure"))
	_bm._execute_ability(cleric, "cure", [cleric, hurt, fine])
	assert_eq(healed.map(func(h): return h[0]), [cleric, hurt], "each hurt ally once: nobody collects the healthy one's share")
	assert_almost_eq(float(healed[0][1]) / float(whole), GroupCast.HEAL_SHARE, 0.03, "at its share: %d of %d" % [healed[0][1], whole])
	assert_eq(fallen.current_hp, 0, "and a cure raises nobody")


func test_a_cure_on_a_healthy_party_costs_nothing() -> void:
	var cleric := _body("Cleric")
	_field([cleric, _body("B")], [_body("Foe")])
	_bm._execute_ability(cleric, "cure", _bm.player_party.duplicate())
	assert_eq(cleric.current_mp, cleric.max_mp, "it holds, as the one-ally cure does")


func test_wards_regen_and_cleanse_are_shared_out() -> void:
	var cleric := _body("Cleric", 20000)
	var ally := _body("Ally", 20000)
	_field([cleric, ally], [_body("Foe")])
	var both: Array = [cleric, ally]
	var base: float = ally.get_buffed_stat("defense", 100)
	_bm._execute_ability(cleric, "protect", both)
	assert_almost_eq(ally.get_buffed_stat("defense", 100) / base, 1.3, 0.011, "half again becomes three tenths")
	_bm._execute_ability(cleric, "regen", both)
	assert_eq(int(ally.get_meta("_regen_per_turn", 0)), 1200, "3% of 40000 a turn")
	for st in ["poison", "blind"]:
		ally.add_status(st, 5)
	_bm._execute_ability(cleric, "esuna", both)
	assert_eq(int(ally.has_status("poison")) + int(ally.has_status("blind")), 1, "one ailment lifted, one left")
	_bm._execute_ability(cleric, "esuna", [ally])
	assert_false(ally.has_status("poison") or ally.has_status("blind"), "alone it lifts them all")


func test_the_grind_lands_the_same_share() -> void:
	var res = ResolverScript.new()
	res.use_live_enemy_ladder = false
	var cleric := _body("Cleric", 100)
	var ally := _body("Ally", 100)
	var fine := _body("Fine")
	res._player_party = [cleric, ally, fine]
	res._enemy_party = [_body("Foe")]
	_field([cleric, ally, fine], res._enemy_party)
	var want: int = _bm.heal_cast_amount(cleric, GroupCast.spread(JobSystem.get_ability("cure")))
	res._execute_action({"type": "ability", "combatant": cleric, "ability_id": "cure", "targets": [cleric, ally, fine]})
	assert_eq([cleric.current_hp - 100, ally.current_hp - 100], [want, want], "the grind heals each what hand play would")
	cleric.current_hp = cleric.max_hp
	ally.current_hp = ally.max_hp
	var mp: int = cleric.current_mp
	res._execute_action({"type": "ability", "combatant": cleric, "ability_id": "cure", "targets": [cleric, ally, fine]})
	assert_eq(cleric.current_mp, mp, "and holds when nobody needs it")


func test_a_rule_can_aim_a_spell_at_everyone_but_not_a_strike() -> void:
	assert_true(AutobattleSystem.TARGET_TYPES.has("all_enemies"), "the rule editor offers All Enemies")
	var was_party: Array = BattleManager.player_party.duplicate()
	var was_foes: Array = BattleManager.enemy_party.duplicate()
	var mage := _body("Mage")
	BattleManager.player_party.assign([mage])
	BattleManager.enemy_party.assign([_body("A"), _body("B")])
	var spell: Array = AutobattleSystem._resolve_ability_targets(mage, "fire", "all_enemies")
	var strike: Array = AutobattleSystem._resolve_ability_targets(mage, "power_strike", "all_enemies")
	BattleManager.player_party.assign(was_party)
	BattleManager.enemy_party.assign(was_foes)
	assert_eq(spell.size(), 2, "Fire at All Enemies names both")
	assert_eq(strike.size(), 1, "Power Strike has no such choice, so it stays on one")


func _menu(heroes: Array, foes: Array) -> Array:
	var scene := QuietScene.new()
	autofree(scene)
	scene.party_members.assign(heroes)
	scene.test_enemies.assign(foes)
	var menu := BattleCommandMenu.new(scene)
	scene._command_menu = menu
	return [scene, menu]


func test_the_menu_offers_everyone_only_when_there_is_more_than_one() -> void:
	var mage := _body("Mage")
	var foes: Array = [_body("A"), _body("B")]
	var made := _menu([mage, _body("Cleric")], foes)
	var typed: Array[Combatant] = []
	typed.assign(foes)
	var rows: Array = made[1]._build_ability_menu_item("fire", mage, typed, Transform2D.IDENTITY)["submenu"]
	assert_eq(rows.size(), 3, "everyone, then each foe")
	assert_eq(rows[0]["data"], {"ability_id": "fire", "target_all": true, "target_type": "enemy"}, "the row the controller lane builds against")
	assert_string_contains(str(rows[0]["label"]), "each", "it quotes what one foe takes")
	assert_string_contains(str(rows[0]["label"]), "total", "and what they take together")
	var cures: Array = made[1]._build_ability_menu_item("cure", mage, typed, Transform2D.IDENTITY)["submenu"]
	assert_eq(str(cures[0]["id"]), "ability_cure_all", "a cure offers the whole party")
	assert_eq(made[0]._targets_for_queued_ability("cure", mage, true), made[0].party_members, "and names the party, not the foes")
	assert_eq(made[0]._targets_for_queued_ability("fire", mage, true), foes, "while fire names the foes")
	typed.pop_back()
	rows = made[1]._build_ability_menu_item("fire", mage, typed, Transform2D.IDENTITY)["submenu"]
	assert_false(rows.any(func(r): return r["data"].has("target_all")), "one foe left: no everyone row")
