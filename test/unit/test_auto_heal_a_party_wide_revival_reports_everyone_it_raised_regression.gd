extends GutTest

## #525 revive stage: _cast_for aims a party-wide revival at the whole party, but only its aimed target was
## recorded as revived. Everyone else that one cast stood up was read later as "healed +N" from 0 HP.

const MASS := "test_mass_raise_525"


func before_each() -> void:
	JobSystem.abilities[MASS] = {"id": MASS, "name": "Mass Raise", "type": "revival", "target_type": "all_dead_allies",
		"mp_cost": 30, "revive_percentage": 50}


func after_each() -> void:
	JobSystem.abilities.erase(MASS)


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _down(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


func test_one_mass_revival_lists_every_member_it_raised() -> void:
	var cleric := _pc("Cleric", "cleric", 100)
	cleric.learned_abilities.append(MASS)
	var mage := _pc("Mage", "mage", 0)
	var fighter := _pc("Fighter", "fighter", 0)
	_down(mage)
	_down(fighter)
	assert_eq(FieldCast.target_mode(JobSystem.get_ability(MASS)), "all", "PRECONDITION: the planted spell is party-wide")
	var r := AutoHeal.run([cleric, mage, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_true(mage.is_alive and fighter.is_alive, "one cast stands both up")
	assert_eq(cleric.current_mp, 100 - int(JobSystem.get_ability_mp_cost(cleric, MASS)), "and it was ONE cast")
	assert_has(r["revived"], "Mage")
	assert_has(r["revived"], "Fighter")
	assert_false((r["healed"] as Dictionary).has("Mage"), "a raised member is not reported as healed from 0 HP")
	assert_false((r["healed"] as Dictionary).has("Fighter"), "a raised member is not reported as healed from 0 HP")
	assert_string_contains(str(r["text"]), "revived")
	assert_false(str(r["text"]).contains("Mage +") or str(r["text"]).contains("Fighter +"), str(r["text"]))


## CONTROL: a single-target Raise still lists both fallen, one cast each, as before.
func test_single_raise_still_lists_both() -> void:
	var cleric := _pc("Cleric", "cleric", 100)
	cleric.learned_abilities.append("raise")
	var mage := _pc("Mage", "mage", 0)
	var fighter := _pc("Fighter", "fighter", 0)
	_down(mage)
	_down(fighter)
	var r := AutoHeal.run([cleric, mage, fighter])
	assert_true(mage.is_alive and fighter.is_alive, str(r["text"]))
	assert_has(r["revived"], "Mage")
	assert_has(r["revived"], "Fighter")
	assert_false((r["healed"] as Dictionary).has("Mage"))
	assert_false((r["healed"] as Dictionary).has("Fighter"))
