extends GutTest

## Regression: drawn on the painted Fire Dragon Cave (or Sandrift), a press entered the door stacked south of it, because overlaps were ranked by door node distance.

const OVERWORLD := "res://src/exploration/OverworldScene.tscn"
## [door drawn on, the door stacked against it, where a press on it must go]
const STACKS := [
	["FireDragonCave", "IronhavenEntrance", "fire_dragon_cave"],
	["IronhavenEntrance", "FireDragonCave", "ironhaven_village"],
	["SandriftEntrance", "LightningDragonCave", "sandrift_village"],
	["LightningDragonCave", "SandriftEntrance", "lightning_dragon_cave"],
]

const GAMELOOP := "res://src/GameLoop.gd"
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
	if is_instance_valid(_scratch):
		_scratch.free()
	_scratch = null
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	_w = null
	await get_tree().process_frame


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


## Where the player stands when he is drawn on this door's painted landmark.
func _on_painting(d: AreaTransition) -> Vector2:
	return d.global_position + Vector2(0, OverworldScene.TILE_SIZE * 3 + InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX)


func _stand(at: Vector2) -> Node2D:
	var player: Node2D = _w.get("player")
	player.global_position = Vector2(-9000, -9000)
	for _i in range(3):
		await get_tree().physics_frame
	player.global_position = at
	for _i in range(4):
		await get_tree().physics_frame
	return player


## The overworld's first-visit hints swallow a Confirm press (it closes them), which a player would see; close them so the press judges the door.
func _close_hints() -> void:
	TutorialHints._pending.clear()
	for h in get_tree().root.find_children("*", "", true, false):
		if h is TutorialHint:
			h.free()


## A portal press holds "world_transition" through its dissolve, which in the game ends on a scene change; wait it out, bounded.
func _settle_locks() -> void:
	var ilm = get_tree().root.get_node_or_null("InputLockManager")
	var waited := 0
	while ilm != null and ilm.is_locked() and waited < 600:
		await get_tree().process_frame
		waited += 1
	assert_false(ilm != null and ilm.is_locked(), "CONTROL: no input lock is left up to swallow the next press: %s" % [ilm.get("_locks") if ilm else {}])


## A real Confirm press through the viewport: returns the target_map of every door that fired.
func _press_at(at: Vector2) -> Array:
	var fired: Array = []
	var cbs: Array = []
	for d in _doors():
		var cb := func(m: String, _s: String): fired.append(m)
		d.transition_triggered.connect(cb)
		cbs.append([d, cb])
	await _settle_locks()
	await _stand(at)
	_close_hints()
	assert_false(TutorialHint.is_any_active(), "CONTROL: no tutorial hint is up to swallow the press at %s" % at)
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


func test_the_stacked_doors_are_built() -> void:
	for s in STACKS:
		assert_not_null(_door(s[0]), "%s is built" % s[0])
		assert_not_null(_door(s[1]), "%s is built" % s[1])


func test_the_contested_paintings_really_lie_in_both_doors() -> void:
	for s in [STACKS[0], STACKS[2]]:
		var mine: AreaTransition = _door(s[0])
		var other: AreaTransition = _door(s[1])
		var player: Node2D = await _stand(_on_painting(mine))
		assert_eq(mine._get_player_in_zone(), player, "CONTROL: drawn on the painted %s, the player is in its door" % s[0])
		assert_eq(other._get_player_in_zone(), player, "CONTROL: and in %s's too, so the tie-break decides" % s[1])


func test_a_press_on_each_stacked_painting_enters_that_door() -> void:
	for s in STACKS:
		var fired: Array = await _press_at(_on_painting(_door(s[0])))
		assert_eq(fired, [s[2]], "a Confirm press drawn on the painted %s enters %s, not %s" % [s[0], s[2], s[1]])


## {map_id: res path} from GameLoop's own dispatch, as test_every_door_names_a_spot_its_map_has derives it.
func _map_table() -> Dictionary:
	var src := FileAccess.get_file_as_string(GAMELOOP)
	var consts := {}
	for m in RegEx.create_from_string('(?m)^const (\\w+)\\s*=\\s*preload\\("([^"]+)"\\)').search_all(src):
		consts[m.get_string(1)] = m.get_string(2)
	var lines := src.split("\n")
	var start := -1
	for i in lines.size():
		if lines[i] == "\tmatch _current_map_id:" and i + 2 < lines.size() and lines[i + 2].contains("exploration_scene ="):
			start = i
			break
	var table := {}
	var arm := RegEx.create_from_string('^\\t\\t"([a-z0-9_]+)":\\s*$')
	var ref := RegEx.create_from_string("\\b(\\w+(?:Script|Res))\\b")
	var helper := RegEx.create_from_string("\\b(_create_\\w+)\\(")
	var i := start + 1
	while start >= 0 and i < lines.size() and not lines[i].begins_with("\t\t_:"):
		var a := arm.search(lines[i])
		if a != null:
			var body: String = lines[i + 1]
			var h := helper.search(body)
			if h != null and not body.contains("_from_script"):
				var at := src.find("\nfunc %s(" % h.get_string(1))
				var stop := src.find("\nfunc ", at + 1)
				body = src.substr(at, stop - at) if at >= 0 else ""
			for r in ref.search_all(body):
				if consts.has(r.get_string(1)):
					table[a.get_string(1)] = consts[r.get_string(1)]
					break
		i += 1
	return table


## Every spot the built map sends a player back to the W1 overworld at: its doors to "overworld", and a dungeon's overworld_exit_spawn.
func _arrivals_back_from(path: String) -> Array:
	if _scratch == null:
		_scratch = SubViewport.new()
		_scratch.world_2d = World2D.new()
		add_child(_scratch)
	var res = load(path)
	var made = res.instantiate() if res is PackedScene else res.new()
	var out: Array = []
	if not (made is Node):
		return out
	_scratch.add_child(made)
	await get_tree().process_frame
	await get_tree().process_frame
	var exit_spawn = made.get("overworld_exit_spawn")
	if made.get("overworld_exit_map") == "overworld" and exit_spawn is String and exit_spawn != "":
		out.append(exit_spawn)
	for n in made.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n.target_map == "overworld" and not out.has(n.target_spawn):
			out.append(n.target_spawn)
	made.free()
	return out


## Every W1 door, pressed at once on arrival back out of the place it leads to, must enter that place again.
func _every_arrival_reenters(state: String) -> void:
	var table: Dictionary = _map_table()
	assert_gt(table.size(), 40, "CONTROL: the map table is derived from GameLoop")
	var judged := 0
	for d in _doors():
		var tm: String = d.target_map
		assert_true(table.has(tm), "%s (%s): GameLoop builds %s" % [d.name, state, tm])
		if not table.has(tm):
			continue
		var spots: Array = await _arrivals_back_from(table[tm])
		assert_false(spots.is_empty(), "%s (%s): %s has a way back to the overworld" % [d.name, state, tm])
		for spot in spots:
			assert_true(_w.spawn_points.has(spot), "%s (%s): W1 has the arrival spot %s" % [d.name, state, spot])
			if not _w.spawn_points.has(spot):
				continue
			var fired: Array = await _press_at(_w.spawn_points[spot])
			assert_eq(fired, [tm], "%s (%s): arriving at %s and pressing at once enters %s" % [d.name, state, spot, tm])
			judged += 1
	assert_gt(judged, 10, "%s: the arrivals were judged" % state)


func test_every_arrival_pressed_at_once_enters_the_door_it_came_out_of() -> void:
	await _every_arrival_reenters("before Mordaine")


func test_after_mordaine_every_arrival_still_reenters() -> void:
	GameState.game_constants[W1_DONE] = true
	_w.free()
	_w = load(OVERWORLD).instantiate()
	_vp.add_child(_w)
	for _i in range(4):
		await get_tree().physics_frame
	assert_not_null(_door("CastleHarmonia"), "CONTROL: the castle's door is built after Mordaine")
	await _every_arrival_reenters("after Mordaine")
