extends GutTest

## #525: the cleric's only healing spell was Crystal Heal (self-only) with full MP, the fighter hurt and the bard
## down. The refusal said "Not enough MP, and no usable items, to help anyone." It now names reach, then the rest.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(spells: Array, cleric_mp: int, bard_down: bool, rogue_poisoned: bool) -> Array:
	var fighter := _pc("Fighter", 100)
	var rogue := _pc("Rogue", 100)
	var bard := _pc("Bard", 100)
	var cleric := _pc("Cleric", cleric_mp)
	fighter.current_hp = 500
	if bard_down:
		bard.current_hp = 0
		bard.is_alive = false
	if rogue_poisoned:
		rogue.add_status("poison")
	for s in spells:
		cleric.learned_abilities.append(s)
	return [fighter, rogue, bard, cleric]


func _refused(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_false(r["ok"], "PRECONDITION: nothing could be done: " + str(r["text"]))
	return str(r["text"])


func test_a_self_only_heal_and_no_reviver_names_reach_and_the_missing_spell() -> void:
	var t := _refused(_party(["crystal_heal"], 100, true, false))
	assert_eq(t, "No one's healing spell reaches who is hurt; nobody knows a revival spell for Bard.")


func test_a_self_only_heal_and_no_cleanser_names_reach_and_the_missing_spell() -> void:
	var t := _refused(_party(["crystal_heal"], 100, false, true))
	assert_eq(t, "No one's healing spell reaches who is hurt; nobody knows a cleansing spell to cure Rogue (poison).")


func test_a_self_only_heal_and_a_reviver_short_of_mp_names_reach_then_mp() -> void:
	var t := _refused(_party(["crystal_heal", "raise"], 0, true, false))
	assert_eq(t, "No one's healing spell reaches who is hurt; not enough MP to revive Bard.")


## CONTROL: a Cure that reaches but has no MP: MP is why, and reach is not named.
func test_a_reaching_heal_out_of_mp_keeps_the_mp_wording() -> void:
	var t := _refused(_party(["cure"], 0, true, false))
	assert_eq(t, "Not enough MP to heal anyone, and nobody knows a revival spell for Bard.")
