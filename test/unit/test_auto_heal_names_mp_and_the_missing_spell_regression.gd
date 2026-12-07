extends GutTest

## #525: with a fallen rogue, a poisoned fighter at full HP, an empty bag and a cleric at 0 MP who knows Raise (or
## Esuna) but not the other, Auto-Heal said "No one in the party can cast a healing spell, and there are no healing
## items." No one needed healing. Now it says MP is short for the spell known and names the spell no one knows.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(spells: Array) -> Array:
	var cleric := _pc("Cleric", "cleric", 0)
	for s in spells:
		cleric.learned_abilities.append(s)
		assert_true(cleric.get_known_abilities().has(s), "PRECONDITION: the cleric knows " + str(s))
	var rogue := _pc("Rogue", "rogue", 0)
	rogue.current_hp = 0
	rogue.is_alive = false
	var fighter := _pc("Fighter", "fighter", 0)
	fighter.add_status("poison")
	assert_true(fighter.has_status("poison"), "PRECONDITION: the fighter is poisoned")
	return [cleric, rogue, fighter]


func test_a_reviver_without_mp_and_no_cleanser() -> void:
	var r := AutoHeal.run(_party(["raise"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to revive Rogue, and nobody knows a cleansing spell to cure Fighter (poison).")


func test_a_cleanser_without_mp_and_no_reviver() -> void:
	var r := AutoHeal.run(_party(["esuna"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to cure Fighter (poison), and nobody knows a revival spell for Rogue.")


func test_both_known_without_mp() -> void:
	var r := AutoHeal.run(_party(["raise", "esuna"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to revive Rogue or cure Fighter (poison).")


## CONTROL: with neither spell known, both missing spells are the reason, not MP.
func test_neither_known_keeps_the_nobody_knows_wording() -> void:
	var r := AutoHeal.run(_party([]))
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "Nobody knows a revival or cleansing spell")
	assert_false(str(r["text"]).contains("MP"), str(r["text"]))
