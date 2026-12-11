extends GutTest

## #525: the cleanse and regen stages took one free Pray top-up and then spent it. A Mage whose bar holds one Esuna (or
## one Regen) cured or regened one member and stopped at "Out of MP" while the Cleric's Pray could still refill them.


func _pc(cname: String, hp: int, max_mp: int, free_pray: bool) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": max_mp, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric", "free_move": {"type": "ability", "ability_id": "pray"}} if free_pray else {"id": "mage"}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 0
	return c


func _cost(id: String) -> int:
	return int(JobSystem.get_ability(id).get("mp_cost", 0))


func test_pray_refills_between_esunas() -> void:
	var mage := _pc("Mage", 1000, _cost("esuna") + 5, false)
	mage.learned_abilities.append("esuna")
	var cleric := _pc("Cleric", 1000, 100, true)
	var fighter := _pc("Fighter", 1000, 0, false)
	var rogue := _pc("Rogue", 1000, 0, false)
	fighter.add_status("poison")
	rogue.add_status("poison")
	assert_lt(int(mage.max_mp), 2 * _cost("esuna"), "PRECONDITION: one bar holds a single Esuna")
	var r := AutoHeal.run([fighter, rogue, mage, cleric])
	assert_false(fighter.has_status("poison"), "the first Esuna landed: " + str(r.get("text", "")))
	assert_false(rogue.has_status("poison"), "Pray refilled the Mage for the second Esuna: " + str(r.get("text", "")))


func test_pray_refills_between_regens() -> void:
	var mage := _pc("Mage", 1000, _cost("regen") + 3, false)
	mage.learned_abilities.append("regen")
	var cleric := _pc("Cleric", 1000, 100, true)
	var fighter := _pc("Fighter", 300, 0, false)
	var rogue := _pc("Rogue", 300, 0, false)
	assert_lt(int(mage.max_mp), 2 * _cost("regen"), "PRECONDITION: one bar holds a single Regen")
	var r := AutoHeal.run([fighter, rogue, mage, cleric])
	assert_gt(int(fighter.current_hp), 300, "a Regen landed on the Fighter: " + str(r.get("text", "")))
	assert_gt(int(rogue.current_hp), 300, "Pray refilled the Mage for the Rogue's Regen: " + str(r.get("text", "")))


## Control: with no Pray in the party the second Esuna cannot be paid for, so the guard is about the refill.
func test_without_pray_one_esuna_is_all_there_is() -> void:
	var mage := _pc("Mage", 1000, _cost("esuna") + 5, false)
	mage.learned_abilities.append("esuna")
	mage.current_mp = mage.max_mp
	var fighter := _pc("Fighter", 1000, 0, false)
	var rogue := _pc("Rogue", 1000, 0, false)
	fighter.add_status("poison")
	rogue.add_status("poison")
	var r := AutoHeal.run([fighter, rogue, mage])
	assert_eq(int(fighter.has_status("poison")) + int(rogue.has_status("poison")), 1, "one Esuna, one still poisoned: " + str(r.get("text", "")))
