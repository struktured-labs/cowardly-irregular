extends GutTest

const WhisperingCaveScript := preload("res://src/maps/dungeons/WhisperingCave.gd")

## The dragon caves name their floor and say where each stair leads; the Whispering Cave, the one that teaches dungeons, said nothing.

var _saved: Dictionary = {}
var _party: Array[Dictionary] = []


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_party = GameState.player_party
	var somebody: Array[Dictionary] = [{"name": "Hero"}]
	GameState.player_party = somebody


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.player_party = _party


func _floor(n: int, beaten: bool = false) -> Node2D:
	GameState.game_constants["dungeon_flags"] = {"cave_rat_king_defeated": beaten}
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: Node2D = (load("res://src/maps/dungeons/WhisperingCave.gd") as GDScript).new()
	cave.current_floor = n
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func _signs(cave: Node2D) -> Array:
	var out: Array = []
	for n in cave.transitions.get_children():
		if n is Signpost and not n.is_queued_for_deletion():
			out.append(n.sign_text)
	return out


func test_each_floor_says_where_it_is_and_where_its_stairs_go() -> void:
	var want := {
		1: ["Whispering Cave · Floor 1 / 6", "▲ Floor 2", "▼ Exit"],
		3: ["Whispering Cave · Floor 3 / 6", "▲ Floor 4", "▼ Floor 2", "▶ The annex"],
		5: ["Whispering Cave · Floor 5 / 6", "▲ The Rat King ⚠", "▼ Floor 4"],
		6: ["Whispering Cave · Floor 6 / 6", "▼ Floor 5"],
		7: ["Whispering Cave · the annex", "◀ Floor 3"],  # its only stair; nothing pointed back
	}
	for n in want:
		var said := _signs(_floor(n))
		for text in want[n]:
			assert_has(said, text, "floor %d" % n)


func test_once_the_king_is_gone_the_warning_points_to_the_way_out() -> void:
	assert_has(_signs(_floor(5, true)), "▲ Floor 6 · way out")
	assert_does_not_have(_signs(_floor(5, true)), "▲ The Rat King ⚠")


## A sign stands on plain floor, on nothing that fires on touch and on no other sign's cell.
func test_no_two_signs_share_a_cell() -> void:
	for n in [1, 2, 3, 4, 5, 6, 7]:
		var cave := _floor(n)
		var cells := {}
		for s in cave.transitions.get_children():
			if s is Signpost and not s.is_queued_for_deletion():
				var c := Vector2i(s.position / 32.0)
				assert_false(cells.has(c), "floor %d: two signs on %s" % [n, c])
				cells[c] = true
				assert_true(str(cave.floor_layouts[n][c.y])[c.x] in ".i", "floor %d: '%s' stands on plain floor" % [n, s.sign_text])


## Walking steps from `from` to every reachable cell; walls and the lever pit stop a step.
func _steps(rows: Array, from: Vector2i) -> Dictionary:
	var d := {from: 0}
	var todo: Array[Vector2i] = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_front()
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + step
			if d.has(n) or n.y < 0 or n.y >= rows.size() or n.x < 0 or n.x >= str(rows[n.y]).length() or str(rows[n.y])[n.x] in "MGl":
				continue
			d[n] = d[c] + 1
			todo.append(n)
	return d


## "▲ Floor 2" stood four rows below its stair, in the next corridor: a stair's sign is the free floor nearest it on foot, past the room an arrival needs.
func test_a_stair_sign_stands_by_its_own_stair() -> void:
	var room: int = (load("res://src/maps/dungeons/WhisperingCave.gd") as GDScript).get_script_constant_map().get("ARRIVAL_ROOM", -1)
	assert_gt(room, 0, "FLOOR: the arrival room was read")
	var judged := 0
	for n in [1, 2, 3, 4, 5, 6, 7]:
		var cave := _floor(n)
		var rows: Array = cave.floor_layouts[n]
		var says: Dictionary = cave.stair_sign_texts(n)
		var where := {}
		for s in cave.transitions.get_children():
			if s is Signpost and not s.is_queued_for_deletion():
				where[s.sign_text] = Vector2i(s.position / 32.0)
		var spawned := {}
		for k in cave.spawn_points:
			if cave.spawn_points[k] is Vector2:
				spawned[Vector2i(Vector2(cave.spawn_points[k]) / 32.0)] = true
		var stairs: Array = []
		for key in ["stairs_up", "stairs_down", "stairs_side"]:
			if cave.spawn_points.has(key):
				stairs.append(Vector2i(Vector2(cave.spawn_points[key]) / 32.0))
		for key in says:
			if key == "default":
				continue
			var stair := Vector2i(Vector2(cave.spawn_points[key]) / 32.0)
			var cell: Vector2i = where.get(says[key], Vector2i(-1, -1))
			var steps := _steps(rows, stair)
			assert_true(steps.has(cell), "floor %d: '%s' can be walked to from its stair (%s)" % [n, says[key], cell])
			if not steps.has(cell):
				continue
			for st in stairs:
				assert_gt(maxi(absi(cell.x - st.x), absi(cell.y - st.y)), room, "floor %d: '%s' leaves an arrival its room" % [n, says[key]])
			var crystal: Vector2i = cave.save_crystal_cell(n)
			for c in steps:
				if steps[c] >= steps[cell] or not (str(rows[c.y])[c.x] in ".i") or where.values().has(c) or spawned.has(c) or cave.prop_room(n).has(c) or _in_another_signs_room(c, cell, where):
					continue
				if crystal.x >= 0 and WhisperingCaveScript.room_around(crystal).has(c):
					continue
				var free := true
				for st in stairs:
					free = free and maxi(absi(c.x - st.x), absi(c.y - st.y)) > room
				assert_false(free, "floor %d: '%s' stands %d steps out while %s, %d steps, was free" % [n, says[key], steps[cell], c, steps[c]])
			judged += 1
	assert_gt(judged, 10, "CONTROL: the stair signs of every floor were judged (%d)" % judged)


## The .946 picture: floor 5's "▲ The Rat King ⚠" stood in the row the tally wall's "X Examine" draws in, its post through the words.
func test_no_sign_stands_where_the_tally_wall_reads() -> void:
	var cave := _floor(5)
	var room: Dictionary = cave.prop_room(5)
	assert_gte(room.size(), 9, "CONTROL: the tally wall, its marks and its prompt row are reserved (%d cells)" % room.size())
	var wall_cell := Vector2i(-1, -1)
	var signs := 0
	for s in cave.transitions.get_children():
		if s.is_queued_for_deletion():
			continue
		if s is Signpost:
			signs += 1
			assert_false(room.has(Vector2i(s.position / 32.0)), "'%s' stands clear of the tally wall's prompt" % s.sign_text)
		elif s.get_script() and str(s.get_script().resource_path).ends_with("TallyWall.gd"):
			wall_cell = Vector2i(int(s.position.x / 32.0), int(s.position.y / 32.0))
	assert_gt(signs, 1, "CONTROL: floor 5 placed its signs (%d)" % signs)
	assert_true(room.has(wall_cell), "and the reserved room is where the wall really stands (%s)" % wall_cell)


## A cell inside another sign's SIGN_ROOM is not free to a stair sign (the room rule, DragonCave.SIGN_ROOM).
func _in_another_signs_room(c: Vector2i, own: Vector2i, where: Dictionary) -> bool:
	for other in where.values():
		if other != own and WhisperingCaveScript.room_around(other).has(c):
			return true
	return false


## Floor 3's crystal stands two cells into the arrival corridor; a stair sign in its room had its caption drawn across it.
func test_no_stair_sign_stands_in_the_crystals_room() -> void:
	var judged := 0
	for n in [1, 2, 3, 4, 5, 6, 7]:
		var cave := _floor(n)
		var crystal: Vector2i = cave.save_crystal_cell(n)
		if crystal.x < 0:
			continue
		var points: Array = cave.transitions.get_children().filter(func(c): return c is SavePoint)
		assert_eq(points.size(), 1, "CONTROL: floor %d builds its crystal" % n)
		if points.size() == 1:
			assert_eq(Vector2i(points[0].position / 32.0), crystal, "floor %d: the crystal stands where the signs were told it does" % n)
		for s in cave.transitions.get_children():
			if s is Signpost and not s.is_queued_for_deletion() and cave.stair_sign_texts(n).values().has(s.sign_text):
				judged += 1
				assert_false(WhisperingCaveScript.room_around(crystal).has(Vector2i(s.position / 32.0)), "floor %d: '%s' stands clear of the crystal's room" % [n, s.sign_text])
	assert_gt(judged, 0, "CONTROL: a stair sign was held against the crystal")
