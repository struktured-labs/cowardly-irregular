extends GutTest

## #525 cure stage: spells first, items for the rest. When the only member who knows Esuna was silenced, nobody
## could cast, so every ailment was bought from the bag: Echo Herbs for the cleric plus an Antidote or Eye Drops
## for each of the others. Lifting only the cleric's silence lets their Esuna cure everyone else for MP.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _count(party: Array, id: String) -> int:
	var n := 0
	for m in party:
		n += int((m as Combatant).inventory.get(id, 0))
	return n


func _stock(holder: Combatant) -> void:
	holder.inventory["echo_herbs"] = 2
	holder.inventory["antidote"] = 3
	holder.inventory["eye_drops"] = 2
	holder.inventory["remedy"] = 2


func _esuna_cost(c: Combatant) -> int:
	var cost := int(JobSystem.get_ability_mp_cost(c, "esuna"))
	assert_gt(cost, 0, "PRECONDITION: Esuna costs MP")
	return cost


func test_a_silenced_cleric_is_cured_and_cleanses_the_rest() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 60)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("esuna")
	cleric.add_status("silence")
	mage.add_status("poison")
	mage.add_status("blind")
	fighter.add_status("poison")
	_stock(mage)
	var p := [mage, cleric, fighter]
	var cost := _esuna_cost(cleric)
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	for m in p:
		assert_eq(FieldCast._ailments(m), [] as Array[String], "%s is clear: %s" % [m.combatant_name, r["text"]])
	assert_eq(_count(p, "echo_herbs"), 1, "one Echo Herbs for the cleric: " + str(r["text"]))
	assert_eq(_count(p, "antidote"), 3, "no Antidote spent; Esuna cured the poison: " + str(r["text"]))
	assert_eq(_count(p, "eye_drops"), 2, "no Eye Drops spent: " + str(r["text"]))
	assert_eq(_count(p, "remedy"), 2, "no Remedy spent: " + str(r["text"]))
	assert_eq(cleric.current_mp, 60 - 2 * cost, "two Esunas from the cleric's MP")


## The cleric's own poison is theirs to cure too: the item lifts only the silence.
func test_a_silenced_and_poisoned_cleric_needs_only_the_echo_herbs() -> void:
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
	for m in p:
		assert_eq(FieldCast._ailments(m), [] as Array[String], "%s is clear: %s" % [m.combatant_name, r["text"]])
	assert_eq(_count(p, "echo_herbs"), 1, str(r["text"]))
	assert_eq(_count(p, "antidote"), 3, "no Antidote spent: " + str(r["text"]))
	assert_eq(_count(p, "remedy"), 2, "no Remedy spent: " + str(r["text"]))


## A silenced reviver who also knows Esuna: the same rule in the revive stage. Echo Herbs only, then Raise and Esuna.
func test_a_silenced_poisoned_reviver_keeps_the_antidote() -> void:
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
	mage.inventory["phoenix_down"] = 1
	var p := [mage, cleric, fighter]
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_true(fighter.is_alive, "the fighter is raised: " + str(r["text"]))
	assert_eq(_count(p, "phoenix_down"), 1, "Raise, not the feather: " + str(r["text"]))
	assert_eq(FieldCast._ailments(cleric), [] as Array[String], str(r["text"]))
	assert_eq(_count(p, "antidote"), 3, "Esuna cured the cleric's poison: " + str(r["text"]))
	assert_eq(_count(p, "remedy"), 2, str(r["text"]))


## CONTROL: a silenced cleric without the MP for Esuna gains nothing from going first: items cure everyone, as before.
func test_a_silenced_cleric_without_the_mp_changes_nothing() -> void:
	var mage := _pc("Mage", "mage", 50)
	var cleric := _pc("Cleric", "cleric", 0)
	cleric.learned_abilities.append("esuna")
	cleric.add_status("silence")
	mage.add_status("poison")
	_stock(mage)
	var p := [mage, cleric]
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	for m in p:
		assert_eq(FieldCast._ailments(m), [] as Array[String], "%s is clear: %s" % [m.combatant_name, r["text"]])
	assert_eq(_count(p, "antidote"), 2, "the mage's poison took an Antidote")
	assert_eq(cleric.current_mp, 0)
