extends GutTest

## #525: the cleric's only healing spell was Crystal Heal (self-only) with full MP. An Antidote cured the rogue; the
## fighter stayed hurt and the bard stayed down. The leftover line said "Out of MP and items, and nobody knows a
## revival spell", blaming MP for the wound. It now names reach first, then what MP or a missing spell leaves.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(spells: Array, cleric_mp: int, mage_blind: bool) -> Array:
	var fighter := _pc("Fighter", 100)
	var rogue := _pc("Rogue", 100)
	var bard := _pc("Bard", 100)
	var mage := _pc("Mage", 100)
	var cleric := _pc("Cleric", cleric_mp)
	fighter.current_hp = 500
	rogue.add_status("poison")
	rogue.inventory["antidote"] = 1
	bard.current_hp = 0
	bard.is_alive = false
	if mage_blind:
		mage.add_status("blind")
	for s in spells:
		cleric.learned_abilities.append(s)
	return [fighter, rogue, bard, mage, cleric]


func _leftover(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "PRECONDITION: the Antidote was used: " + str(r["text"]))
	assert_false((p[1] as Combatant).has_status("poison"), "PRECONDITION: the rogue is cured")
	assert_eq((p[0] as Combatant).current_hp, 500, "PRECONDITION: the fighter stays hurt")
	var last := str((r["lines"] as Array).back())
	assert_true(str(r["text"]).ends_with(last.replace(": ", "; ") + "."), "the toast and the text agree: " + str(r["text"]) + " | " + last)
	return last


func test_reach_and_no_reviver() -> void:
	var t := _leftover(_party(["crystal_heal"], 100, false))
	assert_eq(t, "No one's healing spell reaches who is hurt, and nobody knows a revival spell: 1 still down, 1 still hurt")


func test_reach_and_a_reviver_short_of_mp() -> void:
	var t := _leftover(_party(["crystal_heal", "raise"], 10, false))
	assert_eq(t, "No one's healing spell reaches who is hurt, and out of MP and items for the rest: 1 still down, 1 still hurt")


func test_reach_a_reviver_short_of_mp_and_no_cleanser() -> void:
	var t := _leftover(_party(["crystal_heal", "raise"], 10, true))
	assert_eq(t, "No one's healing spell reaches who is hurt, out of MP and items for the rest, and nobody knows a cleansing spell: 1 still down, 1 still hurt, 1 still ailing")


## CONTROL: a Cure that reaches but has no MP: MP is why, and reach is not named.
func test_a_reaching_heal_out_of_mp_keeps_the_mp_wording() -> void:
	var t := _leftover(_party(["cure"], 0, false))
	assert_eq(t, "Out of MP and items, and nobody knows a revival spell: 1 still down, 1 still hurt")
