extends GutTest

## "Something small is standing on a rock at the cave mouth, trying very hard to be tall" was read over a painting with nobody on the rock (2026-12-26).

const S := "prince_snary"


func test_he_is_up_before_the_words_and_small() -> void:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	d._skipping = true
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_companion_join.json"))["steps"]
	var told := false
	for step in steps:
		if step["type"] == "narration":
			told = str(step).contains("standing on a rock")
			break
		if step["type"] == "show_figure":
			d._execute_step(step)
	assert_true(told, "CONTROL: the first words are about the rock")
	var spr = d._props.get(S, null)
	assert_not_null(spr, "he is on it")
	if spr == null:
		return
	var screen: Vector2 = d.get_viewport().get_visible_rect().size
	assert_lt(128.0 * spr.scale.y, screen.y * 0.25, "and he is small")
	assert_gt(spr.position.x, screen.x * 0.5, "on the right: he is drawn looking left, at the party")
	assert_lt(spr.position.y, screen.y * 0.62, "on the rock, clear of the words below")
	for step in steps:
		assert_ne(step["type"], "hide_prop", "he joins them: nothing takes him away")
