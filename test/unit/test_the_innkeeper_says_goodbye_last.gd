extends GutTest

## #1255: talking to Marta gave her greeting, then "May the road rise to meet you. Do come back.", and only then the room: her
## goodbye came before the offer. (Her name said twice is the talk box's to fix: cowir-cutscenes' without_own_name, .947.)

const InnInteriorScript := preload("res://src/maps/interiors/InnInterior.gd")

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
	inn._input(ev)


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
