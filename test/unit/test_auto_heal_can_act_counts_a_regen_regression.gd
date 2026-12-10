extends GutTest

## #525: can_act (what lights the field row and lets H act) only counted heal, revive and cleanse spells. A Cleric who
## knows only Regen, beside a Fighter below 70% HP, greyed the row though run() would cast the Regen.


func _pc(cname: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "cleric"}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 0
	return c


func _party(fighter_hp: int) -> Array:
	var cleric := _pc("Cleric", 1000)
	cleric.learned_abilities.append("regen")
	cleric.current_mp = 100
	return [_pc("Fighter", fighter_hp), cleric]


func test_a_regen_below_the_line_lights_the_row() -> void:
	var p := _party(500)
	assert_true(AutoHeal.can_act(p), "Regen can help the Fighter at 50%")
	var r := AutoHeal.run(p)
	assert_true(bool(r.get("ok", false)), "PRECONDITION-AFTER: run() agrees it could act: " + str(r.get("text", "")))


## Regen waits for anyone below 70%: at 80% run() casts nothing, so the row greys.
func test_a_regen_above_the_line_leaves_the_row_grey() -> void:
	assert_false(AutoHeal.can_act(_party(800)), "no Regen at 80%, so nothing can act")


## Something more urgent pending that nothing can fix (a doom, no Esuna): run() holds the Regen, so the row greys.
func test_a_regen_held_by_a_doom_leaves_the_row_grey() -> void:
	var p := _party(500)
	var mage := _pc("Mage", 1000)
	mage.doom_counter = 3
	p.append(mage)
	assert_false(AutoHeal.can_act(p), "the Regen waits behind the doom, so nothing can act")
