extends GutTest

## #525: when Auto-Heal can do nothing because the only healer is silenced and nothing in the bag cures silence,
## the refusal blamed MP ("Not enough MP...") or said nobody could cast, with the cleric at full MP and Cure known.
## The refusal now names the silence, which is the thing the player can actually fix.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(bag: Dictionary) -> Array:
	var cleric := _pc("Cleric", "cleric", 100)
	var fighter := _pc("Fighter", "fighter", 0)
	cleric.learned_abilities.append("cure")
	cleric.add_status("silence")
	fighter.current_hp = 400
	for id in bag:
		fighter.inventory[id] = bag[id]
	assert_true(cleric.has_status("silence"), "PRECONDITION: the cleric is silenced")
	return [cleric, fighter]


func test_an_empty_bag_names_the_silenced_cleric() -> void:
	var p := _party({})
	var r := AutoHeal.run(p)
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "Cleric is silenced")
	assert_eq((p[1] as Combatant).current_hp, 400, "nothing happened")


## A bag holding nothing that cures silence (or heals) still points at the silence, not at MP.
func test_a_bag_without_a_cure_names_the_silenced_cleric() -> void:
	var p := _party({"tent": 1})
	var r := AutoHeal.run(p)
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "Cleric is silenced")
	assert_false(str(r["text"]).contains("MP"), "MP is not the problem: " + str(r["text"]))


## CONTROL: the same party with Echo Herbs is cured and healed, so the refusal above is only for when it's stuck.
func test_echo_herbs_unstick_it() -> void:
	var p := _party({"echo_herbs": 1})
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_false((p[0] as Combatant).has_status("silence"))
	assert_gt((p[1] as Combatant).current_hp, 400, "the cleric's Cure landed: " + str(r["text"]))


## CONTROL: a silenced member with no spell that would help is not blamed; the old wording stands.
func test_a_silenced_fighter_is_not_blamed() -> void:
	var mage := _pc("Mage", "mage", 0)
	var fighter := _pc("Fighter", "fighter", 0)
	fighter.add_status("silence")
	mage.current_hp = 400
	var r := AutoHeal.run([mage, fighter])
	assert_false(r["ok"])
	assert_false(str(r["text"]).contains("silenced"), str(r["text"]))
