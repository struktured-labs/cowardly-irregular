extends GutTest

## #525: the cleric's only healing spell was Crystal Heal, which heals the caster alone. With the rogue cured by an
## Antidote and the fighter left hurt, the leftover line said "Out of MP and items" though the cleric had full MP.
## It now says the spell does not reach, as the refusal already does.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(spell: String, cleric_mp: int, cleric_hurt: bool, antidote: bool) -> Array:
	var fighter := _pc("Fighter", "fighter", 100)
	var rogue := _pc("Rogue", "rogue", 100)
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	fighter.current_hp = 500
	if antidote:
		rogue.add_status("poison")
		rogue.inventory["antidote"] = 1
	if cleric_hurt:
		cleric.current_hp = 900
	cleric.learned_abilities.append(spell)
	return [fighter, rogue, cleric]


func _assert_reach(r: Dictionary, p: Array) -> void:
	assert_true(r["ok"], "PRECONDITION: something was done: " + str(r["text"]))
	assert_eq((p[0] as Combatant).current_hp, 500, "PRECONDITION: the fighter stays hurt")
	assert_string_contains(str(r["text"]), "No one's healing spell reaches who is hurt")
	assert_false(str(r["text"]).contains("Out of MP"), "the cleric has MP: " + str(r["text"]))
	var last := str((r["lines"] as Array).back())
	assert_string_contains(last, "No one's healing spell reaches who is hurt")
	assert_string_contains(last, "1 still hurt")


func test_an_antidote_then_a_self_only_heal_names_reach() -> void:
	var p := _party("crystal_heal", 100, false, true)
	var r := AutoHeal.run(p)
	assert_false((p[1] as Combatant).has_status("poison"), "PRECONDITION: the Antidote cured the rogue")
	_assert_reach(r, p)


func test_a_self_heal_then_a_hurt_ally_names_reach() -> void:
	var p := _party("crystal_heal", 100, true, false)
	var r := AutoHeal.run(p)
	assert_eq((p[2] as Combatant).current_hp, 1000, "PRECONDITION: Crystal Heal topped the cleric off: " + str(r["text"]))
	_assert_reach(r, p)


## The refusal arm: with nothing else to do, the old refusal already names reach.
func test_nothing_else_to_do_refuses_on_reach() -> void:
	var r := AutoHeal.run(_party("crystal_heal", 100, false, false))
	assert_false(r["ok"], str(r["text"]))
	assert_eq(str(r["text"]), "No one's healing spell reaches who is hurt.")


## CONTROL: a Cure that reaches everyone but has no MP behind it: MP is why, as before.
func test_a_reaching_spell_out_of_mp_keeps_the_old_wording() -> void:
	var r := AutoHeal.run(_party("cure", 0, false, true))
	assert_true(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "Out of MP and items, 1 still hurt")
	assert_false(str(r["text"]).contains("reaches"), str(r["text"]))
