extends GutTest

## #1379: a save from before the Infernal Grotto was rebuilt (no layout version, fire_dragon_cave_floor = 4, the party
## at tile (1, 2)) continued into the rebuilt cave. The cave restarted on floor 1, but the loaded tile carried floor 0
## ("apply anywhere"), so the old floor-4 coordinates landed in rock on the new floor 1.
## A loaded tile now carries the floor and layout it was saved on; a cave that opens elsewhere keeps its entrance.

const GAME_LOOP := "res://src/GameLoop.gd"


class _Cave extends Node2D:
	var player: Node2D
	var current_floor: int = 1
	var layout_version: int = 1


func _loop() -> Node:
	var gl = load(GAME_LOOP).new()
	autofree(gl)
	return gl


func _cave(floor_num: int, layout: int) -> _Cave:
	var c := _Cave.new()
	add_child_autofree(c)
	c.player = Node2D.new()
	c.add_child(c.player)
	c.player.position = Vector2(336, 432)
	c.current_floor = floor_num
	c.layout_version = layout
	return c


## The loaded save's tile, as Continue places it: the consumed tile, or the entrance the cave already spawned.
func _continue_into(gl: Node, saved_at: Vector2, constants: Dictionary, map_id: String, cave: _Cave) -> Vector2:
	gl._player_position = saved_at
	gl._tag_loaded_tile(map_id, constants)
	var tile: Vector2 = gl._consume_return_tile(cave)
	if tile != Vector2.ZERO:
		cave.player.position = tile
	return cave.player.position


func test_the_grotto_really_was_rebuilt() -> void:
	var grotto = load("res://src/maps/dungeons/FireDragonCave.gd").new()
	assert_gt(int(grotto.layout_version), 1, "CONTROL: the Grotto's layout moved past 1, so a save without the key is pre-rebuild")
	assert_eq(str(grotto.cave_id), "fire_dragon_cave", "CONTROL: its saved keys are named for the map id the loader reads")
	grotto.free()


func test_a_pre_rebuild_floor_4_save_lands_at_the_entrance() -> void:
	var gl := _loop()
	var cave := _cave(1, 2)
	var at := _continue_into(gl, Vector2(48, 80), {"fire_dragon_cave_floor": 4}, "fire_dragon_cave", cave)
	assert_eq(at, Vector2(336, 432), "the old floor-4 tile is rock on the rebuilt floor 1; the party must stay at the entrance")
	assert_eq(gl._player_position, Vector2.ZERO, "the dropped tile is spent")
	assert_eq(gl._position_layout, 0, "the layout tag is spent with it")


func test_a_pre_rebuild_floor_1_save_lands_at_the_entrance() -> void:
	var gl := _loop()
	var cave := _cave(1, 2)
	var at := _continue_into(gl, Vector2(48, 80), {"fire_dragon_cave_floor": 1}, "fire_dragon_cave", cave)
	assert_eq(at, Vector2(336, 432), "floor 1 was rebuilt too; its old tile can be rock just the same")


func test_a_save_on_a_floor_the_cave_does_not_open_lands_at_the_entrance() -> void:
	var gl := _loop()
	var cave := _cave(1, 2)
	var at := _continue_into(gl, Vector2(48, 80), {"fire_dragon_cave_floor": 5, "fire_dragon_cave_layout_version": 2}, "fire_dragon_cave", cave)
	assert_eq(at, Vector2(336, 432), "a floor-5 tile must not be applied to the floor 1 the cave opened (a beaten boss resets to it)")


func test_a_current_save_on_its_own_floor_keeps_its_tile() -> void:
	var gl := _loop()
	var cave := _cave(4, 2)
	var at := _continue_into(gl, Vector2(48, 80), {"fire_dragon_cave_floor": 4, "fire_dragon_cave_layout_version": 2}, "fire_dragon_cave", cave)
	assert_eq(at, Vector2(48, 80), "CONTROL: a save on floor 4 of the current layout reopens on floor 4 at its own tile")


func test_a_save_outside_any_cave_keeps_its_tile() -> void:
	var gl := _loop()
	var cave := _cave(1, 2)
	var at := _continue_into(gl, Vector2(1500, 800), {"fire_dragon_cave_floor": 4}, "overworld", cave)
	assert_eq(gl._position_floor, 0, "CONTROL: no overworld_floor key, so the tile is untagged")
	assert_eq(at, Vector2(1500, 800), "an untagged tile applies wherever it opens, as before")
