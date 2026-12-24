extends GutTest

## The way out was a flag in the middle of a paved patch while wall and hedge ran unbroken round the village.
## It is now a gate: the road runs south through hedge and wall, and you arrive and leave there.

const T := 32

var _v: Node2D = null


func before_each() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	_v = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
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
	var cells := _exit_cells()
	assert_gt(cells.size(), 0, "the village must have a way out")
	var last: int = _v._map_rows.size() - 1
	var row: String = _v._map_rows[last]
	for c in cells:
		assert_eq(c.y, last, "exit cell %s must be in the wall's own row" % str(c))
	assert_eq(row[cells[0].x - 1], "W", "wall on the gate's left")
	assert_eq(row[cells[-1].x + 1], "W", "wall on the gate's right")


func test_you_arrive_inside_the_gate_and_can_walk_out_and_in() -> void:
	var at := _cell(_v.spawn_points["entrance"])
	var cells := _exit_cells()
	assert_false(cells.has(at), "arriving on the exit would throw the player straight out")
	var seen := {at: true}
	var queue: Array[Vector2i] = [at]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if not seen.has(n) and _v._is_cell_walkable(n) and _v._can_step(c, n):
				seen[n] = true
				queue.append(n)
	for c in cells:
		assert_true(seen.has(c), "the road from the arrival spot must reach the gate at %s" % str(c))
	for landmark in {"the well": Vector2i(25, 21), "Theron": Vector2i(14, 10), "the inn door": Vector2i(9, 14)}.values():
		var near := false
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				near = near or seen.has(landmark + Vector2i(dx, dy))
		assert_true(near, "and the village itself, near %s" % str(landmark))


func test_nothing_stands_in_the_gateway() -> void:
	var cells := _exit_cells()
	for y in range(cells[0].y - 4, cells[0].y + 1):
		for x in range(cells[0].x, cells[-1].x + 1):
			assert_true(_v._is_cell_walkable(Vector2i(x, y)), "the gate road is blocked at %d,%d" % [x, y])
