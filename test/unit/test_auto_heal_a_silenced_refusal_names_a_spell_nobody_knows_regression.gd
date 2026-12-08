extends GutTest

## #525: a silenced Cleric with Cure, a hurt Fighter and a downed Bard, nobody knowing a revival spell: the refusal said
## only "Cleric is silenced, and there's nothing to cure it with." Curing the silence would still leave the Bard down,
## so the refusal now also names the spell nobody knows.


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
	if down:
		bard.current_hp = 0
		bard.is_alive = false
	return [cleric, fighter, bard]


func _refused(p: Array) -> String:
	var r := AutoHeal.run(p)
	assert_false(r["ok"], str(r["text"]))
	return str(r["text"])


func test_a_fallen_nobody_can_revive_is_named_beside_the_silence() -> void:
	assert_eq(_refused(_party(true, false)), "Cleric is silenced, and there's nothing to cure it with; nobody knows a revival spell for Bard.")


## CONTROL: the Cleric knows Raise, so lifting the silence would cover the Bard too; the silence alone is why.
func test_a_known_raise_leaves_the_silence_alone() -> void:
	assert_eq(_refused(_party(true, true)), "Cleric is silenced, and there's nothing to cure it with.")


## CONTROL: nobody is down, so there is no missing spell to name.
func test_nobody_down_leaves_the_silence_alone() -> void:
	assert_eq(_refused(_party(false, false)), "Cleric is silenced, and there's nothing to cure it with.")
