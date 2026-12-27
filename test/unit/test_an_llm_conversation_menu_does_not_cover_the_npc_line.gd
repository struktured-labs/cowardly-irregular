extends GutTest

## #590 moved story choice menus off the held prompt at 200% Text Size; DynamicConversation built its own menu and never asked.
## Drives the real _show_choice_menu over a real held NPCDialogue line, so dropping its placement call reds here.

const LINE := "You want the long version? The mill burned, the miller blamed the river, the river blamed nobody, and the elder wrote all of it down in a book that burned with the mill. Since then everyone here has had a version, and every version has a fire, a river and somebody else to blame. I like the fourth."
const OPTIONS: Array[String] = ["Who actually started the fire?", "Does the miller still live here?", "Tell me about the river.", "What did the elder say about it?", "Farewell."]

var _saved_scale: float = 1.0
var _saved_speed: String = "normal"


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)
	_saved_speed = str(GameState.text_speed)
	GameState.text_speed = "instant"


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	GameState.text_speed = _saved_speed


func _presets() -> Array:
	var p: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	return p


## Holds the NPC line the way a conversation does before its menu, at the current Text Size.
func _conversation_holding_the_line() -> DynamicConversation:
	var conv := DynamicConversation.new()
	add_child_autofree(conv)
	conv._ensure_npc_dialogue()
	conv._npc_dialogue.say_lines([{"speaker": "Old Wen", "text": LINE, "theme": "villager", "portrait": "villager"}], true)
	return conv


func test_a_bare_menu_at_200_percent_covers_the_npc_line() -> void:
	GameState.text_size_scale = 2.0
	var conv := _conversation_holding_the_line()
	await get_tree().process_frame
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := DialogueChoiceMenu.new()
	layer.add_child(menu)
	menu.present(OPTIONS.duplicate())
	for _i in 3:
		await get_tree().process_frame
	var text: Rect2 = conv._npc_dialogue.held_text_rect()
	assert_gt(text.size.y, 0.0, "CONTROL: the NPC line is held on screen")
	assert_true((menu.get("_panel") as Control).get_global_rect().intersects(text), "CONTROL: unplaced, the menu covers the line at 200%")
	menu.dismiss()
	await get_tree().process_frame


func test_the_conversation_menu_does_not_cover_the_npc_line_at_any_text_size() -> void:
	var presets := _presets()
	assert_gt(presets.size(), 1, "CONTROL: the Text Size presets were read")
	var covered: Array = []
	for scale in presets:
		GameState.text_size_scale = float(scale)
		var conv := _conversation_holding_the_line()
		await get_tree().process_frame
		conv._show_choice_menu(OPTIONS.duplicate())
		for _i in 3:
			await get_tree().process_frame
		var menu: Node = conv._choice_menu
		assert_not_null(menu, "CONTROL: the conversation's menu is up at Text Size %s" % scale)
		if menu == null:
			continue
		var panel: Control = menu.get("_panel")
		var text: Rect2 = conv._npc_dialogue.held_text_rect()
		assert_gt(text.size.y, 0.0, "CONTROL: the NPC line is still held at Text Size %s" % scale)
		if panel.get_global_rect().intersects(text):
			covered.append("%s: menu %s over line %s" % [scale, panel.get_global_rect(), text])
		assert_lte(panel.get_global_rect().end.y, panel.get_viewport_rect().size.y, "the menu stays on screen at Text Size %s" % scale)
		assert_gte(text.position.y, 0.0, "the NPC line stays on screen at Text Size %s" % scale)
		menu.dismiss()
		for _i in 2:
			await get_tree().process_frame
	assert_eq(covered, [], "the conversation's choice menu covered the NPC line it answers: %s" % [covered])


## cowir-cutscenes 31915: a line lifted for a tall menu stayed at the top after the pick, under the thinking dots, until the reply came.
func test_a_lifted_npc_line_sits_back_down_once_the_menu_closes() -> void:
	GameState.text_size_scale = 2.0
	var conv := _conversation_holding_the_line()
	await get_tree().process_frame
	var seated: float = conv._npc_dialogue.held_text_rect().position.y
	conv._show_choice_menu(OPTIONS.duplicate())
	for _i in 3:
		await get_tree().process_frame
	assert_lt(conv._npc_dialogue.held_text_rect().position.y, seated, "CONTROL: at 200% the menu needed the line lifted")
	conv._choice_menu.dismiss()
	for _i in 3:
		await get_tree().process_frame
	assert_almost_eq(conv._npc_dialogue.held_text_rect().position.y, seated, 0.5, "the NPC line went back to where a dialogue line sits")
