extends GutTest

## world5_allocated_never_freed was withheld (wiring_pending): its district stood nowhere, steps 1-3 had no emitter and the Cached Memory was never placed.
## The district now stands in Node Prime, two examine points trace the leak, and talking to it on step 3 offers the archive or the free.

const QID := "world5_allocated_never_freed"
const GIVER := "memory_leak_district"
const MEMORY := "cached_memory_w5"
const DIAGNOSED := "quest_world5_allocated_never_freed_leak_diagnosed"
const ORIGIN := "quest_world5_allocated_never_freed_origin_found"
const RESOLVED := "quest_world5_allocated_never_freed_resolved"
const ARCHIVED := "quest_world5_allocated_never_freed_archived"
const FREED := "quest_world5_allocated_never_freed_freed"
const LOG := "npc_interaction_log"
const STUB_GAMELOOP := "extends Node\nvar party: Array = []\n"

var _qs: Node
var _real_quest: Dictionary = {}
var _held: Dictionary = {}
var _stub: Node = null


func before_each() -> void:
	_qs = get_tree().root.get_node_or_null("QuestSystem")
	_real_quest = (_qs.get_quest(QID) as Dictionary).duplicate(true)
	_held = {"story": GameState.story_flags.duplicate(true), "state": GameState.quests.get(QID, null)}
	for f in [DIAGNOSED, ORIGIN, RESOLVED, ARCHIVED, FREED]:
		GameState.story_flags.erase(f)


func after_each() -> void:
	_qs._quests[QID] = _real_quest
	GameState.story_flags = _held["story"]
	if _held["state"] == null:
		GameState.quests.erase(QID)
	else:
		GameState.quests[QID] = _held["state"]
	if _stub != null and is_instance_valid(_stub):
		get_tree().root.remove_child(_stub)
		_stub.free()
	_stub = null


func _node_prime() -> Node:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node = load("res://src/maps/villages/NodePrimeVillage.gd").new()
	vp.add_child(v)
	await get_tree().process_frame
	return v


func _npc(v: Node, id: String) -> Node:
	for n in v.npcs.get_children():
		if n.has_method("get_npc_id") and n.get_npc_id() == id:
			return n
	return null


func _point(v: Node, flag: String) -> Node:
	for n in v.npcs.get_children():
		if n.get("quest_id") == QID and n.get("flag") == flag:
			return n
	return null


func _cell(n: Node) -> Vector2i:
	return Vector2i(floori(n.position.x / 32.0), floori(n.position.y / 32.0))


func _can_be_talked_to(v: Node, n: Node) -> bool:
	var c := _cell(n)
	for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
		if v._is_cell_walkable(c + d):
			return true
	return false


func test_the_quest_is_offered_and_every_step_has_an_answer() -> void:
	assert_false(bool(_real_quest.get("wiring_pending", false)), "the quest is offered to players")
	assert_false(_qs.is_wiring_pending(QID), "and QuestSystem agrees")
	var wired := false
	for e in _qs.CHOICE_EMITTERS.get(GIVER, []):
		wired = wired or (e["quest"] == QID and e["flag"] == RESOLVED)
	assert_true(wired, "the district is who answers step 3")
	var sets: Array = []
	for c in _real_quest["objectives"][2].get("choices", []):
		sets.append(str(c.get("sets", "")))
		assert_eq(str(c.get("requires_item", "")), "", "%s is open to any party" % c.get("sets", ""))
	assert_eq(sets, [ARCHIVED, FREED], "one answer per path the notes name")
	assert_eq(str(_real_quest["objectives"][3].get("target_npc", "")), MEMORY, "CONTROL: step 4 is heard by the Cached Memory")
	assert_false((_real_quest["dialogue"].get("complete_freed", []) as Array).is_empty(), "the freed path has its own ending")


func test_the_district_and_the_cached_memory_stand_in_node_prime() -> void:
	var v: Node = await _node_prime()
	for id in [GIVER, MEMORY]:
		var n: Node = _npc(v, id)
		assert_not_null(n, "%s is placed in Node Prime" % id)
		if n != null:
			assert_true(_can_be_talked_to(v, n), "a cell beside %s can be stood on" % id)


func test_each_examine_point_moves_its_own_step_on() -> void:
	var v: Node = await _node_prime()
	var steps := [[DIAGNOSED, 0], [ORIGIN, 1]]
	for s in steps:
		var point: Node = _point(v, s[0])
		assert_not_null(point, "Node Prime has somewhere to set %s" % s[0])
		if point == null:
			continue
		assert_true(v._is_cell_walkable(_cell(point)), "%s sits where the party can walk up to it" % s[0])
		assert_eq(point.position.x - floorf(point.position.x / 32.0) * 32.0, 16.0, "%s stands at its cell's centre" % s[0])
		GameState.quests[QID] = {"state": "active", "objective_index": 1 - int(s[1])}
		assert_false(point._is_live(), "CONTROL: %s is not live on another step" % s[0])
		GameState.quests[QID] = {"state": "active", "objective_index": s[1]}
		assert_true(point._is_live(), "CONTROL: %s is live on its own step" % s[0])
		point._examine()
		assert_true(_qs._flag(s[0]), "examining sets %s" % s[0])
		assert_eq(_qs.get_objective_index(QID), int(s[1]) + 1, "the quest moves past step %d" % (int(s[1]) + 1))


## The real answers with step 4 answered elsewhere, so a choice stops at the step under test.
func _arm() -> Node2D:
	var q: Dictionary = _real_quest.duplicate(true)
	q["dialogue"] = {}
	for c in q["objectives"][2].get("choices", []):
		c["lines"] = []
	q["objectives"][3]["target_npc"] = "zz_someone_else"
	_qs._quests[QID] = q
	GameState.quests[QID] = {"state": "active", "objective_index": 2}
	assert_eq(_qs.get_objective_index(QID), 2, "CONTROL: the choosing step is current")
	assert_null(get_tree().root.get_node_or_null("GameLoop"), "CONTROL: no live GameLoop for the stub to shadow")
	var sc := GDScript.new()
	sc.source_code = STUB_GAMELOOP
	sc.reload()
	_stub = Node.new()
	_stub.set_script(sc)
	_stub.name = "GameLoop"
	var c: Combatant = Combatant.new()
	add_child_autofree(c)
	_stub.party = [c]
	get_tree().root.add_child(_stub)
	var npc := Node2D.new()
	npc.set("npc_name", "The Stuttering District")
	add_child_autofree(npc)
	return npc


func _held_logs() -> int:
	return int(_stub.party[0].inventory.get(LOG, 0)) if _stub != null else -1


## Every dialogue under the npc skipped and the choice menu confirmed at `index`.
func _choose(index: int) -> void:
	var npc := _arm()
	assert_eq(_held_logs(), 0, "CONTROL: the party holds no log yet")
	_qs.run_giver_dialogue(GIVER, npc)
	var menu: Node = null
	for _i in range(30):
		await get_tree().process_frame
		menu = get_tree().root.find_child("QuestChoice", true, false)
		if menu != null and not menu.is_queued_for_deletion():
			break
		menu = null
	assert_not_null(menu, "talking to the district on step 3 offers the answers")
	if menu == null:
		return
	menu._selection = index
	menu._confirm()
	for _i in range(40):
		await get_tree().process_frame
		for node in npc.find_children("*", "", true, false):
			if node.has_method("skip_all"):
				node.skip_all()
		if _qs._flag(RESOLVED):
			break


func test_writing_the_archive_keeps_every_record() -> void:
	await _choose(0)
	assert_true(_qs._flag(RESOLVED), "an answer resolves the leak")
	assert_true(_qs._flag(ARCHIVED), "the archive is remembered as its path")
	assert_false(_qs._flag(FREED), "and not as the free")
	assert_eq(_held_logs(), 1, "the archive hands the party the Interaction Log")
	assert_eq(_qs.get_objective_index(QID), 3, "the quest moves on to telling the Cached Memory")


func test_freeing_it_keeps_nothing() -> void:
	await _choose(1)
	assert_true(_qs._flag(RESOLVED), "an answer resolves the leak")
	assert_true(_qs._flag(FREED), "the free is remembered as its path")
	assert_false(_qs._flag(ARCHIVED), "and not as the archive")
	assert_eq(_held_logs(), 0, "nothing was archived, so nothing is handed over")


func test_the_cached_memory_ends_on_the_path_chosen() -> void:
	GameState.set_story_flag(FREED, true)
	assert_eq(_qs.completion_lines(QID), _real_quest["dialogue"]["complete_freed"], "the freed path hears its own ending")
	GameState.story_flags.erase(FREED)
	GameState.set_story_flag(ARCHIVED, true)
	assert_eq(_qs.completion_lines(QID), _real_quest["dialogue"]["complete"], "the archive hears the authored complete")
