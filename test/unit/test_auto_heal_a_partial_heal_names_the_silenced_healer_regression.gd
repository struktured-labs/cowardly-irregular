extends GutTest

## #525: when Auto-Heal did part of the job (an Antidote for the fighter) but the cleric, at full MP with Cure, was
## silenced with nothing to cure it, the leftover line said "Out of MP and items: 1 still hurt". MP was never the
## problem. The leftover line now names the silence, as the full refusal already does.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(cleric_silenced: bool, cleric_mp: int) -> Array:
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("cure")
	if cleric_silenced:
		cleric.add_status("silence")
	fighter.current_hp = 400
	fighter.add_status("poison")
	fighter.inventory["antidote"] = 1
	return [cleric, fighter]


func test_the_leftover_line_names_the_silenced_cleric() -> void:
	var p := _party(true, 100)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "the Antidote was used: " + str(r["text"]))
	assert_false((p[1] as Combatant).has_status("poison"), "PRECONDITION: something was done")
	assert_eq((p[1] as Combatant).current_hp, 400, "PRECONDITION: nobody healed the fighter")
	assert_string_contains(str(r["text"]), "Cleric is silenced")
	assert_false(str(r["text"]).contains("Out of MP"), "MP is not the problem: " + str(r["text"]))
	var last := str((r["lines"] as Array).back())
	assert_string_contains(last, "Cleric is silenced")
	assert_string_contains(last, "1 still hurt")


## CONTROL: the same cleric at 0 MP and silenced is out of MP: the old wording stands.
func test_a_silenced_cleric_without_mp_keeps_the_old_wording() -> void:
	var r := AutoHeal.run(_party(true, 0))
	assert_true(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "Out of MP and items")
	assert_false(str(r["text"]).contains("silenced"), str(r["text"]))


## CONTROL: an unsilenced cleric casts Cure, and nobody is blamed for silence.
func test_an_unsilenced_cleric_heals_and_is_not_blamed() -> void:
	var p := _party(false, 100)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_gt((p[1] as Combatant).current_hp, 400, str(r["text"]))
	assert_false(str(r["text"]).contains("silenced"), str(r["text"]))
