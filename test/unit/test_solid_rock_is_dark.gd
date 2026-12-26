extends GutTest

## A cave floor was filled with the wall tile and its lit ledge, so solid rock looked like more corridors. Rock that touches no open cell
## is now dark. It may never cover a cell somebody can stand on, a wall beside one, or point at a hidden way.

const DIR := "res://src/maps/dungeons/"
const CAVES := ["WhisperingCave", "FireDragonCave", "IceDragonCave", "LightningDragonCave", "ShadowDragonCave", "CastleHarmonia"]


func _cave(stem: String, floor_num: int) -> Node:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: Node = (load(DIR + stem + ".gd") as GDScript).new()
	cave.current_floor = floor_num
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func test_the_rule() -> void:
	var rows := ["MMMMMMM", "MMMMMMM", "MMMMMMM", "MMMMMM.", "MMMMMMM"]
	var deep := DeepRock.deep_cells(rows, Vector2i(7, 5))
	assert_true(deep.has(Vector2i(0, 0)), "the corner is rock all the way out")
	assert_true(deep.has(Vector2i(4, 3)), "two cells from the floor is dark")
	assert_false(deep.has(Vector2i(5, 3)), "the wall beside the floor is drawn")
	assert_false(deep.has(Vector2i(5, 2)), "and the wall at its corner")
	assert_false(deep.has(Vector2i(6, 3)), "and never the floor")


func test_a_hidden_way_is_not_pointed_at() -> void:
	var hidden := ["MMMMMMM", "MMMMMMM", "MMMHMMM", "MMMMMMM", "MMMMMMM"]
	var plain := ["MMMMMMM", "MMMMMMM", "MMMMMMM", "MMMMMMM", "MMMMMMM"]
	var a := DeepRock.deep_cells(hidden, Vector2i(7, 5))
	var b := DeepRock.deep_cells(plain, Vector2i(7, 5))
	b.erase(Vector2i(3, 2))
	assert_eq(a, b, "the rock around a hidden way is as dark as anywhere")


func test_no_cave_loses_a_cell_you_can_reach_or_the_wall_beside_it() -> void:
	var dark := 0
	for stem in CAVES:
		var cave := _cave(stem, 1)
		for floor_num in cave.floor_layouts:
			var rows: Array = cave.floor_layouts[floor_num]
			var size := Vector2i(str(rows[0]).length(), rows.size())
			for c: Vector2i in DeepRock.deep_cells(rows, size):
				dark += 1
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var n := c + Vector2i(dx, dy)
						if n.x < 0 or n.y < 0 or n.x >= size.x or n.y >= size.y or n.x >= str(rows[n.y]).length():
							continue
						if not str(rows[n.y])[n.x] in ["M", "H"]:
							assert_true(false, "%s floor %s: %s is dark beside '%s'" % [stem, floor_num, c, str(rows[n.y])[n.x]])
	assert_gt(dark, 100, "CONTROL: the caves have solid rock (%d cells)" % dark)


func test_it_lies_over_the_tiles_and_under_everything_else_and_follows_the_floor() -> void:
	for stem in CAVES:
		var cave := _cave(stem, 1)
		var rock: Node2D = cave.get_node_or_null("DeepRock")
		assert_not_null(rock, "%s draws its rock dark" % stem)
		if rock == null:
			continue
		assert_gt(rock.get_index(), cave.tile_map.get_index(), "%s: over the tiles" % stem)
		assert_lt(rock.get_index(), cave.transitions.get_index(), "%s: under signs, chests and people" % stem)
		for floor_num in cave.floor_layouts:
			cave.tile_map.clear()
			cave._generate_map_for_floor(floor_num)
			var rows: Array = cave.floor_layouts[floor_num]
			assert_eq(rock._cells, DeepRock.deep_cells(rows, cave.tile_map.get_used_rect().size), "%s: floor %s has its own rock" % [stem, floor_num])


## Later worlds draw walls of their own; the dark belongs to the cave tile's ledge.
func test_a_later_worlds_dungeon_is_left_alone() -> void:
	var cave := _cave("SuburbanUnderground", 1)
	assert_true(cave.get_node("DeepRock")._cells.is_empty(), "no dark rock in a storm drain")
