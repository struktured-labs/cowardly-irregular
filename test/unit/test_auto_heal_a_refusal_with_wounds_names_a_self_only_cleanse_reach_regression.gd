extends GutTest

## #525: the fighter hurt, the rogue poisoned, and Garbage Collect (self-only) the only cleansing spell, with no MP.
## The refusal said "Not enough MP to heal anyone or cure Rogue (poison)." though no MP lets it reach the rogue.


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


func test_a_self_only_cleanse_beside_wounds_names_reach_then_mp() -> void:
	assert_eq(_refused(["cure", "garbage_collect"], false), "No one's cleansing spell reaches Rogue (poison); not enough MP to heal anyone.")


func test_a_self_only_cleanse_beside_wounds_and_the_fallen_names_reach_mp_and_the_missing_spell() -> void:
	assert_eq(_refused(["cure", "garbage_collect"], true), "No one's cleansing spell reaches Rogue (poison); not enough MP to heal anyone, and nobody knows a revival spell for Bard.")


## CONTROL: an Esuna that reaches: MP is why for both.
func test_a_reaching_cleanse_keeps_the_mp_wording() -> void:
	assert_eq(_refused(["cure", "esuna"], false), "Not enough MP to heal anyone or cure Rogue (poison).")


## CONTROL: an Esuna that reaches, the bard down, no reviver: MP, and the revival spell named.
func test_a_reaching_cleanse_beside_the_fallen_keeps_the_mp_wording() -> void:
	assert_eq(_refused(["cure", "esuna"], true), "Not enough MP to heal anyone or cure Rogue (poison), and nobody knows a revival spell for Bard.")
