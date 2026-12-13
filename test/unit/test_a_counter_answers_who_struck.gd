extends GutTest

## Counter and Royal Spite say they answer an attack, but aimed like any swing; they now strike whoever last struck the caster.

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


func _make(cname: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = cname
	c.max_hp = hp
	c.max_mp = 100
	c.attack = 10
	c.defense = 10
	c.magic = 10
	c.speed = 10
	c.current_ap = 2
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 100
	c.is_alive = true
	return c


func _stage(party: Array, foes: Array) -> void:
	_bm.player_party.clear()
	_bm.enemy_party.clear()
	for m in party:
		_bm.player_party.append(m)
	for f in foes:
		_bm.enemy_party.append(f)


## The target a counter picks, 20 times over; a guess that is right by luck cannot pass all 20.
func _counter_picks(king: Combatant, party: Array) -> Array:
	var picks: Array = []
	for i in 20:
		picks.append(_bm._choose_target(king, party, JobSystem.get_ability("royal_spite")))
	return picks


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_not_null(_bm, "BattleManager autoload required")
	assert_true(_bm.has_method("_choose_target") and _bm.has_method("_execute_attack"), "the chooser and the attack these arms drive")
	assert_eq(str(JobSystem.get_ability("royal_spite").get("target_type", "")), "last_attacker", "CONTROL: Royal Spite answers its last attacker")
	assert_eq(str(JobSystem.get_ability("counter").get("target_type", "")), "last_attacker", "CONTROL: so does Counter")


func test_a_counter_answers_the_fighter_who_struck() -> void:
	var fighter := _make("Fighter", 900)
	var mage := _make("Mage", 100)
	var king := _make("King", 99999)
	_stage([fighter, mage], [king])
	_bm._execute_attack(fighter, king)
	var picks := _counter_picks(king, [fighter, mage])
	assert_eq(picks.count(fighter), 20, "Royal Spite answers the Fighter who struck, not the frailer Mage (%d of 20)" % picks.count(fighter))


func test_a_counter_answers_a_spell_too() -> void:
	var fighter := _make("Fighter", 100)
	var mage := _make("Mage", 900)
	var king := _make("King", 99999)
	mage.learned_abilities.append("fire")
	_stage([fighter, mage], [king])
	_bm._execute_ability(mage, "fire", [king])
	var picks := _counter_picks(king, [fighter, mage])
	assert_eq(picks.count(mage), 20, "a Fire is an attack on the crown too (%d of 20)" % picks.count(mage))


func test_a_counter_whose_striker_fell_picks_someone_standing() -> void:
	var fighter := _make("Fighter", 900)
	var mage := _make("Mage", 100)
	var king := _make("King", 99999)
	_stage([fighter, mage], [king])
	_bm._execute_attack(fighter, king)
	fighter.current_hp = 0
	fighter.is_alive = false
	var picks := _counter_picks(king, [mage])
	assert_eq(picks.count(mage), 20, "the striker is not a legal target, so the counter falls back to who can be hit")


func test_a_taunt_still_outranks_the_counter() -> void:
	var fighter := _make("Fighter", 900)
	var guardian := _make("Guardian", 900)
	var king := _make("King", 99999)
	_stage([fighter, guardian], [king])
	_bm._execute_attack(fighter, king)
	king.add_status("taunted_Guardian", 3)
	assert_eq(_bm._find_taunter(king, [fighter, guardian]), guardian, "CONTROL: the King is taunted by the Guardian")
	var picks := _counter_picks(king, [fighter, guardian])
	assert_eq(picks.count(guardian), 20, "a taunt still decides the target")


func test_control_a_plain_swing_keeps_its_usual_aim() -> void:
	var fighter := _make("Fighter", 900)
	var mage := _make("Mage", 100)
	var king := _make("King", 99999)
	_stage([fighter, mage], [king])
	_bm._execute_attack(fighter, king)
	var picks: Array = []
	for i in 20:
		picks.append(_bm._choose_target(king, [fighter, mage], {}))
	assert_gt(picks.count(mage), 0, "CONTROL: a plain swing still leans on the frailest target, struck or not")
