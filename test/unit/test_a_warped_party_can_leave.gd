extends GutTest

## The Skiptrotter's warp puts the party on the boss floor with every gate below still shut. The stair down then led into
## floors they could not cross (fire, ice, lightning, shadow), and the Warren's only portal waits for a lever they never saw.

const SKIP := "meta_dungeon_skip_pending"
const STAIR := "res://src/maps/dungeons/FireDragonCave.gd"
const PORTAL := "res://src/maps/dungeons/ContrarianDepths.gd"

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func _enter(path: String, warp: bool, floor_num := 1) -> DragonCave:
	var cave: DragonCave = load(path).new()
	var flags: Dictionary = (GameState.game_constants.get("dungeon_flags", {}) as Dictionary).duplicate()
	flags.erase(cave.boss_flag_key)
	GameState.game_constants["dungeon_flags"] = flags
	for s in DragonCave.PUZZLE_STATE_SUFFIXES:
		GameState.game_constants.erase(cave.cave_id + s)
	GameState.game_constants[cave.cave_id + "_layout_version"] = cave.layout_version
	GameState.game_constants[cave.cave_id + "_floor"] = floor_num
	GameState.game_constants[SKIP] = warp
	return _stand(cave)


func _stand(cave: DragonCave) -> DragonCave:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	vp.add_child(cave)
	return cave


func _settled(cave: DragonCave) -> bool:
	for _i in 600:
		if not cave._transitioning:
			return true
		await get_tree().process_frame
	return false


func test_the_stair_down_takes_a_warped_party_to_the_entrance() -> void:
	var cave := _enter(STAIR, true)
	assert_eq(cave.current_floor, cave.total_floors, "CONTROL: the warp put them on the boss floor")
	assert_true(await _settled(cave), "CONTROL: they have arrived")
	cave._on_stairs_down_entered(cave.player)
	assert_true(await _settled(cave), "CONTROL: the stair finishes")
	assert_eq(cave.current_floor, 1, "out the way they came, not into floors they cannot cross")
	assert_lt(cave.player.position.distance_to(cave.spawn_points["entrance"] if cave.spawn_points.has("entrance") else cave.spawn_points["default"]), 2.0, "standing at the entrance")
	assert_false(cave.warped_here(), "and from here on they walk like anybody")


func test_who_walked_up_walks_down_one_floor() -> void:
	var cave := _enter(STAIR, false, 6)
	assert_eq(cave.current_floor, cave.total_floors, "CONTROL: on the boss floor on foot")
	cave._on_stairs_down_entered(cave.player)
	assert_true(await _settled(cave), "CONTROL: the stair finishes")
	assert_eq(cave.current_floor, cave.total_floors - 1, "the stair down is an ordinary stair")


func test_the_warrens_portal_lets_a_warped_party_out() -> void:
	var on_foot := _enter(PORTAL, false, 4)
	assert_eq(_portals(on_foot), 0, "CONTROL: without the lever the portal is not there")
	var cave := _enter(PORTAL, true)
	assert_eq(cave.current_floor, cave.total_floors, "CONTROL: warped to its boss")
	assert_eq(_portals(cave), 1, "for a warped party it stands open")
	assert_true(await _settled(cave), "CONTROL: they have arrived")
	cave._puzzle_layer._on_portal_body_entered(cave.player, "c", cave.current_floor, Vector2i(3, 8))
	assert_true(await _settled(cave), "CONTROL: the portal finishes")
	assert_eq(cave.current_floor, 1, "and leads to the entrance")


func _portals(cave: DragonCave) -> int:
	var n := 0
	for c in cave._puzzle_layer._container.get_children():
		n += int(c is Area2D and str(c.name).begins_with("Portal_"))
	return n


## Saved on the boss floor and loaded again: the way out must still be the way out.
func test_a_reload_remembers_the_warp() -> void:
	var first := _enter(STAIR, true)
	assert_true(first.warped_here(), "CONTROL: warped")
	var again := _stand(load(STAIR).new())
	assert_eq(again.current_floor, again.total_floors, "CONTROL: loaded on the boss floor")
	assert_true(again.warped_here(), "and it still knows")


func test_coming_in_by_the_door_forgets_an_old_warp() -> void:
	var cave: DragonCave = load(STAIR).new()
	GameState.game_constants.erase(cave.cave_id + "_floor")
	GameState.game_constants[cave.cave_id + DragonCave.SKIPPED_SUFFIX] = true
	GameState.game_constants[SKIP] = false
	_stand(cave)
	assert_eq(cave.current_floor, 1, "CONTROL: at the entrance")
	assert_false(GameState.game_constants.has(cave.cave_id + DragonCave.SKIPPED_SUFFIX), "an old warp must not turn the boss floor's stair later")


## The Warren's arrival point touches its portal: opening it for them must not throw them out before they have seen the boss.
func test_arriving_on_the_portal_does_not_throw_them_out() -> void:
	var cave := _enter(PORTAL, true)
	var portal := Vector2(3.5, 8.5) * 32.0
	assert_lt(cave.player.position.distance_to(portal), 32.0, "CONTROL: they arrive on it")
	assert_true(await _settled(cave), "CONTROL: the arrival ends")
	for _i in 60:
		await get_tree().physics_frame
	assert_eq(cave.current_floor, cave.total_floors, "still on the boss floor")
	cave.player.position = portal + Vector2(96, 0)
	for _i in 6:
		await get_tree().physics_frame
	cave.player.position = portal
	for _i in 6:
		await get_tree().physics_frame
	assert_true(await _settled(cave), "CONTROL: the portal finishes")
	assert_eq(cave.current_floor, 1, "stepping off and on again is how they leave")
