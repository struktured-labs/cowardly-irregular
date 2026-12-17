extends GutTest

## Regression: arriving back on W1 from the Lightning cave (or Whispering Cave, once the castle stood) and pressing at once entered a DIFFERENT door; in W2-W5 the arrival out of each town entered NOTHING.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")
const DoorPress := preload("res://test/unit/helpers/door_press.gd")
const W1 := "overworld"
const W1_DONE := "cutscene_flag_world1_mordaine_defeated"

var _vp: SubViewport = null
var _w: Node = null
var _scratch: SubViewport = null
var _had_w1_done := false
var _w1_done_was: Variant = null


func before_each() -> void:
	_had_w1_done = GameState.game_constants.has(W1_DONE)
	_w1_done_was = GameState.game_constants.get(W1_DONE)
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)


func after_each() -> void:
	if _had_w1_done:
		GameState.game_constants[W1_DONE] = _w1_done_was
	else:
		GameState.game_constants.erase(W1_DONE)
	Input.action_release("ui_accept")
	for vp in [_scratch, _vp]:
		if is_instance_valid(vp):
			vp.free()
	_scratch = null
	_vp = null
	_w = null
	await get_tree().process_frame


## Every overworld GameLoop builds: W1's "overworld" and each "<world>_overworld".
func _worlds(table: Dictionary) -> Array:
	var out: Array = []
	for id in table:
		if id == W1 or str(id).ends_with("_overworld"):
			out.append(id)
	out.sort()
	return out


func _build(path: String) -> Node:
	var res = load(path)
	return res.instantiate() if res is PackedScene else res.new()


func _open_world(path: String) -> void:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)
	_w = _build(path)
	_vp.add_child(_w)
	for _i in range(4):
		await get_tree().physics_frame


## Every spot the built map sends a player back to `world_id` at: its doors there, and a dungeon's overworld_exit_spawn.
func _arrivals_back_from(path: String, world_id: String) -> Array:
	if _scratch == null:
		_scratch = SubViewport.new()
		_scratch.world_2d = World2D.new()
		add_child(_scratch)
	var made = _build(path)
	var out: Array = []
	if not (made is Node):
		return out
	_scratch.add_child(made)
	await get_tree().process_frame
	await get_tree().process_frame
	var exit_spawn = made.get("overworld_exit_spawn")
	if made.get("overworld_exit_map") == world_id and exit_spawn is String and exit_spawn != "":
		out.append(exit_spawn)
	for n in made.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n.target_map == world_id and not out.has(n.target_spawn):
			out.append(n.target_spawn)
	made.free()
	return out


## Every door of `world_id`, pressed at once on arrival back out of the place it leads to, must enter that place again. Returns arrivals judged.
func _judge(world_id: String, table: Dictionary, state: String) -> int:
	await _open_world(table[world_id])
	var doors: Array = DoorPress.doors(_w)
	assert_gt(doors.size(), 0, "CONTROL: %s (%s) builds its doors" % [world_id, state])
	var judged := 0
	for d in doors:
		var tm: String = d.target_map
		## A portal to another world lands its arrival CLEAR of the way back by design (InteractGeometry.arrival_clear_of).
		if tm == W1 or tm.ends_with("_overworld"):
			continue
		assert_true(table.has(tm), "%s %s (%s): GameLoop builds %s" % [world_id, d.name, state, tm])
		if not table.has(tm):
			continue
		var spots: Array = await _arrivals_back_from(table[tm], world_id)
		assert_false(spots.is_empty(), "%s %s (%s): %s has a way back to %s" % [world_id, d.name, state, tm, world_id])
		for spot in spots:
			assert_true(_w.spawn_points.has(spot), "%s %s (%s): %s has the arrival spot %s" % [world_id, d.name, state, world_id, spot])
			if not _w.spawn_points.has(spot):
				continue
			var fired: Array = await DoorPress.press_at(self, _vp, _w, _w.spawn_points[spot])
			assert_eq(fired, [tm], "%s %s (%s): arriving at %s and pressing at once enters %s" % [world_id, d.name, state, spot, tm])
			judged += 1
	return judged


func test_the_worlds_are_derived_from_gameloop() -> void:
	var table: Dictionary = MapTable.read()["table"]
	assert_gt(table.size(), 40, "CONTROL: the map table is derived from GameLoop")
	var worlds := _worlds(table)
	assert_eq(worlds.size(), 6, "CONTROL: GameLoop builds six overworlds: %s" % str(worlds))
	assert_true(worlds.has(W1), "CONTROL: W1's id is %s" % W1)


func test_every_arrival_pressed_at_once_enters_the_door_it_came_out_of() -> void:
	var table: Dictionary = MapTable.read()["table"]
	for world_id in _worlds(table):
		var judged := await _judge(world_id, table, "default")
		assert_gt(judged, 10 if world_id == W1 else 0, "%s: its arrivals were judged (%d)" % [world_id, judged])


func test_after_mordaine_every_w1_arrival_still_reenters() -> void:
	GameState.game_constants[W1_DONE] = true
	var table: Dictionary = MapTable.read()["table"]
	var judged := await _judge(W1, table, "after Mordaine")
	var castle := false
	for d in DoorPress.doors(_w):
		castle = castle or str(d.name) == "CastleHarmonia"
	assert_true(castle, "CONTROL: the castle's door is built after Mordaine")
	assert_gt(judged, 10, "after Mordaine: the W1 arrivals were judged")
