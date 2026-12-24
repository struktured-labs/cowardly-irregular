extends GutTest

## A warning toast over the open command menu ran its orange words across HP bars and menu rows (cowir-ai's web shots, 2026-12-24).

var _saved_scale: float


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	for live in Toast._active_layers:
		if is_instance_valid(live):
			live.queue_free()
	Toast._active_layers.clear()


func _shown(text: String) -> CanvasLayer:
	var host := Control.new()
	add_child_autofree(host)
	Toast.show_warning(host, text)
	return Toast._active_layers.back() if not Toast._active_layers.is_empty() else null


func test_every_toast_stands_on_a_plate_as_big_as_its_words() -> void:
	for scale in [1.0, 2.0]:
		for text in ["Your save may be lost", "A long warning that has to wrap ".repeat(8)]:
			GameState.text_size_scale = scale
			var live := _shown(text)
			assert_not_null(live, "FLOOR: a toast is up")
			if live == null:
				return
			await get_tree().process_frame
			var plate := live.get_node_or_null("Plate") as Panel
			var words := live.get_node_or_null("Text") as Label
			assert_not_null(plate, "it has a plate")
			if plate == null or words == null:
				return
			assert_lt(plate.get_index(), words.get_index(), "drawn under the words")
			assert_true(plate.get_global_rect().grow(0.5).encloses(words.get_global_rect()), "at %.0f%% the plate %s holds the words %s" % [scale * 100.0, str(plate.get_global_rect()), str(words.get_global_rect())])
			assert_true(plate.get_global_rect().grow(0.5).encloses((live.get_node("Shadow") as Label).get_global_rect()), "and their shadow, which stuck out by 2 px")
			assert_true(Toast._rect_of(live).grow(0.5).encloses(plate.get_global_rect()), "and takes no more room than the toast already claims")
			assert_eq(plate.mouse_filter, Control.MOUSE_FILTER_IGNORE, "a click goes through it")
			assert_gt((plate.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a, 0.7, "dark enough to read on")


func test_the_plate_comes_and_goes_with_the_words() -> void:
	var live := _shown("Your save may be lost")
	assert_not_null(live, "FLOOR: a toast is up")
	if live == null:
		return
	var plate := live.get_node("Plate") as Panel
	var words := live.get_node("Text") as Label
	assert_eq(plate.modulate.a, 0.0, "CONTROL: both start clear")
	var tween: Tween = live.get_meta("toast_tween")
	tween.custom_step(0.31)
	assert_almost_eq(words.modulate.a, 1.0, 0.05, "CONTROL: the words are in")
	assert_almost_eq(plate.modulate.a, words.modulate.a, 0.05, "and the plate with them")
	tween.custom_step(2.25)
	assert_lt(words.modulate.a, 0.7, "CONTROL: the words are fading")
	assert_almost_eq(plate.modulate.a, words.modulate.a, 0.05, "and the plate with them")
