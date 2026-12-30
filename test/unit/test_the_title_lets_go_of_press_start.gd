extends GutTest

## "PRESS START" is painted into title_screen.png, so it never left: with a save the title menu has six rows and the
## last one, QUIT, was drawn over the painted words (seen 2026-12-28 in cowir-cutscenes' new-game picture). The menu
## now comes up over title_screen_menu.png, the same art with that band taken from title_key_art.png; and a TV remote,
## which has no Start, sees that picture from the first frame with "PRESS OK" pulsing where the words stood.

const TITLE := "res://src/ui/TitleScreen.gd"
const ART := "res://assets/sprites/ui/title_screen.png"
const CLEAN := "res://assets/sprites/ui/title_key_art.png"

var _remote_before: bool
var _devices_before: Variant
var _hand_before: bool
var _touch_before: bool


func before_each() -> void:
	_remote_before = KeyLabel.tv_remote
	_devices_before = RealPads.fake_devices
	_hand_before = RealPads.remote_in_hand
	_touch_before = RealPads.touch_pad


func after_each() -> void:
	KeyLabel.tv_remote = _remote_before
	RealPads.fake_devices = _devices_before
	RealPads.remote_in_hand = _hand_before
	RealPads.touch_pad = _touch_before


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
	assert_true(t._bg_texture.visible, "the painted title is visible before Start")
	assert_null(t._press_start, "with a pad or keyboard the painted PRESS START is the only one")
	t._transition_to_menu()
	await wait_seconds(0.8)
	assert_almost_eq(t._bg_menu.modulate.a, 1.0, 0.01, "with the menu up, the picture without the words covers them")
	assert_not_null(t._bg_menu.texture, "the menu art loaded")
	assert_false(t._bg_texture.visible, "translucent menu pixels cannot reveal the old letters")
	assert_gt(t.get_children().find(t._bg_menu), t.get_children().find(t._bg_texture), "drawn over the art, not under it")
	assert_lt(t.get_children().find(t._bg_menu), t.get_children().find(t._menu_container), "and under the menu")


func test_a_tv_remote_is_told_to_press_ok_where_start_was_painted() -> void:
	KeyLabel.tv_remote = true
	if not KeyLabel.remote_only():
		pending("a pad is plugged in, so this is not a remote-only box")
		return
	var t: Control = await _title()
	assert_almost_eq(t._bg_menu.modulate.a, 1.0, 0.01, "a remote never sees the painted PRESS START")
	assert_false(t._bg_texture.visible, "the painted title is hidden from the first frame")
	assert_not_null(t._press_start, "a remote is told what to press")
	if t._press_start == null:
		return
	assert_eq(t._press_start.text, "PRESS OK", "OK, the button a remote has")
	var spot: Rect2 = t.painted_press_start_on_screen()
	assert_almost_eq(t._press_start.get_rect().get_center().x, spot.get_center().x, 1.0, "where the painted words stood")
	assert_almost_eq(t._press_start.get_rect().get_center().y, spot.get_center().y, 1.0, "where the painted words stood")


func test_the_painted_words_are_found_on_any_screen_shape() -> void:
	## KEEP_ASPECT_COVERED: at 16:9 the band scales by the screen's own factor; at 4:3 the art is cropped at the sides.
	var t: Control = await _title()
	var vp: Vector2 = t._vp_size()
	var r: Rect2 = t.painted_press_start_on_screen()
	var s := maxf(vp.x / 960.0, vp.y / 540.0)
	assert_almost_eq(r.size.x, 209.0 * s, 0.5, "the band scales with the art")
	assert_almost_eq(r.get_center().x, vp.x / 2.0 + (481.5 - 480.0) * s, 1.5, "centred like the art: the words sit mid-screen")
	assert_gt(r.position.y, vp.y * 0.8, "near the bottom, where the art paints them")


func test_prompt_switches_with_the_device_until_start() -> void:
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	RealPads.remote_in_hand = false
	RealPads.touch_pad = false
	var t: Control = await _title()
	assert_true(t._bg_texture.visible, "a paired pad starts with the painted prompt")
	RealPads.remote_in_hand = true
	InputProfileManager.input_device_changed.emit(false)
	assert_false(t._bg_texture.visible, "picking up the remote removes the painted words")
	assert_not_null(t._press_start, "the remote gets a prompt without restarting the title")
	if t._press_start == null:
		return
	var label: Label = t._press_start
	assert_true(label.visible and label.text == "PRESS OK", "the remote names its OK button")
	RealPads.remote_in_hand = false
	InputProfileManager.input_device_changed.emit(true)
	assert_true(t._bg_texture.visible and not label.visible, "the pad gets Start back")
	assert_false(t._press_tween.is_running(), "the hidden label stops pulsing")
	assert_eq(t._bg_menu.modulate.a, 0.0, "the clean picture no longer hides Start")
	RealPads.fake_devices = {}
	InputProfileManager.input_device_changed.emit(false)
	assert_true(label.visible and label == t._press_start, "disconnect reuses the remote label")
	assert_true(t._press_tween.is_running(), "the visible label pulses again")
	t._transition_to_menu()
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	InputProfileManager.input_device_changed.emit(true)
	assert_false(t._bg_texture.visible, "a pad arriving during the fade cannot restore Start")
	await wait_seconds(0.8)
	assert_almost_eq(label.modulate.a, 0.0, 0.01, "the pulse stopped and OK faded out")
	RealPads.fake_devices = {}
	InputProfileManager.input_device_changed.emit(false)
	assert_almost_eq(label.modulate.a, 0.0, 0.01, "the menu stays free of prompts")
