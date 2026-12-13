extends GutTest

## struktured 2026-12-01: the cave with the Cave Rat King (Whispering Cave)
## should have a higher representation of rats than a typical dungeon.
## Random encounters on floors that can host a catalog rat (2–5) are the
## majority rats, roughly 60–70%. Floor 1 stays at its original L1–L2
## range (no catalog rat exists there). Floor 6 is the boss arena and
## stays empty. Weights are duplicate ids in data/enemy_pools.json.


const RAT_IDS := {"cave_rat": true, "rat_guard": true, "diseased_rat": true}
const TARGET_LO := 0.60
const TARGET_HI := 0.75
const RAT_FLOORS := [2, 3, 4, 5]


func _pools() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_pools.json"))


func _monsters() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))


func _spawn_id(entry: Variant) -> String:
	return str(entry.get("id", "")) if entry is Dictionary else str(entry)


func _base_id(spawn_id: String) -> String:
	if EncounterSystem:
		return EncounterSystem.spawn_base_id(spawn_id)
	return spawn_id


func _is_rat(spawn_id: String) -> bool:
	return RAT_IDS.has(_base_id(spawn_id))


func _share(pool: Array) -> float:
	if pool.is_empty():
		return 0.0
	var rats := 0
	for entry in pool:
		if _is_rat(_spawn_id(entry)):
			rats += 1
	return float(rats) / float(pool.size())


func test_floors_two_through_five_are_mostly_rats() -> void:
	var pools := _pools()
	assert_true(pools is Dictionary, "PRECONDITION: enemy_pools.json parses")
	for floor_n in RAT_FLOORS:
		var key := "cave_floor_%d" % floor_n
		var pool: Array = pools.get(key, [])
		assert_false(pool.is_empty(), "PRECONDITION: %s has encounters" % key)
		var share := _share(pool)
		assert_gte(share, TARGET_LO, "%s rat share is %.0f%%, want at least %.0f%%" % [key, share * 100.0, TARGET_LO * 100.0])
		assert_lte(share, TARGET_HI, "%s rat share is %.0f%%, want at most %.0f%%" % [key, share * 100.0, TARGET_HI * 100.0])


func test_floor_one_stays_inside_its_level_range() -> void:
	var pools := _pools()
	var monsters := _monsters()
	var pool: Array = pools.get("cave_floor_1", [])
	assert_gt(pool.size(), 0, "PRECONDITION: floor 1 has encounters")
	for entry in pool:
		var sid := _spawn_id(entry)
		var mid := _base_id(sid)
		var row: Dictionary = monsters.get(mid, {})
		assert_false(row.is_empty(), "PRECONDITION: %s is in the catalog" % mid)
		var marked := 0
		if EncounterSystem:
			marked = EncounterSystem.spawn_level_of(sid)
		var level := marked if marked > 0 else int(row.get("level", 0))
		assert_lte(level, 2, "floor 1 must stay in its L1–L2 range; %s is L%d" % [sid, level])


func test_the_boss_floor_stays_empty() -> void:
	var pools := _pools()
	var pool: Array = pools.get("cave_floor_6", [])
	assert_eq(pool.size(), 0, "floor 6 is the Cave Rat King arena — no random encounters")


func test_only_existing_rat_species_are_used() -> void:
	var pools := _pools()
	var monsters := _monsters()
	for floor_n in [1, 2, 3, 4, 5]:
		for entry in pools.get("cave_floor_%d" % floor_n, []):
			var mid := _base_id(_spawn_id(entry))
			if mid.find("rat") < 0:
				continue
			assert_true(RAT_IDS.has(mid), "%s is not an ordinary cave rat (boss and other-world rats stay out of the trash pools)" % mid)
			assert_true(monsters.has(mid), "%s must already exist in the catalog" % mid)
