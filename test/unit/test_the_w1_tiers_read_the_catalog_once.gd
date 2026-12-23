extends GutTest
## After the Rat King every W1 zone crossing, roamer touch and grind roster ranked its species by parsing all of monsters.json again.

const Encounters := preload("res://src/encounters/EncounterSystem.gd")


class Save extends RefCounted:
	func is_story_flag_set(flag: String) -> bool:
		return flag == "rat_king_defeated"


var _kept: Dictionary


func before_each() -> void:
	_kept = Encounters._native_rows_kept
	Encounters._native_rows_kept = {}
	Encounters.catalog_reads = 0


func after_each() -> void:
	Encounters._native_rows_kept = _kept


func _pools() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_pools.json"))


func _zones() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(Encounters.W1_TIERS_PATH))["pools"]


func test_every_zone_and_a_touch_share_one_read() -> void:
	var pools := _pools()
	var marked := 0
	for zone in _zones():
		var out: Array = Encounters.tiered_pool(zone, pools[zone], Save.new())
		marked += out.filter(func(id): return Encounters.spawn_level_of(str(id)) > 0).size()
		Encounters.tiered_group(zone, [pools[zone][0]], Save.new())
	assert_gt(marked, 8, "CONTROL: the tier is open, so every zone really was ranked")
	assert_eq(Encounters.catalog_reads, 1, "the whole map's tiers cost one read of monsters.json")


func test_the_kept_rows_rank_as_the_file_does() -> void:
	var whole: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var rows: Dictionary = Encounters._native_rows()
	assert_gt(whole.size(), 100, "CONTROL: the catalog was read")
	var wrong: Array = []
	for id in whole:
		if Encounters._native_strength(id, rows) != Encounters._native_strength(id, whole):
			wrong.append(id)
	assert_eq(wrong, [], "every species keeps the level and HP it is ranked by")


func test_before_the_rat_king_nothing_is_read() -> void:
	var pools := _pools()
	var early := RefCounted.new()
	assert_eq(Encounters.tiered_pool("overworld_plains", pools["overworld_plains"], early), pools["overworld_plains"], "no tier without a story flag")
	assert_eq(Encounters.catalog_reads, 0, "so there is nothing to look up")
