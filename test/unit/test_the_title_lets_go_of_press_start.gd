extends GutTest

## "PRESS START" is painted into title_screen.png, so it never left: with a save the title menu has six rows and the
## last one, QUIT, was drawn over the painted words (seen 2026-12-28 in cowir-cutscenes' new-game picture). The menu
## now comes up over title_screen_menu.png, the same art with that band taken from title_key_art.png; and a TV remote,
## which has no Start, sees that picture from the first frame with "PRESS OK" pulsing where the words stood.

const TITLE := "res://src/ui/TitleScreen.gd"
const ART := "res://assets/sprites/ui/title_screen.png"
const CLEAN := "res://assets/sprites/ui/title_key_art.png"

var _remote_before: bool


func before_each() -> void:
	_remote_before = KeyLabel.tv_remote


func after_each() -> void:
	KeyLabel.tv_remote = _remote_before


func _img(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	assert_not_null(img, "%s opens" % path)
	return img


func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.004 and absf(a.g - b.g) < 0.004 and absf(a.b - b.b) < 0.004


func _title() -> Control:
	var t: Control = load(TITLE).new()
	add_child_autofree(t)
	await wait_frames(2)
	return t


func test_the_menu_picture_differs_from_the_art_only_where_the_words_are_painted() -> void:
	var art := _img(ART)
	var menu := _img(load(TITLE).MENU_BG_PATH)
	var clean := _img(CLEAN)
	if art == null or menu == null or clean == null:
		return
	assert_eq(menu.get_size(), art.get_size(), "same size as the art, so nothing moves when it fades in")
	var band: Rect2i = Rect2i(load(TITLE).PAINTED_PRESS_START)
	var outside_off := 0
	var inside_off := 0
	var words := 0
	for y in range(0, art.get_height(), 2):
		for x in range(0, art.get_width(), 2):
			var m := menu.get_pixel(x, y)
			if band.has_point(Vector2i(x, y)):
				if not _same(m, clean.get_pixel(x, y)):
					inside_off += 1
				if not _same(art.get_pixel(x, y), clean.get_pixel(x, y)):
					words += 1
			elif not _same(m, art.get_pixel(x, y)):
				outside_off += 1
	assert_gt(words, 100, "CONTROL: the art really has painted words in the band (%d differing samples)" % words)
	assert_eq(inside_off, 0, "inside the band the menu picture is the clean art: no painted words left")
	assert_eq(outside_off, 0, "outside the band it is the title art, logo and all")


func test_the_words_are_gone_once_the_menu_is_up() -> void:
	KeyLabel.tv_remote = false
	var t: Control = await _title()
	assert_almost_eq(t._bg_menu.modulate.a, 0.0, 0.01, "before Start the painted words show")
	assert_null(t._press_start, "with a pad or keyboard the painted PRESS START is the only one")
	t._transition_to_menu()
	await wait_seconds(0.8)
	assert_almost_eq(t._bg_menu.modulate.a, 1.0, 0.01, "with the menu up, the picture without the words covers them")
	assert_gt(t.get_children().find(t._bg_menu), t.get_children().find(t._bg_texture), "drawn over the art, not under it")
	assert_lt(t.get_children().find(t._bg_menu), t.get_children().find(t._menu_container), "and under the menu")


func test_a_tv_remote_is_told_to_press_ok_where_start_was_painted() -> void:
	KeyLabel.tv_remote = true
	if not KeyLabel.remote_only():
		pending("a pad is plugged in, so this is not a remote-only box")
		return
	var t: Control = await _title()
	assert_almost_eq(t._bg_menu.modulate.a, 1.0, 0.01, "a remote never sees the painted PRESS START")
	assert_not_null(t._press_start, "a remote is told what to press")
	if t._press_start == null:
		return
	assert_eq(t._press_start.text, "PRESS OK", "OK, the button a remote has")
	var spot: Rect2 = t.painted_press_start_on_screen()
	assert_almost_eq(t._press_start.get_rect().get_center().x, spot.get_center().x, 1.0, "where the painted words stood")
	assert_almost_eq(t._press_start.get_rect().get_center().y, spot.get_center().y, 1.0, "where the painted words stood")
	## As big as the painted words, for a TV across a room, judged on the DRAWN capitals (7 rows x the face's step), not the
	## asked size: the face snaps, so a size can look right and draw a step too big (.946's first try: 35 px against 27).
	var painted: float = t.PAINTED_LETTERS_H * spot.size.y / t.PAINTED_PRESS_START.size.y
	var drawn: float = float(UiFont.ROWS * UiFont.scale_for(t._press_start.get_theme_font_size("font_size")))
	assert_almost_eq(drawn / painted, 1.0, 0.15, "PRESS OK's capitals are %.0f px, the painted ones %.0f" % [drawn, painted])
	## CONTROL, derived from the face it measures (codex-sq-review / cowir-main 2026-12-30): the old share-of-the-band size
	## must draw FARTHER from the painted capitals than the chosen one. At nominal 9 (720p) it draws 35 px against 28; at
	## COWIR_UIFONT_NOMINAL=10 both land on 4x, so the arm cannot tell them apart there and says so instead of passing.
	var old_drawn: float = float(UiFont.ROWS * UiFont.scale_for(int(round(spot.size.y / 0.75))))
	if is_equal_approx(old_drawn, drawn):
		pending("on this face (nominal %d) the old size draws the same %.0f px step, so the control cannot judge" % [UiFont.nominal(), drawn])
	else:
		assert_gt(absf(old_drawn / painted - 1.0), absf(drawn / painted - 1.0),
			"CONTROL: the old size draws %.0f px against %.0f painted, farther than the chosen %.0f" % [old_drawn, painted, drawn])


func test_the_painted_words_are_found_on_any_screen_shape() -> void:
	## KEEP_ASPECT_COVERED: at 16:9 the band scales by the screen's own factor; at 4:3 the art is cropped at the sides.
	var t: Control = await _title()
	var vp: Vector2 = t._vp_size()
	var r: Rect2 = t.painted_press_start_on_screen()
	var s := maxf(vp.x / 960.0, vp.y / 540.0)
	assert_almost_eq(r.size.x, 209.0 * s, 0.5, "the band scales with the art")
	assert_almost_eq(r.get_center().x, vp.x / 2.0 + (481.5 - 480.0) * s, 1.5, "centred like the art: the words sit mid-screen")
	assert_gt(r.position.y, vp.y * 0.8, "near the bottom, where the art paints them")
