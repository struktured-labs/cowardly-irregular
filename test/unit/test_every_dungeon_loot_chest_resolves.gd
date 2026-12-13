extends GutTest

## A forced_item_chests entry whose key names no T marker, or whose item id does not resolve, is
## silent: DragonCave._place_floor_treasure just never matches the key, and that chest pays gold or
## a potion instead of the authored loot. test_w1_dungeon_depth_solver checks this for its five W1
## dungeons only; six W2-W6 dungeons author forced chests too. This file derives every dungeon that
## authors one from src/maps/dungeons, so a new dungeon is covered the day it lands.

const DUNGEON_DIR := "res://src/maps/dungeons/"


func _resolvable_item_ids() -> Dictionary:
	var ok := {}
	var items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	if items is Dictionary:
		for iid in items:
			ok[iid] = true
	var equipment = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
	if equipment is Dictionary:
		for cat in ["weapons", "armors", "accessories"]:
			for eid in (equipment as Dictionary).get(cat, {}):
				ok[eid] = true
	return ok


## Script files whose own source authors a non-empty forced_item_chests, read from disk.
func _authoring_files() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DUNGEON_DIR):
		if not f.ends_with(".gd"):
			continue
		var src := FileAccess.get_file_as_string(DUNGEON_DIR + f)
		if RegEx.create_from_string("forced_item_chests\\s*=\\s*\\{\\s*\"").search(src) != null:
			out.append(f)
	return out


## Chest keys DragonCave would build for this cave: cave_id, floor, and the T marker's row-major index.
func _placed_chest_keys(cave) -> Dictionary:
	var placed := {}
	for f in (cave.floor_layouts as Dictionary):
		var idx := 0
		for row in (cave.floor_layouts[f] as Array):
			for ch in str(row):
				if ch == "T":
					placed["%s_f%s_c%d" % [cave.cave_id, str(f), idx]] = true
					idx += 1
	return placed


func test_the_derived_corpus_reaches_past_world_one() -> void:
	## CONTROL: the W1 solver already covers five; anything at or under that proves nothing new.
	var files := _authoring_files()
	assert_gt(files.size(), 5, "only %d dungeons author forced chests: %s" % [files.size(), str(files)])
	for f in ["AssemblyCore.gd", "SuburbanUnderground.gd", "RootProcess.gd"]:
		assert_has(files, f, "%s authors forced chests and must be in the corpus" % f)


func test_every_forced_chest_in_every_dungeon_names_a_real_chest_and_item() -> void:
	var ok := _resolvable_item_ids()
	assert_gt(ok.size(), 0, "FLOOR: no item/equipment ids parsed, so every check below is vacuous")
	var files := _authoring_files()
	var caves := 0
	var checked := 0
	for f in files:
		var cave = load(DUNGEON_DIR + f).new()
		autofree(cave)
		var forced: Dictionary = cave.forced_item_chests
		assert_false(forced.is_empty(), "%s authors forced_item_chests in source but the instance holds none" % f)
		caves += 1
		var placed := _placed_chest_keys(cave)
		for key in forced:
			checked += 1
			assert_true(placed.has(key), "%s: forced chest '%s' has no matching T marker, so it never spawns its loot" % [f, key])
			var value := str(forced[key])
			var item_id := value.substr(10) if value.begins_with("equipment:") else value
			assert_true(ok.has(item_id), "%s: forced chest '%s' = '%s' is not an item or equipment id" % [f, key, value])
	assert_eq(caves, files.size(), "CONTROL: every authoring file must instantiate and be checked")
	assert_gt(checked, files.size(), "CONTROL: only %d forced chests checked across %d dungeons" % [checked, files.size()])
