extends GutTest

## #525: a silenced, poisoned cleric who knows Esuna gets an item for the silence first, so their Esuna can cure the
## rest. With no Echo Herbs that item is a Remedy, which lifts the poison too, but the readout said only
## "cured Cleric (silence)": the poison came off unreported. It now names what the item actually lifted.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


## The cleric's one cured entry, e.g. "Cleric (poison, silence)"; "" if they are not listed.
func _cleric_entry(r: Dictionary) -> String:
	for e in r["cured"]:
		if str(e).begins_with("Cleric ("):
			return str(e)
	return ""


func _party(bag: Dictionary) -> Array:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 60)
	cleric.learned_abilities.append("esuna")
	cleric.add_status("silence")
	cleric.add_status("poison")
	mage.add_status("poison")
	for id in bag:
		mage.inventory[id] = bag[id]
	return [mage, cleric]


func test_a_remedy_that_lifts_the_poison_too_says_so() -> void:
	var p := _party({"remedy": 2})
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_eq(int((p[0] as Combatant).inventory.get("remedy", 0)), 1, "PRECONDITION: one Remedy, for the cleric: " + str(r["text"]))
	assert_eq(FieldCast._ailments(p[1]), [] as Array[String], "PRECONDITION: the cleric is clear: " + str(r["text"]))
	var e := _cleric_entry(r)
	assert_string_contains(e, "silence", "the readout names the silence: " + str(r["text"]))
	assert_string_contains(e, "poison", "the readout names the poison the Remedy lifted: " + str(r["text"]))


## CONTROL: Echo Herbs lift only the silence; Esuna cures the cleric's poison, and the readout says both, once.
func test_echo_herbs_and_esuna_still_read_as_one_cure() -> void:
	var p := _party({"echo_herbs": 1, "remedy": 2})
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_eq(int((p[0] as Combatant).inventory.get("echo_herbs", 0)), 0, "PRECONDITION: Echo Herbs for the silence: " + str(r["text"]))
	assert_eq(int((p[0] as Combatant).inventory.get("remedy", 0)), 2, "PRECONDITION: no Remedy spent: " + str(r["text"]))
	var e := _cleric_entry(r)
	assert_string_contains(e, "silence", str(r["text"]))
	assert_string_contains(e, "poison", str(r["text"]))
	assert_string_contains(str(r["text"]), "Mage (poison)")
