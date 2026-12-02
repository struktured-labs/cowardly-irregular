extends GutTest

## Settings → Text Size is "Scale dialogue text size". CutsceneDialogue multiplies
## speaker, body, and the continue hint through TextScale. BattleDialogue (boss
## intro, low-HP taunt, defeat line) kept 14/13/10, so 200% still drew the
## pre-fight lines at the default size — and simply scaling those three fonts
## paints the name through the line and the continue hint past the box.
## The panel grows with the same fonts. 100% uses the 2x body face, so the
## box is taller than the historical 120px panel; 80% floors at BOX_HEIGHT.

var _saved_scale: float = 1.0


func before_each() -> void:
	if GameState and "text_size_scale" in GameState:
		_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	if GameState and "text_size_scale" in GameState:
		GameState.text_size_scale = _saved_scale


func _box() -> BattleDialogue:
	var box := BattleDialogue.new()
	add_child_autofree(box)
	return box


func _wrapped(text: String, font: Font, width: float, fsz: int) -> float:
	var tp := TextParagraph.new()
	tp.width = width
	tp.add_string(text, font, fsz)
	return tp.get_size().y


## A body that fits the 100% body slot and does not fit that same slot at 200% unscaled.
func _body_that_overflows_the_unscaled_slot(width: float, slot_h: float) -> String:
	var font := ThemeDB.fallback_font
	var body_px := TextScale.scaled(14)
	var text := ""
	for i in 40:
		text += "sovereign%d " % i
		var h100 := _wrapped(text, font, width, body_px)
		var h200 := _wrapped(text, font, width, body_px * 2)
		if h100 <= slot_h - 4.0 and h200 > slot_h:
			return text.strip_edges()
		if h100 > slot_h - 4.0:
			break
	return ""


func test_one_hundred_percent_uses_the_body_face_and_fits_the_box() -> void:
	GameState.text_size_scale = 1.0
	var box := _box()
	box.show_boss_intro("Cave Rat King", ["Cave Rat King: Kneel, irregular."])
	assert_eq(box._speaker_label.get_theme_font_size("font_size"), TextScale.scaled(14),
		"100% speaker is the body size")
	assert_eq(box._text_label.get_theme_font_size("normal_font_size"), TextScale.scaled(14),
		"100% body is the 2x pixel face, not the old 1x 13px")
	assert_eq(box._advance_hint.get_theme_font_size("font_size"), TextScale.scaled(14),
		"100% continue hint is the body size, not the old 1x 10px")
	assert_gte(int(box._dialogue_box.size.y), BattleDialogue.BOX_HEIGHT,
		"100% panel is at least the authored floor, and grows to fit the 2x face")
	var speaker := box._speaker_label
	var speaker_font := speaker.get_theme_font("font")
	var speaker_px := speaker.get_theme_font_size("font_size")
	assert_lte(speaker.position.y + speaker_font.get_height(speaker_px), box._text_label.position.y + 1.0,
		"the boss name must sit above the line, not through it")
	assert_lte(box._text_label.position.y + box._text_label.size.y, box._dialogue_box.size.y,
		"the body slot must stay inside the panel")
	var hint := box._advance_hint
	var hint_font := hint.get_theme_font("font")
	var hint_px := hint.get_theme_font_size("font_size")
	var hint_w := hint_font.get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_px).x
	assert_lte(hint.position.y + hint_font.get_height(hint_px), box._dialogue_box.size.y - float(BattleDialogue.TILE_SIZE),
		"the continue hint must stay above the bottom border")
	assert_lte(hint.position.x + hint_w, box._dialogue_box.size.x - float(BattleDialogue.TILE_SIZE),
		"the continue hint must stay inside the right border")


func test_a_larger_text_size_enlarges_the_boss_line_and_keeps_it_in_the_box() -> void:
	GameState.text_size_scale = 1.0
	var probe := _box()
	probe.show_boss_intro("Cave Rat King", ["Cave Rat King: Hi."])
	var width := probe._text_label.size.x
	var slot_100: float = probe._text_label.size.y
	var body := _body_that_overflows_the_unscaled_slot(width, slot_100)
	assert_ne(body, "", "CONTROL: the fixture must be a line the 100% slot can hold and the unscaled 200% slot cannot")
	var font := ThemeDB.fallback_font
	assert_lte(_wrapped(body, font, width, TextScale.scaled(14)), slot_100, "CONTROL: this line fits the 100% body")
	assert_gt(_wrapped(body, font, width, TextScale.scaled(14) * 2), slot_100, "CONTROL: this line does not fit the unscaled 200% body in the 100% slot")

	GameState.text_size_scale = 2.0
	var box := _box()
	box.show_boss_intro("Cave Rat King", ["Cave Rat King: %s" % body])
	assert_eq(box._speaker_label.get_theme_font_size("font_size"), TextScale.scaled(14),
		"the boss name must use Text Size, the same helper cutscene dialogue uses")
	assert_eq(box._text_label.get_theme_font_size("normal_font_size"), TextScale.scaled(14),
		"the boss line must use Text Size")
	assert_eq(box._advance_hint.get_theme_font_size("font_size"), TextScale.scaled(14),
		"the continue hint must use Text Size")
	assert_gt(int(box._dialogue_box.size.y), BattleDialogue.BOX_HEIGHT,
		"the panel must grow, or the larger glyphs have nowhere to go")

	var speaker := box._speaker_label
	var speaker_font := speaker.get_theme_font("font")
	var speaker_px := speaker.get_theme_font_size("font_size")
	assert_lte(speaker.position.y + speaker_font.get_height(speaker_px), box._text_label.position.y + 1.0,
		"the boss name must sit above the line, not through it")

	var shaped := _wrapped(body, box._text_label.get_theme_font("normal_font"), width, box._text_label.get_theme_font_size("normal_font_size"))
	assert_lte(shaped, box._text_label.size.y, "the boss line must fit inside the body slot")
	assert_lte(box._text_label.position.y + box._text_label.size.y, box._dialogue_box.size.y,
		"the body slot must stay inside the panel")

	var hint := box._advance_hint
	var hint_font := hint.get_theme_font("font")
	var hint_px := hint.get_theme_font_size("font_size")
	var hint_w := hint_font.get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_px).x
	assert_lte(hint.position.y + hint_font.get_height(hint_px), box._dialogue_box.size.y - float(BattleDialogue.TILE_SIZE),
		"the continue hint must stay above the bottom border")
	assert_lte(hint.position.x + hint_w, box._dialogue_box.size.x - float(BattleDialogue.TILE_SIZE),
		"the continue hint must stay inside the right border")
	assert_gte(hint.position.x, float(BattleDialogue.TILE_SIZE),
		"the continue hint must stay inside the left border")


func test_the_smaller_text_size_shrinks_the_font_and_keeps_the_panel() -> void:
	GameState.text_size_scale = 0.8
	var box := _box()
	box.show_boss_intro("Cave Rat King", ["Cave Rat King: Kneel, irregular."])
	assert_eq(box._text_label.get_theme_font_size("normal_font_size"), TextScale.scaled(14),
		"80% must shrink the boss line")
	assert_eq(box._speaker_label.get_theme_font_size("font_size"), TextScale.scaled(14))
	assert_eq(box._advance_hint.get_theme_font_size("font_size"), TextScale.scaled(14))
	assert_gte(int(box._dialogue_box.size.y), BattleDialogue.BOX_HEIGHT,
		"80% floors the panel at BOX_HEIGHT; smaller glyphs fit the existing slots")
	assert_lte(box._text_label.position.y + box._text_label.size.y, box._dialogue_box.size.y)
