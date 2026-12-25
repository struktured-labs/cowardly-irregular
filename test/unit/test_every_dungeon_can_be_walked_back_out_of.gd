extends GutTest

## From every state a player can walk into, the way out on floor 1 must still be reachable. The depth solvers ask only
## the other direction (entrance to boss) and call a timed gate open for good, so neither trap below was visible to them:
## fire floor 4's pocket behind its timed gate (struktured 2026-12-24), and Rivet Row's second floor with no stair down.
## Every lock stands as it really can on arrival. A timed gate may shut the moment nobody stands in it, and leaving a floor shuts it.
## The Skiptrotter's warp starts on the boss floor with nothing opened; its way out is DragonCave.leave_as_they_came.

const DIR := "res://src/maps/dungeons/"
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const MAX_STATES := 400000

var _c: Dictionary = {}


## Off origin/main the rule does not exist yet; asking by name lets this file run there and red on the trap itself.
func _lets_you_out(floor_num: int, cell: Vector2i) -> bool:
	var script: GDScript = load("res://src/exploration/DungeonMechanics.gd")
	for m in script.get_script_method_list():
		if str(m["name"]) == "behind_timed_gate":
			return bool(script.call("behind_timed_gate", _c["rows"], floor_num, cell))
	return false


func _caves() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".gd"):
			continue
		var node = load(DIR + f).new()
		autofree(node)
		if "floor_layouts" in node and not (node.floor_layouts as Dictionary).is_empty():
			out.append([f, node])
	return out


func _ch(f: int, c: Vector2i) -> String:
	return DungeonMechanics._char_at(_c["rows"], f, c)


func _find(f: int, mark: String) -> Vector2i:
	var rows: Array = (_c["rows"] as Dictionary).get(f, [])
	for y in rows.size():
		var x := str(rows[y]).find(mark)
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _entrance(cave, f: int) -> Vector2i:
	var e: Vector2 = (cave.floor_spawn_points.get(f, {}) as Dictionary).get("entrance", Vector2(10, 12))
	return Vector2i(e)


## Everything a step asks, keyed by [floor, cell] once per cave.
func _index(cave) -> void:
	var rows: Dictionary = cave.floor_layouts
	_c = {"rows": rows, "cave": cave, "switch": {}, "flip": {}, "pickup": {}, "lock": {}, "mirror": {}, "mirror_cell": {},
		"cold": {}, "crust": {}, "block": {}, "seat": {}, "push": {}, "gated": {}, "far": {},
		"pickups": DungeonMechanics.scan_pickups(rows), "locks": DungeonMechanics.scan_locks(rows), "braziers": DungeonFire.scan_braziers(rows)}
	var switches := DungeonPuzzleLayer.scan_switches(rows)
	for i in switches.size():
		var sw: Dictionary = switches[i]
		_c["switch"][[sw["floor"], sw["cell"]]] = i
		var eff: Dictionary = (cave.switch_effects as Dictionary).get(sw["id"], {})
		for p in eff.get("flip", []):
			var k := [DungeonPuzzleLayer.flip_floor(eff, int(sw["floor"])), Vector2i(int(p[0]), int(p[1]))]
			_c["flip"][k] = int(_c["flip"].get(k, 0)) | (1 << i)
		var reveal := str(eff.get("reveal", ""))
		if reveal.begins_with("portal_"):
			_c["gated"][reveal.substr(7)] = int(_c["gated"].get(reveal.substr(7), 0)) | (1 << i)
	for i in (_c["pickups"] as Array).size():
		_c["pickup"][[_c["pickups"][i]["floor"], _c["pickups"][i]["cell"]]] = i
	for i in (_c["locks"] as Array).size():
		_c["lock"][[_c["locks"][i]["floor"], _c["locks"][i]["cell"]]] = i
	var mirrors := DungeonMechanics.scan_mirror_levers(rows)
	for i in mirrors.size():
		_c["mirror"][[mirrors[i]["floor"], mirrors[i]["cell"]]] = i
		var eff: Dictionary = (cave.mirror_effects as Dictionary).get(mirrors[i]["id"], {})
		for side in ["a", "b"]:
			for p in eff.get(side, []):
				_c["mirror_cell"][[mirrors[i]["floor"], Vector2i(int(p[0]), int(p[1]))]] = [i, side == "b"]
	for i in (_c["braziers"] as Array).size():
		var br: Dictionary = _c["braziers"][i]
		if bool(br["eternal"]):
			continue
		_c["cold"][[br["floor"], br["cell"]]] = i
		for q in DungeonFire.crust_of(rows, cave.brazier_effects if "brazier_effects" in cave else {}, br):
			var k := [br["floor"], q]
			_c["crust"][k] = int(_c["crust"].get(k, 0)) | (1 << i)
	var puzzles := DungeonMechanics.block_puzzles(rows)
	for i in puzzles.size():
		var bp: Dictionary = puzzles[i]
		_c["block"][[bp["floor"], bp["block_cell"]]] = i
		_c["seat"][[bp["floor"], bp["target_cell"]]] = i
		_c["push"][[bp["floor"], bp["from_cell"]]] = [i, bp["block_cell"]]
		for g in bp["gate_cells"]:
			_c["block"][[bp["floor"], g]] = i


## State: [floor, cell, switches, pickups, locks opened, blocks seated, braziers lit, mirrors, timed gate open (2 = warped in, still on the boss floor)]
func _open(s: Array, n: Vector2i) -> bool:
	var ch := _ch(s[0], n)
	var k := [s[0], n]
	if _c["mirror_cell"].has(k):
		var m: Array = _c["mirror_cell"][k]
		return bool((int(s[7]) >> int(m[0])) & 1) == bool(m[1])
	match ch:
		"", "F", "N":
			return false
		"M":
			return bool(int(s[2]) & int(_c["flip"].get(k, 0)))
		"l":
			return bool(int(s[2]) & int(_c["flip"].get(k, 0))) or bool(int(s[6]) & int(_c["crust"].get(k, 0)))
		"G", "Z", "V":
			return bool((int(s[4]) >> int(_c["lock"][k])) & 1)
		"X", "O":
			return _c["block"].has(k) and bool((int(s[5]) >> int(_c["block"][k])) & 1)
		"J":
			return not (_c["seat"].has(k) and bool((int(s[5]) >> int(_c["seat"][k])) & 1))
		"W":
			return bool(s[8])
	return true


func _with(s: Array, i: int, v) -> Array:
	var n := s.duplicate()
	n[i] = v
	return n


func _moved(s: Array, f: int, c: Vector2i) -> Array:
	var n := s.duplicate()
	n[0] = f
	n[1] = c
	if f != int(s[0]):
		n[8] = 0
	return n


func _steps(s: Array) -> Array:
	var out: Array = []
	var cave = _c["cave"]
	var f: int = s[0]
	var c: Vector2i = s[1]
	var k := [f, c]
	var ch := _ch(f, c)
	var sliding := ch == "j" or (ch == "l" and not _open(s, c))
	for d in DIRS:
		var n: Vector2i = c + d
		if sliding:
			out.append(_moved(s, f, DungeonMechanics.ice_slide_landing(_c["rows"], f, c, d)))
			continue
		if f in (cave.wrap_floors as Array):
			var h: int = (_c["rows"][f] as Array).size()
			n = Vector2i(posmod(n.x, str(_c["rows"][f][0]).length()), posmod(n.y, h))
		if _ch(f, n) == "j":
			out.append(_moved(s, f, DungeonMechanics.ice_slide_landing(_c["rows"], f, n, d)))
		elif _open(s, n):
			out.append(_moved(s, f, n))
	if int(s[8]) == 2 and f == int(cave.total_floors) and (ch == "D" or DungeonPuzzleLayer.PORTAL_CHARS.has(ch)):
		return [_moved(s, 1, _entrance(cave, 1))] if cave.has_method("leave_as_they_came") else out
	if int(s[8]) == 1 and ch != "W":
		out.append(_with(s, 8, 0))
	if ch == "U" and f + 1 <= int(cave.total_floors):
		var land := _find(f + 1, "D")
		out.append(_moved(s, f + 1, land if land.x >= 0 else _entrance(cave, f + 1)))
	elif ch == "D" and f > 1:
		var land := _find(f - 1, "U")
		out.append(_moved(s, f - 1, land if f > 2 and land.x >= 0 else _entrance(cave, f - 1)))
	elif ch == "A":
		for g in _c["rows"]:
			if int(g) != f and _find(int(g), "A").x >= 0:
				out.append(_moved(s, int(g), _find(int(g), "A")))
	if _c["switch"].has(k):
		out.append(_with(s, 2, int(s[2]) | (1 << int(_c["switch"][k]))))
	if _c["pickup"].has(k):
		out.append(_with(s, 3, int(s[3]) | (1 << int(_c["pickup"][k]))))
	if _c["mirror"].has(k):
		out.append(_with(s, 7, int(s[7]) ^ (1 << int(_c["mirror"][k]))))
	if _c["push"].has(k) and not ((int(s[5]) >> int(_c["push"][k][0])) & 1):
		var pushed := _with(s, 5, int(s[5]) | (1 << int(_c["push"][k][0])))
		pushed[1] = _c["push"][k][1]
		out.append(pushed)
	for d in DIRS:
		var beside := [f, c + d]
		if _c["lock"].has(beside) and not ((int(s[4]) >> int(_c["lock"][beside])) & 1) and _can_unlock(s, int(_c["lock"][beside])):
			out.append(_with(s, 4, int(s[4]) | (1 << int(_c["lock"][beside]))))
		if _c["cold"].has(beside) and _has_flame(s):
			out.append(_with(s, 6, int(s[6]) | (1 << int(_c["cold"][beside]))))
	if int(s[8]) == 0:
		if not _c["far"].has(k):
			_c["far"][k] = ch == "Y" or _lets_you_out(f, c)
		if _c["far"][k]:
			out.append(_with(s, 8, 1))
	if DungeonPuzzleLayer.PORTAL_CHARS.has(ch) and (not _c["gated"].has(ch) or (int(s[2]) & int(_c["gated"][ch]))):
		var dest := DungeonPuzzleLayer.portal_destination(_c["rows"], cave.portal_links, f, c)
		if not dest.is_empty():
			out.append(_moved(s, int(dest["floor"]), dest["cell"]))
	return out


func _can_unlock(s: Array, lock: int) -> bool:
	var got := {}
	var spent := {}
	for i in (_c["pickups"] as Array).size():
		if (int(s[3]) >> i) & 1:
			got[_c["pickups"][i]["id"]] = true
	for i in (_c["locks"] as Array).size():
		if (int(s[4]) >> i) & 1:
			spent[_c["locks"][i]["id"]] = true
	return DungeonMechanics.resource_available(str(_c["locks"][lock]["resource"]), _c["pickups"], _c["locks"], got, spent)


func _has_flame(s: Array) -> bool:
	for i in (_c["braziers"] as Array).size():
		var br: Dictionary = _c["braziers"][i]
		if int(br["floor"]) == int(s[0]) and (bool(br["eternal"]) or bool((int(s[6]) >> i) & 1)):
			return true
	return false


## {"states", "floors", "stuck": {"floor cell": true}} where stuck means the floor-1 way out can no longer be reached.
func _walk(cave, warped := false) -> Dictionary:
	_index(cave)
	var start: Array = [1, _entrance(cave, 1), 0, 0, 0, 0, 0, 0, 0]
	if warped:
		var top := int(cave.total_floors)
		start = [top, Vector2i((cave._entrance_spawn_px(top, cave.floor_layouts[top]) / 32.0).floor()), 0, 0, 0, 0, 0, 0, 2]
	var ids := {start: 0}
	var states: Array = [start]
	var back: Array = [[]]
	var head := 0
	while head < states.size() and states.size() < MAX_STATES:
		for n in _steps(states[head]):
			var id: int = ids.get(n, -1)
			if id < 0:
				id = states.size()
				ids[n] = id
				states.append(n)
				back.append([])
			if id != head:
				(back[id] as Array).append(head)
		head += 1
	var out_ok := {}
	var stack: Array = []
	var floors := {}
	for i in states.size():
		floors[int(states[i][0])] = true
		if int(states[i][0]) == 1 and _ch(1, states[i][1]) == "D":
			out_ok[i] = true
			stack.append(i)
	while not stack.is_empty():
		for p in back[stack.pop_back()]:
			if not out_ok.has(p):
				out_ok[p] = true
				stack.append(p)
	var stuck := {}
	for i in states.size():
		if not out_ok.has(i):
			stuck["floor %d %s" % [states[i][0], states[i][1]]] = true
	return {"states": states.size(), "floors": floors, "stuck": stuck, "finished": head == states.size()}


func test_no_dungeon_can_shut_you_in() -> void:
	var walked := 0
	for pair in _caves():
		var cave = pair[1]
		var r := _walk(cave)
		walked += 1
		gut.p("%s: %d states, %d stuck" % [pair[0], r["states"], (r["stuck"] as Dictionary).size()])
		assert_true(bool(r["finished"]), "%s: CONTROL: the walk must finish, not hit its cap" % pair[0])
		assert_eq((r["floors"] as Dictionary).size(), (cave.floor_layouts as Dictionary).size(), "%s: CONTROL: the walk must reach every floor" % pair[0])
		assert_eq((r["stuck"] as Dictionary).size(), 0, "%s: you can walk in here and never out again: %s" % [pair[0], (r["stuck"] as Dictionary).keys().slice(0, 6)])
	assert_gt(walked, 12, "CONTROL: every dungeon with floors is walked, read from the folder")


func test_no_dungeon_strands_a_party_that_warped_to_its_boss() -> void:
	var walked := 0
	for pair in _caves():
		var cave = pair[1]
		if not cave is DragonCave or cave.boss_id == "" or cave.total_floors < 2:
			continue
		var r := _walk(cave, true)
		walked += 1
		gut.p("%s: warped, %d states, %d stuck" % [pair[0], r["states"], (r["stuck"] as Dictionary).size()])
		assert_true(bool(r["finished"]), "%s: CONTROL: the walk must finish" % pair[0])
		assert_gt(int(r["states"]), 20, "%s: CONTROL: the party must be able to move at all" % pair[0])
		assert_eq((r["stuck"] as Dictionary).size(), 0, "%s: a warped party can never leave: %s" % [pair[0], (r["stuck"] as Dictionary).keys().slice(0, 6)])
	assert_gt(walked, 8, "CONTROL: every dungeon the warp works in was walked")


class Pocket extends DragonCave:
	func _init() -> void:
		total_floors = 2
		floor_spawn_points = {1: {"entrance": Vector2(1, 1)}}


## CONTROL: the same walk must see a pocket when there is one, behind a lock the game really has.
func test_the_walk_sees_a_one_way_pocket() -> void:
	var cave := Pocket.new()
	autofree(cave)
	cave.floor_layouts = {1: ["MMMMMM", "MD..UM", "MMMMMM"], 2: ["MMMMMM", "MD.jjM", "MMMMMM"]}
	assert_eq((_walk(cave)["stuck"] as Dictionary).size(), 0, "CONTROL: two open floors shut nobody in")
	cave.floor_layouts = {1: ["MMMMMM", "MD..UM", "MMMMMM"], 2: ["MMMMMM", "MU...M", "MMMMMM"]}
	cave.floor_spawn_points[2] = {"entrance": Vector2(2, 1)}
	assert_gt((_walk(cave)["stuck"] as Dictionary).size(), 0, "a top floor with no stair down shuts you in")
