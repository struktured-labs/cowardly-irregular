extends GutTest

## #525: a fighter hurt AND blind, nobody who knows a healing or cleansing spell, and nothing in the bag. Auto-Heal
## said "No one in the party can cast a healing spell, and there are no healing items." and left the blindness out.
## The refusal now names every missing spell, as the leftover line already does.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func test_hurt_and_ailing_names_both_missing_spells() -> void:
	var fighter := _pc("Fighter", "fighter", 100)
	var rogue := _pc("Rogue", "rogue", 100)
	fighter.current_hp = 500
	fighter.add_status("blind")
	var r := AutoHeal.run([fighter, rogue])
	assert_false(r["ok"], str(r["text"]))
	assert_eq(fighter.current_hp, 500, "nothing happened")
	assert_string_contains(str(r["text"]), "Nobody knows a healing or cleansing spell")
	assert_false(str(r["text"]).contains("MP"), "MP is not the problem: " + str(r["text"]))


func test_hurt_and_fallen_names_both_missing_spells() -> void:
	var fighter := _pc("Fighter", "fighter", 100)
	var rogue := _pc("Rogue", "rogue", 100)
	fighter.current_hp = 500
	rogue.current_hp = 0
	rogue.is_alive = false
	assert_true(rogue.can_be_revived(), "PRECONDITION: the rogue can be revived")
	var r := AutoHeal.run([fighter, rogue])
	assert_false(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "Nobody knows a healing or revival spell")


## CONTROL: a cleric who knows Cure and Esuna but has no MP is out of MP: no "Nobody knows".
func test_a_healer_out_of_mp_keeps_the_mp_wording() -> void:
	var fighter := _pc("Fighter", "fighter", 100)
	var cleric := _pc("Cleric", "cleric", 0)
	cleric.learned_abilities.append("cure")
	cleric.learned_abilities.append("esuna")
	fighter.current_hp = 500
	fighter.add_status("blind")
	var r := AutoHeal.run([fighter, cleric])
	assert_false(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "MP")
	assert_false(str(r["text"]).contains("Nobody knows"), str(r["text"]))
