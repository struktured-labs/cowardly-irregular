extends GutTest

## The way out of every World 1 village was a flag on open ground while its wall ran unbroken behind it.
## It is a gate now: the road runs south through the wall, and you leave there.

const T := 32
const VILLAGES := ["Harmonia", "Eldertree", "Frosthold", "Grimhollow", "Ironhaven", "Sandrift"]

var _v: Node2D = null


func _enter(village: String) -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var scene := "res://src/maps/villages/%sVillage.tscn" % village
	_v = (load(scene) as PackedScene).instantiate() if ResourceLoader.exists(scene) else (load("res://src/maps/villages/%sVillage.gd" % village) as GDScript).new()
	vp.add_child(_v)


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(int(p.x / T), int(p.y / T))


func _exit_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in _v._map_rows.size():
		for x in str(_v._map_rows[y]).length():
			if str(_v._map_rows[y])[x] == "X":
				out.append(Vector2i(x, y))
	return out


func test_the_exit_is_a_gap_in_the_town_wall() -> void:
	for village in VILLAGES:
		_enter(village)
		var cells := _exit_cells()
		assert_gt(cells.size(), 0, "%s must have a way out" % village)
		var last: int = _v._map_rows.size() - 1
		var row: String = _v._map_rows[last]
		for c in cells:
			assert_eq(c.y, last, "%s: exit cell %s must be in the wall's own row" % [village, str(c)])
		assert_eq(row[cells[0].x - 1] + row[cells[-1].x + 1], "WW", "%s: wall on both sides of the gate" % village)


func test_the_road_from_where_you_arrive_reaches_the_gate() -> void:
	for village in VILLAGES:
		_enter(village)
		var at := _cell(_v.spawn_points["entrance"])
		var cells := _exit_cells()
		assert_false(cells.has(at), "%s: arriving on the exit would throw the player straight out" % village)
		var seen := {at: true}
		var queue: Array[Vector2i] = [at]
		while not queue.is_empty():
			var c: Vector2i = queue.pop_front()
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if not seen.has(n) and _v._is_cell_walkable(n) and _v._can_step(c, n):
					seen[n] = true
					queue.append(n)
		assert_gt(seen.size(), 60, "%s: control: the village opens up from there" % village)
		for c in cells:
			assert_true(seen.has(c), "%s: the way to the gate at %s is blocked" % [village, str(c)])


func test_nothing_stands_in_the_gateway() -> void:
	for village in VILLAGES:
		_enter(village)
		var cells := _exit_cells()
		for y in range(cells[0].y - 2, cells[0].y + 1):
			for x in range(cells[0].x, cells[-1].x + 1):
				assert_true(_v._is_cell_walkable(Vector2i(x, y)), "%s: the gate road is blocked at %d,%d" % [village, x, y])


func test_the_way_out_opens_where_the_gate_is() -> void:
	for village in VILLAGES:
		_enter(village)
		var door: Node2D = _v.transitions.get_node_or_null("Exit")
		assert_not_null(door, "%s: control: it has its exit" % village)
		if door != null:
			assert_true(_exit_cells().has(_cell(door.position)), "%s: the exit fires at %s, not in the gate" % [village, str(_cell(door.position))])
