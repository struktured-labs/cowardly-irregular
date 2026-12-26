extends GutTest

## Fire floor 4's gate gets floor tiles for the plate's 6 s, and nothing put the wall back: it looked shut and slammed, and you walked through.
## It must never shut on the player: in it, on its edge, or behind it (struktured was stuck there on 2026-12-24).

const FIRE := "res://src/maps/dungeons/FireDragonCave.gd"
const FLOOR := 4
const PLATE := Vector2i(3, 5)
const GATE := Vector2i(4, 5)
const STAIR := Vector2i(5, 5)
const WEST := Vector2i(1, 5)

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	for k in ["fire_dragon_cave_floor", "fire_dragon_cave_mechanics2"]:
		GameState.game_constants.erase(k)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


## The floor with the player well west of the plate, and the stairs held so standing near them asks only about the gate.
func _cave() -> DragonCave:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = load(FIRE).new()
	cave.current_floor = FLOOR
	cave.set_meta("restoring_floor", true)
	cave.floor_spawn_points[FLOOR] = {"entrance": Vector2(WEST)}
	vp.add_child(cave)
	cave._transitioning = true
	return cave


func _px(cell: Vector2i) -> Vector2:
	return Vector2(cell * 32) + Vector2(16, 16)


func _is_solid(cave: DragonCave) -> bool:
	var data := cave.tile_map.get_cell_tile_data(GATE)
	return data == null or data.get_collision_polygons_count(0) > 0


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


## The plate by hand, then its sensor off: standing near it must not wind the clock up again behind the test's back.
func _open_it(cave: DragonCave) -> void:
	cave._mechanics_layer._on_timed_plate_entered(cave.player, FLOOR)
	await _frames(3)
	for a in cave._mechanics_layer._container.get_children():
		if a is Area2D:
			(a as Area2D).monitoring = false


func _run_out(cave: DragonCave) -> void:
	cave._mechanics_layer._timed_open_until[FLOOR] = Time.get_ticks_msec() - 1


## East with real collision. Returns how far they got.
func _walk_east(cave: DragonCave) -> float:
	for _i in 60:
		await get_tree().physics_frame
		cave.player.move_and_collide(Vector2(2, 0))
	return cave.player.position.x


func test_the_wall_comes_back_and_stops_you() -> void:
	var cave := _cave()
	var wall := cave.tile_map.get_cell_atlas_coords(GATE)
	assert_true(_is_solid(cave), "CONTROL: shut before anyone steps on the plate")
	await _open_it(cave)
	assert_false(_is_solid(cave), "CONTROL: the plate opens it")
	_run_out(cave)
	await _frames(3)
	assert_true(_is_solid(cave), "the time is up, so the gate must be a wall again")
	assert_eq(cave.tile_map.get_cell_atlas_coords(GATE), wall, "and the same wall tile as before")
	cave.player.teleport(_px(PLATE) - Vector2(32, 0))
	assert_lt(await _walk_east(cave), float(GATE.x * 32), "and it stops a body")


func test_it_stays_open_while_the_clock_runs() -> void:
	var cave := _cave()
	await _open_it(cave)
	cave._mechanics_layer._timed_open_until[FLOOR] = Time.get_ticks_msec() + 600000
	await _frames(5)
	assert_false(_is_solid(cave), "time left, so it stays open")
	cave.player.teleport(_px(PLATE) - Vector2(32, 0))
	assert_gt(await _walk_east(cave), float(GATE.x * 32), "CONTROL: the walk that a shut gate stops does get through an open one")


func test_the_plate_opens_it_again_afterwards() -> void:
	var cave := _cave()
	for _round in 2:
		await _open_it(cave)
		assert_false(_is_solid(cave), "each step on the plate opens it")
		_run_out(cave)
		await _frames(3)
		assert_true(_is_solid(cave), "and each time it shuts")


func test_another_rebuild_after_the_time_does_not_keep_it_open() -> void:
	var cave := _cave()
	await _open_it(cave)
	_run_out(cave)
	cave._mechanics_layer.rebuild_floor(FLOOR)
	await _frames(3)
	assert_true(_is_solid(cave), "a key picked up as the time ends must not leave it open for good")


## Centre still on the plate's cell, toes in the gate: a wall appearing there would hold them.
func test_it_waits_for_toes_on_its_edge() -> void:
	var cave := _cave()
	await _open_it(cave)
	cave.player.teleport(Vector2(GATE.x * 32 - 3, _px(GATE).y))
	assert_eq(Vector2i(cave.player.position / 32.0), PLATE, "CONTROL: they count as standing on the plate's cell")
	_run_out(cave)
	await _frames(4)
	assert_lt(int(cave._mechanics_layer._timed_open_until[FLOOR]), Time.get_ticks_msec(), "CONTROL: the time really is up")
	assert_false(_is_solid(cave), "part of them is in the gate, so it waits")
	cave.player.teleport(_px(WEST))
	_run_out(cave)
	await _frames(4)
	assert_true(_is_solid(cave), "they stepped back, so it shuts")


func test_in_it_or_behind_it_it_stays_open_for_good() -> void:
	for cell in [GATE, STAIR]:
		var cave := _cave()
		await _open_it(cave)
		cave.player.teleport(_px(cell))
		_run_out(cave)
		await _frames(4)
		assert_false(_is_solid(cave), "from %s the plate is out of reach, so it must not shut" % cell)
		cave.player.teleport(_px(WEST))
		await _frames(4)
		assert_false(_is_solid(cave), "and a gate opened from behind stays open once they are out")
