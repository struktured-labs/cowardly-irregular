extends GutTest

## #525: with nothing to heal, Auto-Heal refused with "Everyone is already at full HP, up and clear of ailments"
## even when a member was permanently dead (permakilled), whom no revive reaches. The refusal was right and the
## sentence was false. Now it names who can't be brought back.


func _pc(cname: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "fighter"}
	add_child_autofree(c)
	return c


func test_a_permanently_dead_member_is_named_not_called_up() -> void:
	var bram := _pc("Bram")
	var rogue := _pc("Rogue")
	rogue.current_hp = 0
	rogue.is_alive = false
	rogue.status_effects.append("permakilled")
	assert_false(rogue.can_be_revived(), "PRECONDITION: permakilled can't be revived")
	var r := AutoHeal.run([bram, rogue])
	assert_false(r["ok"], "still a refusal: there is nothing Auto-Heal can do")
	assert_false(str(r["text"]).contains("up and clear"), "must not call the party up: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "Rogue")
	assert_eq(r["lines"][0], r["text"], "the readout shows the same sentence")


## CONTROL: a party that really is all up keeps the old sentence.
func test_an_all_up_party_keeps_the_full_hp_sentence() -> void:
	var r := AutoHeal.run([_pc("Bram"), _pc("Rogue")])
	assert_false(r["ok"])
	assert_eq(str(r["text"]), "Everyone is already at full HP, up and clear of ailments.")
