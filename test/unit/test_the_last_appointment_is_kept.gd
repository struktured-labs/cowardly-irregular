extends GutTest

## world6_last_appointment was withheld (wiring_pending): madame_orrery_w6 stood nowhere and nothing set step 2's flag.
## Five Fool Card marks now call her to Vertex, a seat beside her hears the route, and talking to her again ends the chain.

const QID := "world6_last_appointment"
const GIVER := "madame_orrery_w6"
const MARKS := "quest_wiring_fool_card_five_marks"
const HEARD := "quest_world6_last_appointment_route_heard"

var _qs: Node
var _held: Dictionary = {}


func before_each() -> void:
	_qs = get_tree().root.get_node_or_null("QuestSystem")
	_held = {"story": GameState.story_flags.duplicate(true), "consts": GameState.game_constants.duplicate(true),
		"state": GameState.quests.get(QID, null)}
	for f in [MARKS, HEARD]:
		GameState.story_flags.erase(f)
		GameState.game_constants.erase("cutscene_flag_" + f)
	GameState.quests.erase(QID)


func after_each() -> void:
	GameState.story_flags = _held["story"]
	GameState.game_constants = _held["consts"]
	if _held["state"] == null:
		GameState.quests.erase(QID)
	else:
		GameState.quests[QID] = _held["state"]


func _vertex() -> Node:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node = load("res://src/maps/villages/VertexVillage.gd").new()
	vp.add_child(v)
	await get_tree().process_frame
	return v


func _npc(v: Node, id: String) -> Node:
	for n in v.npcs.get_children():
		if n.has_method("get_npc_id") and n.get_npc_id() == id:
			return n
	return null


func _seat(v: Node) -> Node:
	for n in v.npcs.get_children():
		if n.get("quest_id") == QID and n.get("flag") == HEARD:
			return n
	return null


func _cell(n: Node) -> Vector2i:
	return Vector2i(floori(n.position.x / 32.0), floori(n.position.y / 32.0))


func test_five_marks_bring_her_to_vertex_where_she_can_be_reached() -> void:
	assert_not_null(_qs, "CONTROL: QuestSystem is loaded")
	assert_false(_qs.is_wiring_pending(QID), "the finale is offered to players")
	assert_eq(str(_qs.get_quest(QID).get("prereq_flag", "")), MARKS, "CONTROL: the offer still waits on five marks")
	assert_false(_qs.is_offerable(QID), "CONTROL: four marks or fewer, nothing to offer")
	var before: Node = await _vertex()
	assert_null(_npc(before, GIVER), "CONTROL: without five marks she is still travelling")
	assert_null(_seat(before), "CONTROL: and there is nowhere to sit with her")
	GameState.set_story_flag(MARKS, true)
	assert_true(_qs.is_offerable(QID), "five marks make the finale offerable")
	var v: Node = await _vertex()
	var orrery: Node = _npc(v, GIVER)
	assert_not_null(orrery, "the quest's giver stands in Vertex")
	if orrery != null:
		var c := _cell(orrery)
		assert_true(v._is_cell_walkable(c + Vector2i(1, 0)) or v._is_cell_walkable(c + Vector2i(0, 1)),
			"a cell beside her can be stood on, so she can be talked to")
	var seat: Node = _seat(v)
	assert_not_null(seat, "Vertex has somewhere to sit with her")
	if seat != null:
		assert_true(v._is_cell_walkable(_cell(seat)), "the seat is where the party can walk up to it")


## The village guards build Vertex with no flags, so they never see her; this arm judges her cell the way they would.
func test_she_and_her_seat_stand_where_authored_and_alone() -> void:
	GameState.set_story_flag(MARKS, true)
	var v: Node = await _vertex()
	var orrery: Node = _npc(v, GIVER)
	var seat: Node = _seat(v)
	assert_not_null(orrery, "CONTROL: she is built with five marks")
	assert_not_null(seat, "CONTROL: so is the seat")
	if orrery == null or seat == null:
		return
	assert_eq(orrery.position, Vector2(4 * 32, 13 * 32), "she was not relocated off an impassable cell")
	var others := 0
	for n in v.npcs.get_children():
		if n == orrery or n == seat or not (n is Node2D):
			continue
		others += 1
		assert_ne(_cell(n), _cell(orrery), "%s shares her cell" % n.name)
		assert_ne(_cell(n), _cell(seat), "%s shares the seat's cell" % n.name)
		assert_gt((n as Node2D).position.distance_to(seat.position), 64.0, "%s is close enough to the seat to contest a press" % n.name)
	assert_gt(others, 4, "FLOOR: Vertex's other NPCs were compared (%d)" % others)
	assert_gt(orrery.position.distance_to(seat.position), 64.0, "her talk and the seat's examine do not contest one press")
	var save_cell := Vector2i(floori(v._get_save_point_position().x / 32.0), floori(v._get_save_point_position().y / 32.0))
	assert_ne(_cell(orrery), save_cell, "she does not stand on the save point")
	assert_ne(_cell(seat), save_cell, "nor does the seat")


## The real press router, not a distance: from a cell beside each, facing it, the press must land on it.
func test_a_press_reaches_her_and_the_seat_and_never_swaps_them() -> void:
	GameState.set_story_flag(MARKS, true)
	var v: Node = await _vertex()
	var orrery: Node2D = _npc(v, GIVER) as Node2D
	var seat: Node2D = _seat(v) as Node2D
	assert_not_null(orrery, "CONTROL: she is built with five marks")
	assert_not_null(seat, "CONTROL: so is the seat")
	if orrery == null or seat == null:
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space: PhysicsDirectSpaceState2D = (v.get_parent() as SubViewport).world_2d.direct_space_state
	var reached := {"her": 0, "seat": 0}
	var swapped: Array = []
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var at_her: Vector2 = InteractGeometry.anchor(orrery) - d * 32.0
		if v._is_cell_walkable(Vector2i(floori(at_her.x / 32.0), floori(at_her.y / 32.0))) and InteractGeometry.press_target_at(at_her, d, space, get_tree()) == orrery:
			reached["her"] += 1
		var at_seat: Vector2 = seat.global_position - d * 32.0
		if not v._is_cell_walkable(Vector2i(floori(at_seat.x / 32.0), floori(at_seat.y / 32.0))):
			continue
		var won: Node2D = InteractGeometry.press_target_at(at_seat, d, space, get_tree(), seat)
		if won == seat:
			reached["seat"] += 1
		elif won == orrery:
			swapped.append("facing %s toward the seat from %s" % [d, at_seat])
	assert_gt(reached["her"], 0, "a press beside her, facing her, talks to her")
	assert_gt(reached["seat"], 0, "a press beside the seat, facing it, sits down")
	assert_eq(swapped, [], "a press aimed at the seat lands on her instead")


func test_sitting_with_her_hears_the_route_and_her_question_ends_the_chain() -> void:
	GameState.set_story_flag(MARKS, true)
	var v: Node = await _vertex()
	var seat: Node = _seat(v)
	assert_not_null(seat, "CONTROL: the seat exists once she is here")
	if seat == null:
		return
	GameState.quests[QID] = {"state": "active", "objective_index": 0}
	assert_false(seat._is_live(), "CONTROL: before she is answered, the seat is only a seat")
	GameState.quests[QID] = {"state": "active", "objective_index": 1}
	assert_true(seat._is_live(), "the seat answers while hearing the route is the current step")
	seat._examine()
	assert_true(_qs._flag(HEARD), "sitting is what step 2 asks for")
	assert_eq(_qs.get_objective_index(QID), 2, "the quest moves on to her question")
	assert_eq(_qs.notify_talk(GIVER), QID, "answering her is the last step, and the turn-in plays her scene")
	assert_eq(_qs.get_state(QID), "complete", "the chain's finale completes")
	assert_true(FileAccess.file_exists("res://data/cutscenes/%s.json" % str(_qs.get_quest(QID).get("cutscene_on_complete", ""))),
		"the scene the turn-in plays is on disk")
