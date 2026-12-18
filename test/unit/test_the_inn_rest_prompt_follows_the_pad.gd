extends GutTest

## The inn's rest prompt names Confirm and Back ("[A] confirm · [B] leave it") and stays up while it
## waits for an answer, but it derived them once, when it opened. Plugging in a pad, unplugging, a
## rebind or the Nintendo toggle left it naming buttons for a device that was gone. Headless has no
## pads, so these arms EMIT InputProfileManager's signals and a planted sentinel shows a re-derive.

const INN_PATH := "res://src/maps/interiors/InnInterior.gd"
const STALE := "ZZZ_STALE"

var _prior_gold: int = 0


func before_each() -> void:
	_prior_gold = GameState.party_gold


func after_each() -> void:
	GameState.party_gold = _prior_gold


func _pending_inn() -> Node2D:
	var inn: Node2D = load(INN_PATH).new()
	add_child_autofree(inn)
	await get_tree().process_frame
	inn._rest_pending = true
	inn._show_rest_prompt()
	return inn


func _label(inn) -> Label:
	if inn._rest_dialog == null or not is_instance_valid(inn._rest_dialog):
		return null
	var found: Array = inn._rest_dialog.find_children("*", "Label", true, false)
	return found[0] as Label if found.size() > 0 else null


func _change_the_pad() -> void:
	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	InputProfileManager.bindings_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame


func test_a_pending_rest_prompt_follows_the_pad() -> void:
	var inn := await _pending_inn()
	var label := _label(inn)
	assert_not_null(label, "CONTROL: the rest prompt must render a label")
	if label == null:
		return
	label.text = STALE
	await get_tree().process_frame
	assert_eq(label.text, STALE, "CONTROL: nothing rewrites the prompt on its own, so a change below is the pad's")

	await _change_the_pad()

	assert_true(is_instance_valid(label), "the pad change rebuilt the prompt instead of re-deriving it in place")
	assert_eq(label.text, inn._rest_prompt_text(),
		"the pad changed and the open rest prompt still names the buttons it opened under")


## The refresh must touch only a PENDING prompt: the same layer shows the refusal and the morning
## line, whose text is not the prompt's, and re-deriving those would overwrite them with the question.
func test_a_prompt_no_longer_pending_is_left_alone() -> void:
	var inn := await _pending_inn()
	inn._rest_pending = false
	var label := _label(inn)
	assert_not_null(label, "CONTROL: the dialog must still be up")
	if label == null:
		return
	label.text = STALE
	await _change_the_pad()
	assert_eq(label.text, STALE, "a pad change rewrote a dialog that is no longer the rest prompt")
