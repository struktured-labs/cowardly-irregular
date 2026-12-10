extends GutTest

## #525 cure stage: with MP for one Esuna, the spell went in party order, to the poisoned Fighter, and the doomed Mage
## stayed doomed though an Antidote sat in the bag for the poison. No item lifts doom, so the doomed get the spell first.


func _pc(cname: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_hp = 1000
	c.current_mp = 0
	return c


## The Fighter, first in line, is poisoned; the Mage is doomed; the Cleric has MP for exactly one Esuna.
func _party(antidote: bool) -> Array:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("esuna")
	var esuna := int(JobSystem.get_ability_mp_cost(cleric, "esuna"))
	assert_gt(esuna, 0, "PRECONDITION: Esuna costs MP")
	cleric.current_mp = esuna
	var fighter := _pc("Fighter")
	fighter.add_status("poison")
	assert_true(fighter.has_status("poison"), "PRECONDITION: the fighter is poisoned")
	var mage := _pc("Mage")
	mage.doom_counter = 3
	if antidote:
		cleric.inventory["antidote"] = 1
	return [fighter, mage, cleric]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_the_doomed_get_the_esuna_and_the_antidote_cures_the_poison() -> void:
	var p := _party(true)
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_eq(int(p[1].doom_counter), 0, "the Mage's doom is lifted: " + str(r.get("text", "")))
	assert_false(p[0].has_status("poison"), "the Antidote cured the Fighter: " + str(r.get("text", "")))


## No Antidote: the one Esuna still goes to the doom, which kills, and the poison is what is left.
func test_without_an_antidote_the_doom_still_goes_first() -> void:
	var p := _party(false)
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_eq(int(p[1].doom_counter), 0, "the Mage's doom is lifted: " + str(r.get("text", "")))
	assert_true(p[0].has_status("poison"), "the poison is left: " + str(r.get("text", "")))
