extends GutTest

## #525: the Cleric (Cure, full MP) was silenced with nothing to cure it, and the Fighter was poisoned with no cleansing
## spell known: the refusal and the leftover line named only the silence. Lifting it would still leave the poison, so
## both now name the cleansing spell nobody knows; the healer's own silence is not counted, as the line already names it.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(fighter_poisoned: bool, bard_poisoned: bool, esuna: bool, antidotes: int) -> Array:
	var cleric := _pc("Cleric", 100)
	var fighter := _pc("Fighter", 0)
	var bard := _pc("Bard", 0)
	cleric.learned_abilities.append("cure")
	if esuna:
		cleric.learned_abilities.append("esuna")
	cleric.add_status("silence")
	fighter.current_hp = 400
	if fighter_poisoned:
		fighter.add_status("poison")
	if bard_poisoned:
		bard.add_status("poison")
	if antidotes > 0:
		fighter.inventory["antidote"] = antidotes
	return [cleric, fighter, bard]


func _refusal(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_false(r["ok"], "PRECONDITION: nothing could be done: " + str(r["text"]))
	return str(r["text"])


func _leftover(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "the Antidote was used: " + str(r["text"]))
	var still := int((p[1] as Combatant).has_status("poison")) + int((p[2] as Combatant).has_status("poison"))
	assert_eq(still, 1, "PRECONDITION: one Antidote for two poisoned")
	return str((r["lines"] as Array).back())


func test_a_refusal_names_the_cleansing_spell_nobody_knows() -> void:
	assert_eq(_refusal(_party(true, false, false, 0)), "Cleric is silenced, and there's nothing to cure it with; nobody knows a cleansing spell for Fighter.")


## CONTROL: the Cleric knows Esuna, so lifting the silence would cover the poison too.
func test_a_known_esuna_leaves_the_refusal_alone() -> void:
	assert_eq(_refusal(_party(true, false, true, 0)), "Cleric is silenced, and there's nothing to cure it with.")


## CONTROL: only the Cleric's own silence ails, which the line already names.
func test_the_healers_own_silence_is_not_named_again() -> void:
	assert_eq(_refusal(_party(false, false, false, 0)), "Cleric is silenced, and there's nothing to cure it with.")


func test_a_leftover_names_the_cleansing_spell_nobody_knows() -> void:
	assert_eq(_leftover(_party(true, true, false, 1)), "Cleric is silenced and nothing cures it, and nobody knows a cleansing spell: 1 still hurt, 2 still ailing")


## CONTROL: the Cleric knows Esuna, so lifting the silence would cover the poison left.
func test_a_known_esuna_leaves_the_leftover_alone() -> void:
	assert_eq(_leftover(_party(true, true, true, 1)), "Cleric is silenced and nothing cures it: 1 still hurt, 2 still ailing")
