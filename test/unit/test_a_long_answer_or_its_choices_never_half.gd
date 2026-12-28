extends GutTest

## At 200% Text Size an eight-line answer and a five-choice menu cannot both be whole, and the menu cut the answer's last lines (2026-12-27). The answer has been read whole by then, so it steps aside until a choice is made.

const LONG := "You want the long version? The mill burned, the miller blamed the river, the river blamed nobody, and the elder wrote all of it down in a book that burned with the mill. Since then everyone in this village has had a version, and every version has a fire, a river and somebody else to blame. I have heard nine. I like the fourth. Ask me something, and I will tell you which one you are about to believe."
const CHOICES: Array[String] = ["Who actually started the fire?", "Does the miller still live here?", "Tell me about the river.", "What did the elder say about it?", "Farewell."]

var _saved_scale: float = 1.0
var _saved_speed: String = "normal"


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)
	_saved_speed = str(GameState.text_speed)
	GameState.text_speed = "instant"


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	GameState.text_speed = _saved_speed


func _conversation(line: String) -> DynamicConversation:
	var conv := DynamicConversation.new()
	add_child_autofree(conv)
	conv._ensure_npc_dialogue()
	conv._npc_dialogue.say_lines([{"speaker": "Old Wen", "text": line, "theme": "villager", "portrait": "villager"}], true)
	return conv


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func test_the_answer_is_whole_alone_then_the_choices_are() -> void:
	GameState.text_size_scale = 2.0
	var conv := _conversation(LONG)
	await _frames(2)
	var panel: CutsceneDialogue = conv._npc_dialogue._dialogue
	assert_eq(panel._pages.size(), 1, "CONTROL: the whole answer is one page")
	assert_true(panel._dialogue_box.visible, "first the answer, on its own")
	assert_lte(float(panel._text_label.get_content_height()), panel._text_label.size.y, "and all of it")
	conv._show_choice_menu(CHOICES.duplicate())
	await _frames(3)
	var menu: Control = conv._choice_menu.get("_panel")
	assert_false(panel._dialogue_box.visible, "then it steps aside")
	assert_lte(menu.get_global_rect().end.y, menu.get_viewport_rect().size.y, "and every choice is on the screen")
	assert_gte(menu.get_global_rect().position.y, 0.0, "from the first")
	conv._choice_menu.dismiss()
	await _frames(3)
	assert_true(panel._dialogue_box.visible, "a choice made, the box is back for the reply")


func test_a_line_that_leaves_room_stays() -> void:
	for scale in [0.8, 1.0, 1.25, 1.5, 2.0]:
		GameState.text_size_scale = scale
		var conv := _conversation("The mill burned. Ask the miller, if you can find him.")
		await _frames(2)
		conv._show_choice_menu(CHOICES.duplicate())
		await _frames(3)
		var box: Control = conv._npc_dialogue._dialogue._dialogue_box
		assert_true(box.visible, "at %.2f a short line stays under its choices" % scale)
		conv._choice_menu.dismiss()
		await _frames(2)


func test_the_next_line_is_never_left_unseen() -> void:
	var d = load("res://src/cutscene/CutsceneDialogue.gd").new()
	add_child_autofree(d)
	d.show_dialogue([{"speaker": "Old Wen", "text": "Well?", "theme": "villager"}], true)
	d.step_aside()
	assert_false(d._dialogue_box.visible, "CONTROL: it stepped aside")
	d.dismiss_held_line()
	d.show_dialogue([{"speaker": "Old Wen", "text": "Good choice.", "theme": "villager"}])
	assert_true(d._dialogue_box.visible, "a new line is always seen")
