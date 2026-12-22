extends GutTest

## Every door on every world map: come back out of the place it leads to and one press opens that same door.
##
## A village or dungeon leaves by its own exit transition, which names a spawn on the world map. That
## spawn and the world's door into the place are authored in different files, so nothing keeps them
## together, and Mode 7 doors overlap their neighbours. This builds each world with every door present,
## builds each place a door leads to, reads the exit back to that world, and asks the door code itself
## (box containment plus AreaTransition._rank_distance) what a press opens where you land.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")
const NEAR_TILES := 2.0

var _vp: SubViewport = null
var _saved: Dictionary = {}
const FLAGS := ["world1_mordaine_defeated", "world6_chapter3_complete", "w6_trial_passed"]
const LEAKED_FLOOR := "castle_harmonia_floor"


## Late game: every gated door (castle, portals, the Vertex rooms) is built, so every overlap is in play.
func before_each() -> void:
	_saved = {"worlds": GameState.worlds_unlocked}
	for f in FLAGS:
		_saved[f] = GameState.is_story_flag_set(f)
		GameState.set_story_flag(f, true)
	GameState.worlds_unlocked = 6
	## Plant the leak that turned .925 red, so a build that honours a saved deep floor reds here in every run, not only in suite order.
	_saved["had_floor"] = GameState.game_constants.has(LEAKED_FLOOR)
	_saved["floor"] = GameState.game_constants.get(LEAKED_FLOOR, 0)
	GameState.game_constants[LEAKED_FLOOR] = 3


func after_each() -> void:
	if _saved.get("had_floor", false):
		GameState.game_constants[LEAKED_FLOOR] = _saved["floor"]
	else:
		GameState.game_constants.erase(LEAKED_FLOOR)
	GameState.worlds_unlocked = _saved.get("worlds", GameState.worlds_unlocked)
	for f in FLAGS:
		GameState.set_story_flag(f, bool(_saved.get(f, false)))
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame


func _is_world(id: String) -> bool:
	return id == "overworld" or id.ends_with("_overworld")


func _open(path: String) -> Node:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	add_child(_vp)
	var res = load(path)
	var w: Node = res.instantiate() if res is PackedScene else res.new()
	## A dungeon reopens on its saved floor, and only floor 1 has the way out; another test's leaked <cave_id>_floor read as "no exit back" (.925 red).
	w.set_meta("restoring_floor", true)
	_vp.add_child(w)
	await get_tree().process_frame
	await get_tree().process_frame
	return w


func _doors(w: Node) -> Array:
	var out: Array = []
	for n in w.find_children("*", "Area2D", true, false):
		if n is AreaTransition:
			out.append(n)
	return out


func _box(t: AreaTransition) -> Rect2:
	for c in t.get_children():
		if c is CollisionShape2D and (c as CollisionShape2D).shape is RectangleShape2D:
			var s: Vector2 = ((c as CollisionShape2D).shape as RectangleShape2D).size
			return Rect2(t.global_position + (c as CollisionShape2D).position - s * 0.5, s)
	return Rect2()


func _gap(r: Rect2, p: Vector2) -> float:
	var dx: float = maxf(0.0, maxf(r.position.x - p.x, p.x - r.end.x))
	var dy: float = maxf(0.0, maxf(r.position.y - p.y, p.y - r.end.y))
	return Vector2(dx, dy).length()


func test_coming_back_out_of_a_place_opens_the_door_you_used() -> void:
	var table: Dictionary = MapTable.read()["table"]
	var worlds: Array = []
	for id in table:
		if _is_world(str(id)):
			worlds.append(str(id))
	assert_eq(worlds.size(), 6, "CONTROL: GameLoop builds six world maps; found %s" % str(worlds))

	## world -> [place map ids its doors lead to]
	var places: Dictionary = {}
	for wid in worlds:
		var w: Node = await _open(table[wid])
		var ids: Array = []
		for d in _doors(w):
			var t := str(d.target_map)
			if table.has(t) and not _is_world(t) and not ids.has(t):
				ids.append(t)
		places[wid] = ids

	## (world, place) -> [exit spawn names on that world]
	var exits: Dictionary = {}
	var no_way_back: Array = []
	for wid in worlds:
		for pid in places[wid]:
			var p: Node = await _open(table[pid])
			var names: Array = []
			for d in _doors(p):
				if str(d.target_map) == wid and not names.has(str(d.target_spawn)):
					names.append(str(d.target_spawn))
			if names.is_empty():
				no_way_back.append("%s -> %s" % [wid, pid])
			exits["%s|%s" % [wid, pid]] = names

	var wrong: Array = []
	var judged := 0
	for wid in worlds:
		var w: Node = await _open(table[wid])
		var doors: Array = _doors(w)
		var spawns: Dictionary = w.get("spawn_points")
		var tile: float = float(w.TILE_SIZE)
		var marker := Node2D.new()
		w.add_child(marker)
		for pid in places[wid]:
			for sname in exits.get("%s|%s" % [wid, pid], []):
				if not spawns.has(sname):
					wrong.append("%s's way out to %s names spawn '%s', which %s does not have" % [pid, wid, sname, wid])
					continue
				marker.global_position = spawns[sname]
				judged += 1
				var own: Array = doors.filter(func(d): return str(d.target_map) == pid)
				var best_own: AreaTransition = null
				for d in own:
					if best_own == null or d._rank_distance(marker) < best_own._rank_distance(marker):
						best_own = d
				var in_own: bool = _box(best_own).has_point(marker.global_position)
				if not in_own and _gap(_box(best_own), marker.global_position) > tile * NEAR_TILES:
					wrong.append("leaving %s for %s via '%s' lands at %s, %.0f px from its own door %s" % [
						pid, wid, sname, marker.global_position, _gap(_box(best_own), marker.global_position), best_own.name])
					continue
				for d in doors:
					if d.target_map == pid or not _box(d).has_point(marker.global_position):
						continue
					if not in_own or d._rank_distance(marker) < best_own._rank_distance(marker):
						wrong.append("leaving %s for %s via '%s' lands at %s, where a press opens %s (%s)" % [
							pid, wid, sname, marker.global_position, d.name, d.target_map])
	assert_gt(judged, 20, "CONTROL: only %d exits judged across six worlds" % judged)
	assert_eq(no_way_back, [], "%d place(s) reached from a world have no exit back to it: %s" % [no_way_back.size(), "; ".join(no_way_back)])
	assert_eq(wrong, [], "%d exit(s) do not land at the door used: %s" % [wrong.size(), "; ".join(wrong)])
