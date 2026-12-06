extends GutTest

## #525: the cleric healed the mage, but the fighter stayed down because nobody knew Raise and there was no Phoenix
## Down, and the leftover line said "Out of MP and items: 1 still down" with the cleric's MP to spare. It now says
## nobody knows a revival spell, as the full refusal already does.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(knows_raise: bool, cleric_mp: int) -> Array:
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	var mage := _pc("Mage", "mage", 0)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("cure")
	if knows_raise:
		cleric.learned_abilities.append("raise")
	mage.current_hp = 950
	mage.inventory["potion"] = 1
	fighter.current_hp = 0
	fighter.is_alive = false
	return [cleric, mage, fighter]


func test_the_leftover_line_says_nobody_can_revive() -> void:
	var p := _party(false, 100)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_eq((p[1] as Combatant).current_hp, 1000, "PRECONDITION: the mage was healed: " + str(r["text"]))
	assert_false((p[2] as Combatant).is_alive, "PRECONDITION: the fighter stays down")
	assert_string_contains(str(r["text"]), "Nobody knows a revival spell")
	assert_false(str(r["text"]).contains("Out of MP"), "MP is not the problem: " + str(r["text"]))
	var last := str((r["lines"] as Array).back())
	assert_string_contains(last, "Nobody knows a revival spell")
	assert_string_contains(last, "1 still down")


## CONTROL: a cleric who knows Raise but spent the MP on the heal is out of MP: the old wording stands.
func test_a_reviver_out_of_mp_keeps_the_old_wording() -> void:
	var p := _party(true, 0)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "the potion healed the mage: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "Out of MP and items")
	assert_false(str(r["text"]).contains("Nobody knows"), str(r["text"]))
