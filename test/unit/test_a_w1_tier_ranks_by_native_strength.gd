extends GutTest

## After the Rat King, a W1 pool's @L marks follow native strength (catalog level, then base max HP), not pool order.
## Pool order had put slime first, so slime@L18 sat at the top of every plains fight.

const ES := preload("res://src/encounters/EncounterSystem.gd")


class Flags extends RefCounted:
	var on: Array = []

	func is_story_flag_set(f: String) -> bool:
		return on.has(f)


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _cfg() -> Dictionary:
	return _json(ES.W1_TIERS_PATH)


func _gs(dragons: int, opened: bool = true) -> Flags:
	var g := Flags.new()
	if opened:
		g.on.append(str(_cfg()["opens_with"]))
	for i in dragons:
		g.on.append(str(_cfg()["dragon_flags"][i]))
	return g


func _native(species: String) -> Array:
	var row: Variant = (_json("res://data/monsters.json") as Dictionary).get(species, {})
	if not (row is Dictionary):
		return [0, 0]
	var stats: Variant = (row as Dictionary).get("stats", {})
	var hp := int((stats as Dictionary).get("max_hp", 0)) if stats is Dictionary else 0
	return [int((row as Dictionary).get("level", 0)), hp]


func _marked(pool: Array) -> Dictionary:
	var out: Dictionary = {}
	for e in pool:
		var lv: int = ES.spawn_level_of(str(e))
		if lv > 0:
			out[ES.spawn_base_id(str(e))] = lv
	return out


func test_a_weaker_species_never_out_levels_a_stronger_one() -> void:
	var pools: Dictionary = _json("res://data/enemy_pools.json")
	for id in _cfg()["pools"]:
		var base: Array = pools.get(id, [])
		for k in 5:
			var marked: Dictionary = _marked(ES.tiered_pool(id, base, _gs(k)))
			assert_false(marked.is_empty(), "CONTROL: %s after %d dragon(s) gained a tier" % [id, k])
			var names: Array = marked.keys()
			for i in names.size():
				for j in names.size():
					if i == j:
						continue
					var a := str(names[i])
					var b := str(names[j])
					var sa: Array = _native(a)
					var sb: Array = _native(b)
					if int(sa[0]) < int(sb[0]) or (int(sa[0]) == int(sb[0]) and int(sa[1]) < int(sb[1])):
						assert_lte(int(marked[a]), int(marked[b]), "%s after %d dragon(s): %s (L%d/%d HP) at @L%d out-levels %s (L%d/%d HP) at @L%d" % [id, k, a, sa[0], sa[1], marked[a], b, sb[0], sb[1], marked[b]])


func test_plains_with_two_dragons_ranks_goblin_above_bat_above_slime() -> void:
	var base: Array = (_json("res://data/enemy_pools.json") as Dictionary).get("overworld_plains", [])
	var marked: Dictionary = _marked(ES.tiered_pool("overworld_plains", base, _gs(2)))
	assert_eq(int(marked.get("goblin", 0)), 18, "goblin is the plains' strongest and takes L18")
	assert_eq(int(marked.get("bat", 0)), 17, "bat is next and takes L17")
	assert_eq(int(marked.get("slime", 0)), 16, "slime is the weakest and takes L16")


func test_a_touched_slime_fights_at_the_slime_level() -> void:
	## A pack of slimes used to take L18, L17, L16 by pack index. Every slime now fights at the slime's own rank.
	var group: Array = ES.tiered_group("overworld_plains", ["slime", "slime", "slime"], _gs(2))
	assert_eq(group, ["slime@L16", "slime@L16", "slime@L16"], "a plains slime pack after two dragons is all L16")
	var goblins: Array = ES.tiered_group("overworld_plains", ["goblin", "goblin"], _gs(2))
	assert_eq(goblins, ["goblin@L18", "goblin@L18"], "a plains goblin pack after two dragons is all L18")
	var elite: Array = ES.tiered_group("overworld_plains", ["slime@elite"], _gs(2))
	assert_eq(elite, ["slime@elite"], "a field elite still keeps its own party-level scaling")
