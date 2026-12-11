extends GutTest

## #525: Regen gave up on the whole party when its lowest member was out of reach. Recreatio is self-only, so a Fighter
## lower than the one who knows it ended the stage, and that caster, also below the line, was never regened.


func _pc(cname: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "fighter"}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = 100
	return c


func test_a_self_regen_still_lands_when_someone_lower_is_out_of_reach() -> void:
	var fighter := _pc("Fighter", 200)
	var knight := _pc("Knight", 300)
	knight.learned_abilities.append("regenerate")
	assert_eq(FieldCast.target_mode(JobSystem.get_ability("regenerate")), "self", "PRECONDITION: Recreatio is self-only")
	var r := AutoHeal.run([fighter, knight])
	assert_eq(int(fighter.current_hp), 200, "PRECONDITION-AFTER: no one can reach the Fighter: " + str(r.get("text", "")))
	assert_gt(int(knight.current_hp), 300, "the Knight still regened themselves: " + str(r.get("text", "")))


## Control: with the Knight lowest, the self-regen lands either way, so the guard is about passing over the Fighter.
func test_a_self_regen_lands_when_the_caster_is_lowest() -> void:
	var fighter := _pc("Fighter", 300)
	var knight := _pc("Knight", 200)
	knight.learned_abilities.append("regenerate")
	var r := AutoHeal.run([fighter, knight])
	assert_gt(int(knight.current_hp), 200, "the Knight regened themselves: " + str(r.get("text", "")))
