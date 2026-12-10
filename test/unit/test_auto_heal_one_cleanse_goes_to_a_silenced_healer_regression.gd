extends GutTest

## #525 cure stage: the cleanse pass cured the ailing in party order. With MP for one Esuna, a silenced fighter ahead
## of a silenced cleric took it, and the cleric's MP healed no one. A cleanse now goes first to a silenced member who,
## speaking again, can heal the hurt.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_mp = mp
	c.current_hp = 500
	return c


## Ann with MP for exactly one Esuna; a silenced fighter ahead of a silenced cleric with MP for a few Cures; all hurt.
func _party() -> Array:
	var ann := _pc("Ann", 0)
	ann.learned_abilities.append("esuna")
	var cost := int(JobSystem.get_ability_mp_cost(ann, "esuna"))
	assert_gt(cost, 0, "PRECONDITION: Esuna costs MP")
	ann.current_mp = cost
	var fighter := _pc("Fighter", 0)
	fighter.add_status("silence")
	var cleric := _pc("Cleric", 0)
	cleric.learned_abilities.append("cure")
	cleric.current_mp = int(JobSystem.get_ability_mp_cost(cleric, "cure")) * 3
	cleric.add_status("silence")
	assert_true(fighter.has_status("silence") and cleric.has_status("silence"), "PRECONDITION: both are silenced")
	return [ann, fighter, cleric]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_the_one_cleanse_frees_the_cleric_who_heals() -> void:
	var p := _party()
	var mp0 := int(p[2].current_mp)
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[2].has_status("silence"), "the cleric speaks again: " + str(r.get("text", "")))
	assert_lt(int(p[2].current_mp), mp0, "and her MP heals: " + str(r.get("text", "")))
	assert_eq(int(p[0].current_mp), 0, "Ann's MP paid for the one Esuna")


## CONTROL: with no one hurt, the cleric's Cure helps no one; the fighter, first in line, is cleansed as before.
func test_with_no_one_hurt_the_cleric_does_not_jump_the_line() -> void:
	var p := _party()
	for m in p:
		m.current_hp = m.max_hp
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[1].has_status("silence"), "the fighter is cleansed: " + str(r.get("text", "")))
	assert_true(p[2].has_status("silence"), "and the cleric, with no one to heal, stays silenced")
