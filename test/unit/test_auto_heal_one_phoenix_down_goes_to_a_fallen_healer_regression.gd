extends GutTest

## #525 revive stage, item fallback: with one Phoenix Down, two down and no one standing who can raise, the item went
## to whoever came first in the party. A fighter ahead of a fallen cleric took it, and the cleric's MP (death keeps it)
## healed no one. The revive items now follow the same order as the spell: revivers, then healers and cleansers.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _down(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


## Ann, hurt, no MP, one Phoenix Down; a fighter down ahead of a cleric down who knows Cure and has MP for it.
func _party() -> Array:
	var ann := _pc("Ann", 0)
	ann.current_hp = 500
	ann.inventory["phoenix_down"] = 1
	var fighter := _pc("Fighter", 0)
	var cleric := _pc("Cleric", 0)
	cleric.learned_abilities.append("cure")
	cleric.current_mp = 3 * int(JobSystem.get_ability_mp_cost(cleric, "cure"))
	assert_gt(cleric.current_mp, 0, "PRECONDITION: Cure costs MP")
	_down(fighter)
	_down(cleric)
	return [ann, fighter, cleric]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_the_one_phoenix_down_goes_to_the_cleric_whose_mp_heals() -> void:
	var p := _party()
	var mp0 := int(p[2].current_mp)
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[2].is_alive, "the cleric stands up: " + str(r.get("text", "")))
	assert_lt(int(p[2].current_mp), mp0, "and her MP goes to healing: " + str(r.get("text", "")))
	assert_eq(int(p[0].inventory.get("phoenix_down", 0)), 0, "the one Phoenix Down was spent")


## CONTROL: a fallen cleric without MP heals no one and has no claim; the fighter, first in line, is raised as before.
func test_a_cleric_without_the_mp_does_not_jump_the_line() -> void:
	var p := _party()
	p[2].current_mp = 0
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[1].is_alive, "the fighter is raised: " + str(r.get("text", "")))
	assert_false(p[2].is_alive, "and the cleric, who could help no one, is left down")
