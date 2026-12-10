extends GutTest

## #525 cure stage: the bag's cure items went to the ailing in party order. With one Echo Herbs, a silenced fighter
## ahead of a silenced cleric took it, and the cleric's MP healed no one. A cure item now goes first to a silenced
## member who, speaking again, can heal another.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_mp = mp
	c.current_hp = 500
	return c


## Both hurt and silenced, one Echo Herbs in the fighter's bag, the cleric with MP for a few Cures.
func _party() -> Array:
	var fighter := _pc("Fighter", 0)
	fighter.add_status("silence")
	fighter.inventory["echo_herbs"] = 1
	var cleric := _pc("Cleric", 0)
	cleric.learned_abilities.append("cure")
	var cost := int(JobSystem.get_ability_mp_cost(cleric, "cure"))
	assert_gt(cost, 0, "PRECONDITION: Cure costs MP")
	cleric.current_mp = cost * 3
	cleric.add_status("silence")
	assert_true(fighter.has_status("silence") and cleric.has_status("silence"), "PRECONDITION: both are silenced")
	return [fighter, cleric]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_the_one_echo_herb_frees_the_cleric_who_heals() -> void:
	var p := _party()
	var mp0 := int(p[1].current_mp)
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[1].has_status("silence"), "the cleric speaks again: " + str(r.get("text", "")))
	assert_lt(int(p[1].current_mp), mp0, "and her MP heals: " + str(r.get("text", "")))
	assert_eq(int(p[0].inventory.get("echo_herbs", 0)), 0, "the Echo Herbs was spent")


## CONTROL: a silenced cleric without the MP for Cure has no claim; the fighter, first in line, gets the herb as before.
func test_a_cleric_without_the_mp_does_not_jump_the_line() -> void:
	var p := _party()
	p[1].current_mp = 0
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[0].has_status("silence"), "the fighter gets the herb: " + str(r.get("text", "")))
	assert_true(p[1].has_status("silence"), "and the cleric, who could heal no one, stays silenced")
