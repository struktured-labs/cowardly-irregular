extends GutTest

## The TURN ORDER names were 10 and 11, which the pixel face draws at its ~7 px step at 100% and 125% (battle sweep 40851).

const UIScript = preload("res://src/battle/BattleUIManager.gd")

var _was: float


func before_each() -> void:
	_was = float(GameState.text_size_scale)
	GameState.text_size_scale = 1.0


func after_each() -> void:
	GameState.text_size_scale = _was


func _name_px(is_current: bool) -> int:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Goblin A"
	var ui = UIScript.new(null)
	var card: PanelContainer = ui._create_ctb_entry(c, is_current, false, 1)
	add_child_autofree(card)
	var l := card.find_child("NameLabel", true, false) as Label
	assert_not_null(l, "CONTROL: the card has its name label")
	return l.get_theme_font_size("font_size") if l else 0


func test_the_read_size_is_the_faces_2x_step() -> void:
	assert_eq(UiFont.scale_for(UIScript.ctb_name_px()), 2, "the name size draws 2x")
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "CONTROL: one under the face's 2x size draws the small step")


func test_every_turn_order_name_draws_2x_at_100() -> void:
	for is_current in [true, false]:
		var px := _name_px(is_current)
		assert_gte(UiFont.scale_for(px), 2, "%s name built at %d, the small step" % ["current" if is_current else "queued", px])
