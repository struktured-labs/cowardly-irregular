extends GutTest

## #525 revive stage: with MP for one Raise, two down and no reviver among them, the spell went to whoever came first
## in the party. A fighter ahead of a fallen cleric took it, and the cleric's MP (death keeps it) healed no one. A Raise
## now goes first to a fallen member who, standing, can heal or cleanse someone else.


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


## Ann, hurt, with MP for exactly one Raise; a fighter down ahead of a cleric down who knows Cure and has MP for it.
func _party() -> Array:
	var ann := _pc("Ann", 0)
	ann.learned_abilities.append("raise")
	var cost := int(JobSystem.get_ability_mp_cost(ann, "raise"))
	assert_gt(cost, 0, "PRECONDITION: Raise costs MP")
	ann.current_mp = cost
	ann.current_hp = 500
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


func test_the_one_raise_goes_to_the_cleric_who_heals_ann() -> void:
	var p := _party()
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[2].is_alive, "the cleric stands up: " + str(r.get("text", "")))
	assert_gt(int(p[0].current_hp), 500, "and heals Ann: " + str(r.get("text", "")))
	assert_eq(int(p[0].current_mp), 0, "Ann's MP paid for the one Raise")


## CONTROL: a fallen cleric without MP heals no one and has no claim; the fighter, first in line, is raised as before.
func test_a_cleric_without_the_mp_does_not_jump_the_line() -> void:
	var p := _party()
	p[2].current_mp = 0
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[1].is_alive, "the fighter is raised: " + str(r.get("text", "")))
	assert_false(p[2].is_alive, "and the cleric, who could help no one, is left down")
