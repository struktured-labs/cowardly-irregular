extends GutTest

## #525 revive stage: the Raise caster was picked by MP fraction alone. With Ann (Raise only) and a Cleric (Raise and
## Cure) both able to raise, the Cleric spent the MP her Cure needed on the fighter she then could not heal, and Ann's
## MP was left unspent. A revival now goes first to someone who cannot heal: the raised always stand up hurt.


func _pc(cname: String, max_mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": max_mp, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_hp = 1000
	return c


## Ann holds a smaller share of her MP than the Cleric, so a fraction-only pick hands the Raise to the Cleric.
func _party() -> Array:
	var cleric := _pc("Cleric", 100)
	cleric.learned_abilities.append("raise")
	cleric.learned_abilities.append("cure")
	var ann := _pc("Ann", 400)
	ann.learned_abilities.append("raise")
	var raise := int(JobSystem.get_ability_mp_cost(ann, "raise"))
	assert_gt(raise, 0, "PRECONDITION: Raise costs MP")
	assert_eq(int(JobSystem.get_ability_mp_cost(cleric, "raise")), raise, "PRECONDITION: both pay the same for Raise")
	cleric.current_mp = raise
	ann.current_mp = raise
	var fighter := _pc("Fighter", 0)
	fighter.current_hp = 0
	fighter.is_alive = false
	assert_gt(float(cleric.current_mp) / cleric.max_mp, float(ann.current_mp) / ann.max_mp, "PRECONDITION: the Cleric holds the larger MP share")
	return [cleric, ann, fighter]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_ann_raises_and_the_cleric_heals() -> void:
	var p := _party()
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[2].is_alive, "the fighter is up: " + str(r.get("text", "")))
	assert_eq(int(p[1].current_mp), 0, "Ann's MP paid for the Raise: " + str(r.get("text", "")))
	assert_gt(int(p[2].current_hp), int(p[2].max_hp) / 2, "and the Cleric's Cure took the fighter past what Raise leaves: " + str(r.get("text", "")))


## CONTROL: Ann without the MP for Raise has no claim; the Cleric raises the fighter as before.
func test_without_anns_mp_the_cleric_still_raises() -> void:
	var p := _party()
	p[1].current_mp = 0
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_true(p[2].is_alive, "the fighter is up: " + str(r.get("text", "")))
	assert_eq(int(p[0].current_mp), 0, "the Cleric's MP paid for it: " + str(r.get("text", "")))
