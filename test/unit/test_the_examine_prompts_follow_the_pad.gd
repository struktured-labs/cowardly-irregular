extends GutTest

## Quest examine points and the tavern's locked stairs froze "<button> Examine" / "<button> Locked"
## when the map loaded, so a pad plugged in, unplugged or rebound left them naming the old device's
## button. Headless has no pads, so each arm EMITS InputProfileManager's signals and a planted
## sentinel shows the re-derive.

const STALE := "ZZZ_STALE"


func _expected(verb: String) -> String:
	var hint: String = InputProfileManager.hint_for_action("ui_accept")
	return "%s %s" % [hint, verb] if hint != "" else verb


func _follows(prop: Node, verb: String, what: String) -> void:
	add_child_autofree(prop)
	await get_tree().process_frame
	var label: Label = prop.get("_indicator")
	assert_not_null(label, "CONTROL: the %s must build its prompt" % what)
	if label == null:
		return
	assert_eq(label.text, _expected(verb), "CONTROL: the %s's prompt is the button plus its words" % what)
	label.text = STALE
	await get_tree().process_frame
	assert_eq(label.text, STALE, "CONTROL: nothing rewrites the prompt on its own, so a change below is the pad's")

	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, _expected(verb), "a pad arrived and the %s still names the old device's button" % what)

	label.text = STALE
	InputProfileManager.bindings_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, _expected(verb), "a rebind left the %s naming the old binding" % what)


func test_a_quest_examine_point_follows_the_pad() -> void:
	await _follows(QuestExaminePoint.new(), "Examine", "quest examine point")


func test_a_quest_examine_point_keeps_its_own_words() -> void:
	var p := QuestExaminePoint.new()
	p.indicator_verb = "Trace the junction"
	await _follows(p, "Trace the junction", "junction")


func test_the_locked_stairs_follow_the_pad() -> void:
	var d := LockedDoorFlavor.new()
	d.indicator_verb = "Locked"
	await _follows(d, "Locked", "locked stairs")


## An explicit full caption carries no button, so a pad change must not grow one onto it.
func test_a_full_caption_gets_no_button() -> void:
	var p := QuestExaminePoint.new()
	p.indicator_text = "Read the plaque"
	add_child_autofree(p)
	await get_tree().process_frame
	var label: Label = p._indicator
	assert_eq(label.text, "Read the plaque", "CONTROL: a full caption is shown as written")
	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, "Read the plaque", "a pad change put a button onto a caption that has none")
