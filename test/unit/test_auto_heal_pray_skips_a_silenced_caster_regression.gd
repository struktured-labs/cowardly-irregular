extends GutTest

## #525: the free Pray top-up refilled a silenced caster, who cannot cast the spell the MP was for. A silenced Mage
## who knows Cure, beside a hurt Fighter and a Cleric with only Pray, ended with a full bar and the Fighter still hurt.


func _pc(cname: String, hp: int, free_pray: bool) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric", "free_move": {"type": "ability", "ability_id": "pray"}} if free_pray else {"id": "mage"}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 0
	return c


func test_no_refill_for_a_silenced_caster() -> void:
	var mage := _pc("Mage", 1000, false)
	mage.learned_abilities.append("cure")
	mage.add_status("silence")
	var cleric := _pc("Cleric", 1000, true)
	var fighter := _pc("Fighter", 400, false)
	assert_true(mage.has_status("silence"), "PRECONDITION: the Mage is silenced")
	var r := AutoHeal.run([fighter, mage, cleric])
	assert_eq(int(fighter.current_hp), 400, "PRECONDITION-AFTER: no one could heal: " + str(r.get("text", "")))
	assert_eq(int(mage.current_mp), 0, "the silenced Mage was not refilled for nothing: " + str(r.get("text", "")))


## Control: the same Mage unsilenced is refilled by Pray and heals the Fighter. 600 HP is several bars of Cure: the heal
## stage planned once against one bar and stopped at "Out of MP" while Pray could still refill (also #525).
func test_an_unsilenced_caster_is_refilled_and_heals() -> void:
	var mage := _pc("Mage", 1000, false)
	mage.learned_abilities.append("cure")
	var cleric := _pc("Cleric", 1000, true)
	var fighter := _pc("Fighter", 400, false)
	var r := AutoHeal.run([fighter, mage, cleric])
	assert_eq(int(fighter.current_hp), 1000, "Pray paid for the Mage's Cures: " + str(r.get("text", "")))


## Once Esuna lifts the silence, the Mage has work again: Pray refills them and the Fighter is healed.
func test_a_refill_after_esuna_lifts_the_silence() -> void:
	var mage := _pc("Mage", 1000, false)
	mage.learned_abilities.append("cure")
	mage.add_status("silence")
	var cleric := _pc("Cleric", 1000, true)
	cleric.learned_abilities.append("esuna")
	var fighter := _pc("Fighter", 400, false)
	var r := AutoHeal.run([fighter, mage, cleric])
	assert_false(mage.has_status("silence"), "Esuna lifted the silence: " + str(r.get("text", "")))
	assert_eq(int(fighter.current_hp), 1000, "then Pray paid for the Mage's Cures: " + str(r.get("text", "")))
