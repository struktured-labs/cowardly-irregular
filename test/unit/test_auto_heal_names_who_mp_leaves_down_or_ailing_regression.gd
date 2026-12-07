extends GutTest

## #525: with only a fallen rogue (or only a poisoned fighter), a cleric who knows Raise (or Esuna) at 0 MP and an
## empty bag, Auto-Heal said "No one in the party can cast a healing spell, and there are no healing items." No one
## needed healing, and the spell was known: MP was short. Now the line says so and names who is left as they are.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func test_a_reviver_without_mp_names_who_stays_down() -> void:
	var cleric := _pc("Cleric", "cleric", 0)
	cleric.learned_abilities.append("raise")
	assert_true(cleric.get_known_abilities().has("raise"), "PRECONDITION: the cleric knows Raise")
	var rogue := _pc("Rogue", "rogue", 0)
	rogue.current_hp = 0
	rogue.is_alive = false
	var r := AutoHeal.run([cleric, rogue])
	assert_false(r["ok"])
	assert_false(rogue.is_alive, "nothing happened")
	assert_eq(str(r["text"]), "Not enough MP to revive Rogue.")


func test_a_cleanser_without_mp_names_who_stays_ailing() -> void:
	var cleric := _pc("Cleric", "cleric", 0)
	cleric.learned_abilities.append("esuna")
	assert_true(cleric.get_known_abilities().has("esuna"), "PRECONDITION: the cleric knows Esuna")
	var fighter := _pc("Fighter", "fighter", 0)
	fighter.add_status("poison")
	var r := AutoHeal.run([cleric, fighter])
	assert_false(r["ok"])
	assert_true(fighter.has_status("poison"), "nothing happened")
	assert_eq(str(r["text"]), "Not enough MP to cure Fighter (poison).")


## CONTROL: with nobody knowing Raise, the missing spell is the reason, not MP.
func test_no_reviver_still_says_nobody_knows() -> void:
	var cleric := _pc("Cleric", "cleric", 0)
	var rogue := _pc("Rogue", "rogue", 0)
	rogue.current_hp = 0
	rogue.is_alive = false
	var r := AutoHeal.run([cleric, rogue])
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "Nobody knows a revival spell")
	assert_false(str(r["text"]).contains("MP"), str(r["text"]))
