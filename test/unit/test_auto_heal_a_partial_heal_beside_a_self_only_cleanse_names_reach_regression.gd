extends GutTest

## #525: a partial heal (one Cure on the fighter) left wounds and the rogue's poison, and Garbage Collect (self-only)
## was the only cleansing spell. The leftover said "Out of MP and items" though no MP lets it reach the rogue.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _leftover(spells: Array, bard_down: bool) -> String:
	var fighter := _pc("Fighter", 100)
	var rogue := _pc("Rogue", 100)
	var bard := _pc("Bard", 100)
	var cleric := _pc("Cleric", 6)
	fighter.current_hp = 900
	rogue.add_status("poison")
	if bard_down:
		bard.current_hp = 0
		bard.is_alive = false
	for s in spells:
		cleric.learned_abilities.append(s)
	var r := AutoHeal.run([fighter, rogue, bard, cleric])
	assert_true(r["ok"], "PRECONDITION: the cure landed: " + str(r["text"]))
	assert_gt(fighter.current_hp, 900, "PRECONDITION: the fighter was healed some")
	return str((r["lines"] as Array).back())


func test_a_self_only_cleanse_beside_wounds_names_reach_then_mp() -> void:
	assert_eq(_leftover(["cure", "garbage_collect"], false), "No one's cleansing spell reaches who is ailing, and out of MP and items for the rest: 1 still hurt, 1 still ailing")


func test_a_self_only_cleanse_beside_wounds_and_the_fallen_names_reach_mp_and_the_missing_spell() -> void:
	assert_eq(_leftover(["cure", "garbage_collect"], true), "No one's cleansing spell reaches who is ailing, out of MP and items for the rest, and nobody knows a revival spell: 1 still down, 1 still hurt, 1 still ailing")


## CONTROL: an Esuna that reaches: MP is why.
func test_a_reaching_cleanse_keeps_the_mp_wording() -> void:
	assert_eq(_leftover(["cure", "esuna"], false), "Out of MP and items: 1 still hurt, 1 still ailing")


## CONTROL: an Esuna that reaches, the bard down, no reviver: MP, and the revival spell named.
func test_a_reaching_cleanse_beside_the_fallen_keeps_the_mp_wording() -> void:
	assert_eq(_leftover(["cure", "esuna"], true), "Out of MP and items, and nobody knows a revival spell: 1 still down, 1 still hurt, 1 still ailing")
