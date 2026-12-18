extends GutTest

## A CHOICE_EMITTERS step only ran on its NPC's giver path, so an NPC asked on another quest's behalf (a countersign, a rumor) said its own lines and nothing moved.

const QID := "world6_the_last_thing"
const NPC_ID := "last_shopkeeper_w6"
const FLAG := "quest_world6_the_last_thing_items_recalled"
const PLANT := "zz_choice_filter_plant"

var _qs: Node
var _real_quest: Dictionary = {}
var _held_state: Variant = null
var _flag_was: Variant = null
var _plant_was: Variant = null


func before_each() -> void:
	_qs = get_tree().root.get_node_or_null("QuestSystem")
	_real_quest = (_qs.get_quest(QID) as Dictionary).duplicate(true)
	_held_state = GameState.quests.get(QID, null)
	_flag_was = GameState.story_flags.get(FLAG, null)
	_plant_was = GameState.story_flags.get(PLANT, null)
	GameState.story_flags.erase(FLAG)
	GameState.story_flags.erase(PLANT)


func after_each() -> void:
	_qs._quests[QID] = _real_quest
	if _held_state == null:
		GameState.quests.erase(QID)
	else:
		GameState.quests[QID] = _held_state
	for pair in [[FLAG, _flag_was], [PLANT, _plant_was]]:
		if pair[1] == null:
			GameState.story_flags.erase(pair[0])
		else:
			GameState.story_flags[pair[0]] = pair[1]
	var menu: Node = get_tree().root.find_child("QuestChoice", true, false)
	if menu != null:
		menu._cancel()


## The real quest, its giver moved elsewhere, its step-2 choices replaced by one of each filter; silent, stopping at step 3.
func _arm() -> void:
	var q: Dictionary = _real_quest.duplicate(true)
	q["dialogue"] = {}
	q["giver"]["npc_id"] = "zz_some_other_giver"
	q["objectives"][1]["choices"] = [
		{"label": "Here", "at_npc": NPC_ID, "lines": []},
		{"label": "Elsewhere", "at_npc": "zz_elsewhere", "lines": []},
		{"label": "Needs the plant", "requires_flag": PLANT, "lines": []},
		{"label": "Unless the plant", "unless_flag": PLANT, "lines": []},
	]
	q["objectives"][2]["target_npc"] = "zz_someone_else"
	_qs._quests[QID] = q
	GameState.quests[QID] = {"state": "active", "objective_index": 1}
	assert_eq(_qs.get_objective_index(QID), 1, "CONTROL: the choice step is current")
	assert_false(_qs.has_giver_business(NPC_ID), "CONTROL: the shopkeeper gives nothing now, so only the new path can ask")


func _stand_in() -> Node2D:
	var npc := Node2D.new()
	add_child_autofree(npc)
	return npc


func _menu() -> Node:
	for _i in range(30):
		await get_tree().process_frame
		var menu: Node = get_tree().root.find_child("QuestChoice", true, false)
		if menu != null:
			return menu
	return null


func _settle() -> void:
	for _i in range(10):
		await get_tree().process_frame


func test_each_filter_decides_what_is_offered() -> void:
	_arm()
	_qs.run_open_choice(NPC_ID, _stand_in())
	var menu: Node = await _menu()
	assert_not_null(menu, "an NPC with no giver business is still asked its choice")
	if menu == null:
		return
	assert_eq(Array(menu._choices), ["Here", "Unless the plant"], "at_npc elsewhere and an unmet requires_flag are not offered")
	menu._cancel()
	await _settle()
	GameState.story_flags[PLANT] = true
	_qs.run_open_choice(NPC_ID, _stand_in())
	menu = await _menu()
	assert_not_null(menu, "asked again on the next visit")
	if menu == null:
		return
	assert_eq(Array(menu._choices), ["Here", "Needs the plant"], "with the flag, requires_flag opens and unless_flag closes")
	menu._cancel()
	await _settle()


func test_an_npc_with_no_choice_addressed_to_it_is_not_asked() -> void:
	_arm()
	var q: Dictionary = _qs._quests[QID]
	q["objectives"][1]["choices"] = [{"label": "Elsewhere", "at_npc": "zz_elsewhere", "lines": []}]
	assert_false(_qs.has_open_choice(NPC_ID), "nothing is addressed here, so no ? marker")
	_qs.run_open_choice(NPC_ID, _stand_in())
	var menu: Node = await _menu()
	assert_null(menu, "and no menu opens here")
	if menu != null:
		menu._cancel()
		await _settle()
	assert_false(_qs._flag(FLAG), "the step stays open for the NPC it names")


func test_the_marker_shows_where_a_choice_waits() -> void:
	_arm()
	assert_true(_qs.has_open_choice(NPC_ID), "an open choice addressed here")
	assert_eq(_qs.giver_business_kind(NPC_ID), "talk", "a ? hangs over an NPC that is not the giver but has a choice waiting")


func test_talking_to_the_npc_takes_the_choice() -> void:
	_arm()
	var npc := OverworldNPC.new()
	npc.npc_name = "The Shopkeeper"
	npc.npc_id = NPC_ID
	npc.dialogue_lines = ["Its own line, which a choice outranks."]
	add_child_autofree(npc)
	npc._start_dialogue()
	var menu: Node = await _menu()
	assert_not_null(menu, "talking to a non-giver NPC reaches the choice another quest addressed to it")
	if menu == null:
		return
	menu._selection = 0
	menu._confirm()
	await _settle()
	assert_true(_qs._flag(FLAG), "taking the choice sets the step's flag")
	assert_eq(_qs.get_objective_index(QID), 2, "and moves the quest on")
