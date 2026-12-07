extends GutTest

## #525: a fighter down, a rogue poisoned, a cleric who knows Cure but neither Raise nor Esuna, and no Phoenix Down or
## Antidote. Auto-Heal blamed MP ("Not enough MP, and no usable items" / "Out of MP and items") though the cleric had
## MP to spare: nobody knows either spell. Both the refusal and the leftover line now say so.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(cleric_mp: int, knows: Array, mage_hurt: bool) -> Array:
	var cleric := _pc("Cleric", "cleric", cleric_mp)
	var mage := _pc("Mage", "mage", 0)
	var rogue := _pc("Rogue", "rogue", 0)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("cure")
	for id in knows:
		cleric.learned_abilities.append(id)
	if mage_hurt:
		mage.current_hp = 950
	rogue.add_status("poison")
	fighter.current_hp = 0
	fighter.is_alive = false
	return [cleric, mage, rogue, fighter]


func test_the_refusal_says_nobody_knows_either_spell() -> void:
	var r := AutoHeal.run(_party(100, [], false))
	assert_false(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "Nobody knows a revival or cleansing spell")
	assert_string_contains(str(r["text"]), "Fighter")
	assert_string_contains(str(r["text"]), "Rogue (poison)")
	assert_false(str(r["text"]).contains("MP"), "MP is not the problem: " + str(r["text"]))


func test_the_leftover_line_says_nobody_knows_either_spell() -> void:
	var p := _party(100, [], true)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_eq((p[1] as Combatant).current_hp, 1000, "PRECONDITION: the mage was healed: " + str(r["text"]))
	assert_false(str(r["text"]).contains("Out of MP"), "MP is not the problem: " + str(r["text"]))
	var last := str((r["lines"] as Array).back())
	assert_string_contains(last, "Nobody knows a revival or cleansing spell")
	assert_string_contains(last, "1 still down")
	assert_string_contains(last, "1 still ailing")


## CONTROL: knowing Raise and Esuna with no MP is a real MP shortage: the old wording stands, both paths.
func test_known_spells_without_mp_keep_the_mp_wording() -> void:
	var r := AutoHeal.run(_party(0, ["raise", "esuna"], false))
	assert_false(r["ok"])
	assert_false(str(r["text"]).contains("Nobody knows"), str(r["text"]))
	assert_string_contains(str(r["text"]), "MP")
	var p := _party(0, ["raise", "esuna"], true)
	(p[1] as Combatant).inventory["potion"] = 1
	var r2 := AutoHeal.run(p)
	assert_true(r2["ok"], "the potion healed the mage: " + str(r2["text"]))
	assert_string_contains(str(r2["text"]), "Out of MP and items")
	assert_false(str(r2["text"]).contains("Nobody knows"), str(r2["text"]))
