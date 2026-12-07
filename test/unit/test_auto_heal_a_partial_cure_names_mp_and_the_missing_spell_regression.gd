extends GutTest

## #525: an Antidote cured the rogue, the cleric had no MP left, and the fighter stayed hurt and blind. The cleric
## knew Cure but nobody knew Esuna, and the leftover line said only "Out of MP and items". It now also names the
## spell nobody knows, as the refusal does.


func _pc(cname: String, job: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(spells: Array, blind: bool, fallen_bard: bool) -> Array:
	var fighter := _pc("Fighter", "fighter", 100)
	var rogue := _pc("Rogue", "rogue", 100)
	var cleric := _pc("Cleric", "cleric", 0)
	fighter.current_hp = 500
	if blind:
		fighter.add_status("blind")
	rogue.add_status("poison")
	rogue.inventory["antidote"] = 1
	for s in spells:
		cleric.learned_abilities.append(s)
	var p: Array = [fighter, rogue, cleric]
	if fallen_bard:
		var bard := _pc("Bard", "bard", 0)
		bard.current_hp = 0
		bard.is_alive = false
		p.append(bard)
	return p


func _check(r: Dictionary, missing: String, left: Array) -> void:
	assert_true(r["ok"], "PRECONDITION: the Antidote cured the rogue: " + str(r["text"]))
	var want := "Out of MP and items, and nobody knows a %s spell" % missing
	assert_string_contains(str(r["text"]), want)
	var last := str((r["lines"] as Array).back())
	assert_string_contains(last, want)
	for l in left:
		assert_string_contains(last, str(l))


func test_cure_known_esuna_unknown_names_the_cleansing_spell() -> void:
	_check(AutoHeal.run(_party(["cure"], true, false)), "cleansing", ["1 still hurt", "1 still ailing"])


func test_esuna_known_cure_unknown_names_the_healing_spell() -> void:
	_check(AutoHeal.run(_party(["esuna"], true, false)), "healing", ["1 still hurt", "1 still ailing"])


func test_cure_known_raise_unknown_names_the_revival_spell() -> void:
	_check(AutoHeal.run(_party(["cure", "esuna"], false, true)), "revival", ["1 still down", "1 still hurt"])


## CONTROL: every spell needed is known and only MP is short: the old wording stands, with nothing named.
func test_every_spell_known_keeps_the_old_wording() -> void:
	var r := AutoHeal.run(_party(["cure", "esuna"], true, false))
	assert_true(r["ok"], str(r["text"]))
	assert_string_contains(str(r["text"]), "Out of MP and items,")
	assert_false(str(r["text"]).to_lower().contains("nobody knows"), str(r["text"]))
