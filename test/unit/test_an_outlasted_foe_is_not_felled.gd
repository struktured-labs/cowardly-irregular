extends GutTest

## #1255: after the Cleric's duel the banner read "THE GRINDING WOUND FELLED", but the Wound is only outlasted and still stands. The Bard's Courtier is swayed, not felled.


func _boss(alive: bool, swayed: int = 0) -> Combatant:
	var b := Combatant.new()
	b.initialize({"name": "The Grinding Wound", "max_hp": 100, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	add_child_autofree(b)
	b.is_alive = alive
	if swayed > 0:
		b.set_meta("_swayed_stacks", swayed)
	return b


func test_a_boss_that_went_down_is_felled() -> void:
	assert_eq(VictoryOverlay.foe_fate(_boss(false)), "FELLED", "CONTROL: a kill still says FELLED")


func test_a_boss_still_standing_is_outlasted() -> void:
	assert_eq(VictoryOverlay.foe_fate(_boss(true)), "OUTLASTED", "the Cleric's duel: she held out, the Wound stands")


func test_a_swayed_boss_is_won_over() -> void:
	assert_eq(VictoryOverlay.foe_fate(_boss(true, 3)), "WON OVER", "the Bard's duel: the Courtier is talked round, not cut down")


func test_the_banner_asks_the_boss_not_a_fixed_word() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/VictoryOverlay.gd")
	var at := src.find("func _build_subtitle")
	assert_gt(at, -1, "the subtitle builder exists")
	var body := src.substr(at, src.find("\n\n\n", at) - at)
	assert_true(body.contains("foe_fate("), "the subtitle reads the boss's fate")
	assert_false(body.contains("\"%s FELLED\""), "no fixed FELLED left in it")
