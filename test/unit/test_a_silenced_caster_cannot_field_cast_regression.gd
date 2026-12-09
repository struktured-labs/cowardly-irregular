extends GutTest

## #525: silence stays on after a fight and blocks casting (JobSystem.can_use_ability). Auto-Heal honoured that and
## told the player "Cleric is silenced, and there's nothing to cure it with", while the Abilities menu's field Cast
## went straight to FieldCast.cast, which never checked: the same silenced cleric cast Cure from the menu.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _pair(silenced: bool) -> Array:
	var cleric := _pc("Cleric", 60)
	cleric.learned_abilities.append("cure")
	if silenced:
		cleric.add_status("silence")
	var fighter := _pc("Fighter", 0)
	fighter.current_hp = 500
	return [cleric, fighter]


func test_a_silenced_cleric_cannot_cast_cure_from_the_menu() -> void:
	var p := _pair(true)
	var cleric: Combatant = p[0]
	var fighter: Combatant = p[1]
	assert_false(JobSystem.can_use_ability(cleric, "cure"), "PRECONDITION: the game's rule is that silence blocks casting")
	var r := FieldCast.cast(cleric, "cure", [fighter])
	assert_false(bool(r["ok"]), "the cast is refused: " + str(r["text"]))
	assert_string_contains(str(r["text"]), "silenced")
	assert_eq(fighter.current_hp, 500, "no HP restored")
	assert_eq(cleric.current_mp, 60, "no MP spent")


## Auto-Heal and the menu now say the same thing about the same cleric.
func test_auto_heal_agrees() -> void:
	var p := _pair(true)
	var r := AutoHeal.run(p)
	assert_false(bool(r["ok"]), str(r["text"]))
	assert_string_contains(str(r["text"]), "silenced")


## CONTROL: the same cast without the silence lands.
func test_without_silence_the_cast_lands() -> void:
	var p := _pair(false)
	var cleric: Combatant = p[0]
	var fighter: Combatant = p[1]
	var r := FieldCast.cast(cleric, "cure", [fighter])
	assert_true(bool(r["ok"]), str(r["text"]))
	assert_gt(fighter.current_hp, 500)
	assert_lt(cleric.current_mp, 60)
