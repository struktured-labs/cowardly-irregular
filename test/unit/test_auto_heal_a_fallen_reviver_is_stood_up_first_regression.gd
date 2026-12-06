extends GutTest

## #525 revive stage: spells first, items for whoever is left. When the only member who knows a revival spell
## was down too, nobody could cast, so every fallen member got a revive item: two down meant two Phoenix Downs
## (1000g). Death keeps MP, so one item on the reviver and one Raise from them does it for 500g and some MP.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _down(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


func _feathers(party: Array) -> int:
	var n := 0
	for m in party:
		n += int((m as Combatant).inventory.get("phoenix_down", 0))
	return n


func _raise_cost(c: Combatant) -> int:
	var cost := int(JobSystem.get_ability_mp_cost(c, "raise"))
	assert_gt(cost, 0, "PRECONDITION: Raise costs MP")
	return cost


func test_a_fallen_cleric_is_stood_up_and_raises_the_rest() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 60)
	cleric.learned_abilities.append("raise")
	var fighter := _pc("Fighter", "fighter", 0)
	_down(cleric)
	_down(fighter)
	mage.inventory["phoenix_down"] = 2
	var cost := _raise_cost(cleric)
	assert_lte(cost, 60, "PRECONDITION: the cleric holds enough MP for one Raise")
	var r := AutoHeal.run([mage, cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_true(cleric.is_alive, "the cleric stands up")
	assert_true(fighter.is_alive, "and so does the fighter")
	assert_eq(_feathers([mage, cleric, fighter]), 1, "one Phoenix Down for the cleric; the fighter is Raised")
	assert_eq(cleric.current_mp, 60 - cost, "the cleric's own MP paid for the Raise")
	assert_has(r["revived"], "Cleric")
	assert_has(r["revived"], "Fighter")


## CONTROL: with nobody able to raise anyone, every fallen member still gets an item, as before.
func test_with_no_reviver_every_fallen_member_gets_an_item() -> void:
	var mage := _pc("Mage", "mage", 50)
	var rogue := _pc("Rogue", "rogue", 0)
	var fighter := _pc("Fighter", "fighter", 0)
	_down(rogue)
	_down(fighter)
	mage.inventory["phoenix_down"] = 2
	var r := AutoHeal.run([mage, rogue, fighter])
	assert_true(rogue.is_alive and fighter.is_alive, str(r["text"]))
	assert_eq(_feathers([mage, rogue, fighter]), 0)


## A reviver without the MP for a Raise is no better than anyone else: both get items, and no MP is spent.
func test_a_fallen_cleric_without_the_mp_is_not_preferred_for_nothing() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 0)
	cleric.learned_abilities.append("raise")
	var fighter := _pc("Fighter", "fighter", 0)
	_down(cleric)
	_down(fighter)
	mage.inventory["phoenix_down"] = 2
	var r := AutoHeal.run([mage, cleric, fighter])
	assert_true(cleric.is_alive and fighter.is_alive, str(r["text"]))
	assert_eq(_feathers([mage, cleric, fighter]), 0)
	assert_eq(cleric.current_mp, 0)


## One feather and two down: it goes to the one who can bring the other back.
func test_one_feather_goes_to_the_reviver() -> void:
	var mage := _pc("Mage", "mage", 50)
	var fighter := _pc("Fighter", "fighter", 0)
	var cleric := _pc("Cleric", "cleric", 60)
	cleric.learned_abilities.append("raise")
	_down(fighter)
	_down(cleric)
	mage.inventory["phoenix_down"] = 1
	var r := AutoHeal.run([mage, fighter, cleric])
	assert_true(cleric.is_alive, "the feather went to the cleric: " + str(r["text"]))
	assert_true(fighter.is_alive, "who raised the fighter")
	assert_eq(_feathers([mage, fighter, cleric]), 0)
