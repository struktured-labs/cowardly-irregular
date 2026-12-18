extends GutTest

## Below Specification's chip was a silent talk step at Sprocket; it is now his own choice, seven seconds late if his W3 lag is still unfixed.
## He can still be offering his own W3 quest, so the offer path asks another quest's choice first, as it already completed another quest's talk.

const QID := "world4_below_specification"
const W3 := "world3_delay_in_everything"
const NPC_ID := "sprocket_brasston"
const CHIP := "quest_world4_below_specification_beacon_obtained"
const FIXED := "quest_world3_delay_in_everything_complete"
const LATE := "quest_world4_below_specification_late"

var _qs: Node
var _real: Dictionary = {}
var _held_states: Dictionary = {}
var _held_flags: Dictionary = {}


func before_each() -> void:
	_qs = get_tree().root.get_node_or_null("QuestSystem")
	for qid in [QID, W3]:
		_real[qid] = (_qs.get_quest(qid) as Dictionary).duplicate(true)
		_held_states[qid] = GameState.quests.get(qid, null)
	_held_flags.clear()
	for f in [CHIP, FIXED, LATE]:
		if GameState.story_flags.has(f):
			_held_flags[f] = GameState.story_flags[f]
		GameState.story_flags.erase(f)


func after_each() -> void:
	for name in ["QuestChoice", "QuestOfferChoice"]:
		var menu: Node = get_tree().root.find_child(name, true, false)
		if menu != null:
			menu._cancel()
	await _settle()
	for qid in [QID, W3]:
		_qs._quests[qid] = _real[qid]
		if _held_states[qid] == null:
			GameState.quests.erase(qid)
		else:
			GameState.quests[qid] = _held_states[qid]
	for f in [CHIP, FIXED, LATE]:
		GameState.story_flags.erase(f)
	for f in _held_flags:
		GameState.story_flags[f] = _held_flags[f]


## The chip step current with its lines silenced; Sprocket's own W3 quest in the given state, silenced too.
func _arm(w3_state: String) -> void:
	var q: Dictionary = _real[QID].duplicate(true)
	q["dialogue"] = {}
	for c in q["objectives"][2].get("choices", []):
		c["lines"] = []
	_qs._quests[QID] = q
	GameState.quests[QID] = {"state": "active", "objective_index": 2}
	var w3: Dictionary = _real[W3].duplicate(true)
	w3["dialogue"] = {}
	_qs._quests[W3] = w3
	if w3_state == "":
		GameState.quests.erase(W3)
	else:
		GameState.quests[W3] = {"state": w3_state, "objective_index": 0}
	if w3_state == "complete":
		GameState.story_flags[FIXED] = true
	assert_eq(_qs.get_objective_index(QID), 2, "CONTROL: the chip step is current")
	assert_false(_qs._flag(CHIP), "CONTROL: no chip yet")


func _stand_in() -> Node2D:
	var npc := Node2D.new()
	add_child_autofree(npc)
	return npc


func _menu(name: String) -> Node:
	for _i in range(30):
		await get_tree().process_frame
		var menu: Node = get_tree().root.find_child(name, true, false)
		if menu != null and not menu.is_queued_for_deletion():
			return menu
	return null


func _settle() -> void:
	for _i in range(10):
		await get_tree().process_frame


func _variant_lines(i: int) -> Array:
	return _real[QID]["objectives"][2]["choices"][i]["lines"]


func test_the_two_variants_split_on_his_w3_fix() -> void:
	var choices: Array = _real[QID]["objectives"][2].get("choices", [])
	assert_eq(choices.size(), 2, "one chip with his lag fixed, one without")
	assert_eq(str(choices[0].get("requires_flag", "")), FIXED, "the prompt one needs his W3 fix")
	assert_eq(str(choices[1].get("unless_flag", "")), FIXED, "the late one is ruled out by it")
	for line in _variant_lines(1):
		assert_true(str(line["text"]).begins_with("..."), "every late line arrives late: %s" % line["text"])


func test_after_his_fix_he_answers_on_time() -> void:
	_arm("complete")
	_qs.run_open_choice(NPC_ID, _stand_in())
	var menu: Node = await _menu("QuestChoice")
	assert_not_null(menu, "Sprocket asks about the chip")
	if menu == null:
		return
	assert_eq(menu._choices.size(), 1, "only one variant is offered")
	menu._selection = 0
	menu._confirm()
	await _settle()
	assert_true(_qs._flag(CHIP), "the chip is obtained")
	assert_eq(_qs.get_objective_index(QID), 3, "and the beacon goes on to the niche")
	assert_false(_qs._flag(LATE), "an on-time chip is not the late path")
	_qs._quests[QID]["dialogue"] = _real[QID]["dialogue"].duplicate(true)
	assert_eq(_qs.completion_lines(QID), _real[QID]["dialogue"]["complete"], "so his turn-in is the on-time ending")


func test_while_he_still_offers_his_own_quest_the_chip_is_asked_first() -> void:
	_arm("")
	assert_true(_qs.is_offerable(W3), "CONTROL: Sprocket is still offering his W3 quest")
	_qs.run_giver_dialogue(NPC_ID, _stand_in())
	var menu: Node = await _menu("QuestChoice")
	assert_not_null(menu, "the offer path asks another quest's choice before its own offer")
	if menu == null:
		return
	menu._selection = 0
	menu._confirm()
	await _settle()
	assert_true(_qs._flag(CHIP), "the late chip is obtained")
	assert_eq(_qs.get_objective_index(QID), 3, "and the quest moves on")
	var offer: Node = await _menu("QuestOfferChoice")
	assert_not_null(offer, "his own offer still follows")


func test_a_late_chip_makes_his_turn_in_late_too() -> void:
	_arm("")
	assert_eq(str(_real[QID]["objectives"][2]["choices"][1].get("sets", "")), LATE, "the late chip marks the late path")
	_qs._quests[QID]["dialogue"] = _real[QID]["dialogue"].duplicate(true)
	assert_eq(_qs.completion_lines(QID), _real[QID]["dialogue"]["complete"], "CONTROL: before the chip, the on-time ending")
	_qs.run_open_choice(NPC_ID, _stand_in())
	var menu: Node = await _menu("QuestChoice")
	assert_not_null(menu, "Sprocket asks about the chip")
	if menu == null:
		return
	menu._selection = 0
	menu._confirm()
	await _settle()
	assert_true(_qs._flag(LATE), "the late chip sets the late path")
	var late: Array = _qs.completion_lines(QID)
	assert_eq(late, _real[QID]["dialogue"].get("complete_late", []), "his turn-in plays the late ending")
	assert_gt(late.size(), 0, "and the late ending is authored")
	for line in late:
		assert_true(str(line["text"]).begins_with("..."), "every late turn-in line arrives late: %s" % line["text"])
