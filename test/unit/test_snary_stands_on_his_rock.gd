extends GutTest

## "Something small is standing on a rock at the cave mouth" was read over a painting with nobody on the rock, and "I am standing right here" was said by nobody (2026-12-26).

const S := "prince_snary"
const SCENES := ["world1_companion_join", "world1_chat_companion_stitches", "world1_chat_companion_loyal"]


func _steps(id: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))["steps"]


func test_the_join_still_opens_on_the_rock() -> void:
	for step in _steps("world1_companion_join"):
		if step["type"] == "narration":
			assert_true(str(step).contains("standing on a rock"), "the first words are about the rock he is put on")
			return
	fail_test("the join has no narration")


func test_he_is_up_before_the_first_word_and_small() -> void:
	for id in SCENES:
		var d = load("res://src/cutscene/CutsceneDirector.gd").new()
		add_child_autofree(d)
		d._skipping = true
		for step in _steps(id):
			assert_ne(step["type"], "hide_prop", "%s: nothing takes him away" % id)
		for step in _steps(id):
			if step["type"] in ["narration", "dialogue"]:
				break
			if step["type"] == "show_figure":
				d._execute_step(step)
		var spr = d._props.get(S, null)
		assert_not_null(spr, "%s: he is there" % id)
		if spr == null:
			continue
		var screen: Vector2 = d.get_viewport().get_visible_rect().size
		assert_lt(128.0 * spr.scale.y, screen.y * 0.25, "%s: and he is small" % id)
		assert_gt(spr.position.x, screen.x * 0.5, "%s: on the right, he is drawn looking left" % id)
		assert_lt(spr.position.y, screen.y * 0.62, "%s: up on something, clear of the words below" % id)
