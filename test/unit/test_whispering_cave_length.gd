extends GutTest

## Whispering Cave length pass (struktured 2026-11-30): open the sealed rooms, keep only the
## floor-4 key/door stair bounce, add a skippable annex off floor 3, and keep the Rat King on
## floor 6. This file is the reachability + stair-loop contract for that work.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const CAVE_PATH := "res://src/maps/dungeons/WhisperingCave.gd"
const LOOT_PATH := "res://src/exploration/FirstDungeonLoot.gd"
const EQUIPMENT_PATH := "res://data/equipment.json"
const CHAT_JSON := "res://data/cutscenes/event_chat_cave_stair_trope.json"

var _cave = null


func before_each() -> void:
	_cave = load(CAVE_PATH).new()
	autofree(_cave)


func _rows(floor_num: int) -> Array:
	return _cave.floor_layouts[floor_num]


func _opened(floor_num: int) -> Dictionary:
	var open := {}
	if floor_num == 3:
		open[Vector2i(11, 8)] = true
	if floor_num == 4:
		open[Vector2i(15, 8)] = true
	return open


func _walkable(floor_num: int, cell: Vector2i) -> bool:
	if _opened(floor_num).has(cell):
		return true
	var rows: Array = _rows(floor_num)
	if cell.y < 0 or cell.y >= rows.size():
		return false
	var row: String = rows[cell.y]
	if cell.x < 0 or cell.x >= row.length():
		return false
	var ch := row[cell.x]
	return ch != "M" and ch != "G" and ch != "Z"


func _reachable(floor_num: int, start: Vector2i, blocked: Dictionary = {}) -> Dictionary:
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var head := 0
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		for d in DIRS:
			var n: Vector2i = cur + d
			if seen.has(n) or blocked.has(n):
				continue
			if not _walkable(floor_num, n):
				continue
			seen[n] = true
			q.append(n)
	return seen


func _components(floor_num: int, blocked: Dictionary = {}) -> Array:
	var cells: Array[Vector2i] = []
	var rows: Array = _rows(floor_num)
	for y in range(rows.size()):
		var row: String = rows[y]
		for x in range(row.length()):
			var c := Vector2i(x, y)
			if blocked.has(c):
				continue
			if _walkable(floor_num, c):
				cells.append(c)
	var left := {}
	for c in cells:
		left[c] = true
	var sizes: Array = []
	while not left.is_empty():
		var start: Vector2i = left.keys()[0]
		var seen := _reachable(floor_num, start, blocked)
		var n := 0
		for c in seen.keys():
			if left.has(c):
				left.erase(c)
				n += 1
		sizes.append(n)
	sizes.sort()
	return sizes


func _markers(floor_num: int, ch: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rows: Array = _rows(floor_num)
	for y in range(rows.size()):
		var row: String = rows[y]
		for x in range(row.length()):
			if row[x] == ch:
				out.append(Vector2i(x, y))
	return out


func _last(ch_floor: int, ch: String) -> Vector2i:
	var marks := _markers(ch_floor, ch)
	assert_false(marks.is_empty(), "floor %d must have '%s'" % [ch_floor, ch])
	return marks[marks.size() - 1]


func _arrival(floor_num: int) -> Vector2i:
	if floor_num == 1:
		return Vector2i(12, 14)
	if floor_num == _cave.SIDE_FLOOR:
		return _last(floor_num, "A")
	return _last(floor_num, "D")


func _loot_cells() -> Array:
	var out: Array = []
	var Loot = load(LOOT_PATH)
	var chests: Dictionary = Loot.floor_chests()
	for floor_num in chests.keys():
		for raw in chests[floor_num]:
			if raw is Dictionary and raw.has("cell") and raw["cell"] is Vector2i:
				out.append({"floor": int(floor_num), "cell": raw["cell"], "id": str(raw.get("id", ""))})
	return out


func test_control_the_cave_declares_six_main_floors_and_an_annex() -> void:
	assert_eq(_cave.total_floors, 6, "the main descent, including the Rat King, is still 6 floors")
	assert_eq(_cave.SIDE_FLOOR, 7, "the annex is floor 7")
	assert_true((_cave.floor_layouts as Dictionary).has(7), "the annex layout must exist")
	assert_eq(_markers(6, "B"), [Vector2i(10, 7)] as Array[Vector2i], "the Cave Rat King stays at (10, 7)")


func test_every_authored_chest_is_reachable_from_that_floor_arrival() -> void:
	var cells := _loot_cells()
	assert_gt(cells.size(), 6, "CONTROL: expected a cell on each of floors 1-5 and the annex")
	for row in cells:
		var f: int = row["floor"]
		var cell: Vector2i = row["cell"]
		var start := _arrival(f)
		var reach := _reachable(f, start)
		assert_true(reach.has(cell), "chest %s at %s on floor %d must be reachable from arrival %s" % [row["id"], str(cell), f, str(start)])


func test_the_tally_wall_and_save_crystal_are_reachable() -> void:
	var save: Vector2i = _last(3, "D") + _cave.SAVE_CRYSTAL_OFFSET
	assert_true(_reachable(3, _arrival(3)).has(save), "floor 3 save crystal at %s must be reachable without recrossing the down-stair" % str(save))
	assert_eq(_rows(3)[save.y][save.x], ".", "save crystal stands on plain floor")
	var tally := Vector2i(11, 9)
	assert_true(_reachable(5, _arrival(5)).has(tally), "the Warden tally wall at %s must be reachable on floor 5" % str(tally))


func test_the_annex_is_reachable_from_floor_3_and_its_relic_is_there() -> void:
	var annex_stair := _last(3, "A")
	assert_true(_reachable(3, _arrival(3)).has(annex_stair), "floor 3's annex stair must be reachable after the lever (optional, not required)")
	var relic_cells := _loot_cells()
	var found := false
	for row in relic_cells:
		if str(row["id"]) == "cave_annex_relic":
			found = true
			assert_eq(int(row["floor"]), 7)
			assert_true(_reachable(7, _arrival(7)).has(row["cell"]), "the annex relic chest must be reachable from the annex stair")
	assert_true(found, "FirstDungeonLoot must place cave_annex_relic on the annex")


func test_no_accidental_stair_loops_except_floor_4_down_stair() -> void:
	## A stair is a leave-and-return loop when it is a cut vertex of the solved floor.
	for floor_num in (_cave.floor_layouts as Dictionary).keys():
		var f := int(floor_num)
		var base := _components(f)
		for ch in ["U", "D", "A"]:
			for cell in _markers(f, ch):
				if ch == "D" and f == 1:
					# Floor 1's exit is a 4x2 pad; only the last D is the sensor, and the pad is not a corridor cut.
					continue
				var blocked := {cell: true}
				var after := _components(f, blocked)
				var is_cut: bool = after.size() > base.size()
				var allowed_gimmick: bool = (f == 4 and ch == "D")
				if allowed_gimmick:
					assert_true(is_cut, "floor 4's down-stair must remain the intentional key/door bounce")
				else:
					assert_false(is_cut, "floor %d %s at %s is an accidental stair loop (cut vertex)" % [f, ch, str(cell)])


func test_floor_4_key_and_door_still_split_around_the_down_stair() -> void:
	var d := _last(4, "D")
	var key := _markers(4, "K")[0]
	var door := _markers(4, "G")[0]
	var from_west := _reachable(4, d + Vector2i(-1, 0), {d: true})
	var from_east := _reachable(4, d + Vector2i(1, 0), {d: true})
	assert_true(from_west.has(key), "the key stays west of the down-stair")
	assert_false(from_west.has(door), "the door must not be reachable from the key side without recrossing D")
	assert_true(from_east.has(door), "the door stays east of the down-stair")
	assert_false(from_east.has(key), "the key must not be reachable from the door side without recrossing D")


func test_the_rat_king_floor_has_no_random_encounters_and_f5_rate_is_held() -> void:
	var src := FileAccess.get_file_as_string(CAVE_PATH)
	assert_true(src.contains("if floor == 5:"), "floor 5 must special-case its encounter rate")
	assert_true(src.contains("encounter_rate = 0.05"), "floor 5 holds 5% so the longer gauntlet adds at most a few fights")
	assert_true(src.contains("is_side_floor") or src.contains("SIDE_FLOOR"), "the annex must be identified")
	assert_true(src.contains("is_boss_floor = (floor == 6)"), "the boss floor stays floor 6")


func test_the_dripstone_bead_is_a_modest_original_relic() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(EQUIPMENT_PATH))
	assert_true(parsed is Dictionary)
	var acc: Dictionary = parsed.get("accessories", {})
	assert_true(acc.has("dripstone_bead"), "dripstone_bead must exist in equipment.json")
	var bead: Dictionary = acc["dripstone_bead"]
	assert_eq(str(bead.get("name", "")), "Dripstone Bead")
	var mods: Dictionary = bead.get("stat_mods", {})
	assert_eq(int(mods.get("defense", 0)), 25, "modest defense, well below barrier_ring")
	assert_eq(int(mods.get("magic_defense", 0)), 20, "modest magic defense, well below barrier_ring")
	assert_lt(int(bead.get("cost", 0)), 700, "cheaper than the village lucky charm")
	assert_false(mods.has("attack"), "the optional relic must not be a damage swing into the Rat King")


func test_the_stair_trope_chat_is_wired_as_a_placeholder_for_story() -> void:
	assert_eq(_cave.STAIR_TROPE_CHAT_ID, "event_chat_cave_stair_trope")
	assert_eq(_cave.STAIR_TROPE_FLAG, "event_flag_cave_stair_trope")
	var raw := FileAccess.get_file_as_string(CHAT_JSON)
	var parsed = JSON.parse_string(raw)
	assert_true(parsed is Dictionary, "placeholder cutscene must parse")
	assert_eq(str(parsed.get("id", "")), "event_chat_cave_stair_trope")
	var src := FileAccess.get_file_as_string(CAVE_PATH)
	assert_true(src.contains("_maybe_play_stair_trope_chat"), "returning to floor 4 must consider the trope chat")
	assert_true(src.contains("_floor_4_key_is_collected"), "the chat must wait until the key is in hand")
	var reg_src := FileAccess.get_file_as_string("res://src/cutscene/PartyChatSystem.gd")
	assert_true(reg_src.contains("event_chat_cave_stair_trope"), "PartyChatSystem must list the new chat")
