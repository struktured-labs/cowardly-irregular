extends GutTest

## #525: Garbage Collect (self-only) was the only cleansing spell, the rogue poisoned and the bard down. The refusal
## said "Not enough MP to revive Bard or cure Rogue (poison)." though no MP lets it reach the rogue. It names reach.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _refused(spells: Array, cleric_mp: int) -> String:
	var fighter := _pc("Fighter", 100)
	var rogue := _pc("Rogue", 100)
	var bard := _pc("Bard", 100)
	var cleric := _pc("Cleric", cleric_mp)
	rogue.add_status("poison")
	bard.current_hp = 0
	bard.is_alive = false
	for s in spells:
		cleric.learned_abilities.append(s)
	var r := AutoHeal.run([fighter, rogue, bard, cleric])
	assert_false(r["ok"], "PRECONDITION: nothing could be done: " + str(r["text"]))
	return str(r["text"])


func test_a_self_only_cleanse_and_a_reviver_short_of_mp_names_reach_then_mp() -> void:
	assert_eq(_refused(["garbage_collect", "raise"], 15), "No one's cleansing spell reaches Rogue (poison); not enough MP to revive Bard.")


func test_a_self_only_cleanse_and_no_reviver_names_reach_then_the_missing_spell() -> void:
	assert_eq(_refused(["garbage_collect"], 100), "No one's cleansing spell reaches Rogue (poison); nobody knows a revival spell for Bard.")


## CONTROL: an Esuna that reaches, no MP: MP is why for both.
func test_a_reaching_cleanse_out_of_mp_keeps_the_mp_wording() -> void:
	assert_eq(_refused(["esuna", "raise"], 0), "Not enough MP to revive Bard or cure Rogue (poison).")


## CONTROL: an Esuna that reaches, no MP, no reviver: MP for the cure, the revival spell named.
func test_a_reaching_cleanse_and_no_reviver_keeps_the_mp_wording() -> void:
	assert_eq(_refused(["esuna"], 0), "Not enough MP to cure Rogue (poison), and nobody knows a revival spell for Bard.")
