extends GutTest

## #525 revive stage: the spell pass raised the fallen in party order. With MP for one Raise and two down, a fighter
## ahead of a fallen cleric took it, and the cleric's own MP (death keeps it) never raised anyone: one stood up where
## two could. A Raise now goes first to whoever, once standing, can raise another.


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


## A living caster with MP for exactly one Raise, a fighter down ahead of a cleric down with MP for one more.
func _party() -> Array:
	var ann := _pc("Ann", 0)
	ann.learned_abilities.append("raise")
	var cost := int(JobSystem.get_ability_mp_cost(ann, "raise"))
	assert_gt(cost, 0, "PRECONDITION: Raise costs MP")
	ann.current_mp = cost
	var fighter := _pc("Fighter", 0)
	var cleric := _pc("Cleric", cost)
	cleric.learned_abilities.append("raise")
	_down(fighter)
	_down(cleric)
	return [ann, fighter, cleric]


func test_the_one_raise_goes_to_the_cleric_who_raises_the_fighter() -> void:
	var p := _party()
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_true(p[2].is_alive, "the cleric stands up: " + str(r["text"]))
	assert_true(p[1].is_alive, "and raises the fighter: " + str(r["text"]))
	assert_eq(int(p[0].current_mp), 0, "Ann's MP paid for one Raise")
	assert_eq(int(p[2].current_mp), 0, "the cleric's MP paid for the other")


## A silenced cleric is raised first too: their silence is lifted next round (an Echo Herbs here), then they raise.
func test_a_silenced_cleric_is_raised_cured_and_raises_the_fighter() -> void:
	var p := _party()
	p[2].add_status("silence")
	assert_true(p[2].has_status("silence"), "PRECONDITION: silence survives death")
	p[0].inventory["echo_herbs"] = 1
	var r := AutoHeal.run(p)
	assert_true(p[2].is_alive and not p[2].has_status("silence"), "the cleric stands and speaks: " + str(r["text"]))
	assert_true(p[1].is_alive, "and raises the fighter: " + str(r["text"]))
	assert_eq(int(p[0].inventory.get("echo_herbs", 0)), 0, "one Echo Herbs spent on the cleric")


## CONTROL: a fallen cleric without the MP for a Raise has no claim; the fighter, first in line, is raised as before.
func test_a_cleric_without_the_mp_does_not_jump_the_line() -> void:
	var p := _party()
	p[2].current_mp = 0
	var r := AutoHeal.run(p)
	assert_true(p[1].is_alive, "the fighter is raised: " + str(r["text"]))
	assert_false(p[2].is_alive, "and the cleric, who could not raise anyone, is left down")
