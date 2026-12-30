extends GutTest

## cowir-cutscenes 40097: since April, Diamond ("Tank absorbs hits") and Spread ("Resist AoE attacks") only moved the sprites. cowir-main 40098 gave each its rule; live and grind read the one in BattleFormation.

const Resolver := preload("res://src/autogrind/HeadlessBattleResolver.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
var _guard
var _was := 0
var _party: Array[Combatant] = []
var _foe: Combatant
var _log: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_was = BattleFormation.current
	_party = []
	for j in ["fighter", "cleric", "mage"]:
		_party.append(_c(j.capitalize(), j))
	_foe = _c("Ogre", "")
	BattleManager.player_party.assign(_party)
	BattleManager.enemy_party.assign([_foe])
	BattleManager._diamond_said = false
	_log = []
	BattleManager.battle_log_message.connect(_hear)


func after_each() -> void:
	BattleManager.battle_log_message.disconnect(_hear)
	BattleFormation.current = _was
	_guard.restore()


func _hear(l: String) -> void:
	_log.append(l)


func _c(n: String, job: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 9000, "max_mp": 90, "attack": 60, "defense": 20, "magic": 60, "speed": 10})
	c.job = {"id": job, "abilities": []}
	add_child_autofree(c)
	return c


func _took(at: Combatant, rolls: int = 3000) -> float:
	var n := 0
	for i in rolls:
		n += 1 if BattleManager._maybe_cover_ally(_foe, at) == _party[0] else 0
	return float(n) / rolls


func test_diamond_sends_about_one_in_three_to_the_tank_and_only_diamond() -> void:
	seed(11)
	for f in BattleFormation.NAMES.size():
		BattleFormation.current = f
		var share: float = _took(_party[1])
		if f == BattleFormation.DIAMOND:
			assert_almost_eq(share, 1.0 / 3.0, 0.04, "Diamond")
		else:
			assert_eq(share, 0.0, "%s moves no blow" % BattleFormation.NAMES[f])
	assert_eq(_log.filter(func(l): return "Diamond holds" in l).size(), 1, "told once a fight: %s" % [_log.slice(0, 3)])


func test_who_the_tank_is() -> void:
	BattleFormation.current = BattleFormation.DIAMOND
	assert_eq(BattleFormation.who_takes(_party[1], _party, 0.1), _party[0], "the Fighter, without a Guardian")
	_party[2].job = {"id": "guardian"}
	assert_eq(BattleFormation.who_takes(_party[1], _party, 0.1), _party[2], "a Guardian before the Fighter")
	_party[2].is_alive = false
	assert_eq(BattleFormation.who_takes(_party[1], _party, 0.1), _party[1], "nobody, when the tank is down")
	_party[2].is_alive = true
	assert_eq(BattleFormation.who_takes(_party[1], _party, 0.5), _party[1], "two blows in three go where they were aimed")
	var alone: Array[Combatant] = [_party[0]]
	assert_eq(BattleFormation.who_takes(_party[0], alone, 0.0), _party[0], "a duel has nobody to step in")


func test_a_taunter_keeps_the_foe_it_taunted() -> void:
	BattleFormation.current = BattleFormation.DIAMOND
	_foe.add_status("taunted_%s" % _party[1].combatant_name, 3)
	assert_eq(BattleManager._find_taunter(_foe, _party), _party[1], "CONTROL: the taunt holds")
	assert_eq(_took(_party[1], 300), 0.0)


func test_the_party_never_steps_in_for_a_foe() -> void:
	BattleFormation.current = BattleFormation.DIAMOND
	for i in 200:
		assert_eq(BattleManager._maybe_cover_ally(_party[1], _foe), _foe)


## [what `ability` ("" = a plain swing) takes from the Cleric, live or in the grind], the same roll each time.
func _dealt(grind: bool, ability: String, formation: int) -> int:
	BattleFormation.current = formation
	var hero: Combatant = _party[1]
	hero.current_hp = hero.max_hp
	_foe.current_mp = _foe.max_mp
	seed(5)
	if grind:
		var r = Resolver.new()
		r._player_party.assign(_party)
		r._enemy_party.assign([_foe])
		if ability == "":
			r._resolve_attack(_foe, hero)
		else:
			r._resolve_ability(_foe, ability, _party if JobSystem.get_ability(ability)["target_type"] == "all_enemies" else [hero])
	elif ability == "":
		BattleManager._execute_attack(_foe, hero)
	else:
		BattleManager._execute_ability_resolve(_foe, ability, JobSystem.get_ability(ability), str(JobSystem.get_ability(ability)["type"]), _party if JobSystem.get_ability(ability)["target_type"] == "all_enemies" else [hero])
	assert_eq(hero.blow_share, 1.0, "the share is put back")
	return hero.max_hp - hero.current_hp


func test_spread_softens_the_wide_blow_and_sharpens_the_single_one_in_both_engines() -> void:
	for grind in [false, true]:
		var where: String = "grind" if grind else "live"
		for row in [["", 1.10], ["bone_throw", 1.10], ["life_drain", 1.10], ["blizzard_breath", 0.85], ["lightning_dash", 0.85]]:
			var v: int = _dealt(grind, row[0], 0)
			var s: int = _dealt(grind, row[0], BattleFormation.SPREAD)
			assert_gt(v, 8, "CONTROL %s %s: it hurts (%d)" % [where, row[0], v])
			assert_almost_eq(float(s), v * float(row[1]), 2.0, "%s %s: %d in V, %d in Spread" % [where, row[0], v, s])


func test_the_words_carry_the_numbers() -> void:
	assert_string_contains(BattleFormation.DESCRIPTIONS[BattleFormation.DIAMOND], "1 in 3")
	assert_string_contains(BattleFormation.DESCRIPTIONS[BattleFormation.SPREAD], "-%d%%" % roundi((1.0 - BattleFormation.SPREAD_WIDE) * 100))
	assert_string_contains(BattleFormation.DESCRIPTIONS[BattleFormation.SPREAD], "+%d%%" % roundi((BattleFormation.SPREAD_SINGLE - 1.0) * 100))
	for f in BattleFormation.NAMES.size():
		BattleFormation.current = f
		var page = load("res://src/ui/FormationsMenu.gd").new()
		page.party = _party
		add_child_autofree(page)
		assert_string_contains(page._stance.text, BattleFormation.DESCRIPTIONS[f], "the Formations page says how the party stands")


## Diamond with no Guardian or Fighter does nothing; the page said "the tank takes 1 in 3" all the same.
func test_the_page_says_who_steps_in_or_that_nobody_can() -> void:
	var mage := _c("Mira", "mage")
	var bard := _c("Bo", "bard")
	var fighter := _c("Leo", "fighter")
	BattleFormation.current = BattleFormation.DIAMOND
	var none := BattleFormation.stance_line([mage, bard])
	assert_true("nobody here can step in" in none and "Guardian or a Fighter" in none, none)
	assert_eq(BattleFormation.who_takes(mage, [mage, bard], 0.0), mage, "CONTROL: and truly nobody does")
	var named := BattleFormation.stance_line([mage, fighter, bard])
	assert_true(BattleFormation.DESCRIPTIONS[BattleFormation.DIAMOND] in named and "Your tank is Leo." in named, named)
	BattleFormation.current = BattleFormation.SPREAD
	assert_eq(BattleFormation.stance_line([mage, bard]), "Your party stands in Spread: %s." % BattleFormation.DESCRIPTIONS[BattleFormation.SPREAD], "other formations keep their line")
	var menu := FormationsMenu.new()
	menu.party = [mage, bard]
	BattleFormation.current = BattleFormation.DIAMOND
	add_child_autofree(menu)
	assert_eq(menu._stance.text, none, "the page shows it")
