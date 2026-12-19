extends GutTest

## Regression: Coward's Clause is refused in a boss room until its boss is beaten, and "boss room" meant
## "the last floor". The Rivet Row tunnels have no boss, so it was never beaten and the item said
## "won't work in a boss room" on tunnels floor 2 forever. A bossless dungeon's last floor is now just a floor.
## The same "last floor = boss floor" rule also switched off floor 2's authored encounters. Assembly Core is the control for both.

const ITEM_ID := "cowards_clause"
const ITEM_NAME := "Coward's Clause"


func _reason_on_last_floor(path: String, map_id: String) -> Dictionary:
	var cave = load(path).new()
	autofree(cave)
	cave.current_floor = int(cave.total_floors)
	cave.boss_defeated = false
	return {
		"boss_id": str(cave.boss_id),
		"total": int(cave.total_floors),
		"reason": ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {"map_id": map_id, "scene": cave}),
	}


func test_the_control_last_floor_is_still_a_boss_room() -> void:
	var r := _reason_on_last_floor("res://src/maps/dungeons/AssemblyCore.gd", "assembly_core")
	assert_ne(r["boss_id"], "", "CONTROL: Assembly Core has a boss")
	assert_eq(r["reason"], "%s won't work in a boss room" % ITEM_NAME,
		"a dungeon with an unbeaten boss still refuses the item on its last floor")


func test_the_tunnels_last_floor_lets_the_party_leave() -> void:
	var r := _reason_on_last_floor("res://src/maps/dungeons/RivetRowTunnels.gd", "rivet_row_tunnels")
	assert_eq(r["boss_id"], "", "CONTROL: the tunnels are the bossless dungeon this guards")
	assert_gt(int(r["total"]), 1, "CONTROL: the tunnels have a last floor past the first")
	assert_eq(r["reason"], "", "the tunnels' last floor has no boss room, so Coward's Clause works there")


## The same rule turned encounters off: every last floor was a "boss floor", so tunnels floor 2's authored pool never fired.
func _built_on_last_floor(path: String) -> Dictionary:
	var saved: Dictionary = GameState.game_constants.duplicate(true)
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave = load(path).new()
	cave.set("current_floor", int(cave.total_floors))
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	await get_tree().process_frame
	var out := {
		"floor": int(cave.current_floor),
		"total": int(cave.total_floors),
		"pool": (cave.floor_encounter_pools as Dictionary).get(int(cave.total_floors), []),
		"encounters": bool(cave.controller.encounter_enabled),
	}
	GameState.game_constants = saved
	return out


func test_the_control_boss_floor_still_holds_its_encounters() -> void:
	var r: Dictionary = await _built_on_last_floor("res://src/maps/dungeons/AssemblyCore.gd")
	assert_eq(r["floor"], r["total"], "CONTROL: Assembly Core built its last floor")
	assert_false(r["encounters"], "a boss floor holds its random encounters")


func test_the_tunnels_last_floor_keeps_its_authored_encounters() -> void:
	var r: Dictionary = await _built_on_last_floor("res://src/maps/dungeons/RivetRowTunnels.gd")
	assert_eq(r["floor"], r["total"], "CONTROL: the tunnels built their last floor")
	assert_false((r["pool"] as Array).is_empty(), "CONTROL: the tunnels author a pool for their last floor")
	assert_true(r["encounters"], "the tunnels' last floor has no boss, so its authored encounters stay on")
