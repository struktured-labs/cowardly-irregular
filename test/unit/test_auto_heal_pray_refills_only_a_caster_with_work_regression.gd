extends GutTest

## #525: the free Pray/Channel top-up refilled anyone who knew a paid spell, even when that spell had no one to land on.
## A Cleric who knows only Esuna, beside a hurt Fighter and no ailment, was refilled by Pray and the refusal said
## nothing of it: MP moved with no line in the readout.


func _pc(cname: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric", "free_move": {"type": "ability", "ability_id": "pray"}}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 0
	return c


func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func test_no_refill_when_the_only_paid_spell_has_no_target() -> void:
	var cleric := _pc("Cleric", 1000)
	cleric.learned_abilities.append("esuna")
	var fighter := _pc("Fighter", 400)
	var r := _run([fighter, cleric])
	assert_false(bool(r.get("ok", true)), "PRECONDITION-AFTER: nothing could be done: " + str(r.get("text", "")))
	assert_eq(int(cleric.current_mp), 0, "the Cleric's MP was not refilled for nothing: " + str(r.get("text", "")))


## Control: the same Cleric with an ailing Fighter has work for Esuna, so Pray pays for it.
func test_a_refill_when_the_paid_spell_has_a_target() -> void:
	var cleric := _pc("Cleric", 1000)
	cleric.learned_abilities.append("esuna")
	var fighter := _pc("Fighter", 1000)
	fighter.add_status("poison")
	assert_true(fighter.has_status("poison"), "PRECONDITION: the Fighter is poisoned")
	var r := _run([fighter, cleric])
	assert_false(fighter.has_status("poison"), "Pray paid for the Esuna: " + str(r.get("text", "")))


## Once everyone is topped off, nothing is left to pay for: the Cleric keeps what the last Cure left, not a full bar.
func test_no_refill_after_the_work_is_done() -> void:
	var cleric := _pc("Cleric", 1000)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", 900)
	var r := _run([fighter, cleric])
	assert_eq(int(fighter.current_hp), 1000, "PRECONDITION-AFTER: the Fighter is full: " + str(r.get("text", "")))
	assert_lt(int(cleric.current_mp), int(cleric.max_mp), "no Pray after the last Cure: " + str(r.get("text", "")))
