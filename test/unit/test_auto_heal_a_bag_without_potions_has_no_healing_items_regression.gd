extends GutTest

## #525: a fighter at half HP, nobody who knows a healing spell, and a bag holding only Antidotes. Auto-Heal said
## "Not enough MP, and no usable items, to help anyone." because the bag was not EMPTY, though nothing in it heals.
## The refusal now says what is true: no one can cast a healing spell and there are no healing items.


func _pc(cname: String, job: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = 100
	return c


func _party() -> Array:
	var fighter := _pc("Fighter", "fighter")
	var rogue := _pc("Rogue", "rogue")
	fighter.current_hp = 500
	rogue.inventory["antidote"] = 2
	assert_true((AutoHeal.gather([fighter, rogue])["healers"] as Array).is_empty(), "PRECONDITION: nobody knows a heal")
	return [fighter, rogue]


func test_antidotes_alone_are_not_healing_items() -> void:
	var p := _party()
	var r := AutoHeal.run(p)
	assert_false(r["ok"], str(r["text"]))
	assert_eq((p[0] as Combatant).current_hp, 500, "nothing happened")
	assert_eq(int((p[1] as Combatant).inventory["antidote"]), 2, "no Antidote spent on a wound")
	assert_string_contains(str(r["text"]), "No one in the party can cast a healing spell")
	assert_false(str(r["text"]).contains("MP"), "MP is not the problem: " + str(r["text"]))


## CONTROL: a Potion in the same bag heals the fighter, so the refusal is only for a bag with nothing that heals.
func test_a_potion_heals_the_fighter() -> void:
	var p := _party()
	(p[1] as Combatant).inventory["potion"] = 1
	var r := AutoHeal.run(p)
	assert_true(r["ok"], str(r["text"]))
	assert_gt((p[0] as Combatant).current_hp, 500, str(r["text"]))
