extends GutTest

## #525: an Antidote cured the Fighter, the Cleric (Cure, full MP) was silenced with nothing to cure it, and the Bard
## was down with no revival spell known: the leftover line said only "Cleric is silenced and nothing cures it". Lifting
## the silence would still leave the Bard down, so the line now also names the spell nobody knows.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(down: bool, raise: bool) -> Array:
	var cleric := _pc("Cleric", 100)
	var fighter := _pc("Fighter", 0)
	var bard := _pc("Bard", 0)
	cleric.learned_abilities.append("cure")
	if raise:
		cleric.learned_abilities.append("raise")
	cleric.add_status("silence")
	fighter.current_hp = 400
	fighter.add_status("poison")
	fighter.inventory["antidote"] = 1
	if down:
		bard.current_hp = 0
		bard.is_alive = false
	return [cleric, fighter, bard]


func _leftover(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "the Antidote was used: " + str(r["text"]))
	assert_false((p[1] as Combatant).has_status("poison"), "PRECONDITION: something was done")
	return str((r["lines"] as Array).back())


func test_a_fallen_nobody_can_revive_is_named_beside_the_silence() -> void:
	assert_eq(_leftover(_party(true, false)), "Cleric is silenced and nothing cures it, and nobody knows a revival spell: 1 still down, 1 still hurt, 1 still ailing")


## CONTROL: the Cleric knows Raise, so lifting the silence would cover the Bard too; the silence alone is why.
func test_a_known_raise_leaves_the_silence_alone() -> void:
	assert_eq(_leftover(_party(true, true)), "Cleric is silenced and nothing cures it: 1 still down, 1 still hurt, 1 still ailing")


## CONTROL: nobody is down, so there is no missing spell to name.
func test_nobody_down_leaves_the_silence_alone() -> void:
	assert_eq(_leftover(_party(false, false)), "Cleric is silenced and nothing cures it: 1 still hurt, 1 still ailing")
