extends GutTest

## Form Exception-Alpha's countersign and The Watercolors' archive rumor were custom steps nothing emitted, so both quests stalled at step 2.
## The Orrery or (with his trust) the union rep countersigns, and Dorrit tells where the archive is; each is a choice at an NPC who is not that quest's giver.

const FORM := "world4_form_exception_alpha"
const PAINT := "world4_the_watercolors"
const SIGNED := "quest_world4_form_exception_alpha_countersigned"
const LOCATED := "quest_world4_the_watercolors_archive_located"
const TRUST := "quest_world4_words_per_conversation_complete"
const FLAGS := [SIGNED, LOCATED, TRUST]

var _qs: Node
var _real: Dictionary = {}
var _held_states: Dictionary = {}
var _held_flags: Dictionary = {}


func before_each() -> void:
	_qs = get_tree().root.get_node_or_null("QuestSystem")
	for qid in [FORM, PAINT]:
		_real[qid] = (_qs.get_quest(qid) as Dictionary).duplicate(true)
		_held_states[qid] = GameState.quests.get(qid, null)
	_held_flags.clear()
	for f in FLAGS:
		if GameState.story_flags.has(f):
			_held_flags[f] = GameState.story_flags[f]
		GameState.story_flags.erase(f)


func after_each() -> void:
	for qid in [FORM, PAINT]:
		_qs._quests[qid] = _real[qid]
		if _held_states[qid] == null:
			GameState.quests.erase(qid)
		else:
			GameState.quests[qid] = _held_states[qid]
	for f in FLAGS:
		GameState.story_flags.erase(f)
	for f in _held_flags:
		GameState.story_flags[f] = _held_flags[f]
	var menu: Node = get_tree().root.find_child("QuestChoice", true, false)
	if menu != null:
		menu._cancel()


## The real quest on step 2, its lines silenced and step 3 left alone, so a run stops at the step under test.
func _arm(qid: String) -> void:
	var q: Dictionary = _real[qid].duplicate(true)
	q["dialogue"] = {}
	for c in q["objectives"][1].get("choices", []):
		c["lines"] = []
	_qs._quests[qid] = q
	GameState.quests[qid] = {"state": "active", "objective_index": 1}
	assert_eq(_qs.get_objective_index(qid), 1, "CONTROL: %s is on its step 2" % qid)


func _stand_in() -> Node2D:
	var npc := Node2D.new()
	add_child_autofree(npc)
	return npc


func _menu() -> Node:
	for _i in range(30):
		await get_tree().process_frame
		var menu: Node = get_tree().root.find_child("QuestChoice", true, false)
		if menu != null and not menu.is_queued_for_deletion():
			return menu
	return null


func _settle() -> void:
	for _i in range(10):
		await get_tree().process_frame


## Asks npc_id, checks what is offered, takes the first choice; returns false if no menu came.
func _take(npc_id: String, expect: Array) -> bool:
	_qs.run_open_choice(npc_id, _stand_in())
	var menu: Node = await _menu()
	assert_not_null(menu, "%s is asked" % npc_id)
	if menu == null:
		return false
	assert_eq(Array(menu._choices), expect, "%s is offered only what is addressed to them" % npc_id)
	menu._selection = 0
	menu._confirm()
	await _settle()
	return true


func _labels(qid: String) -> Array:
	var out: Array = []
	for c in _real[qid]["objectives"][1].get("choices", []):
		out.append(str(c["label"]))
	return out


func test_both_steps_are_no_longer_withheld() -> void:
	assert_false(_qs.is_wiring_pending(FORM), "Form Exception-Alpha is offered now its countersign is wired")
	assert_false(_qs.is_wiring_pending(PAINT), "The Watercolors is offered now its rumor is wired")


func test_the_orrery_countersigns() -> void:
	_arm(FORM)
	if not await _take("madame_orrery_w4", [_labels(FORM)[0]]):
		return
	assert_true(_qs._flag(SIGNED), "her stamp countersigns the form")
	assert_eq(_qs.get_objective_index(FORM), 2, "and the form goes on to the tube")


func test_the_union_rep_signs_only_once_he_trusts_you() -> void:
	_arm(FORM)
	assert_false(_qs.has_open_choice("union_rep_w4"), "without his trust nothing waits at the union rep")
	GameState.story_flags[TRUST] = true
	assert_true(_qs.has_open_choice("union_rep_w4"), "CONTROL: with it, his signature waits there")
	if not await _take("union_rep_w4", [_labels(FORM)[1]]):
		return
	assert_true(_qs._flag(SIGNED), "his signature countersigns the form")
	assert_eq(_qs.get_objective_index(FORM), 2, "and the form goes on to the tube")


func test_dorrit_tells_where_the_archive_is() -> void:
	_arm(PAINT)
	if not await _take("dorrit_w4", _labels(PAINT)):
		return
	assert_true(_qs._flag(LOCATED), "her rumor locates the archive")
	assert_eq(_qs.get_objective_index(PAINT), 2, "and the quest goes on to the tunnels")
