extends GutTest

## Stairs that take you deeper (U) and stairs that take you back (D) must not
## share a nook. Whispering Cave floor 4 used to place them two tiles apart
## with the key-door between them, so after the tutorial gate opened you could
## arrive and leave without walking the floor (F12 2026-11-29, floor 4 after
## Floor 3 -> 4 -> 5). Floor 3 had the same shape behind the lever.
##
## The layouts stay authored (saves and seeds do not reshape them). This test
## measures 4-dir path distance after every flip is on and every G/Z/O/W lock
## is open — the state you are in once the floor's gates are solved. Floors
## that still have no walk path (ice-slide / portal-only) are reported, not
## failed. Dragon cave floors already cleared a required-gate pass; they are
## included so a later adjacency cannot slip in.

const MIN_PATH := 16
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

const CAVES := [
	"res://src/maps/dungeons/WhisperingCave.gd",
	"res://src/maps/dungeons/FireDragonCave.gd",
	"res://src/maps/dungeons/IceDragonCave.gd",
	"res://src/maps/dungeons/ShadowDragonCave.gd",
	"res://src/maps/dungeons/LightningDragonCave.gd",
]


func _char_at(rows: Array, cell: Vector2i, map_w: int, map_h: int) -> String:
	if cell.x < 0 or cell.y < 0 or cell.x >= map_w or cell.y >= map_h or cell.y >= rows.size():
		return "M"
	var row: String = rows[cell.y]
	if cell.x >= row.length():
		return "M"
	return row[cell.x]


func _markers(rows: Array, map_w: int, map_h: int, ch: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(mini(map_h, rows.size())):
		var row: String = rows[y]
		for x in range(mini(map_w, row.length())):
			if row[x] == ch:
				out.append(Vector2i(x, y))
	return out


func _flips_for(cave, floor_num: int) -> Dictionary:
	var open := {}
	for sw_id in (cave.switch_effects as Dictionary):
		var eff: Dictionary = cave.switch_effects[sw_id]
		for pair in (eff.get("flip", []) as Array):
			if pair is Array and pair.size() >= 2:
				open[Vector2i(int(pair[0]), int(pair[1]))] = true
			elif pair is Vector2i:
				open[pair] = true
	return open


func _walkable(ch: String, cell: Vector2i, flips: Dictionary) -> bool:
	if ch == "l":
		return false
	if ch == "M":
		return flips.has(cell)
	if ch == "G" or ch == "Z" or ch == "O" or ch == "W":
		return true
	return true


func _path(rows: Array, start: Vector2i, goal: Vector2i, map_w: int, map_h: int, flips: Dictionary) -> int:
	if start == goal:
		return 0
	var seen := {start: 0}
	var q: Array[Vector2i] = [start]
	var head := 0
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		var dist: int = seen[cur]
		for d in DIRS:
			var n: Vector2i = cur + d
			if seen.has(n):
				continue
			var ch := _char_at(rows, n, map_w, map_h)
			if not _walkable(ch, n, flips):
				continue
			if n == goal:
				return dist + 1
			seen[n] = dist + 1
			q.append(n)
	return -1


func _last(arr: Array[Vector2i]) -> Vector2i:
	return arr[arr.size() - 1]


func test_control_the_named_caves_load_with_layouts() -> void:
	var n := 0
	for path in CAVES:
		var cave = load(path).new()
		autofree(cave)
		assert_false((cave.floor_layouts as Dictionary).is_empty(), "%s must declare floor_layouts" % path.get_file())
		n += 1
	assert_eq(n, CAVES.size())


func test_solved_up_and_down_stairs_are_a_floor_walk_apart() -> void:
	var checked := 0
	var skipped: Array = []
	var short: Array = []
	var rows_out: Array = []
	for path in CAVES:
		var cave = load(path).new()
		autofree(cave)
		var map_w: int = cave.MAP_WIDTH
		var map_h: int = cave.MAP_HEIGHT
		for floor_num in (cave.floor_layouts as Dictionary).keys():
			var f := int(floor_num)
			var rows: Array = cave.floor_layouts[floor_num]
			var ups := _markers(rows, map_w, map_h, "U")
			var downs := _markers(rows, map_w, map_h, "D")
			if ups.is_empty() or downs.is_empty():
				continue
			var flips := _flips_for(cave, f)
			var start := _last(downs)
			var goal := _last(ups)
			var dist := _path(rows, start, goal, map_w, map_h, flips)
			var label := "%s floor %d  D%s -> U%s  path=%s" % [path.get_file(), f, str(start), str(goal), str(dist)]
			rows_out.append(label)
			if dist < 0:
				skipped.append(label)
				continue
			checked += 1
			if dist < MIN_PATH:
				short.append("%s (min %d)" % [label, MIN_PATH])
	for line in rows_out:
		gut.p(line)
	assert_gt(checked, 8, "CONTROL: only %d floors had a walkable U/D pair — the sweep missed the caves" % checked)
	assert_eq(short, [], "up and down stairs are too close after gates are solved:\n  %s" % "\n  ".join(short))
	for s in skipped:
		gut.p("SKIP (no walk path after flips+locks; ice-slide or portal): %s" % s)


func test_whispering_floor_6_boss_trigger_stays_at_336_240() -> void:
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	autofree(cave)
	var rows: Array = cave.floor_layouts[6]
	var bosses := _markers(rows, cave.MAP_WIDTH, cave.MAP_HEIGHT, "B")
	assert_eq(bosses.size(), 1, "floor 6 must keep a single B marker")
	var b: Vector2i = bosses[0]
	var px := Vector2(b.x * cave.TILE_SIZE + cave.TILE_SIZE / 2.0, b.y * cave.TILE_SIZE + cave.TILE_SIZE / 2.0)
	assert_eq(b, Vector2i(10, 7), "the Cave Rat King cell must stay at (10, 7)")
	assert_eq(px, Vector2(336, 240), "the boss trigger must stay at (336, 240)")


func test_whispering_floor_3_save_crystal_still_stands_on_plain_floor() -> void:
	## The crystal is placed at stairs_down + SAVE_CRYSTAL_OFFSET (west, same side as the lever).
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	autofree(cave)
	var rows: Array = cave.floor_layouts[3]
	var downs := _markers(rows, cave.MAP_WIDTH, cave.MAP_HEIGHT, "D")
	assert_false(downs.is_empty())
	var d: Vector2i = _last(downs)
	var crystal: Vector2i = d + cave.SAVE_CRYSTAL_OFFSET
	var ch := _char_at(rows, crystal, cave.MAP_WIDTH, cave.MAP_HEIGHT)
	assert_eq(ch, ".", "floor 3 save crystal at %s (D%s + %s) must stand on plain floor, got '%s'" % [str(crystal), str(d), str(cave.SAVE_CRYSTAL_OFFSET), ch])
	var ups := _markers(rows, cave.MAP_WIDTH, cave.MAP_HEIGHT, "U")
	assert_false(ups.has(crystal), "the save crystal must not sit on the up-stairs")
	assert_false(downs.has(crystal), "the save crystal must not sit on the down-stairs")
