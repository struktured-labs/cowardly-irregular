extends GutTest

## #525: with a fighter down, a cleric at full MP who knows Cure but not yet Raise, and no Phoenix Down, Auto-Heal
## could do nothing and said "Not enough MP, and no usable items, to help anyone." MP was never the problem: no one
## knows a revival spell. The refusal now says that and names who is down.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(cleric_mp: int, knows_raise: bool) -> Array:
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("cure")
	if knows_raise:
		cleric.learned_abilities.append("raise")
	assert_eq(cleric.get_known_abilities().has("raise"), knows_raise, "PRECONDITION: Raise is known only when given")
	fighter.current_hp = 0
	fighter.is_alive = false
	return [cleric, fighter]


func test_no_reviver_and_no_feather_says_so() -> void:
	var p := _party(100, false)
	var r := AutoHeal.run(p)
	assert_false(r["ok"])
	assert_false((p[1] as Combatant).is_alive, "nothing happened")
	assert_string_contains(str(r["text"]), "Nobody knows a revival spell")
	assert_string_contains(str(r["text"]), "Fighter")
	assert_false(str(r["text"]).contains("MP"), "MP is not the problem: " + str(r["text"]))


## CONTROL: a cleric who knows Raise but has no MP for it is out of MP: the old wording stands.
func test_a_reviver_without_mp_keeps_the_mp_wording() -> void:
	var r := AutoHeal.run(_party(0, true))
	assert_false(r["ok"])
	assert_false(str(r["text"]).contains("Nobody knows"), str(r["text"]))
	assert_string_contains(str(r["text"]), "MP")


## CONTROL: a Phoenix Down in the bag revives the fighter, so the refusal is only for when nothing can.
func test_a_feather_revives_the_fighter() -> void:
	var p := _party(100, false)
	(p[0] as Combatant).inventory["phoenix_down"] = 1
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_true((p[1] as Combatant).is_alive, str(r["text"]))
