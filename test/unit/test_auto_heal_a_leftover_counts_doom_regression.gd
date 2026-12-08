extends GutTest

## #525: a Potion topped off the doomed Fighter and nobody knew a cleansing spell, but the summary counted only what an
## item can lift, so it ended at the Potion and never said the Fighter was still doomed. Doom now counts as ailing.


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _party(doomed: bool, esuna: bool) -> Array:
	var cleric := _pc("Cleric", 0)
	var fighter := _pc("Fighter", 0)
	if esuna:
		cleric.learned_abilities.append("esuna")
	fighter.current_hp = 990
	if doomed:
		fighter.doom_counter = 3
	fighter.inventory["potion"] = 1
	return [cleric, fighter]


func _lines(p: Array) -> Array:
	var r := AutoHeal.run(p)
	assert_true(r["ok"], "the Potion was used: " + str(r["text"]))
	assert_eq((p[1] as Combatant).current_hp, 1000, "PRECONDITION: the Potion topped the Fighter off")
	return r["lines"]


func test_a_doom_left_is_named() -> void:
	assert_eq(str(_lines(_party(true, false)).back()), "Nobody knows a cleansing spell, and no item cures it: 1 still ailing")


## CONTROL: the Cleric knows Esuna but has no MP, so MP is why the doom is left.
func test_a_known_esuna_without_mp_says_mp() -> void:
	assert_eq(str(_lines(_party(true, true)).back()), "Out of MP and items: 1 still ailing")


## CONTROL: no doom, nothing left, so no leftover line.
func test_no_doom_leaves_nothing_to_name() -> void:
	for line in _lines(_party(false, false)):
		assert_false(str(line).contains("still"), "nothing is left: " + str(line))
