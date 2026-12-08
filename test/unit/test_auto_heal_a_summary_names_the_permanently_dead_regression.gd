extends GutTest

## #525: with nothing to do, Auto-Heal names who can't be brought back. Once it did something, or refused for want
## of MP, a permakilled member went unmentioned, so "Not enough MP to heal anyone" read as if MP was why they stayed down.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(fighter_hp: int, potion: bool, gone: bool) -> Array:
	var cleric := _pc("Cleric", 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", 0)
	fighter.current_hp = fighter_hp
	if potion:
		fighter.inventory["potion"] = 1
	var rogue := _pc("Rogue", 0)
	if gone:
		rogue.current_hp = 0
		rogue.is_alive = false
		rogue.status_effects.append("permakilled")
		assert_false(rogue.can_be_revived(), "PRECONDITION: permakilled can't be revived")
	return [cleric, fighter, rogue]


func test_a_summary_names_the_permanently_dead() -> void:
	var r := AutoHeal.run(_party(990, true, true))
	assert_true(r["ok"], "the Potion was used: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "Rogue can't be brought back.")
	assert_true((r["lines"] as Array).has("Rogue can't be brought back"), "the readout names them: " + str(r["lines"]))


## The leftover line stays last, since the toast stack always keeps the last line.
func test_the_leftover_line_stays_last() -> void:
	var r := AutoHeal.run(_party(500, true, true))
	assert_true(r["ok"], "the Potion was used: " + str(r["text"]))
	assert_true((r["lines"] as Array).has("Rogue can't be brought back"), "the readout names them: " + str(r["lines"]))
	assert_eq(str((r["lines"] as Array).back()), "Out of MP and items: 1 still hurt")


func test_a_refusal_for_want_of_mp_names_the_permanently_dead() -> void:
	var r := AutoHeal.run(_party(500, false, true))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to heal anyone. Rogue can't be brought back.")


## CONTROL: nobody permanently dead, nothing about it in either outcome.
func test_no_one_gone_says_nothing_of_it() -> void:
	var done := AutoHeal.run(_party(990, true, false))
	assert_true(done["ok"], str(done["text"]))
	assert_false(str(done["text"]).contains("brought back"), str(done["text"]))
	var refused := AutoHeal.run(_party(500, false, false))
	assert_eq(str(refused["text"]), "Not enough MP to heal anyone.")
