extends GutTest

## #525: a silenced, poisoned cleric got Echo Herbs, then cast Esuna on their own poison. The readout said
## "cured Cleric (silence), Mage (poison), Cleric (poison)": one member named twice for one tap. One entry each.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _stock(holder: Combatant) -> void:
	holder.inventory["echo_herbs"] = 2
	holder.inventory["antidote"] = 3


func _mentions(text: String, who: String) -> int:
	return text.count(who + " (")


## The cleanse stage: the item lifts the silence, Esuna the poison.
func test_a_cleanser_cured_twice_is_named_once() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 60)
	cleric.learned_abilities.append("esuna")
	cleric.add_status("silence")
	cleric.add_status("poison")
	mage.add_status("poison")
	_stock(mage)
	var p := [mage, cleric]
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_eq(FieldCast._ailments(cleric), [] as Array[String], "PRECONDITION: the cleric is clear: " + str(r["text"]))
	assert_eq(int(mage.inventory.get("echo_herbs", 0)), 1, "PRECONDITION: the silence took Echo Herbs: " + str(r["text"]))
	assert_eq(_mentions(str(r["text"]), "Cleric"), 1, "the cleric is named once: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "Cleric (silence, poison)")
	assert_eq((r["cured"] as Array).size(), 2, "one entry per member cured: " + str(r["cured"]))
	assert_string_contains(str(r["text"]), "Mage (poison)")


## The revive stage: the item lifts a reviver's silence, step 2's Esuna the rest of their ailments.
func test_a_reviver_cured_twice_is_named_once() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 80)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("esuna")
	cleric.learned_abilities.append("raise")
	cleric.add_status("silence")
	cleric.add_status("poison")
	fighter.current_hp = 0
	fighter.is_alive = false
	_stock(mage)
	var p := [mage, cleric, fighter]
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_true(fighter.is_alive, "PRECONDITION: the fighter is raised: " + str(r["text"]))
	assert_eq(FieldCast._ailments(cleric), [] as Array[String], "PRECONDITION: the cleric is clear: " + str(r["text"]))
	assert_eq(_mentions(str(r["text"]), "Cleric"), 1, "the cleric is named once: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "Cleric (silence, poison)")


## CONTROL: two members cured once each stay two entries, each with their own ailments.
func test_members_cured_once_keep_their_own_entries() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 60)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("esuna")
	mage.add_status("poison")
	fighter.add_status("blind")
	var p := [mage, cleric, fighter]
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "Mage (poison)")
	assert_string_contains(str(r["text"]), "Fighter (blind)")
	assert_eq((r["cured"] as Array).size(), 2, str(r["cured"]))
