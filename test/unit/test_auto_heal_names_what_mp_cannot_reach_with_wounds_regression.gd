extends GutTest

## #525: a fighter at half HP plus a fallen rogue (or a poisoned fighter), an empty bag, and a cleric at 0 MP who
## knows some of Cure / Raise / Esuna. The refusal said "Not enough MP, and no usable items, to help anyone." or,
## with no Cure known, "No one in the party can cast a healing spell...". Now it says what MP is short for and
## names any spell no one knows.


func _pc(cname: String, job: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = 0
	return c


func _cleric(spells: Array) -> Combatant:
	var cleric := _pc("Cleric", "cleric")
	for s in spells:
		cleric.learned_abilities.append(s)
		assert_true(cleric.get_known_abilities().has(s), "PRECONDITION: the cleric knows " + str(s))
	return cleric


func _hurt_and_fallen(spells: Array) -> Array:
	var fighter := _pc("Fighter", "fighter")
	fighter.current_hp = 500
	var rogue := _pc("Rogue", "rogue")
	rogue.current_hp = 0
	rogue.is_alive = false
	return [_cleric(spells), fighter, rogue]


func _hurt_and_poisoned(spells: Array) -> Array:
	var fighter := _pc("Fighter", "fighter")
	fighter.current_hp = 500
	fighter.add_status("poison")
	assert_true(fighter.has_status("poison"), "PRECONDITION: the fighter is poisoned")
	return [_cleric(spells), fighter]


func test_cure_known_raise_unknown() -> void:
	var r := AutoHeal.run(_hurt_and_fallen(["cure"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to heal anyone, and nobody knows a revival spell for Rogue.")


func test_raise_known_cure_unknown() -> void:
	var r := AutoHeal.run(_hurt_and_fallen(["raise"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to revive Rogue, and nobody knows a healing spell.")


func test_cure_and_raise_known() -> void:
	var r := AutoHeal.run(_hurt_and_fallen(["cure", "raise"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to heal anyone or revive Rogue.")


func test_cure_known_esuna_unknown() -> void:
	var r := AutoHeal.run(_hurt_and_poisoned(["cure"]))
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Not enough MP to heal anyone, and nobody knows a cleansing spell to cure Fighter (poison).")


## CONTROL: nobody knows any of the spells, so the missing spells are the reason, not MP.
func test_nothing_known_keeps_the_nobody_knows_wording() -> void:
	var r := AutoHeal.run(_hurt_and_fallen([]))
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "Nobody knows a healing or revival spell")
	assert_false(str(r["text"]).contains("MP"), str(r["text"]))
