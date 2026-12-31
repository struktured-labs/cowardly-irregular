extends GutTest

## Mira's box read "Mira" in its header and "Mira: Welcome to The Traveler's Rest!" below it (cowir-controller remote walk, .946).
## ~80 interior lines carry their speaker's name; the box drops it when it matches its own header, and keeps any other name.

const DIALOGUE := preload("res://src/cutscene/CutsceneDialogue.gd")
const INN := preload("res://src/maps/interiors/InnInterior.gd")


func test_a_line_that_names_its_own_speaker_drops_the_name() -> void:
	assert_eq(DIALOGUE.without_own_name("Mira", "Mira: Welcome to The Traveler's Rest!"), "Welcome to The Traveler's Rest!")
	assert_eq(DIALOGUE.without_own_name("Mira", "mira:  Welcome."), "Welcome.", "any case, any spacing after the colon")


func test_a_line_that_names_someone_else_keeps_it() -> void:
	assert_eq(DIALOGUE.without_own_name("Mira", "Fen: The inn is recursive."), "Fen: The inn is recursive.", "CONTROL: another speaker's name is part of the line")
	assert_eq(DIALOGUE.without_own_name("Mira", "Mirabelle: Hello."), "Mirabelle: Hello.", "CONTROL: a longer name that starts with hers is someone else")
	assert_eq(DIALOGUE.without_own_name("", "Mira: Welcome."), "Mira: Welcome.", "CONTROL: a line with no header keeps its name")
	assert_eq(DIALOGUE.without_own_name("Mira", "Mira:"), "Mira:", "CONTROL: a line that is only the name is left alone")


func test_a_first_name_is_her_name_too_and_a_last_word_is_not() -> void:
	assert_eq(DIALOGUE.without_own_name("Borin Ashhand", "Borin: Mind the sparks."), "Mind the sparks.", "the blacksmith's box read 'Borin Ashhand' over 'Borin: ...'")
	var blacksmith: String = FileAccess.get_file_as_string("res://src/maps/interiors/BlacksmithInterior.gd")
	assert_true(blacksmith.contains("\"Borin Ashhand\"") and blacksmith.contains("\"Borin: "), "CONTROL: the blacksmith is still named Borin Ashhand and his lines still say 'Borin:'")
	assert_eq(DIALOGUE.without_own_name("Arbiter of Function", "Function: undefined."), "Function: undefined.", "CONTROL: a last word is the line's own words (the Arbiter's joke)")
	var arbiter: String = FileAccess.get_file_as_string("res://data/cutscenes/world5_arbiter_defeat.json")
	assert_true(arbiter.contains("Function: undefined."), "CONTROL: the Arbiter still says it")
	assert_eq(DIALOGUE.without_own_name("Borin Ashhand", "Ashhand: no."), "Ashhand: no.", "CONTROL: only the first word stands for the name")


func test_every_innkeeper_is_named_once_in_her_own_box() -> void:
	var seen := 0
	for w in INN.INNKEEPERS:
		var keeper: Dictionary = INN.INNKEEPERS[w]
		var who := str(keeper["name"])
		for line in keeper["lines"]:
			if not str(line).begins_with(who + ":"):
				continue
			seen += 1
			var shown := DIALOGUE.without_own_name(who, str(line))
			assert_false(shown.begins_with(who + ":"), "world %s: %s's box still opens with her name: %s" % [w, who, shown])
			assert_ne(shown.strip_edges(), "", "world %s: dropping the name leaves the line's words" % w)
	assert_gt(seen, 5, "CONTROL: the innkeepers' lines still carry their names, so this arm judges something")


func test_the_box_shows_the_line_without_her_name_and_leaves_the_callers_lines_alone() -> void:
	var box: CanvasLayer = DIALOGUE.new()
	add_child_autofree(box)
	await get_tree().process_frame
	var lines: Array = [
		{"speaker": "Mira", "text": "Mira: Welcome to The Traveler's Rest!", "theme": "narrator", "portrait": "narrator"},
		{"speaker": "Mira", "text": "Fen: told me you'd come.", "theme": "narrator", "portrait": "narrator"},
	]
	box.show_dialogue(lines)
	await get_tree().process_frame
	assert_eq(str(box._dialogue_queue[0]["text"]), "Welcome to The Traveler's Rest!", "the box shows her line without her name")
	assert_eq(str(box._dialogue_queue[1]["text"]), "Fen: told me you'd come.", "CONTROL: a line naming someone else is shown whole")
	assert_eq(str(lines[0]["text"]), "Mira: Welcome to The Traveler's Rest!", "the caller's own lines are not rewritten")
	box.skip_all()
