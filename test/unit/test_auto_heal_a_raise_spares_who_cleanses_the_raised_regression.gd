extends GutTest

## #525 revive stage: a fallen member keeps their ailments. The Raise spare check counted only the living ailing, so
## Ann (Raise and Esuna, MP for one) raised a poisoned fighter and the poison stayed, though the Cleric (Raise and
## Cure) had MP for the Raise. Whoever could cleanse the one being raised is no longer the spare caster either.


func _pc(cname: String, max_mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": max_mp, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_hp = 1000
	return c


## The Cleric has MP for Raise and more; Ann has exactly the Raise cost, which covers Esuna instead.
func _party() -> Array:
	var cleric := _pc("Cleric", 100)
	cleric.learned_abilities.append("raise")
	cleric.learned_abilities.append("cure")
	var ann := _pc("Ann", 400)
	ann.learned_abilities.append("raise")
	ann.learned_abilities.append("esuna")
	var raise := int(JobSystem.get_ability_mp_cost(ann, "raise"))
	var esuna := int(JobSystem.get_ability_mp_cost(ann, "esuna"))
	assert_gt(esuna, 0, "PRECONDITION: Esuna costs MP")
	assert_gte(raise, esuna, "PRECONDITION: Ann's MP covers one Esuna")
	cleric.current_mp = 100
	ann.current_mp = raise
	var fighter := _pc("Fighter", 0)
	fighter.current_hp = 0
	fighter.is_alive = false
	fighter.add_status("poison")
	assert_true(fighter.has_status("poison"), "PRECONDITION: the fallen fighter is poisoned")
	return [cleric, ann, fighter]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_the_cleric_raises_and_ann_cleanses() -> void:
	var p := _party()
	var raise := int(JobSystem.get_ability_mp_cost(p[1], "raise"))
	var esuna := int(JobSystem.get_ability_mp_cost(p[1], "esuna"))
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[2].is_alive, "the fighter is up: " + str(r.get("text", "")))
	assert_false(p[2].has_status("poison"), "the fighter is cured: " + str(r.get("text", "")))
	assert_eq(int(p[1].current_mp), raise - esuna, "Ann's MP went to Esuna, not Raise: " + str(r.get("text", "")))


## CONTROL: a fallen fighter clear of ailments needs no Esuna, so Ann is the spare and raises as before.
func test_a_clear_fighter_is_raised_by_ann() -> void:
	var p := _party()
	p[2].remove_status("poison")
	assert_false(p[2].has_status("poison"), "PRECONDITION: the fighter is clear")
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[2].is_alive, "the fighter is up: " + str(r.get("text", "")))
	assert_eq(int(p[1].current_mp), 0, "Ann's MP paid for the Raise: " + str(r.get("text", "")))
