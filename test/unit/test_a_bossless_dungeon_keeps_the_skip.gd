extends GutTest

## Regression: the Skiptrotter's dungeon_skip (30 MP) warps the next dungeon you enter to its boss floor.
## The Rivet Row tunnels have no boss, so their boss was never "defeated" and the skip fired there:
## the player landed on floor 2 with no boss room and the cast was gone. A bossless dungeon now leaves
## the skip pending for the next dungeon that has a boss. The control is Assembly Core, which must still spend it.

const TUNNELS := "res://src/maps/dungeons/RivetRowTunnels.gd"
const CONTROL := "res://src/maps/dungeons/AssemblyCore.gd"
const SKIP := "meta_dungeon_skip_pending"

var _saved_constants: Dictionary = {}


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _saved_constants.duplicate(true)


## Enter a cave fresh with the skip pending and its boss unbeaten; returns the floor it built and whether the skip survived.
func _enter_with_skip(path: String) -> Dictionary:
	var cave = load(path).new()
	var flags: Dictionary = (GameState.game_constants.get("dungeon_flags", {}) as Dictionary).duplicate()
	flags.erase(cave.boss_flag_key)
	GameState.game_constants["dungeon_flags"] = flags
	GameState.game_constants.erase(str(cave.cave_id) + "_floor")
	GameState.game_constants[SKIP] = true
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	vp.add_child(cave)
	await get_tree().process_frame
	return {
		"floor": int(cave.current_floor),
		"total": int(cave.total_floors),
		"boss_id": str(cave.boss_id),
		"skip_left": bool(GameState.game_constants.get(SKIP, false)),
	}


func test_the_control_dungeon_still_spends_the_skip() -> void:
	var r: Dictionary = await _enter_with_skip(CONTROL)
	assert_ne(r["boss_id"], "", "CONTROL: Assembly Core has a boss")
	assert_gt(int(r["total"]), 1, "CONTROL: Assembly Core has floors to skip")
	assert_eq(r["floor"], r["total"], "a dungeon with a boss warps the skip to its boss floor")
	assert_false(r["skip_left"], "and spends the skip doing it")


func test_the_tunnels_leave_the_skip_for_a_dungeon_with_a_boss() -> void:
	var r: Dictionary = await _enter_with_skip(TUNNELS)
	assert_eq(r["boss_id"], "", "CONTROL: the tunnels are the bossless dungeon this guards")
	assert_gt(int(r["total"]), 1, "CONTROL: the tunnels have a deeper floor a wrong skip could land on")
	assert_eq(r["floor"], 1, "the tunnels open at their entrance, not on the floor a skip would pick")
	assert_true(r["skip_left"], "the 30 MP skip is still pending for the next dungeon with a boss")
