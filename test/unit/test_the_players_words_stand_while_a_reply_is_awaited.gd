extends GutTest

## After a choice an AI villager can take seconds to answer, and the villager's OLD answer stood in the box again meanwhile (cowir-main 40220, 2026-12-28).

const ASKED := "Who actually started the fire?"


func _held(words: String = ASKED) -> CutsceneDialogue:
	var npc := NPCDialogue.new()
	add_child_autofree(npc)
	npc.say_lines([{"speaker": "Old Wen", "text": "The mill burned.", "theme": "villager", "portrait": "villager"}], true)
	npc._dialogue._finish_typing()
	npc._dialogue._advance_dialogue()
	npc.hold_said_line(DynamicConversation._said_by_the_leader(words))
	return npc._dialogue


func test_the_box_holds_what_was_asked_not_the_old_answer() -> void:
	var d := _held()
	assert_true(d.visible and d._dialogue_box.visible, "the box stays up")
	assert_eq(d._text_label.text, ASKED, "with the player's words, whole at once")
	assert_ne(d._speaker_label.text, "Old Wen", "and not in the villager's name")
	assert_false(d._advance_hint.visible, "nothing to press yet")
	assert_true(d._conversation_blocks_field(), "and the field stays still under it")


func test_the_dots_say_somebody_is_thinking() -> void:
	var d := _held()
	d.set_thinking(true)
	assert_true(d._advance_hint.visible, "the dots pulse beside the words")
	assert_false(d._thinking_label.visible, "and do not cover them")
	assert_eq(d._advance_hint.text, CutsceneDialogue.THINKING_FRAMES[0])
	assert_eq(d._text_label.text, ASKED, "which stay")
	d.set_thinking(false)
	d.show_dialogue([{"speaker": "Old Wen", "text": "Nobody. That is the trouble.", "theme": "villager"}])
	d._finish_typing()
	assert_eq(d._text_label.text, "Nobody. That is the trouble.", "then the reply takes its place")


func test_a_choice_in_a_conversation_reaches_the_box() -> void:
	var src := FileAccess.get_file_as_string("res://src/llm/DynamicConversation.gd")
	var turn := src.substr(src.find("func _do_player_turn"), src.find("func _do_npc_reply") - src.find("func _do_player_turn"))
	assert_gt(turn.find("hold_said_line"), turn.find("_is_farewell(chosen)"), "a real choice is held; a farewell or a cancel is not")


## The choices are the model's own text and the box reads BBCode (cowir-ai 40230).
func test_markup_in_a_choice_is_shown_not_obeyed() -> void:
	var d := _held("[color=red]Hi[/color] [there")
	assert_eq(d._text_label.get_parsed_text(), "[color=red]Hi[/color] [there", "every bracket is drawn")


## The box can be down when the player's words arrive, after a menu closed it; holding them must still keep the field still.
func test_words_held_after_the_box_went_down_still_hold_the_field() -> void:
	var npc := NPCDialogue.new()
	add_child_autofree(npc)
	npc.say_lines([{"speaker": "Old Wen", "text": "The mill burned.", "theme": "villager", "portrait": "villager"}], true)
	npc._dialogue._finish_typing()
	npc._dialogue._advance_dialogue()
	npc._dialogue.dismiss_held_line()
	assert_false(npc._dialogue._conversation_blocks_field(), "CONTROL: a dismissed box holds nothing")
	npc.hold_said_line(DynamicConversation._said_by_the_leader(ASKED))
	assert_true(npc._dialogue._conversation_blocks_field(), "the player's words hold the field while the reply is awaited")
