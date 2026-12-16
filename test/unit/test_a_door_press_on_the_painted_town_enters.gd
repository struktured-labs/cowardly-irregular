extends GutTest

## Regression (struktured's .886 log): drawn standing on the painted HARMONIA sign, two presses found nothing, because W1's door box ended at the landmark row.

const OVERWORLD := "res://src/exploration/OverworldScene.tscn"
const HARMONIA_MISSES := [Vector2(298.4, 1672.802), Vector2(298.4, 1706.802)]
const HARMONIA_HIT := Vector2(243.6611, 1618.233)
const W1_DONE := "cutscene_flag_world1_mordaine_defeated"

var _vp: SubViewport = null
var _w: Node = null
var _had_w1_done := false
var _w1_done_was: Variant = null


func before_each() -> void:
	_had_w1_done = GameState.game_constants.has(W1_DONE)
	_w1_done_was = GameState.game_constants.get(W1_DONE)
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)
	_w = load(OVERWORLD).instantiate()
	_vp.add_child(_w)
	for _i in range(4):
		await get_tree().physics_frame


func after_each() -> void:
	if _had_w1_done:
		GameState.game_constants[W1_DONE] = _w1_done_was
	else:
		GameState.game_constants.erase(W1_DONE)
	Input.action_release("ui_accept")
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	_w = null
	await get_tree().process_frame


## Rebuilds W1 after Mordaine: the castle, the W2 portal and Scriptura are built too.
func _rebuild_after_mordaine() -> void:
	GameState.game_constants[W1_DONE] = true
	_w.free()
	_w = load(OVERWORLD).instantiate()
	_vp.add_child(_w)
	for _i in range(4):
		await get_tree().physics_frame


func _doors() -> Array:
	var out: Array = []
	for n in _w.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n.get_parent() == _w.get("transitions"):
			out.append(n)
	return out


func _door(door_name: String) -> AreaTransition:
	for d in _doors():
		if str(d.name) == door_name:
			return d
	return null


## The landmark a W1 door was built for: _add_area_transition puts the node TILE_SIZE * 3 north of it.
func _landmark(d: AreaTransition) -> Vector2:
	return d.global_position + Vector2(0, OverworldScene.TILE_SIZE * 3)


func _stand(at: Vector2) -> Node2D:
	var player: Node2D = _w.get("player")
	player.global_position = Vector2(-9000, -9000)
	for _i in range(3):
		await get_tree().physics_frame
	player.global_position = at
	for _i in range(4):
		await get_tree().physics_frame
	return player


## A real Confirm press through the viewport: returns the target_map of every door that fired.
func _press_at(at: Vector2) -> Array:
	var fired: Array = []
	var cbs: Array = []
	for d in _doors():
		var cb := func(m: String, _s: String): fired.append(m)
		d.transition_triggered.connect(cb)
		cbs.append([d, cb])
	await _stand(at)
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	_vp.push_input(ev)
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = "ui_accept"
	up.pressed = false
	_vp.push_input(up)
	await get_tree().process_frame
	for pair in cbs:
		pair[0].transition_triggered.disconnect(pair[1])
	return fired


func test_the_overworld_builds_its_doors() -> void:
	assert_true(InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX > 0.0, "the measured Mode 7 displacement exists")
	assert_true(_w.get("mode7_enabled"), "W1 is a Mode 7 overworld")
	assert_gt(_doors().size(), 10, "W1 builds its doors (CONTROL: an empty list would pass every arm below)")
	assert_not_null(_door("VillageEntrance"), "Harmonia's door is built")
	assert_not_null(_door("CaveEntrance"), "Whispering Cave's door is built")


func test_standing_on_every_painted_landmark_is_inside_its_door() -> void:
	var judged := 0
	for d in _doors():
		var on_painting: Vector2 = _landmark(d) + Vector2(0, InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX)
		var player: Node2D = await _stand(on_painting)
		assert_eq(d._get_player_in_zone(), player, "%s: a player drawn on its painted landmark (%s) is inside the door" % [d.name, on_painting])
		judged += 1
	assert_gt(judged, 10, "every W1 door was judged")


func test_the_gate_end_of_every_door_did_not_move() -> void:
	for d in _doors():
		var at_gate: Vector2 = _landmark(d) + Vector2(0, -OverworldScene.TILE_SIZE * 5.5)
		var player: Node2D = await _stand(at_gate)
		assert_eq(d._get_player_in_zone(), player, "%s: the gate end of the door still enters (%s)" % [d.name, at_gate])


func test_his_presses_on_the_harmonia_sign_enter_harmonia() -> void:
	for at in HARMONIA_MISSES:
		var fired: Array = await _press_at(at)
		assert_eq(fired, ["harmonia_village"], "a Confirm press at %s, drawn on the HARMONIA sign, enters Harmonia" % at)


## His third press entered only through the facing-dependent interact search; it now enters whichever way he faces.
func test_his_third_press_enters_whichever_way_he_faces() -> void:
	var fired: Array = await _press_at(HARMONIA_HIT)
	assert_eq(fired, ["harmonia_village"], "the press at %s enters Harmonia facing south, not only facing north" % HARMONIA_HIT)


## West, not east: Castle Harmonia stands two tiles east of the cave once revealed, so east depends on story flags.
func test_a_tile_west_of_the_cave_is_still_outside_every_door() -> void:
	var cave: AreaTransition = _door("CaveEntrance")
	var beside: Vector2 = _landmark(cave) + Vector2(-OverworldScene.TILE_SIZE * 2, 0)
	var player: Node2D = await _stand(beside)
	for d in _doors():
		assert_ne(d._get_player_in_zone(), player, "%s: a player a tile west of the cave gate (%s) is outside it; the stretch is south only" % [d.name, beside])


func test_after_mordaine_every_door_still_reaches_its_painting() -> void:
	await _rebuild_after_mordaine()
	assert_not_null(_door("CastleHarmonia"), "CONTROL: the castle's door is built after Mordaine")
	var judged := 0
	for d in _doors():
		var on_painting: Vector2 = _landmark(d) + Vector2(0, InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX)
		var player: Node2D = await _stand(on_painting)
		assert_eq(d._get_player_in_zone(), player, "%s (after Mordaine): a player drawn on its painted landmark (%s) is inside the door" % [d.name, on_painting])
		judged += 1
	assert_gt(judged, 12, "the late doors were judged too")
	var cave: AreaTransition = _door("CaveEntrance")
	var beside: Vector2 = _landmark(cave) + Vector2(-OverworldScene.TILE_SIZE * 2, 0)
	var p2: Node2D = await _stand(beside)
	for d in _doors():
		assert_ne(d._get_player_in_zone(), p2, "%s (after Mordaine): a tile west of the cave gate is outside it" % d.name)
