extends GutTest

## #1255: talking to Marta gave "Marta: Welcome...", then "May the road rise to meet you. Do come back.", and only then the
## room. Her name showed on the plate and again in the words, and her goodbye came before the offer.

const InnInteriorScript := preload("res://src/maps/interiors/InnInterior.gd")
const NPCScript := preload("res://src/exploration/OverworldNPC.gd")

const HARMONIA := "harmonia_village"


class InnOfHarmonia extends InnInteriorScript:
	func _origin_map_id() -> String:
		return HARMONIA


func _inn() -> Node:
	var inn := InnOfHarmonia.new()
	add_child_autofree(inn)
	return inn


func _box_text(inn: Node) -> String:
	if inn._rest_dialog == null or not is_instance_valid(inn._rest_dialog):
		return ""
	var label := inn._rest_dialog.find_child("RestText", true, false) as Label
	return label.text if label else ""


func _press(inn: Node, action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	## The offer reads Back in _unhandled_input until #1254's fix moves it to _input; a press reaches whichever is there.
	inn._input(ev)
	if inn._rest_pending and inn.has_method("_unhandled_input"):
		inn._unhandled_input(ev)


func test_her_goodbye_is_not_among_the_lines_before_the_offer() -> void:
	var inn := _inn()
	var farewell: String = InnDialogue.line(HARMONIA, "farewell")
	assert_ne(farewell, "", "CONTROL: Harmonia authored a farewell")
	assert_gt(inn._keeper_greeting.size(), 0, "CONTROL: the keeper has lines")
	assert_false(str(inn._keeper_greeting).contains(farewell), "she says goodbye before she offers the room")


func test_turning_the_room_down_gets_the_goodbye() -> void:
	var inn := _inn()
	inn._rest_pending = true
	inn._show_rest_prompt()
	assert_true(_box_text(inn).contains(str(inn.REST_COST)), "CONTROL: the offer is up")
	_press(inn, "ui_cancel")
	assert_eq(_box_text(inn), InnDialogue.line(HARMONIA, "farewell"), "Back must be answered with her goodbye")
	assert_false(inn._rest_pending, "the goodbye must not leave the offer open")
	await get_tree().create_timer(1.8).timeout
	assert_eq(_box_text(inn), "", "the goodbye must clear itself")


func test_asking_again_during_the_goodbye_keeps_the_new_offer() -> void:
	var inn := _inn()
	inn._on_rest_request()
	_press(inn, "ui_cancel")
	assert_eq(_box_text(inn), InnDialogue.line(HARMONIA, "farewell"), "CONTROL: the goodbye is up")
	await get_tree().create_timer(0.3).timeout
	inn._on_rest_request()
	await get_tree().create_timer(1.8).timeout
	assert_true(_box_text(inn).contains(str(inn.REST_COST)), "the goodbye's timer took the new offer down")
	assert_eq(inn.find_children("RestDialogLayer*", "CanvasLayer", true, false).size(), 1, "the goodbye must not stay under the new offer")
	inn._cancel_pending_rest()


func test_a_name_on_the_plate_is_not_said_again() -> void:
	var npc = NPCScript.new()
	autofree(npc)
	npc.npc_name = "Marta"
	assert_eq(npc._spoken("Marta: Welcome."), "Welcome.")
	assert_eq(npc._spoken("Dorian: *snore*"), "Dorian: *snore*", "a line quoting someone else keeps their name")
	assert_eq(npc._spoken("Ask for Marta: she knows."), "Ask for Marta: she knows.", "only a leading name is the plate's")


func test_both_line_sources_drop_the_name() -> void:
	var src := FileAccess.get_file_as_string("res://src/exploration/OverworldNPC.gd")
	var body := src.substr(src.find("func _start_dialogue("))
	body = body.substr(0, body.find("\nfunc ", 10))
	assert_eq(body.count("\"text\": _spoken(str(line_text))"), body.count("\"text\": "), "a line reaches the box with the name still on it")
	assert_eq(body.count("\"text\": "), 2, "CONTROL: the lines are built here, from the quest's words or her own")
