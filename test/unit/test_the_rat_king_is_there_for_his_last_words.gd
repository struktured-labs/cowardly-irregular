extends GutTest

## The Rat King gave his farewell speech to an empty cave (seen in the first photographs, 2026-12-24). He lies there flat out, crown on, until the line that says he vanished.

const WHO := "cave_rat_king"


func test_he_is_shown_before_he_speaks_and_gone_before_the_line_that_says_so() -> void:
	var order: Array = []
	for step in JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_rat_king_defeat.json"))["steps"]:
		var kind := str(step.get("type", ""))
		if kind == "show_figure" and str(step.get("monster", "")) == WHO:
			order.append("there")
		elif kind == "hide_prop" and str(step.get("prop", "")) == WHO:
			order.append("gone")
		elif kind == "dialogue" and step["lines"].any(func(l): return str(l.get("speaker", "")) == "Cave Rat King"):
			order.append("speaks")
		elif str(step.get("text", "")).begins_with("The rat vanished"):
			order.append("told")
	assert_eq(order.front(), "there")
	assert_true(order.has("speaks"), "CONTROL: he has his say")
	assert_eq(order.slice(-2), ["gone", "told"])


func test_a_pose_plays_once_and_holds() -> void:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	d._step_show_figure({"monster": WHO, "pose": "dead"})
	var row: Dictionary = SpriteList.at("res://data/sprite_manifest.json")["monster_sheets"][WHO]
	var f: SpriteFrames = d._props[WHO].sprite_frames
	assert_false(f.get_animation_loop(&"idle"), "he goes down once")
	assert_eq(f.get_frame_texture(&"idle", 0).region.position.x, float(row["animations"]["dead"]["start"]) * float(row["frame_width"]), "in his beaten pose")
	d._step_show_figure({"monster": WHO})
	assert_true(d._props[WHO].sprite_frames.get_animation_loop(&"idle"), "CONTROL: standing, he breathes on")
