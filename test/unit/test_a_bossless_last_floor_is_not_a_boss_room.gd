extends GutTest

## Regression: Coward's Clause is refused in a boss room until its boss is beaten, and "boss room" meant
## "the last floor". The Rivet Row tunnels have no boss, so it was never beaten and the item said
## "won't work in a boss room" on tunnels floor 2 forever. A bossless dungeon's last floor is now just a floor.
## The control is Assembly Core, whose last floor still refuses the item until its boss is down.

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
