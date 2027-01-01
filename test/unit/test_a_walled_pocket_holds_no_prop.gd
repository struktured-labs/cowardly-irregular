extends GutTest

## .948: pushed off a crystal and a stair halo, a Castle floor 3 sign took (9, 7), plain floor inside a walled block nobody can enter.
## DragonCave._sealed_pockets refuses such cells to every sign claim and to the crystal/chest resolver.

const CASTLE := "res://src/maps/dungeons/CastleHarmonia.gd"
const DragonCaveScript := preload("res://src/maps/dungeons/DragonCave.gd")


func _pockets_of(rows: Array, spawns: Dictionary = {}) -> Dictionary:
	var cave = DragonCaveScript.new()
	cave.floor_layouts = {1: rows}
	cave.spawn_points = spawns
	var out: Dictionary = cave._sealed_pockets(1)
	cave.free()
	return out


func test_the_castle_floor_three_block_is_a_sealed_pocket() -> void:
	var castle = load(CASTLE).new()
	var rows: Array = castle.floor_layouts[3]
	var pockets: Dictionary = castle._sealed_pockets(3)
	castle.free()
	assert_eq(str(rows[7])[9], ".", "CONTROL: (9, 7) is plain floor on the map, so only the walls make it unreachable")
	for cell in [Vector2i(9, 7), Vector2i(8, 7), Vector2i(11, 8)]:
		assert_true(pockets.has(cell), "%s sits inside the walled block, so no sign may claim it" % cell)
	for cell in [Vector2i(1, 1), Vector2i(10, 12), Vector2i(4, 5)]:
		assert_false(pockets.has(cell), "%s is open floor the stairs reach, so a sign may stand there" % cell)


func test_a_pocket_with_a_marker_inside_is_not_sealed() -> void:
	# A region with a stair, chest or portal inside is reached some other way (Contrarian Depths' portals).
	var pockets := _pockets_of([
		"MMMMMMM",
		"M.D.M.M",
		"M...MTM",
		"MMMMMMM",
	])
	assert_false(pockets.has(Vector2i(5, 1)), "a walled region holding a chest is reachable by some route, so it stays open")
	assert_false(pockets.has(Vector2i(1, 1)), "the stair's own region is open")


func test_a_spawn_point_opens_its_pocket() -> void:
	var rows := ["MMMMM", "M.M.M", "MMMMM"]
	assert_true(_pockets_of(rows).has(Vector2i(3, 1)), "CONTROL: with no spawn, the right cell is a sealed pocket")
	var spawns := {"default": Vector2(3 * 32 + 16, 1 * 32 + 16)}
	assert_false(_pockets_of(rows, spawns).has(Vector2i(3, 1)), "the party lands there, so it is not sealed")
