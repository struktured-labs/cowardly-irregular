extends GutTest

## #525: silence lasts between fights and a silenced cleric can't cast. With the cleric silenced and the fighter
## down, the revive stage (step 1) found no caster and spent a Phoenix Down; the cure stage (step 2) then spent
## Echo Herbs on the cleric anyway. Curing the cleric first lets their MP raise the fighter and keeps the feather.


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


func _count(party: Array, id: String) -> int:
	var n := 0
	for m in party:
		n += int((m as Combatant).inventory.get(id, 0))
	return n


func _setup(cleric_mp: int) -> Array:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	cleric.learned_abilities.append("raise")
	cleric.add_status("silence")
	var fighter := _pc("Fighter", "fighter", 0)
	_down(fighter)
	mage.inventory["phoenix_down"] = 1
	mage.inventory["echo_herbs"] = 1
	assert_true(cleric.has_status("silence"), "PRECONDITION: the cleric is silenced")
	return [mage, cleric, fighter]


func test_the_silenced_cleric_is_cured_and_raises_the_fighter() -> void:
	var p := _setup(60)
	var cleric: Combatant = p[1]
	var cost := int(JobSystem.get_ability_mp_cost(cleric, "raise"))
	assert_gt(cost, 0, "PRECONDITION: Raise costs MP")
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_true((p[2] as Combatant).is_alive, "the fighter stands up")
	assert_false(cleric.has_status("silence"), "the cleric's silence is lifted")
	assert_eq(_count(p, "phoenix_down"), 1, "the feather stays in the bag: " + str(r["text"]))
	assert_eq(_count(p, "echo_herbs"), 0, "Echo Herbs lifted the silence")
	assert_eq(cleric.current_mp, 60 - cost, "the cleric's MP paid for the Raise")
	assert_has(r["revived"], "Fighter")


## CONTROL: a silenced cleric without the MP for Raise gains nothing from going first: the feather is used, and
## the silence is still cured in step 2 as before.
func test_a_silenced_cleric_without_the_mp_changes_nothing() -> void:
	var p := _setup(0)
	var r := AutoHeal.run(p)
	assert_true((p[2] as Combatant).is_alive, str(r["text"]))
	assert_eq(_count(p, "phoenix_down"), 0)
	assert_false((p[1] as Combatant).has_status("silence"))


## CONTROL: nobody down, nothing changes: the silence is cured in step 2 and no feather moves.
func test_with_nobody_down_only_the_silence_is_cured() -> void:
	var p := _setup(60)
	(p[2] as Combatant).is_alive = true
	(p[2] as Combatant).current_hp = 1000
	var r := AutoHeal.run(p)
	assert_false((p[1] as Combatant).has_status("silence"), str(r["text"]))
	assert_eq(_count(p, "phoenix_down"), 1)
	assert_eq((p[1] as Combatant).current_mp, 60)


## Silence survives death: a cleric who fell silenced and the fighter beside them. One feather on the cleric, Echo
## Herbs on the cleric, and the cleric's Raise for the fighter (600g); not a feather each plus the herbs (1100g).
func test_a_fallen_silenced_cleric_is_stood_up_cured_and_raises_the_rest() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 60)
	cleric.learned_abilities.append("raise")
	cleric.add_status("silence")
	var fighter := _pc("Fighter", "fighter", 0)
	_down(cleric)
	_down(fighter)
	mage.inventory["phoenix_down"] = 2
	mage.inventory["echo_herbs"] = 1
	var cost := int(JobSystem.get_ability_mp_cost(cleric, "raise"))
	var r := AutoHeal.run([mage, cleric, fighter])
	assert_true(cleric.is_alive and fighter.is_alive, str(r["text"]))
	assert_false(cleric.has_status("silence"), "the cleric's silence is lifted")
	assert_eq(_count([mage, cleric, fighter], "phoenix_down"), 1, "one feather, for the cleric: " + str(r["text"]))
	assert_eq(cleric.current_mp, 60 - cost, "the cleric's MP raised the fighter")
