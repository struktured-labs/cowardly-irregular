extends GutTest

## #525: with a fighter poisoned at full HP, a cleric at full MP who knows Cure but not yet Esuna, and no Antidote,
## Auto-Heal could do nothing and said "Not enough MP, and no usable items, to help anyone." MP was never the problem:
## no one knows a cleansing spell. The refusal now says that and names who is ailing, and with what.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(cleric_mp: int, knows_esuna: bool) -> Array:
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("cure")
	if knows_esuna:
		cleric.learned_abilities.append("esuna")
	assert_eq(cleric.get_known_abilities().has("esuna"), knows_esuna, "PRECONDITION: Esuna is known only when given")
	fighter.add_status("poison")
	assert_true(fighter.has_status("poison"), "PRECONDITION: the fighter is poisoned")
	return [cleric, fighter]


func test_no_cleanser_and_no_antidote_says_so() -> void:
	var p := _party(100, false)
	var r := AutoHeal.run(p)
	assert_false(r["ok"])
	assert_true((p[1] as Combatant).has_status("poison"), "nothing happened")
	assert_string_contains(str(r["text"]), "Nobody knows a cleansing spell")
	assert_string_contains(str(r["text"]), "Fighter (poison)")
	assert_false(str(r["text"]).contains("MP"), "MP is not the problem: " + str(r["text"]))


## CONTROL: a cleric who knows Esuna but has no MP for it is out of MP: the old wording stands.
func test_a_cleanser_without_mp_keeps_the_mp_wording() -> void:
	var r := AutoHeal.run(_party(0, true))
	assert_false(r["ok"])
	assert_false(str(r["text"]).contains("Nobody knows"), str(r["text"]))
	assert_string_contains(str(r["text"]), "MP")


## CONTROL: an Antidote in the bag cures the fighter, so the refusal is only for when nothing can.
func test_an_antidote_cures_the_fighter() -> void:
	var p := _party(100, false)
	(p[0] as Combatant).inventory["antidote"] = 1
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_false((p[1] as Combatant).has_status("poison"), str(r["text"]))
