extends GutTest

## #525: nobody knew a healing spell, and the cleric's only cleansing spell was Garbage Collect (self-only). An
## Antidote cured the rogue; the fighter stayed hurt and the blind mage stayed blind. The leftover said "Out of MP and
## items, and nobody knows a healing spell", blaming MP for the mage. It now names the cleanse's reach first.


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
	assert_true((p[3] as Combatant).has_status("blind"), "PRECONDITION: the mage stays blind")
	var last := str((r["lines"] as Array).back())
	assert_true(str(r["text"]).ends_with(last.replace(": ", "; ") + "."), "the toast and the text agree: " + str(r["text"]) + " | " + last)
	return last


func test_reach_and_no_healer() -> void:
	var t := _leftover(_party(["garbage_collect"], 100, true))
	assert_eq(t, "No one's cleansing spell reaches who is ailing, and nobody knows a healing or revival spell: 1 still down, 1 still hurt, 1 still ailing")


func test_reach_a_reviver_short_of_mp_and_no_healer() -> void:
	var t := _leftover(_party(["garbage_collect", "raise"], 10, true))
	assert_eq(t, "No one's cleansing spell reaches who is ailing, out of MP and items for the rest, and nobody knows a healing spell: 1 still down, 1 still hurt, 1 still ailing")


## CONTROL: an Esuna that reaches but lacks MP: MP is why the mage is left, and reach is not named.
func test_a_reaching_cleanse_short_of_mp_keeps_the_mp_wording() -> void:
	var t := _leftover(_party(["esuna", "raise"], 5, true))
	assert_eq(t, "Out of MP and items, and nobody knows a healing spell: 1 still down, 1 still hurt, 1 still ailing")


## CONTROL: a Cure that reaches beside the self-only cleanse keeps the earlier wording.
func test_a_reaching_heal_beside_a_self_only_cleanse() -> void:
	var t := _leftover(_party(["cure", "garbage_collect", "raise"], 5, true))
	assert_eq(t, "No one's cleansing spell reaches who is ailing, and out of MP and items for the rest: 1 still down, 1 still hurt, 1 still ailing")
