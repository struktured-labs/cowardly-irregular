extends GutTest

## #525: the cleric's only cleansing spell was Garbage Collect (self-only) with full MP and the rogue poisoned.
## The refusal said "Not enough MP to cure Rogue (poison)." and a partial run said "Out of MP and items". It names reach.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(spells: Array, cleric_mp: int, cleric_poisoned: bool) -> Array:
	var fighter := _pc("Fighter", 100)
	var rogue := _pc("Rogue", 100)
	var cleric := _pc("Cleric", cleric_mp)
	rogue.add_status("poison")
	if cleric_poisoned:
		cleric.add_status("poison")
	for s in spells:
		cleric.learned_abilities.append(s)
	return [fighter, rogue, cleric]


func _refused(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_false(r["ok"], "PRECONDITION: nothing could be done: " + str(r["text"]))
	return str(r["text"])


func _last_line(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "PRECONDITION: the cleric cured someone: " + str(r["text"]))
	var lines: Array = r["lines"]
	return str(lines.back()) if not lines.is_empty() else ""


func test_a_self_only_cleanse_on_someone_else_names_reach_not_mp() -> void:
	assert_eq(_refused(_party(["garbage_collect"], 100, false)), "No one's cleansing spell reaches Rogue (poison).")


## CONTROL: an Esuna that reaches but has no MP: MP is why.
func test_a_reaching_cleanse_out_of_mp_keeps_the_mp_wording() -> void:
	assert_eq(_refused(_party(["esuna"], 0, false)), "Not enough MP to cure Rogue (poison).")


func test_a_partial_cure_left_by_a_self_only_cleanse_names_reach() -> void:
	var p := _party(["garbage_collect"], 100, true)
	assert_eq(_last_line(p), "No one's cleansing spell reaches who is ailing: 1 still ailing")
	assert_true((p[2] as Combatant).has_status("poison") == false, "PRECONDITION: the cleric cured themselves")


## CONTROL: an Esuna with MP for one cast: MP is why the other is left.
func test_a_partial_cure_out_of_mp_keeps_the_mp_wording() -> void:
	assert_eq(_last_line(_party(["esuna"], 10, true)), "Out of MP and items: 1 still ailing")
