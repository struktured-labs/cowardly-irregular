extends GutTest
## 2026-12-30 (.946 size sweep): the F1 / right-stick controls reference drew its whole body at size 13, which the pixel face snaps to its 1x step (~7 px) at the default 100%.

var _scale: float


func before_each() -> void:
	_scale = GameState.text_size_scale
	GameState.text_size_scale = 1.0


func after_each() -> void:
	GameState.text_size_scale = _scale


func _body(page: Node) -> RichTextLabel:
	for c in page.get_children():
		if c is RichTextLabel:
			return c
	return null


## Derived from the face's nominal (8/9/10 via COWIR_UIFONT_NOMINAL), so it judges at every one, not only the default 9.
func test_control_one_under_the_read_size_draws_a_step_smaller() -> void:
	var read := UiFont.body_px()
	assert_lt(UiFont.scale_for(read - 1), UiFont.scale_for(read), "CONTROL: one size under %d would draw a step smaller, or this file would judge nothing" % read)


func test_the_body_draws_at_the_read_step_at_100() -> void:
	var page = HowToPlayOverlay.new()
	add_child_autofree(page)
	await get_tree().process_frame
	var body := _body(page)
	assert_not_null(body, "the reference has a body")
	if body == null:
		return
	var px: int = body.get_theme_font_size("normal_font_size")
	assert_gt(body.text.length(), 200, "CONTROL: the body holds the reference, not an empty box")
	assert_gte(UiFont.scale_for(px), UiFont.scale_for(UiFont.body_px()), "the body is built at %d, which draws at the small step at 100%%" % px)
	assert_gte(UiFont.scale_for(body.get_theme_font_size("bold_font_size")), UiFont.scale_for(UiFont.body_px()), "its bold rows draw at the read step too")


func _presets() -> Array:
	return (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])


func test_floor_the_text_size_presets_resolve() -> void:
	assert_gt(_presets().size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, or the heading arm below loops over nothing")


## .947 pictures: the body rose to the read step and the headings stayed at it, so "CONTROLS" drew 14 rows beside 14-row body text.
func test_a_heading_draws_one_step_above_its_body_at_every_text_size() -> void:
	for s in _presets():
		GameState.text_size_scale = float(s)
		var page = HowToPlayOverlay.new()
		add_child_autofree(page)
		await get_tree().process_frame
		var body := _body(page)
		assert_not_null(body, "the reference has a body at %s" % s)
		if body == null:
			continue
		assert_string_contains(body.text, "[b]", "CONTROL: the body still carries bold headings at %s" % s)
		var b: int = UiFont.scale_for(body.get_theme_font_size("normal_font_size"))
		var h: int = UiFont.scale_for(body.get_theme_font_size("bold_font_size"))
		assert_eq(h, b + 1, "at %s%% a heading draws at %dx beside %dx body text: it must stand one step above it" % [int(float(s) * 100), h, b])
