extends GutTest

## #525: Regen waits for whoever is below 70% HP (struktured 2026-12-10). With Regen the only spell and everyone hurt
## at 70% or more, the readout said no one could cast a healing spell, though the Cleric knows one and has the MP.


func _pc(cname: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 0
	return c


func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


func _regen_cleric() -> Combatant:
	var cleric := _pc("Cleric", 1000)
	cleric.learned_abilities.append("regen")
	cleric.current_mp = 100
	return cleric


func test_a_refusal_names_the_regen_threshold() -> void:
	var fighter := _pc("Fighter", 800)
	var r := _run([fighter, _regen_cleric()])
	var text := str(r.get("text", ""))
	assert_false(bool(r.get("ok", true)), "nothing was cast: " + text)
	assert_string_contains(text, "70%", "the refusal says why Regen waited")
	assert_false(text.contains("can cast a healing spell"), "the Cleric's Regen is not denied: " + text)


## Regen lifts the Fighter past 70%; the Mage was never below it. What is left is held back, not unknown.
func test_a_leftover_names_the_regen_threshold() -> void:
	var fighter := _pc("Fighter", 500)
	var mage := _pc("Mage", 800)
	var r := _run([fighter, mage, _regen_cleric()])
	var text := str(r.get("text", ""))
	assert_gt(int(fighter.current_hp), 500, "PRECONDITION: Regen healed the Fighter: " + text)
	assert_lt(int(mage.current_hp), 1000, "PRECONDITION: the Mage is still hurt")
	assert_string_contains(text, "70%", "the leftover says why Regen stopped")
	assert_false(text.contains("Nobody knows a healing spell"), "the Cleric's Regen is not denied: " + text)


## Control: with no Regen known, the wording is the old one.
func test_without_regen_no_one_can_heal() -> void:
	var r := _run([_pc("Fighter", 800), _pc("Cleric", 1000)])
	assert_string_contains(str(r.get("text", "")), "can cast a healing spell", "no Regen, no threshold")
