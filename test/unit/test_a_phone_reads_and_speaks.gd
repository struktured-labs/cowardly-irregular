extends GutTest

## The first pictures of the game on a phone (2026-12-24): text of 5 to 9 real pixels, tips that spoke of arrow keys and
## "R / W", a title offering L, R, Minus and Plus, and upright 300 empty pixels above the picture.

const VG := preload("res://src/ui/VirtualGamepad.gd")

var _pad
var _scale: float


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_scale = GameState.text_size_scale
	GameState.text_size_scale = 1.0
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	add_child_autofree(sv)
	_pad = VG.new()
	sv.add_child(_pad)
	_pad._build()


func after_each() -> void:
	if is_instance_valid(_pad):
		_pad._hide_pad()
	GameState.text_size_scale = _scale
	TextScale.touch_factor = 0.0
	TextScale.touch_min_px = 0
	TextScale.touch_row_px = 0
	TextScale.touch_target_px = 0
	RealPads.touch_pad = false
	RealPads.touch_words = {}
	Input.emulate_mouse_from_touch = true


func test_text_grows_with_how_small_the_picture_is() -> void:
	assert_eq(TextScale.scaled(16), 16, "CONTROL: a screen at full size changes nothing")
	_pad._grow_the_text(1280.0 / 693.0)
	assert_eq(TextScale.scaled(16), 24, "sideways: half as large again")
	assert_gte(TextScale.scaled(9) * 693.0 / 1280.0, 10.5, "and the smallest label is about 11 real pixels")
	_pad._grow_the_text(1280.0 / 390.0)
	assert_eq(TextScale.scaled(16), 32, "upright: double")
	GameState.text_size_scale = 2.0
	_pad._grow_the_text(1280.0 / 693.0)
	assert_eq(TextScale.scaled(16), 32, "a player who chose larger text keeps it")
	assert_eq(GameState.text_size_scale, 2.0, "and their setting is never written")
	_pad._hide_pad()
	GameState.text_size_scale = 1.0
	assert_eq(TextScale.scaled(16), 16, "the buttons gone, so is the growth")


func test_a_menu_row_is_tall_enough_for_a_thumb() -> void:
	var menu := Win98Menu.new()
	add_child_autofree(menu)
	assert_eq(menu._line_row_height(), Win98Menu.ITEM_HEIGHT, "CONTROL: 24 px rows elsewhere")
	_pad._grow_the_text(1280.0 / 693.0)
	assert_eq(menu._line_row_height(), 48)
	assert_gte(TextScale.touch_target_px * 693.0 / 1280.0, 44.0)
	_pad._grow_the_text(1280.0 / 320.0)
	assert_gte(TextScale.touch_target_px * 320.0 / 1280.0, 44.0)
	_pad._hide_pad()
	assert_eq(TextScale.touch_target_px, 0)


func test_tips_say_what_the_buttons_say() -> void:
	_pad._context = "battle"
	RealPads.touch_words = {JOY_BUTTON_LEFT_SHOULDER: "Defer", JOY_BUTTON_RIGHT_SHOULDER: "Advance", JOY_BUTTON_B: "OK", JOY_BUTTON_Y: "Menu"}
	assert_eq(TutorialHints.resolve_tokens("{advance} {defer} {confirm} {move} {field_menu}"), "Advance Defer OK the thumbstick Menu")
	RealPads.touch_pad = false
	assert_string_contains(TutorialHints.resolve_tokens("{move}"), "arrow keys", "CONTROL: a keyboard keeps its keys")


func test_the_title_offers_only_what_works_there() -> void:
	var names: Array = TouchLayout.plan(Vector2(844, 390), Rect2(75, 0, 693, 390), "title", 1.0)["buttons"].map(func(b): return b["name"])
	names.sort()
	assert_eq(names, ["back", "ok"])


func test_upright_the_picture_hangs_at_the_top() -> void:
	var window := Vector2(390, 844)
	var centred := Rect2(0, 312, 390, 219)
	var shift := TouchLayout.picture_shift(window, centred, 1.0)
	assert_eq(centred.position + shift, Vector2(0, TouchLayout.UPRIGHT_TOP))
	assert_eq(TouchLayout.picture_shift(Vector2(844, 390), Rect2(75, 0, 693, 390), 1.0), Vector2.ZERO, "sideways it stays")
	var moved := Rect2(centred.position + shift, centred.size)
	for b in TouchLayout.plan(window, moved, "battle", 1.0)["buttons"]:
		assert_gt(b["at"].y - b["radius"], moved.end.y, "%s is below it" % b["name"])


func test_the_hint_bar_leaves_the_strip_its_room() -> void:
	var scene = load("res://src/battle/BattleScene.gd").new()
	var ui := Control.new()
	ui.name = "UI"
	scene.add_child(ui)
	var bar := PanelContainer.new()
	bar.name = "InputHintBar"
	ui.add_child(bar)
	var label := Label.new()
	label.name = "HintLabel"
	bar.add_child(label)
	scene._let_the_touch_buttons_speak()
	assert_false(bar.visible, "nothing to say, so no bar")
	label.text = "queued 2/4"
	scene._let_the_touch_buttons_speak()
	assert_true(bar.visible, "a queue readout brings it back")
	label.text = ""
	RealPads.touch_pad = false
	scene._let_the_touch_buttons_speak()
	assert_true(bar.visible, "and without the touch buttons it is always there")
	scene.free()


func test_a_damage_number_is_not_a_font_size() -> void:
	assert_eq(DamageNumber.pixel_scale_for(DamageNumber.BASE_PX), 3, "CONTROL: three elsewhere")
	_pad._grow_the_text(1280.0 / 693.0)
	assert_eq(DamageNumber.pixel_scale_for(DamageNumber.BASE_PX), 5, "it grows by the factor; the text floor drew an 18 across half the party")


func test_the_tutorial_card_really_grows() -> void:
	var small := UiFont.scale_for(TextScale.scaled(14))
	_pad._grow_the_text(1280.0 / 693.0)
	var card := TutorialHint.new()
	add_child_autofree(card)
	assert_gt(UiFont.scale_for(card._body_label.get_theme_font_size("font_size")), small, "in whole steps of the face, not in a number it rounds away")


func test_the_quest_log_tip_names_the_button_once() -> void:
	RealPads.touch_words = {JOY_BUTTON_Y: "Menu"}
	assert_eq(TutorialHints.resolve_tokens("Open the menu ({field_menu}) and"), "Open the Menu and")


func test_the_map_legend_closes_up_again() -> void:
	var map := OverworldMinimap.new()
	map._bg = ColorRect.new()
	for i in 3:
		var label := Label.new()
		label.text = "Village"
		label.add_theme_font_size_override("font_size", 9)
		add_child_autofree(label)
		map._legend_rows.append([autofree(ColorRect.new()), label])
	map._on_text_size_changed(1.0)
	var before: float = (map._legend_rows[1][1].position.y - map._legend_rows[0][1].position.y)
	_pad._grow_the_text(1280.0 / 390.0)
	map._on_text_size_changed(2.0)
	assert_gt((map._legend_rows[1][1].position.y - map._legend_rows[0][1].position.y), before, "CONTROL: held upright the rows part")
	for _f in 3:
		await get_tree().process_frame  # a frame drawn at the large size is what the label remembers
	_pad._grow_the_text(0.0)
	map._on_text_size_changed(1.0)
	assert_eq((map._legend_rows[1][1].position.y - map._legend_rows[0][1].position.y), before, "and close up when the phone is turned back")
	map._bg.free()
	map.free()


func test_a_card_has_its_own_words_on_a_phone() -> void:
	assert_eq(TouchLayout.CONTEXTS["battle"]["stick"], "upright", "PRECONDITION: held sideways a fight has no thumbstick")
	for id in ["first_battle", "advance_defer"]:
		var hint: Dictionary = TutorialHints.HINTS[id]
		var said: String = TutorialHints.words_of(str(hint["body"]), str(hint["touch_body"]))
		assert_eq(said, hint["touch_body"], id)
		assert_false(said.contains("thumbstick") or said.contains("Press ") or said.contains("{"), said)
	RealPads.touch_pad = false
	assert_string_contains(TutorialHints.words_of(TutorialHints.HINTS["first_battle"]["body"], TutorialHints.HINTS["first_battle"]["touch_body"]), "arrow keys", "CONTROL: nobody else is told to tap")


func _open_menu(rows: Array) -> Win98Menu:
	var host := Control.new()
	add_child_autofree(host)
	var menu := Win98Menu.new()
	host.add_child(menu)
	menu.battle_mode = true
	menu.is_root_menu = true
	menu.menu_items.assign(rows)
	return menu


func test_advance_is_lit_only_while_the_queue_has_room() -> void:
	assert_false(Win98Menu.advance_has_room(get_tree()), "no menu, nothing to add to")
	var menu := _open_menu([{"id": "a", "label": "Attack"}])
	menu._max_queue_size = 2
	assert_true(Win98Menu.advance_has_room(get_tree()))
	menu._queued_actions.append({"id": "a"})
	assert_true(Win98Menu.advance_has_room(get_tree()), "one of two")
	menu._queued_actions.append({"id": "a"})
	assert_false(Win98Menu.advance_has_room(get_tree()), "full")


func test_the_open_log_names_no_stick() -> void:
	var view = load("res://src/battle/FullLogView.gd").new()
	view.close_btn = autofree(Button.new())
	add_child_autofree(view)
	assert_eq(view.close_btn.text, "✕ Close")
	RealPads.touch_pad = false
	view.refresh_caption()
	assert_string_contains(view.close_btn.text, "(", "CONTROL: a keyboard is told its key")


func test_the_longest_battle_word_fits_without_becoming_a_tiny_line() -> void:
	var font := UiFont.display()
	var word: String = TouchLayout.CATALOG.advance.word
	assert_eq(word, "Advance")
	for scale in [1.0, 1280.0 / 693.0, 1280.0 / 390.0, 4.0]:
		var radius: float = 30.0 * scale
		var height := radius * 0.6
		var width := radius * 1.72
		var px := maxi(UiFont.nominal() * 2, roundi(height))
		var measured := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var fit := VG.word_fit(width, height, measured, font.get_ascent(px))
		assert_lte(measured * fit.x, width + 0.01)
		assert_gte(UiFont.ROWS * UiFont.scale_for(px) * fit.y / scale, 11.0)
		assert_gte(fit.x / fit.y, 0.749)
