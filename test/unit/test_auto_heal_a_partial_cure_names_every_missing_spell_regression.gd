extends GutTest

## #525: an Antidote cured the poisoned rogue, but the fighter stayed hurt and blind with nobody who knew a healing
## or cleansing spell, and the leftover line said "Out of MP and items, 1 still hurt, 1 still ailing". It now names
## both missing spells, as the single-need leftover lines already do.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(with_cleric: bool) -> Array:
	var fighter := _pc("Fighter", "fighter", 100)
	var rogue := _pc("Rogue", "rogue", 100)
	fighter.current_hp = 500
	fighter.add_status("blind")
	rogue.add_status("poison")
	rogue.inventory["antidote"] = 1
	var p: Array = [fighter, rogue]
	if with_cleric:
		var cleric := _pc("Cleric", "cleric", 0)
		cleric.learned_abilities.append("cure")
		cleric.learned_abilities.append("esuna")
		p.append(cleric)
	return p


func test_the_leftover_line_names_both_missing_spells() -> void:
	var p := _party(false)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_false((p[1] as Combatant).has_status("poison"), "PRECONDITION: the Antidote cured the rogue: " + str(r["text"]))
	assert_true((p[0] as Combatant).has_status("blind"), "PRECONDITION: the fighter stays blind")
	assert_eq((p[0] as Combatant).current_hp, 500, "PRECONDITION: the fighter stays hurt")
	assert_string_contains(str(r["text"]), "Nobody knows a healing or cleansing spell")
	assert_false(str(r["text"]).contains("Out of MP"), "MP is not the problem: " + str(r["text"]))
	var last := str((r["lines"] as Array).back())
	assert_string_contains(last, "Nobody knows a healing or cleansing spell")
	assert_string_contains(last, "1 still hurt")
	assert_string_contains(last, "1 still ailing")


## CONTROL: a cleric who knows Cure and Esuna but has no MP is out of MP: the old wording stands.
func test_a_healer_out_of_mp_keeps_the_old_wording() -> void:
	var p := _party(true)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "the Antidote cured the rogue: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "Out of MP and items")
	assert_false(str(r["text"]).contains("Nobody knows"), str(r["text"]))
