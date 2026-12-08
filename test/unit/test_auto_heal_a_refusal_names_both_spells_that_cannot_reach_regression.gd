extends GutTest

## #525: the cleric knew Crystal Heal and Garbage Collect, both self-only, and the fighter was hurt and the rogue
## poisoned. The refusal read "No one's healing spell reaches who is hurt; no one's cleansing spell reaches Rogue
## (poison); not enough MP to revive Bard.": two reaches split like two separate reasons. They are now one clause.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _refused(spells: Array, bard_down: bool) -> String:
	var fighter := _pc("Fighter", 100)
	var rogue := _pc("Rogue", 100)
	var bard := _pc("Bard", 100)
	var cleric := _pc("Cleric", 0)
	fighter.current_hp = 900
	rogue.add_status("poison")
	if bard_down:
		bard.current_hp = 0
		bard.is_alive = false
	for s in spells:
		cleric.learned_abilities.append(s)
	var r := AutoHeal.run([fighter, rogue, bard, cleric])
	assert_false(r["ok"], "PRECONDITION: nothing could be done: " + str(r["text"]))
	return str(r["text"])


func test_both_reaches() -> void:
	assert_eq(_refused(["crystal_heal", "garbage_collect"], false), "No one's healing spell reaches who is hurt, and no one's cleansing spell reaches Rogue (poison).")


func test_both_reaches_and_a_reviver_short_of_mp() -> void:
	assert_eq(_refused(["crystal_heal", "garbage_collect", "raise"], true), "No one's healing spell reaches who is hurt, and no one's cleansing spell reaches Rogue (poison); not enough MP to revive Bard.")


func test_both_reaches_and_no_reviver() -> void:
	assert_eq(_refused(["crystal_heal", "garbage_collect"], true), "No one's healing spell reaches who is hurt, and no one's cleansing spell reaches Rogue (poison); nobody knows a revival spell for Bard.")


## CONTROL: an Esuna that reaches: only the heal's reach is named, and MP is why for the rest.
func test_a_reaching_cleanse_keeps_the_semicolon() -> void:
	assert_eq(_refused(["crystal_heal", "esuna", "raise"], true), "No one's healing spell reaches who is hurt; not enough MP to revive Bard or cure Rogue (poison).")
