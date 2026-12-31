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
