extends GutTest

## Load-bearing solver for the W1 depth pass (struktured 2026-09-06).
##
## BFS over (floor, cell, switch-activation-mask) using each dungeon's REAL
## floor_layouts / switch_effects / portal_links / trap_chests -- not a
## hand-simplified model of them. Mirrors test_contrarian_depths_solver.gd's
## shape across all five W1 story dungeons: the four dragon caves plus
## Castle Harmonia. Proves entrance -> boss reachability, every T/S/L/portal
## marker sits on a real floor tile, every trap_chests key matches a real
## treasure marker, and every dungeon kept its 4-5 floor depth.

const DUNGEON_DIR := "res://src/maps/dungeons/"
const DUNGEONS := {
	"fire_dragon_cave": "FireDragonCave.gd",
	"ice_dragon_cave": "IceDragonCave.gd",
	"lightning_dragon_cave": "LightningDragonCave.gd",
	"shadow_dragon_cave": "ShadowDragonCave.gd",
	"castle_harmonia": "CastleHarmonia.gd",
}
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const TileGeneratorClass = preload("res://src/exploration/TileGenerator.gd")

var _caves: Dictionary = {}


func before_each() -> void:
	_caves.clear()
	_crust_cache.clear()
	for id in DUNGEONS:
		var cave = load(DUNGEON_DIR + DUNGEONS[id]).new()
		autofree(cave)
		_caves[id] = cave


func _switch_bit_index(cave) -> Dictionary:
	var keys: Array = (cave.switch_effects as Dictionary).keys()
	keys.sort()
	assert_lt(keys.size(), 20, "sanity: bitmask assumes a small switch count")
	var out := {}
	for i in range(keys.size()):
		out[keys[i]] = i
	return out


func _switch_id_at(cave, floor_num: int, cell: Vector2i) -> String:
	for sw in DungeonPuzzleLayer.scan_switches(cave.floor_layouts):
		if int(sw["floor"]) == floor_num and (sw["cell"] as Vector2i) == cell:
			return str(sw["id"])
	return ""


func _active_dict(mask: int, bit_index: Dictionary) -> Dictionary:
	var d := {}
	for sw_id in bit_index:
		if mask & (1 << int(bit_index[sw_id])):
			d[sw_id] = true
	return d


func _find_char(cave, floor_num: int, ch: String) -> Vector2i:
	if not (cave.floor_layouts as Dictionary).has(floor_num):
		return Vector2i(-1, -1)
	var rows: Array = cave.floor_layouts[floor_num]
	for y in range(rows.size()):
		var x: int = (rows[y] as String).find(ch)
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _char_here(cave, f: int, cell: Vector2i) -> String:
	var rows: Array = cave.floor_layouts.get(f, [])
	if cell.y < 0 or cell.y >= rows.size():
		return ""
	var row: String = rows[cell.y]
	if cell.x < 0 or cell.x >= row.length():
		return ""
	return row[cell.x]


func _boss_cell(cave) -> Vector2i:
	return _find_char(cave, cave.total_floors, "B")


func _entrance_cell(cave) -> Vector2i:
	var sp: Vector2 = cave.floor_spawn_points[1]["entrance"]
	return Vector2i(int(sp.x), int(sp.y))


func _offer(queue: Array, seen: Dictionary, state: Array) -> void:
	var key := "%d:%d:%d:%d:%d:%d:%d" % state
	if seen.has(key):
		return
	seen[key] = true
	queue.append(state)


## DungeonMechanics pickups (K/Q) and locks (G/Z) each get one bit in a second mask, same
## shape as _switch_bit_index -- pickup bits are set on first visit, lock bits are set once
## DungeonMechanics.resource_available says a matching resource hasn't already been spent.
func _mech_bit_index(cave) -> Dictionary:
	var out := {}
	var i := 0
	for pk in DungeonMechanics.scan_pickups(cave.floor_layouts):
		out[str(pk["id"])] = i
		i += 1
	for lk in DungeonMechanics.scan_locks(cave.floor_layouts):
		out[str(lk["id"])] = i
		i += 1
	assert_lt(i, 20, "sanity: mechanics bitmask assumes a small pickup/lock count")
	return out


func _mech_dicts(mech_mask: int, mech_bits: Dictionary, pickups: Array, locks: Array) -> Array:
	var collected := {}
	var opened := {}
	var pk_ids := {}
	for pk in pickups:
		pk_ids[str(pk["id"])] = true
	for id in mech_bits:
		if not (mech_mask & (1 << int(mech_bits[id]))):
			continue
		if pk_ids.has(id):
			collected[id] = true
		else:
			opened[id] = true
	return [collected, opened]


## True if `n` can be entered given the base cave mechanics plus DungeonMechanics locks --
## a G/Z cell is walkable only once DungeonMechanics.resource_available cleared it.
func _walkable_with_mechanics(cave, f: int, n: Vector2i, active: Dictionary, opened: Dictionary, locks: Array, base_cells: Dictionary) -> bool:
	var ch := _char_here(cave, f, n)
	if ch == "":
		return false
	if DungeonMechanics.RESOURCE_FOR_LOCK.has(ch):
		var lid := DungeonMechanics.lock_id_at(locks, f, n)
		return lid != "" and bool(opened.get(lid, false))
	# Base walkability scans every floor for switch homes on walls and lava.
	# This table belongs to one solve and one switch mask. Locks, crust,
	# blocks, timers and mirrors are resolved before this point on every visit.
	var pos := Vector3i(n.x, n.y, f)
	if not base_cells.has(pos):
		base_cells[pos] = DungeonPuzzleLayer.is_walkable(cave.floor_layouts, cave.switch_effects, f, n, active)
	return base_cells[pos]


## Round 2 (struktured 2026-10-07 required-gate pass). One bit per block-puzzle ("bp%d") and
## timed-puzzle ("tp%d"), monotonic OR like _mech_bit_index -- a block permanently counts as
## pushed once touched, a timed plate permanently counts as triggered (repeatable at runtime,
## so it can never block a RE-attempt; see test_a_timed_gate_stays_within_a_fair_budget for the
## actual window check).
func _puzzle_bit_index(cave) -> Dictionary:
	var out := {}
	var i := 0
	for bp in DungeonMechanics.block_puzzles(cave.floor_layouts):
		out[str(bp["id"])] = i
		i += 1
	for tp in DungeonMechanics.timed_puzzles(cave.floor_layouts):
		out[str(tp["id"])] = i
		i += 1
	# DungeonFire cold braziers ("br%d") share this mask: lit once, lit for good.
	for br in DungeonFire.scan_braziers(cave.floor_layouts):
		if not bool(br["eternal"]):
			out[str(br["id"])] = i
			i += 1
	assert_lt(i, 20, "sanity: puzzle bitmask assumes a small block/timed-plate/brazier count")
	return out


## "f:x:y" -> [cold brazier ids whose light crusts that lava cell], scanned once per cave.
var _crust_cache: Dictionary = {}

func _crust_index(cave) -> Dictionary:
	var key: int = cave.get_instance_id()
	if _crust_cache.has(key):
		return _crust_cache[key]
	var out := {}
	for br in DungeonFire.scan_braziers(cave.floor_layouts):
		if bool(br["eternal"]):
			continue
		for q in DungeonFire.crust_of(cave.floor_layouts, cave.brazier_effects, br):
			var k := "%d:%d:%d" % [int(br["floor"]), q.x, q.y]
			if not out.has(k):
				out[k] = []
			out[k].append(str(br["id"]))
	_crust_cache[key] = out
	return out


func _crusted(cave, f: int, n: Vector2i, puzzle_active: Dictionary) -> bool:
	for id in (_crust_index(cave).get("%d:%d:%d" % [f, n.x, n.y], []) as Array):
		if bool(puzzle_active.get(id, false)):
			return true
	return false


## One bit per mirror lever ("mr%d") -- NOT monotonic, toggled by XOR (see the lever-visit
## transition in _solve), because the lever can be pulled back and forth freely.
func _mirror_bit_index(cave) -> Dictionary:
	var out := {}
	var i := 0
	for mr in DungeonMechanics.scan_mirror_levers(cave.floor_layouts):
		out[str(mr["id"])] = i
		i += 1
	assert_lt(i, 20, "sanity: mirror bitmask assumes a small lever count")
	return out


## True if `n` is a mirror-controlled cell on floor `f` -- `is_mirror_cell` is set and `open_now`
## reports whether it is currently open given `mirror_active`. `mirror_levers` is the cached
## scan_mirror_levers() result -- NEVER rescan per-cell, this is called on every BFS neighbor.
func _mirror_cell_state(cave, mirror_levers: Array, f: int, n: Vector2i, mirror_active: Dictionary) -> Array:
	for mr in mirror_levers:
		if int(mr["floor"]) != f:
			continue
		var mid: String = str(mr["id"])
		var eff: Dictionary = (cave.mirror_effects as Dictionary).get(mid, {})
		var active: bool = bool(mirror_active.get(mid, false))
		for pair in (eff.get("a", []) as Array):
			if Vector2i(int(pair[0]), int(pair[1])) == n:
				return [true, not active]
		for pair in (eff.get("b", []) as Array):
			if Vector2i(int(pair[0]), int(pair[1])) == n:
				return [true, active]
	return [false, false]


## Full round-2 walkability: mirror cells (coordinate-based, checked first since they may be
## authored as plain 'M'), then block/timed-gate chars, then the round-1 K/Q/G/Z + base layer.
## `block_puzzles`/`timed_puzzles`/`mirror_levers` are all cached by the caller -- this runs on
## every BFS neighbor check, so a fresh floor_layouts rescan here would be O(states * floors).
func _walkable_round2(cave, block_puzzles: Array, timed_puzzles: Array, mirror_levers: Array, f: int, n: Vector2i, active: Dictionary, opened: Dictionary, locks: Array, puzzle_active: Dictionary, mirror_active: Dictionary, base_cells: Dictionary) -> bool:
	var mirror_state := _mirror_cell_state(cave, mirror_levers, f, n, mirror_active)
	if bool(mirror_state[0]):
		return bool(mirror_state[1])
	var ch := _char_here(cave, f, n)
	if ch == DungeonFire.ETERNAL_CHAR or ch == DungeonFire.COLD_CHAR:
		return false
	if ch == "l" and _crusted(cave, f, n, puzzle_active):
		return true
	if ch == DungeonMechanics.BLOCK_CHAR:
		for bp in block_puzzles:
			if int(bp["floor"]) == f and (bp["block_cell"] as Vector2i) == n:
				return bool(puzzle_active.get(str(bp["id"]), false))
		return false
	if ch == DungeonMechanics.BLOCK_GATE_CHAR:
		for bp in block_puzzles:
			if int(bp["floor"]) != f:
				continue
			if (bp["gate_cells"] as Array).has(n):
				return bool(puzzle_active.get(str(bp["id"]), false))
		return false
	if ch == DungeonMechanics.TIMED_GATE_CHAR:
		for tp in timed_puzzles:
			if int(tp["floor"]) != f:
				continue
			if (tp["gate_cells"] as Array).has(n):
				return bool(puzzle_active.get(str(tp["id"]), false))
		return false
	return _walkable_with_mechanics(cave, f, n, active, opened, locks, base_cells)


## Mirrors DragonCave._transition_to_floor's landing rule exactly: ascend via
## 'U' lands on the next floor's 'D', descend via 'D' on floor > 1 lands on
## the floor below's 'U' (floor 1's landing is the authored entrance).
## `disabled_puzzles` removes block/timed bits (mutation control); `disabled_mirrors` freezes
## a mirror lever at its default state (its toggle transition is never offered).
var _full_solves := {}


## The unrestricted solve is pure and asked for by five arms per cave; keyed by the layout it read, so an edited cave is solved afresh.
func _solve(cave, allow_portals: bool, disabled_switches: Array = [], disabled_pickups: Array = [], disabled_puzzles: Array = [], disabled_mirrors: Array = []) -> Dictionary:
	var unrestricted := allow_portals and disabled_switches.is_empty() and disabled_pickups.is_empty() and disabled_puzzles.is_empty() and disabled_mirrors.is_empty()
	var key := "%s|%d|%d|%d" % [cave.get_script().resource_path, int(cave.total_floors), str(cave.floor_layouts).hash(), str(cave.switch_effects).hash()]
	if unrestricted and _full_solves.has(key):
		return _full_solves[key]
	var result := _solve_uncached(cave, allow_portals, disabled_switches, disabled_pickups, disabled_puzzles, disabled_mirrors)
	if unrestricted:
		_full_solves[key] = result
	return result


func _solve_uncached(cave, allow_portals: bool, disabled_switches: Array, disabled_pickups: Array, disabled_puzzles: Array, disabled_mirrors: Array) -> Dictionary:
	var bit_index := _switch_bit_index(cave)
	for sw_id in disabled_switches:
		bit_index.erase(sw_id)
	var mech_bits := _mech_bit_index(cave)
	for pk_id in disabled_pickups:
		mech_bits.erase(pk_id)
	var puzzle_bits := _puzzle_bit_index(cave)
	for pz_id in disabled_puzzles:
		puzzle_bits.erase(pz_id)
	var mirror_bits := _mirror_bit_index(cave)
	var pickups := DungeonMechanics.scan_pickups(cave.floor_layouts)
	var locks := DungeonMechanics.scan_locks(cave.floor_layouts)
	# Cached ONCE -- these are static, pure scans over floor_layouts; the BFS below can revisit
	# thousands of states, and each used to rescan every floor from scratch per call.
	var block_puzzles_list := DungeonMechanics.block_puzzles(cave.floor_layouts)
	var timed_puzzles_list := DungeonMechanics.timed_puzzles(cave.floor_layouts)
	var mirror_levers_list := DungeonMechanics.scan_mirror_levers(cave.floor_layouts)
	var switches_list := DungeonPuzzleLayer.scan_switches(cave.floor_layouts)
	var braziers_list := DungeonFire.scan_braziers(cave.floor_layouts)
	var start_cell := _entrance_cell(cave)
	var seen := {"1:%d:%d:0:0:0:0" % [start_cell.x, start_cell.y]: true}
	var queue: Array = [[1, start_cell.x, start_cell.y, 0, 0, 0, 0]]
	var boss_cell := _boss_cell(cave)
	var reached_boss := false
	var visited_cells := {}
	# Local to this BFS. Disabled switches change bit assignments between solves.
	var base_by_mask := {}
	var portals := {}
	var head := 0
	while head < queue.size():
		var state: Array = queue[head]
		head += 1
		var f: int = state[0]
		var cell := Vector2i(state[1], state[2])
		var mask: int = state[3]
		var mech_mask: int = state[4]
		var puzzle_mask: int = state[5]
		var mirror_mask: int = state[6]
		visited_cells["%d:%d:%d" % [f, cell.x, cell.y]] = true
		if f == cave.total_floors and cell == boss_cell:
			reached_boss = true
		if not base_by_mask.has(mask):
			base_by_mask[mask] = {}
		var base_cells: Dictionary = base_by_mask[mask]
		var active := _active_dict(mask, bit_index)
		var mech_dicts := _mech_dicts(mech_mask, mech_bits, pickups, locks)
		var collected: Dictionary = mech_dicts[0]
		var opened: Dictionary = mech_dicts[1]
		var puzzle_active := _active_dict(puzzle_mask, puzzle_bits)
		var mirror_active := _active_dict(mirror_mask, mirror_bits)
		var ch_here := _char_here(cave, f, cell)

		if ch_here == DungeonMechanics.SLIDE_ICE_CHAR or (ch_here == "l" and not _crusted(cave, f, cell, puzzle_active)):
			# Can't take a partial step on ice -- every direction is a full slide to its landing.
			for d in DIRS:
				var landing := DungeonMechanics.ice_slide_landing(cave.floor_layouts, f, cell, d)
				_offer(queue, seen, [f, landing.x, landing.y, mask, mech_mask, puzzle_mask, mirror_mask])
		else:
			for d in DIRS:
				var n: Vector2i = cell + d
				var nch := _char_here(cave, f, n)
				if nch == DungeonMechanics.SLIDE_ICE_CHAR:
					var landing := DungeonMechanics.ice_slide_landing(cave.floor_layouts, f, n, d)
					_offer(queue, seen, [f, landing.x, landing.y, mask, mech_mask, puzzle_mask, mirror_mask])
				elif _walkable_round2(cave, block_puzzles_list, timed_puzzles_list, mirror_levers_list, f, n, active, opened, locks, puzzle_active, mirror_active, base_cells):
					_offer(queue, seen, [f, n.x, n.y, mask, mech_mask, puzzle_mask, mirror_mask])

		if ch_here == "U" and f + 1 <= cave.total_floors:
			var land := _find_char(cave, f + 1, "D")
			if land != Vector2i(-1, -1):
				_offer(queue, seen, [f + 1, land.x, land.y, mask, mech_mask, puzzle_mask, mirror_mask])
		elif ch_here == "D" and f > 1:
			var land2 := _find_char(cave, f - 1, "U")
			if land2 == Vector2i(-1, -1) and f - 1 == 1:
				land2 = start_cell
			if land2 != Vector2i(-1, -1):
				_offer(queue, seen, [f - 1, land2.x, land2.y, mask, mech_mask, puzzle_mask, mirror_mask])

		var sw_id := ""
		for sw in switches_list:
			if int(sw["floor"]) == f and (sw["cell"] as Vector2i) == cell:
				sw_id = str(sw["id"])
				break
		if sw_id != "" and bit_index.has(sw_id):
			var new_mask: int = mask | (1 << int(bit_index[sw_id]))
			if new_mask != mask:
				_offer(queue, seen, [f, cell.x, cell.y, new_mask, mech_mask, puzzle_mask, mirror_mask])

		var pk_id := DungeonMechanics.pickup_id_at(pickups, f, cell)
		if pk_id != "" and mech_bits.has(pk_id) and not (mech_mask & (1 << int(mech_bits[pk_id]))):
			_offer(queue, seen, [f, cell.x, cell.y, mask, mech_mask | (1 << int(mech_bits[pk_id])), puzzle_mask, mirror_mask])

		for lk in locks:
			if int(lk["floor"]) != f:
				continue
			var lcell: Vector2i = lk["cell"]
			var lid: String = str(lk["id"])
			if not mech_bits.has(lid) or (mech_mask & (1 << int(mech_bits[lid]))):
				continue
			if absi(cell.x - lcell.x) + absi(cell.y - lcell.y) > 1:
				continue  # must be standing on or adjacent to the lock to interact with it
			if DungeonMechanics.resource_available(str(lk["resource"]), pickups, locks, collected, opened):
				_offer(queue, seen, [f, cell.x, cell.y, mask, mech_mask | (1 << int(mech_bits[lid])), puzzle_mask, mirror_mask])

		for bp in block_puzzles_list:
			if int(bp["floor"]) != f:
				continue
			var bid: String = str(bp["id"])
			if not puzzle_bits.has(bid) or (puzzle_mask & (1 << int(puzzle_bits[bid]))):
				continue
			if cell == (bp["from_cell"] as Vector2i):
				var bcell: Vector2i = bp["block_cell"]
				_offer(queue, seen, [f, bcell.x, bcell.y, mask, mech_mask, puzzle_mask | (1 << int(puzzle_bits[bid])), mirror_mask])

		for tp in timed_puzzles_list:
			if int(tp["floor"]) != f:
				continue
			var tid: String = str(tp["id"])
			if not puzzle_bits.has(tid) or (puzzle_mask & (1 << int(puzzle_bits[tid]))):
				continue
			if cell == (tp["plate_cell"] as Vector2i):
				_offer(queue, seen, [f, cell.x, cell.y, mask, mech_mask, puzzle_mask | (1 << int(puzzle_bits[tid])), mirror_mask])

		# A cold brazier lights from beside it once some brazier on its floor burns (the flame's reach is its own test below).
		for br in braziers_list:
			if int(br["floor"]) != f or bool(br["eternal"]):
				continue
			var brid: String = str(br["id"])
			var bcell2: Vector2i = br["cell"]
			if not puzzle_bits.has(brid) or (puzzle_mask & (1 << int(puzzle_bits[brid]))) or absi(cell.x - bcell2.x) + absi(cell.y - bcell2.y) != 1:
				continue
			for src in braziers_list:
				if int(src["floor"]) == f and DungeonFire.is_lit(src, puzzle_active):
					_offer(queue, seen, [f, cell.x, cell.y, mask, mech_mask, puzzle_mask | (1 << int(puzzle_bits[brid])), mirror_mask])
					break

		for mr in mirror_levers_list:
			if int(mr["floor"]) != f or (mr["cell"] as Vector2i) != cell:
				continue
			var mid: String = str(mr["id"])
			if not mirror_bits.has(mid) or disabled_mirrors.has(mid):
				continue
			var new_mmask: int = mirror_mask ^ (1 << int(mirror_bits[mid]))
			_offer(queue, seen, [f, cell.x, cell.y, mask, mech_mask, puzzle_mask, new_mmask])

		if allow_portals:
			# Only the destination is static. Recheck usability for each switch state.
			var pos := Vector3i(cell.x, cell.y, f)
			if not portals.has(pos):
				portals[pos] = DungeonPuzzleLayer.portal_destination(cave.floor_layouts, cave.portal_links, f, cell)
			var dest: Dictionary = portals[pos]
			if not dest.is_empty() and DungeonPuzzleLayer.portal_usable(cave.switch_effects, cave.floor_layouts, f, cell, active):
				var dcell: Vector2i = dest["cell"]
				_offer(queue, seen, [int(dest["floor"]), dcell.x, dcell.y, mask, mech_mask, puzzle_mask, mirror_mask])

	return {"reached_boss": reached_boss, "states_explored": queue.size(), "visited_cells": visited_cells}


func test_control_boss_cell_and_entrance_are_found_in_every_dungeon() -> void:
	for id in DUNGEONS:
		var cave = _caves[id]
		assert_ne(_boss_cell(cave), Vector2i(-1, -1), "%s: CONTROL: the 'B' marker must parse on the final floor" % id)
		assert_ne(_entrance_cell(cave), Vector2i(-1, -1), "%s: CONTROL: floor 1 must declare an entrance" % id)


func test_boss_is_reachable_from_the_entrance_in_every_dungeon() -> void:
	for id in DUNGEONS:
		var cave = _caves[id]
		var result := _solve(cave, true)
		assert_gt(int(result["states_explored"]), 20,
			"%s: CONTROL: too few states explored (%d) -- the BFS itself is probably broken" % [id, int(result["states_explored"])])
		assert_true(bool(result["reached_boss"]), "%s: the boss must be reachable from the entrance using the full mechanic set" % id)


## Mutation control (struktured 2026-10-06 maze pass): proves the solver's lock modeling is
## load-bearing, not vacuous. With the matching pickup disabled, every DungeonMechanics lock
## cell in the dungeon must drop OUT of the reachable set; with it enabled, it must be IN.
func test_a_locked_cell_is_reachable_only_once_its_resource_is_collectible() -> void:
	var dungeons_with_locks := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		var locks := DungeonMechanics.scan_locks(cave.floor_layouts)
		if locks.is_empty():
			continue
		dungeons_with_locks += 1
		var pickups := DungeonMechanics.scan_pickups(cave.floor_layouts)
		var pickup_ids: Array = []
		for pk in pickups:
			pickup_ids.append(str(pk["id"]))
		var without := _solve(cave, true, [], pickup_ids)
		var with_resource := _solve(cave, true, [], [])
		for lk in locks:
			var key := "%d:%d:%d" % [int(lk["floor"]), (lk["cell"] as Vector2i).x, (lk["cell"] as Vector2i).y]
			assert_false((without["visited_cells"] as Dictionary).has(key),
				"%s: lock '%s' must NOT be steppable with its resource disabled -- the solver's lock gating is a no-op otherwise" % [id, str(lk["id"])])
			assert_true((with_resource["visited_cells"] as Dictionary).has(key),
				"%s: lock '%s' must be steppable once its resource is collectible" % [id, str(lk["id"])])
	assert_gt(dungeons_with_locks, 0, "CONTROL: at least one W1 dungeon must carry a DungeonMechanics lock, or this test is vacuous")


func test_floor_count_is_at_least_four_in_every_dungeon() -> void:
	for id in DUNGEONS:
		var cave = _caves[id]
		assert_gte(int(cave.total_floors), 4, "%s: dragon dungeons and Castle Harmonia must be 4-5 floors deep now, got %d" % [id, int(cave.total_floors)])


func test_boss_sits_only_on_the_final_floor() -> void:
	for id in DUNGEONS:
		var cave = _caves[id]
		for f in (cave.floor_layouts as Dictionary):
			var pos := _find_char(cave, int(f), "B")
			if pos == Vector2i(-1, -1):
				continue
			assert_eq(int(f), int(cave.total_floors), "%s: a 'B' marker on floor %s is not the last floor (%d)" % [id, str(f), int(cave.total_floors)])


func test_every_marker_sits_on_a_real_floor_tile() -> void:
	var checked := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		for f in (cave.floor_layouts as Dictionary):
			var rows: Array = cave.floor_layouts[f]
			for y in range(rows.size()):
				var row: String = rows[y]
				for x in range(row.length()):
					var ch := row[x]
					if ch in ["T", "S", "L", "a", "b", "c", "d", "e", "f"]:
						checked += 1
						var tile_type: int = cave._char_to_tile_type(ch)
						assert_eq(tile_type, TileGeneratorClass.TileType.CAVE_FLOOR,
							"%s floor %s (%d,%d) '%s' must resolve to a walkable floor tile" % [id, str(f), x, y, ch])
	assert_gt(checked, 20, "CONTROL: too few markers scanned -- the sweep itself is probably broken")


## A floor may be its own size since 2026-11-30 (DragonCave.floor_size); what it may not be is ragged or smaller than a screen.
func test_every_floor_is_a_rectangle_at_least_one_screen_big() -> void:
	var offenders: Array = []
	var floors := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		for f in (cave.floor_layouts as Dictionary):
			floors += 1
			var rows: Array = cave.floor_layouts[f]
			var sz: Vector2i = cave.floor_size(int(f))
			if sz.x < cave.MAP_WIDTH or sz.y < cave.MAP_HEIGHT:
				offenders.append("%s floor %s is %dx%d, under %dx%d" % [id, str(f), sz.x, sz.y, cave.MAP_WIDTH, cave.MAP_HEIGHT])
			for y in range(rows.size()):
				if (rows[y] as String).length() != sz.x:
					offenders.append("%s floor %s row %d has %d chars, its floor is %d wide" % [id, str(f), y, (rows[y] as String).length(), sz.x])
	assert_gt(floors, 20, "CONTROL: the walk saw real floors (%d)" % floors)
	assert_eq(offenders, [], "every floor must be a full rectangle: %s" % str(offenders))


## Mutation control for the Fire rebuild: each new mechanic gates the boss. Take it away and Pyrroth is out of reach.
func test_fires_braziers_and_its_cross_floor_lever_each_gate_the_boss() -> void:
	var cave = _caves["fire_dragon_cave"]
	var cold: Array = []
	for br in DungeonFire.scan_braziers(cave.floor_layouts):
		if not bool(br["eternal"]):
			cold.append(str(br["id"]))
	assert_gt(cold.size(), 2, "CONTROL: Fire authors cold braziers (%d)" % cold.size())
	assert_true(bool(_solve(cave, true)["reached_boss"]), "CONTROL: with everything, the boss is reachable")
	assert_false(bool(_solve(cave, true, [], [], cold)["reached_boss"]), "with no brazier lightable the lava holds and the boss is out of reach")
	var remote: Array = []
	for sw_id in (cave.switch_effects as Dictionary):
		if (cave.switch_effects[sw_id] as Dictionary).has("floor"):
			remote.append(sw_id)
	assert_eq(remote.size(), 1, "CONTROL: Fire has one lever that opens another floor")
	assert_false(bool(_solve(cave, true, remote)["reached_boss"]), "without that lever the Big Key stays sealed and the great door shut")


## A carried flame lasts DungeonFire.FLAME_SECONDS: every cold brazier must stand within a fair walk of another on its floor.
func test_a_cold_brazier_is_within_a_flames_walk_of_a_source() -> void:
	var checked := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		var all := DungeonFire.scan_braziers(cave.floor_layouts)
		for br in all:
			if bool(br["eternal"]):
				continue
			checked += 1
			var best := -1
			for src in all:
				if int(src["floor"]) != int(br["floor"]) or str(src["id"]) == str(br["id"]):
					continue
				var d := _flame_walk(cave, int(br["floor"]), src["cell"], br["cell"])
				if d >= 0 and (best < 0 or d < best):
					best = d
			assert_true(best >= 0 and best <= DungeonFire.FLAME_BUDGET_TILES,
				"%s: cold brazier %s is %d tiles from the nearest flame, over the %d a %.0fs flame fairly covers" % [id, str(br["id"]), best, DungeonFire.FLAME_BUDGET_TILES, DungeonFire.FLAME_SECONDS])
	assert_gt(checked, 0, "CONTROL: some dungeon authors a cold brazier")


## Steps from a cell beside `from_b` to a cell beside `to_b`; lava counts as open only where some brazier's crust bridges it.
func _flame_walk(cave, f: int, from_b: Vector2i, to_b: Vector2i) -> int:
	var crust := _crust_index(cave)
	var dist := {}
	var queue: Array = []
	for d in DIRS:
		var s: Vector2i = from_b + d
		if _flame_open(cave, f, s, crust):
			dist[s] = 0
			queue.append(s)
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if absi(cur.x - to_b.x) + absi(cur.y - to_b.y) == 1:
			return int(dist[cur])
		for d in DIRS:
			var n: Vector2i = cur + d
			if not dist.has(n) and _flame_open(cave, f, n, crust):
				dist[n] = int(dist[cur]) + 1
				queue.append(n)
	return -1


func _flame_open(cave, f: int, c: Vector2i, crust: Dictionary) -> bool:
	var ch := _char_here(cave, f, c)
	if ch == "l":
		return crust.has("%d:%d:%d" % [f, c.x, c.y])
	return ch != "" and not (ch in ["M", "F", "N", "G", "Z", "V", "O", "W"])


func test_every_dungeon_declares_a_portal_pair_a_flip_switch_and_a_trap() -> void:
	for id in DUNGEONS:
		var cave = _caves[id]
		var portal_errors := DungeonPuzzleLayer.validate_portal_pairs(cave.floor_layouts, cave.portal_links)
		assert_eq(portal_errors, [], "%s: portal table must be internally consistent: %s" % [id, str(portal_errors)])
		var portals := DungeonPuzzleLayer.scan_portals(cave.floor_layouts)
		assert_gt(portals.size(), 0, "%s: must declare at least one portal pair" % id)
		var has_flip := false
		var has_trap := false
		for sw_id in (cave.switch_effects as Dictionary):
			var eff: Dictionary = cave.switch_effects[sw_id]
			if eff.has("flip"):
				has_flip = true
			if eff.has("trap"):
				has_trap = true
		assert_true(has_flip, "%s: must declare at least one flip-switch (S plate or L lever)" % id)
		assert_true(has_trap, "%s: must declare at least one trap (a switch trap or a mimic chest)" % id)


func test_at_least_two_dungeons_carry_a_mimic_chest() -> void:
	var with_mimic := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		if not (cave.trap_chests as Array).is_empty():
			with_mimic += 1
	assert_gte(with_mimic, 2, "at least two of the five W1 dungeons must carry a mimic chest (trap_chests)")


func test_every_trap_chest_key_matches_a_real_treasure_marker() -> void:
	for id in DUNGEONS:
		var cave = _caves[id]
		var placed: Dictionary = {}
		for f in (cave.floor_layouts as Dictionary):
			var idx := 0
			var rows: Array = cave.floor_layouts[f]
			for y in range(rows.size()):
				var row: String = rows[y]
				for x in range(row.length()):
					if row[x] == "T":
						placed["%s_f%s_c%d" % [cave.cave_id, str(f), idx]] = true
						idx += 1
		for key in (cave.trap_chests as Array):
			assert_true(placed.has(key), "%s: trap_chests entry '%s' has no matching T marker" % [id, key])
		var real_chests: int = placed.size() - (cave.trap_chests as Array).size()
		assert_gte(real_chests, 2, "%s: must keep at least two REAL (non-mimic) chests" % id)


## Data-integrity companion to the mutation control above: a lock with no matching pickup anywhere
## in the dungeon is a dead prop by construction, independent of maze shape -- authored, not derived.
func test_every_lock_has_at_least_one_matching_resource_pickup() -> void:
	var checked := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		var pickups := DungeonMechanics.scan_pickups(cave.floor_layouts)
		var locks := DungeonMechanics.scan_locks(cave.floor_layouts)
		var have_counts := {}
		for pk in pickups:
			var r: String = str(pk["resource"])
			have_counts[r] = int(have_counts.get(r, 0)) + 1
		var need_counts := {}
		for lk in locks:
			var r2: String = str(lk["resource"])
			need_counts[r2] = int(need_counts.get(r2, 0)) + 1
		for r3 in need_counts:
			checked += 1
			assert_gte(int(have_counts.get(r3, 0)), int(need_counts[r3]),
				"%s: %d '%s' lock(s) but only %d matching pickup(s) -- at least one lock is unopenable" % [id, int(need_counts[r3]), r3, int(have_counts.get(r3, 0))])
	assert_gt(checked, 0, "CONTROL: at least one W1 dungeon must declare a lock, or this test is vacuous")


func _resolvable_item_ids() -> Dictionary:
	var ok: Dictionary = {}
	var items_file := FileAccess.open("res://data/items.json", FileAccess.READ)
	var items = JSON.parse_string(items_file.get_as_text())
	items_file.close()
	if items is Dictionary:
		for iid in (items as Dictionary).keys():
			ok[iid] = true
	var equip_file := FileAccess.open("res://data/equipment.json", FileAccess.READ)
	var equipment = JSON.parse_string(equip_file.get_as_text())
	equip_file.close()
	if equipment is Dictionary:
		for cat in ["weapons", "armors", "accessories"]:
			for eid in (equipment as Dictionary).get(cat, {}):
				ok[eid] = true
	return ok


func test_every_forced_item_chest_id_resolves() -> void:
	var ok := _resolvable_item_ids()
	assert_gt(ok.size(), 0, "CONTROL: parsed item/equipment ids -- zero makes this vacuous")
	var checked := 0
	for id in DUNGEONS:
		var cave = _caves[id]
		var placed: Dictionary = {}
		for f in (cave.floor_layouts as Dictionary):
			var idx := 0
			var rows: Array = cave.floor_layouts[f]
			for y in range(rows.size()):
				var row: String = rows[y]
				for x in range(row.length()):
					if row[x] == "T":
						placed["%s_f%s_c%d" % [cave.cave_id, str(f), idx]] = true
						idx += 1
		for key in (cave.forced_item_chests as Dictionary):
			assert_true(placed.has(key), "%s: forced_item_chests entry '%s' has no matching T marker" % [id, key])
			var value: String = str(cave.forced_item_chests[key])
			var item_id: String = value.substr(10) if value.begins_with("equipment:") else value
			checked += 1
			assert_true(ok.has(item_id), "%s: forced_item_chests['%s'] = '%s' does not resolve in items/equipment" % [id, key, value])
	assert_gt(checked, 5, "CONTROL: too few forced_item_chests entries checked")


## ---- round 2: required Zelda-style gates (struktured 2026-10-07 ruling) ----
## Every W1 dragon cave floor from 2 up to the boss floor must need a puzzle solved to proceed.
## This table names which mechanic gates each floor; the mutation control below disables exactly
## that mechanic and proves the floor's own exit stairs (U) drops OUT of the visited set, while
## the full solve keeps it IN.
const REQUIRED_GATE_KIND := {
	"fire_dragon_cave": {2: "lock", 3: "brazier", 4: "timed", 5: "brazier"},  # rebuilt 2026-11-30: six floors
	"ice_dragon_cave": {2: "lever", 3: "ice", 4: "lock"},
	"lightning_dragon_cave": {2: "block", 3: "lock", 4: "lever"},
	"shadow_dragon_cave": {2: "mirror", 3: "lock", 4: "lever"},
}


## DragonCave._transition_to_floor lands you on a floor's 'D' when ARRIVING (same role as floor
## 1's "entrance") -- so 'D' is trivially reachable by construction. The required gate must block
## the floor's 'U' instead, which is what actually carries you onward to the next floor.
func _floor_exit_stairs(cave, floor_num: int) -> Vector2i:
	return _find_char(cave, floor_num, "U")


## The switch id of the lever (not plate) living on `floor_num`, via the same global scan order
## _switch_bit_index uses -- empty if the floor carries no lever.
func _lever_switch_id_on_floor(cave, floor_num: int) -> String:
	for sw in DungeonPuzzleLayer.scan_switches(cave.floor_layouts):
		if int(sw["floor"]) == floor_num and str(sw["kind"]) == "lever":
			return _switch_id_at(cave, floor_num, sw["cell"])
	return ""


func test_every_w1_dragon_cave_floor_from_2_to_the_boss_floor_requires_its_puzzle() -> void:
	var floors_checked := 0
	for cave_id in REQUIRED_GATE_KIND:
		var cave = _caves[cave_id]
		var per_floor: Dictionary = REQUIRED_GATE_KIND[cave_id]
		for floor_num in per_floor:
			floors_checked += 1
			var kind: String = str(per_floor[floor_num])
			var d_cell := _floor_exit_stairs(cave, int(floor_num))
			assert_ne(d_cell, Vector2i(-1, -1), "%s floor %s: no 'U' marker found" % [cave_id, str(floor_num)])
			var full := _solve(cave, true)
			var full_key := "%d:%d:%d" % [int(floor_num), d_cell.x, d_cell.y]
			assert_true((full["visited_cells"] as Dictionary).has(full_key),
				"%s floor %s: the full solve (every mechanic available) must reach its exit stairs (U)" % [cave_id, str(floor_num)])

			var blocked := {}
			match kind:
				"lock":
					var pickup_ids: Array = []
					for pk in DungeonMechanics.scan_pickups(cave.floor_layouts):
						if int(pk["floor"]) == int(floor_num):
							pickup_ids.append(str(pk["id"]))
					assert_gt(pickup_ids.size(), 0, "%s floor %s: expected a lock gate but found no pickup on this floor" % [cave_id, str(floor_num)])
					blocked = _solve(cave, true, [], pickup_ids)
				"lever":
					var lever_id := _lever_switch_id_on_floor(cave, int(floor_num))
					assert_ne(lever_id, "", "%s floor %s: expected a lever gate but found no lever on this floor" % [cave_id, str(floor_num)])
					blocked = _solve(cave, true, [lever_id])
				"block":
					var bp_ids: Array = []
					for bp in DungeonMechanics.block_puzzles(cave.floor_layouts):
						if int(bp["floor"]) == int(floor_num):
							bp_ids.append(str(bp["id"]))
					assert_gt(bp_ids.size(), 0, "%s floor %s: expected a block/pylon gate but found none on this floor" % [cave_id, str(floor_num)])
					blocked = _solve(cave, true, [], [], bp_ids)
				"timed":
					var tp_ids: Array = []
					for tp in DungeonMechanics.timed_puzzles(cave.floor_layouts):
						if int(tp["floor"]) == int(floor_num):
							tp_ids.append(str(tp["id"]))
					assert_gt(tp_ids.size(), 0, "%s floor %s: expected a timed plate/gate but found none on this floor" % [cave_id, str(floor_num)])
					blocked = _solve(cave, true, [], [], tp_ids)
				"brazier":
					var br_ids: Array = []
					for br in DungeonFire.scan_braziers(cave.floor_layouts):
						if int(br["floor"]) == int(floor_num) and not bool(br["eternal"]):
							br_ids.append(str(br["id"]))
					assert_gt(br_ids.size(), 0, "%s floor %s: expected a cold brazier but found none on this floor" % [cave_id, str(floor_num)])
					blocked = _solve(cave, true, [], [], br_ids)
				"mirror":
					var mr_ids: Array = []
					for mr in DungeonMechanics.scan_mirror_levers(cave.floor_layouts):
						if int(mr["floor"]) == int(floor_num):
							mr_ids.append(str(mr["id"]))
					assert_gt(mr_ids.size(), 0, "%s floor %s: expected a mirror lever but found none on this floor" % [cave_id, str(floor_num)])
					blocked = _solve(cave, true, [], [], [], mr_ids)
				"ice":
					# No disable param for ice (it's always modeled) -- prove requiredness
					# against a NAIVE baseline that treats ice as plain floor and never slides,
					# matching the old plain-walkability reachability test's model exactly.
					blocked = _naive_solve_without_sliding(cave)
				_:
					assert_true(false, "unknown required-gate kind '%s'" % kind)

			var blocked_key := "%d:%d:%d" % [int(floor_num), d_cell.x, d_cell.y]
			assert_false((blocked["visited_cells"] as Dictionary).has(blocked_key),
				"%s floor %s: disabling its '%s' gate must make the exit stairs (U) UNREACHABLE -- the required gate is a no-op otherwise" % [cave_id, str(floor_num), kind])
	assert_gte(floors_checked, 12, "CONTROL: expected 12 required floors (4 caves x floors 2-4), checked %d" % floors_checked)


## "reachable-in-time" proof for every timed plate/gate pair: the shortest walk (4-dir, ignoring
## every other mechanic) from the plate to a cell just past its gate must fit inside a generous
## tile budget for DungeonMechanics.TIMED_PLATE_SECONDS -- fair, not a frame-perfect dash.
const TIMED_BUDGET_TILES := 10

func test_a_timed_gate_stays_within_a_fair_budget() -> void:
	var checked := 0
	for id in DUNGEONS:
		if not _caves.has(id):
			continue
		var cave = _caves[id]
		for tp in DungeonMechanics.timed_puzzles(cave.floor_layouts):
			checked += 1
			var exit_cell := _find_char(cave, int(tp["floor"]), "U")
			assert_ne(exit_cell, Vector2i(-1, -1), "%s: floor %s has a timed plate but no 'U' exit marker" % [id, str(tp["floor"])])
			var dist := DungeonMechanics.shortest_distance(cave.floor_layouts, int(tp["floor"]), tp["plate_cell"], exit_cell)
			assert_gt(dist, -1, "%s: timed plate '%s' has no walkable path to the floor's exit at all" % [id, str(tp["id"])])
			assert_lte(dist, TIMED_BUDGET_TILES, "%s: timed plate '%s' is %d tiles from the exit -- too far for a %.0fs window to be fair" % [id, str(tp["id"]), dist, DungeonMechanics.TIMED_PLATE_SECONDS])
	assert_gt(checked, 0, "CONTROL: at least one W1 dungeon must declare a timed plate/gate pair, or this test is vacuous")


## Plain floor-walkability BFS treating 'i' as ordinary floor (no sliding) and 'l' as always
## impassable -- the ice mutation control's baseline, independent of _solve's mechanics BFS.
func _naive_solve_without_sliding(cave) -> Dictionary:
	var start_cell := _entrance_cell(cave)
	var visited := {}
	var seen := {"1:%d:%d" % [start_cell.x, start_cell.y]: true}
	var queue: Array = [[1, start_cell.x, start_cell.y]]
	var head := 0
	while head < queue.size():
		var state: Array = queue[head]
		head += 1
		var f: int = state[0]
		var cell := Vector2i(state[1], state[2])
		visited["%d:%d:%d" % [f, cell.x, cell.y]] = true
		for d in DIRS:
			var n: Vector2i = cell + d
			var ch := _char_here(cave, f, n)
			if ch == "" or ch == "M" or ch == "l":
				continue
			var key := "%d:%d:%d" % [f, n.x, n.y]
			if not seen.has(key):
				seen[key] = true
				queue.append([f, n.x, n.y])
		var ch_here := _char_here(cave, f, cell)
		if ch_here == "U" and f + 1 <= cave.total_floors:
			var land := _find_char(cave, f + 1, "D")
			if land != Vector2i(-1, -1):
				var key2 := "%d:%d:%d" % [f + 1, land.x, land.y]
				if not seen.has(key2):
					seen[key2] = true
					queue.append([f + 1, land.x, land.y])
		elif ch_here == "D" and f > 1:
			var land2 := _find_char(cave, f - 1, "U")
			if land2 == Vector2i(-1, -1) and f - 1 == 1:
				land2 = start_cell
			if land2 != Vector2i(-1, -1):
				var key3 := "%d:%d:%d" % [f - 1, land2.x, land2.y]
				if not seen.has(key3):
					seen[key3] = true
					queue.append([f - 1, land2.x, land2.y])
	return {"visited_cells": visited}


## test_dungeon_floor_reachability.gd's plain-ASCII BFS forbids these floors' deliberate required
## gates. struktured 2026-10-07: "Required, Zelda-style" overrides that rule for W1 dragon caves
## specifically -- this is the mechanics-aware replacement for them; see that file's own note.
func test_the_mechanics_aware_solver_is_what_certifies_w1_dragon_cave_connectivity_now() -> void:
	for id in DUNGEONS:
		if id == "castle_harmonia":
			continue
		var cave = _caves[id]
		var result := _solve(cave, true)
		assert_true(bool(result["reached_boss"]), "%s: mechanics-aware solver must still reach the boss after the required-gate pass" % id)


## ---- round 3: maze-complexity guard (struktured 2026-10-07, "we need more maze complexity,
## puzzles like zelda") ----
## A required gate embedded in two big open rooms is not a maze -- it undoes round 1's corridor
## work. This guard catches that regression independently of whether the gate itself blocks.

const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## True if the 4x4 block at (x,y)..(x+3,y+3) is fully inside a declared puzzle_chambers rect for
## `floor_num` -- the one kind of "big open room" this guard permits, and only because it is named.
func _in_declared_chamber(cave, floor_num: int, x: int, y: int) -> bool:
	for entry in (cave.puzzle_chambers.get(floor_num, []) as Array):
		var rect: Array = entry["rect"]
		var x0: int = int(rect[0])
		var y0: int = int(rect[1])
		var x1: int = int(rect[2])
		var y1: int = int(rect[3])
		if x >= x0 and y >= y0 and x + 3 <= x1 and y + 3 <= y1:
			return true
	return false


## Every 4x4 all-open window on `floor_num`, minus any fully inside a declared chamber.
func _open4_spots(cave, floor_num: int) -> Array:
	var rows: Array = cave.floor_layouts[floor_num]
	var h: int = rows.size()
	var w: int = (rows[0] as String).length()
	var spots: Array = []
	for y in range(h - 3):
		for x in range(w - 3):
			var all_open := true
			for dy in range(4):
				for dx in range(4):
					if (rows[y + dy] as String)[x + dx] == "M":
						all_open = false
						break
				if not all_open:
					break
			if all_open and not _in_declared_chamber(cave, floor_num, x, y):
				spots.append(Vector2i(x, y))
	return spots


## Cells with exactly one open orthogonal neighbor -- plain maze-shape dead ends, independent of
## any lock/switch state (a dead-end alcove is a dead end whether or not its chest is reachable yet).
func _dead_end_cells(cave, floor_num: int) -> Array:
	var rows: Array = cave.floor_layouts[floor_num]
	var out: Array = []
	for y in range(rows.size()):
		var row: String = rows[y]
		for x in range(row.length()):
			if row[x] == "M":
				continue
			var n := 0
			for d in DIRS4:
				if _char_here(cave, floor_num, Vector2i(x, y) + d) not in ["", "M"]:
					n += 1
			if n == 1:
				out.append(Vector2i(x, y))
	return out


## Shortest D->U walk on `floor_num` treating every mechanic as already solved: any non-'M' char
## is open; a mirror lever's "b" set (closed by default) and every lever/flip switch's "flip" list
## count as open too, since "solved" means every toggle that opens them was thrown. Pure
## maze-shape distance, no masks, no portals -- matches test_dragon_cave_boss_far_end_regression.gd's
## "every switch already thrown" model.
func _solved_shortest_path(cave, floor_num: int) -> int:
	var rows: Array = cave.floor_layouts[floor_num]
	var extra_open := {}
	for mr in DungeonMechanics.scan_mirror_levers(cave.floor_layouts):
		if int(mr["floor"]) != floor_num:
			continue
		var eff: Dictionary = (cave.mirror_effects as Dictionary).get(str(mr["id"]), {})
		for pair in (eff.get("a", []) as Array):
			extra_open[Vector2i(int(pair[0]), int(pair[1]))] = true
		for pair in (eff.get("b", []) as Array):
			extra_open[Vector2i(int(pair[0]), int(pair[1]))] = true
	for sw_id in (cave.switch_effects as Dictionary):
		for pair in ((cave.switch_effects[sw_id] as Dictionary).get("flip", []) as Array):
			extra_open[Vector2i(int(pair[0]), int(pair[1]))] = true
	var start := _find_char(cave, floor_num, "D")
	var goal := _find_char(cave, floor_num, "U")
	if start == Vector2i(-1, -1) or goal == Vector2i(-1, -1):
		return -1
	var seen := {start: true}
	var queue: Array = [[start, 0]]
	var head := 0
	while head < queue.size():
		var state: Array = queue[head]
		head += 1
		var cell: Vector2i = state[0]
		var d: int = state[1]
		if cell == goal:
			return d
		for dir in DIRS4:
			var n: Vector2i = cell + dir
			var ch := _char_here(cave, floor_num, n)
			if ch == "":
				continue
			if ch == "M" and not extra_open.has(n):
				continue
			if seen.has(n):
				continue
			seen[n] = true
			queue.append([n, d + 1])
	return -1


func test_every_w1_dragon_cave_required_floor_is_a_real_maze() -> void:
	var checked := 0
	for cave_id in REQUIRED_GATE_KIND:
		var cave = _caves[cave_id]
		for floor_num in (REQUIRED_GATE_KIND[cave_id] as Dictionary):
			checked += 1
			var f: int = int(floor_num)
			var open4 := _open4_spots(cave, f)
			assert_eq(open4, [] as Array,
				"%s floor %d: %d undeclared 4x4-or-larger open area(s) at %s -- not a maze; declare a puzzle_chambers entry if this is deliberate" % [cave_id, f, open4.size(), str(open4)])

			var deads := _dead_end_cells(cave, f)
			assert_gte(deads.size(), 3, "%s floor %d: only %d dead end(s), need at least 3" % [cave_id, f, deads.size()])

			var start := _find_char(cave, f, "D")
			var goal := _find_char(cave, f, "U")
			assert_ne(start, Vector2i(-1, -1), "%s floor %d: no 'D' marker" % [cave_id, f])
			assert_ne(goal, Vector2i(-1, -1), "%s floor %d: no 'U' marker" % [cave_id, f])
			var man: int = absi(start.x - goal.x) + absi(start.y - goal.y)
			var dist := _solved_shortest_path(cave, f)
			assert_gt(dist, -1, "%s floor %d: D cannot reach U at all even with puzzles solved" % [cave_id, f])
			assert_gte(float(dist), 1.5 * float(man),
				"%s floor %d: shortest solved path is %d tiles, Manhattan is %d -- ratio %.2f is below the 1.5x maze-complexity floor" % [cave_id, f, dist, man, float(dist) / float(man) if man > 0 else 0.0])
	assert_eq(checked, 13, "CONTROL: expected exactly 13 required floors (Fire 2-5, the other three caves 2-4), checked %d" % checked)


## Standing on a floor cell is not being reachable: a chest, crystal, sign or quest point placed on the nearest open
## cell to its mark could sit in a pocket no puzzle opens. With the full mechanic set solved, every prop of every
## floor must stand on or beside a cell the solver visits. (A plain flood that ignores levers reds ~20 times on
## reward rooms the levers DO open; that is why this lives beside the solver.)
func test_every_prop_stands_where_the_solver_can_reach_it() -> void:
	var checked := 0
	for id in DUNGEONS:
		var visited: Dictionary = _solve(_caves[id], true)["visited_cells"]
		assert_false(visited.has("1:0:0"), "CONTROL: %s's border corner is not visited, so 'reached' can say no" % id)
		var vp := SubViewport.new()
		vp.size = Vector2i(64, 64)
		add_child_autofree(vp)
		var live = load(DUNGEON_DIR + DUNGEONS[id]).new()
		vp.add_child(live)
		await get_tree().process_frame
		var tile: int = live.TILE_SIZE
		for f in range(1, int(live.total_floors) + 1):
			live._generate_map_for_floor(f)
			live._setup_transitions_for_floor(f)
			for c in live.transitions.get_children():
				if c.is_queued_for_deletion() or not (c is SavePoint or c is TreasureChest or c is QuestExaminePoint or c is Signpost):
					continue
				checked += 1
				var cell := Vector2i(c.position / tile)
				var ok := false
				for d in [Vector2i.ZERO] + DIRS:
					if visited.has("%d:%d:%d" % [f, cell.x + d.x, cell.y + d.y]):
						ok = true
				var kind: String = c.get_script().get_global_name() if c.get_script() else c.get_class()
				assert_true(ok, "%s floor %d %s at %s stands where no solved route reaches" % [id, f, kind, str(cell)])
	assert_gt(checked, 40, "CONTROL: the walk reached real props (%d)" % checked)
