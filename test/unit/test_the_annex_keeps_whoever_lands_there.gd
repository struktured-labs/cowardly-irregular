extends GutTest

## The optional annex off Whispering Cave floor 3 had no entrance of its own: the fallback took the first open cell, which was its stair,
## and the stair carried the party back to floor 3 within a few frames (found by a picture script, 2026-12-27).

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _saved


func test_a_party_put_down_in_the_annex_stays_there() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: Node2D = (load("res://src/maps/dungeons/WhisperingCave.gd") as GDScript).new()
	cave.current_floor = cave.SIDE_FLOOR
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	for i in 10:
		await get_tree().physics_frame
	assert_eq(cave.current_floor, cave.SIDE_FLOOR, "still in the annex")
	var cell := Vector2i((cave.player.position / 32.0).floor())
	assert_eq(str(cave.floor_layouts[cave.SIDE_FLOOR][cell.y])[cell.x], ".", "and on open floor (%s)" % cell)
	cave.player.teleport(cave.spawn_points["stairs_side"])
	for i in 10:
		await get_tree().physics_frame
	assert_eq(cave.current_floor, 3, "CONTROL: the stair does take you back when you step on it")
