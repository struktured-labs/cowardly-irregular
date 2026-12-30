extends GutTest

## cowir-music's .944 picture at 200%: the ENEMIES list opened on "Fire · / Resist: Physical" with no name above them. ensure_control_visible scrolled the least it could, so the acting foe's box sat at the bottom and only the tail of the one above showed.


func _box(top: float, tall: float) -> Control:
	var b := Control.new()
	b.position = Vector2(0, top)
	b.size = Vector2(180, tall)
	autofree(b)
	return b


func test_a_foe_already_in_view_does_not_move_the_list() -> void:
	assert_eq(BattleUIManager.enemy_scroll_for(_box(40, 100), 0, 200.0), 0, "all of it shows")
	assert_eq(BattleUIManager.enemy_scroll_for(_box(140, 60), 0, 200.0), 0, "it ends exactly at the bottom")


func test_a_foe_below_the_view_brings_its_name_to_the_top() -> void:
	assert_eq(BattleUIManager.enemy_scroll_for(_box(180, 140), 0, 200.0), 180, "its name is the top line, not its last line the bottom")


func test_a_foe_above_the_view_brings_its_name_to_the_top() -> void:
	assert_eq(BattleUIManager.enemy_scroll_for(_box(0, 140), 120, 200.0), 0)


func test_a_foe_taller_than_the_view_still_shows_its_name() -> void:
	assert_eq(BattleUIManager.enemy_scroll_for(_box(180, 400), 0, 200.0), 180)


func test_the_follow_uses_it() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleUIManager.gd")
	var at: int = src.find("func _ensure_enemy_box_visible")
	var body: String = src.substr(at, src.find("\n\n\n", at) - at)
	assert_true("enemy_scroll_for(box, scroll.scroll_vertical, scroll.size.y)" in body, "the follow scrolls by it")
	assert_false("ensure_control_visible" in body, "and not by the least it can")
