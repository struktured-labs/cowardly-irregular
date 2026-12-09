extends GutTest

## #525 cure stage: the cleanse pass cured the ailing in party order. With MP for one Esuna, a poisoned fighter ahead
## of a silenced cleric took it, and the cleric's own MP never cured anyone: one cured where two could be. A cleanse
## now goes first to a silenced member who, speaking again, can cleanse another.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_mp = mp
	return c


## A caster with MP for exactly one Esuna, a poisoned fighter ahead of a silenced cleric with MP for one more.
func _party() -> Array:
	var ann := _pc("Ann", 0)
	ann.learned_abilities.append("esuna")
	var cost := int(JobSystem.get_ability_mp_cost(ann, "esuna"))
	assert_gt(cost, 0, "PRECONDITION: Esuna costs MP")
	ann.current_mp = cost
	var fighter := _pc("Fighter", 0)
	fighter.add_status("poison")
	var cleric := _pc("Cleric", cost)
	cleric.learned_abilities.append("esuna")
	cleric.add_status("silence")
	assert_true(fighter.has_status("poison") and cleric.has_status("silence"), "PRECONDITION: both are ailing")
	return [ann, fighter, cleric]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_the_one_cleanse_frees_the_cleric_who_cures_the_fighter() -> void:
	var p := _party()
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(r.get("ok", false), str(r.get("text", "")))
	assert_false(p[2].has_status("silence"), "the cleric speaks again: " + str(r.get("text", "")))
	assert_false(p[1].has_status("poison"), "and cures the fighter: " + str(r.get("text", "")))
	assert_eq(int(p[0].current_mp), 0, "Ann's MP paid for one Esuna")
	assert_eq(int(p[2].current_mp), 0, "the cleric's MP paid for the other")


## CONTROL: a silenced cleric without the MP for Esuna has no claim; the fighter, first in line, is cured as before.
func test_a_cleric_without_the_mp_does_not_jump_the_line() -> void:
	var p := _party()
	p[2].current_mp = 0
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[1].has_status("poison"), "the fighter is cured: " + str(r.get("text", "")))
	assert_true(p[2].has_status("silence"), "and the cleric, who could cure no one, stays silenced")
