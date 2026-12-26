extends GutTest

## Regression: returning from W6 to W5, and from W2 to W1, landed INSIDE the portal straight back, so its prompt was up as the world faded in and one press left again.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")

var _vp: SubViewport = null
var _worlds_was := 0
var _sound_area_was: String = ""
var _sound_suffix_was: String = ""


func before_each() -> void:
	_sound_area_was = SoundManager._current_area
	_sound_suffix_was = SoundManager._current_world_suffix
	_worlds_was = GameState.worlds_unlocked
	GameState.worlds_unlocked = 6


func after_each() -> void:
	GameState.worlds_unlocked = _worlds_was
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame
	## Building worlds and villages changes the music world; later tests (the boss-music check) must see the one we found.
	SoundManager._current_area = _sound_area_was
	SoundManager._current_world_suffix = _sound_suffix_was


## A portal joins two worlds: W1 is "overworld", W2-W6 are "<world>_overworld".
func _is_world(id: String) -> bool:
	return id == "overworld" or id.ends_with("_overworld")


func _is_world_portal(t: AreaTransition) -> bool:
	return _is_world(str(t.target_map))


func _open(path: String) -> Node:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	add_child(_vp)
	var res = load(path)
	var w: Node = res.instantiate() if res is PackedScene else res.new()
	_vp.add_child(w)
	await get_tree().process_frame
	await get_tree().process_frame
	return w


func _portals(w: Node) -> Array:
	var out: Array = []
	for n in w.find_children("*", "Area2D", true, false):
		if n is AreaTransition and _is_world_portal(n):
			out.append(n)
	return out


## The built box of a transition, from its own CollisionShape2D.
func _box(t: AreaTransition) -> Rect2:
	for c in t.get_children():
		if c is CollisionShape2D and (c as CollisionShape2D).shape is RectangleShape2D:
			var s: Vector2 = ((c as CollisionShape2D).shape as RectangleShape2D).size
			return Rect2(t.global_position + (c as CollisionShape2D).position - s * 0.5, s)
	return Rect2()


## Every (source world, portal name, target world, spawn key) the W1-W6 portals name, derived from the built worlds.
func _routes(table: Dictionary) -> Array:
	var out: Array = []
	for id in table:
		if not _is_world(str(id)):
			continue
		var w: Node = await _open(table[id])
		for p in _portals(w):
			out.append({"from": id, "portal": str(p.name), "to": str(p.target_map), "spawn": str(p.target_spawn)})
	return out


func test_every_world_portal_route_is_judged() -> void:
	var routes: Array = await _routes(MapTable.read()["table"])
	assert_gt(routes.size(), 9, "CONTROL: W1-W6 carry a portal each way between neighbours; found %d" % routes.size())
	var w1 := 0
	for r in routes:
		if r["from"] == "overworld" or r["to"] == "overworld":
			w1 += 1
	assert_eq(w1, 2, "CONTROL: both directions of W1<->W2 are in the corpus (found %d)" % w1)
	var back := 0
	for r in routes:
		if r["portal"] != "WorldPortal":
			back += 1
	assert_gt(back, 3, "CONTROL: the RETURN direction must be in the corpus (found %d back portals)" % back)


func test_no_portal_arrival_lands_inside_a_portal() -> void:
	var table: Dictionary = MapTable.read()["table"]
	var routes: Array = await _routes(table)
	var inside: Array = []
	var judged := 0
	for r in routes:
		assert_true(table.has(r["to"]), "%s's %s names %s, which GameLoop cannot build" % [r["from"], r["portal"], r["to"]])
		if not table.has(r["to"]):
			continue
		var w: Node = await _open(table[r["to"]])
		var spawns: Dictionary = w.get("spawn_points")
		assert_true(spawns.has(r["spawn"]), "%s has no spawn %s for %s's %s" % [r["to"], r["spawn"], r["from"], r["portal"]])
		if not spawns.has(r["spawn"]):
			continue
		var at: Vector2 = spawns[r["spawn"]]
		judged += 1
		for p in _portals(w):
			if _box(p).has_point(at):
				inside.append("%s -> %s lands at %s, inside %s's box %s (to %s)" % [r["from"], r["to"], at, p.name, _box(p), p.target_map])
	assert_gt(judged, 9, "CONTROL: only %d arrivals judged" % judged)
	assert_eq(inside, [], "%d portal arrival(s) land inside a portal: %s" % [inside.size(), "; ".join(inside)])
