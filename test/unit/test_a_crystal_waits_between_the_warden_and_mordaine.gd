extends GutTest

## Playtest (cowir-player, .942): F3's crystal stands before the Warden, so a loss to Mordaine sent you back through him. F4 now has its own.

const CASTLE := "res://src/maps/dungeons/CastleHarmonia.gd"
const ICE := "res://src/maps/dungeons/IceDragonCave.gd"

var _vp: SubViewport = null
var _constants: Dictionary


func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	GameState.game_constants["dungeon_flags"] = {}
	GameState.game_constants.erase("meta_dungeon_skip_pending")


func after_each() -> void:
	GameState.game_constants = _constants


func _build(path: String, floor_n: int) -> Node2D:
	_vp = SubViewport.new()
	_vp.size = Vector2i(64, 64)
	_vp.world_2d = World2D.new()
	add_child_autofree(_vp)
	var d = (load(path) as GDScript).new()
	# Re-enter from the saved floor, as Continue does after a loss.
	GameState.game_constants[d.cave_id + "_layout_version"] = d.layout_version
	GameState.game_constants[d.cave_id + "_floor"] = floor_n
	_vp.add_child(d)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_eq(d.current_floor, floor_n, "Continue restored the requested floor")
	return d


func _crystals(d: Node) -> Array:
	return d.find_children("*", "SavePoint", true, false)


func _cell(d: Node2D, at: Vector2) -> Vector2i:
	return Vector2i((at / float(d.TILE_SIZE)).floor())


func test_mordaines_floor_has_a_crystal_by_the_stair_you_arrive_on() -> void:
	var d := await _build(CASTLE, 4)
	var found := _crystals(d)
	assert_eq(found.size(), 1, "one crystal on Mordaine's floor")
	if found.is_empty():
		return
	var at := _cell(d, (found[0] as Node2D).position)
	var arrive := _cell(d, d.spawn_points["stairs_down"])
	assert_lte(absi(at.x - arrive.x) + absi(at.y - arrive.y), 4, "it stands near the stair you arrive on (%s vs %s)" % [at, arrive])
	var rows: Array = d.floor_layouts[4]
	var boss := Vector2i(-1, -1)
	for y in rows.size():
		var x := str(rows[y]).find("B")
		if x >= 0:
			boss = Vector2i(x, y)
	assert_ne(boss, Vector2i(-1, -1), "the layout contains Mordaine")
	assert_not_null(d.transitions.get_node_or_null("BossTrigger"), "Mordaine still waits after Continue")
	assert_gt(at.y, boss.y + 2, "and outside the chamber where she waits, so saving never starts the fight")


func test_the_warden_floor_keeps_its_crystal() -> void:
	var d := await _build(CASTLE, 3)
	assert_eq(_crystals(d).size(), 1, "F3 still has the rest stop before the Warden")


func test_control_a_dragons_floor_still_has_none() -> void:
	var d := await _build(ICE, 5)
	assert_eq(d.total_floors, 5, "FLOOR: floor 5 is Glacius's")
	assert_eq(_crystals(d).size(), 0, "CONTROL: only the castle gained a boss-floor crystal")
	var d3 := await _build(ICE, 4)
	assert_eq(_crystals(d3).size(), 1, "CONTROL: the dragon's rest stop is where it was")
