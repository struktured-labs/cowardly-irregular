extends GutTest

## #525: with Recreatio (self-only Regen) the only healing known, a Fighter below the line that no Regen reaches was
## reported as "Nobody knows a healing spell", right after the Knight cast Recreatio. Reach, not a missing spell, is why.


func _pc(cname: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "fighter"}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 100
	return c


func test_the_summary_names_reach_after_a_self_regen() -> void:
	var fighter := _pc("Fighter", 200)
	var knight := _pc("Knight", 300)
	knight.learned_abilities.append("regenerate")
	var r := AutoHeal.run([fighter, knight])
	var text := str(r.get("text", ""))
	assert_true(bool(r.get("ok", false)), "PRECONDITION: the Knight's Recreatio landed: " + text)
	assert_string_contains(text, "no one's Regen reaches who is")
	assert_false(text.contains("Nobody knows a healing spell"), "the Knight's Recreatio is not denied: " + text)
	var last := str((r.get("lines", []) as Array).back())
	assert_string_contains(last, "no one's Regen reaches who is")


func test_the_refusal_names_reach_when_nothing_could_be_done() -> void:
	var fighter := _pc("Fighter", 200)
	var knight := _pc("Knight", 1000)
	knight.learned_abilities.append("regenerate")
	var r := AutoHeal.run([fighter, knight])
	assert_false(bool(r.get("ok", true)), "PRECONDITION: nothing could be done")
	assert_eq(str(r.get("text", "")), "Regen is kept for anyone below %d%% HP, and no one's Regen reaches who is." % AutoHeal.REGEN_BELOW_PERCENT)


## Control: with no Regen known at all, the missing spell is still what the readout names.
func test_with_no_regen_known_the_missing_spell_is_named() -> void:
	var fighter := _pc("Fighter", 200)
	var knight := _pc("Knight", 1000)
	var r := AutoHeal.run([fighter, knight])
	var text := str(r.get("text", ""))
	assert_false(text.contains("Regen"), "no Regen to speak of: " + text)
	assert_string_contains(text, "healing spell")
