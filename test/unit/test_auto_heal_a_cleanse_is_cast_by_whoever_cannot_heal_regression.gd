extends GutTest

## #525 cure stage: the cleanse caster was picked by MP fraction alone. With Ann (Esuna only) and a Cleric (Esuna and
## Cure) both able to cleanse, the Cleric cast Esuna with the MP her Cure needed, and Ann's MP was left unspent.
## A cleanse now goes first to someone who cannot heal, while anyone is hurt.


func _pc(cname: String, max_mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": max_mp, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_hp = 1000
	return c


## Ann holds a smaller share of her MP than the Cleric, so a fraction-only pick hands the Esuna to the Cleric.
func _party() -> Array:
	var cleric := _pc("Cleric", 100)
	cleric.learned_abilities.append("esuna")
	cleric.learned_abilities.append("cure")
	var ann := _pc("Ann", 400)
	ann.learned_abilities.append("esuna")
	var esuna := int(JobSystem.get_ability_mp_cost(ann, "esuna"))
	assert_gt(esuna, 0, "PRECONDITION: Esuna costs MP")
	assert_eq(int(JobSystem.get_ability_mp_cost(cleric, "esuna")), esuna, "PRECONDITION: both pay the same for Esuna")
	cleric.current_mp = esuna
	ann.current_mp = esuna
	var fighter := _pc("Fighter", 0)
	fighter.current_hp = 500
	fighter.add_status("poison")
	assert_gt(float(cleric.current_mp) / cleric.max_mp, float(ann.current_mp) / ann.max_mp, "PRECONDITION: the Cleric holds the larger MP share")
	return [cleric, ann, fighter]


## Behind a helper so a broken AutoHeal returns {} and the report assert reds, instead of aborting after the preconditions.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_ann_cleanses_and_the_cleric_heals() -> void:
	var p := _party()
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[2].has_status("poison"), "the fighter is cured: " + str(r.get("text", "")))
	assert_eq(int(p[1].current_mp), 0, "Ann's MP paid for the Esuna: " + str(r.get("text", "")))
	assert_gt(int(p[2].current_hp), 500, "and the Cleric's MP healed the fighter: " + str(r.get("text", "")))


## CONTROL: with nobody hurt, MP for Cure is worth nothing, and the larger MP share casts the Esuna as before.
func test_with_nobody_hurt_the_larger_share_still_cleanses() -> void:
	var p := _party()
	p[2].current_hp = 1000
	var r := _run(p)
	assert_true(r.has("text"), "AutoHeal.run returned a report")
	assert_false(p[2].has_status("poison"), "the fighter is cured: " + str(r.get("text", "")))
	assert_eq(int(p[0].current_mp), 0, "the Cleric, holding the larger share, cast it: " + str(r.get("text", "")))
	assert_eq(int(p[1].current_mp), int(JobSystem.get_ability_mp_cost(p[1], "esuna")), "and Ann kept hers")
