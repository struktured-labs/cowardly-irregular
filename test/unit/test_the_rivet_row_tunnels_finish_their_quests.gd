extends GutTest

## Three W4 quests were written against rivet_row_tunnels, a map that did not exist: Below Specification's giver stood there and
## two other quests' third steps ended there. RivetRowTunnels builds it; these arms judge that each point is placed, reachable and
## wired to its quest's own custom step, and that Rivet Row's hatch opens only for the W3 key.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")
const TUNNELS := "res://src/maps/dungeons/RivetRowTunnels.gd"
const VILLAGE := "res://src/maps/villages/RivetRowVillage.gd"
const QUEST_DIR := "res://data/quests/"
## The custom steps the tunnels exist to emit. Steps 2 of form_exception/watercolors are NPC dialogue elsewhere (cowir-story).
const EXPECTED := {
	"quest_world4_below_specification_problem_identified": "world4_below_specification",
	"quest_world4_below_specification_cool_section_found": "world4_below_specification",
	"quest_world4_below_specification_beacon_placed": "world4_below_specification",
	"quest_world4_form_exception_alpha_submitted": "world4_form_exception_alpha",
	"quest_world4_the_watercolors_archive_reached": "world4_the_watercolors",
}

var _saved_flags: Dictionary = {}
var _saved_consts: Dictionary = {}


func before_each() -> void:
	_saved_flags = GameState.story_flags.duplicate(true)
	_saved_consts = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.story_flags = _saved_flags.duplicate(true)
	GameState.game_constants = _saved_consts.duplicate(true)


func _cave() -> Node:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave = load(TUNNELS).new()
	vp.add_child(cave)
	return cave


func _reachable(rows: Array, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.y < 0 or n.y >= rows.size() or n.x < 0 or n.x >= str(rows[n.y]).length():
				continue
			if str(rows[n.y])[n.x] == "M" or seen.has(n):
				continue
			seen[n] = true
			stack.append(n)
	return seen


func _quest(qid: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(QUEST_DIR + qid + ".json"))
	return parsed if parsed is Dictionary else {}


func test_gameloop_builds_the_tunnels_map() -> void:
	var table: Dictionary = MapTable.read().get("table", {})
	assert_gt(table.size(), 20, "CONTROL: GameLoop's map dispatch was read")
	assert_eq(str(table.get("rivet_row_tunnels", "")), TUNNELS, "GameLoop loads rivet_row_tunnels from RivetRowTunnels.gd")


func test_every_quest_point_and_the_giver_stand_where_the_entrance_can_walk() -> void:
	GameState.set_story_flag("cutscene_flag_world4_chapter2_complete", true)
	var cave = _cave()
	await get_tree().process_frame
	var tile: int = cave.TILE_SIZE
	var placed := {}
	var giver_floor := 0
	for f in range(1, int(cave.total_floors) + 1):
		cave._generate_map_for_floor(f)
		cave._setup_transitions_for_floor(f)
		var rows: Array = cave.floor_layouts[f]
		var entrance := Vector2i((cave.floor_spawn_points[f] as Dictionary)["entrance"] as Vector2)
		var walkable := _reachable(rows, entrance)
		assert_gt(walkable.size(), 20, "CONTROL: floor %d's flood fill left the entrance" % f)
		for c in cave.transitions.get_children():
			if c.is_queued_for_deletion():
				continue
			var cell := Vector2i(c.position / tile)
			if c is QuestExaminePoint:
				placed[c.flag] = c.quest_id
				assert_true(walkable.has(cell), "floor %d: %s at %s is reachable from the entrance" % [f, c.flag, cell])
			elif c is OverworldNPC and c.npc_id == "rat_patrol_junction":
				giver_floor = f
				assert_true(walkable.has(cell), "floor %d: the junction at %s is reachable from the entrance" % [f, cell])
	assert_eq(placed, EXPECTED, "the tunnels place exactly the five custom steps they exist to emit, each under its own quest")
	assert_eq(giver_floor, 1, "Below Specification's giver stands in the hot section, floor 1")


func test_each_point_is_its_quests_own_custom_step() -> void:
	var checked := 0
	for flag in EXPECTED:
		var q := _quest(EXPECTED[flag])
		assert_false(q.is_empty(), "CONTROL: %s parses" % EXPECTED[flag])
		var found := false
		for o in (q.get("objectives", []) as Array):
			if str(o.get("type", "")) == "custom" and str(o.get("required_flag", "")) == flag:
				found = true
		checked += 1
		assert_true(found, "%s is a custom step of %s (a point under the wrong flag is never live)" % [flag, EXPECTED[flag]])
	assert_eq(str(_quest("world4_below_specification").get("giver", {}).get("location", {}).get("map_id", "")), "rivet_row_tunnels",
		"CONTROL: the giver is authored on this map")
	assert_eq(checked, 5)


func _member(inv: Dictionary) -> Combatant:
	var m := Combatant.new()
	m.inventory = inv
	autofree(m)
	return m


func test_the_key_check_reads_every_member() -> void:
	assert_false(RivetRowTunnelsScene.party_holds_a_key([]), "no party, no key")
	assert_false(RivetRowTunnelsScene.party_holds_a_key([_member({"potion": 3})]), "a party without the key")
	assert_true(RivetRowTunnelsScene.party_holds_a_key([_member({"cogsworth_calibration_key": 1})]), "the leader holds world3_orrery's key")
	assert_true(RivetRowTunnelsScene.party_holds_a_key([_member({}), _member({"cogsworth_calibration_key": 1})]), "a reordered party still opens it")
	assert_true(RivetRowTunnelsScene.party_holds_a_key([_member({"redundant_blueprint": 1})]), "the quests' other route opens it too")


func _village_hatch(party: Array) -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var village = load(VILLAGE).new()
	vp.add_child(village)
	await get_tree().process_frame
	var old = village.buildings.get_node_or_null("TunnelsHatch")
	assert_not_null(old, "CONTROL: the village built its hatch")
	if old != null:
		village.buildings.remove_child(old)
		old.free()
	village._add_tunnels_hatch(party)
	return [village, village.buildings.get_node_or_null("TunnelsHatch")]


func test_without_the_key_the_hatch_is_only_read() -> void:
	var got: Array = await _village_hatch([_member({})])
	assert_true(got[1] is ReadableProp, "without the key the hatch reads, it does not open")
	assert_false(got[1] is AreaTransition)


func test_with_the_key_the_hatch_opens_and_the_way_out_lands_on_it() -> void:
	var got: Array = await _village_hatch([_member({"cogsworth_calibration_key": 1})])
	var door = got[1]
	assert_true(door is AreaTransition, "with the key the hatch is a door")
	if not (door is AreaTransition):
		return
	assert_eq(door.target_map, "rivet_row_tunnels")
	var cave = _cave()
	assert_eq(cave.overworld_exit_map, "rivet_row_village", "leaving the tunnels returns to Rivet Row")
	var spawn: Vector2 = got[0].spawn_points.get(cave.overworld_exit_spawn, Vector2(-9999, -9999))
	var box: Rect2
	for c in door.get_children():
		if c is CollisionShape2D:
			var size: Vector2 = (c.shape as RectangleShape2D).size
			box = Rect2(door.position + c.position - size / 2, size)
	assert_true(box.has_point(spawn), "the way out (%s) lands inside the hatch's press box %s, so a press re-enters" % [spawn, box])
