extends GutTest
## 2026-12-19 (cowir-story): three dragon caves read the Fire cave's "A lever, conveniently unlabeled." and Ice repeated its own lever sign on two floors.

const CAVES := [
	"res://src/maps/dungeons/FireDragonCave.gd",
	"res://src/maps/dungeons/IceDragonCave.gd",
	"res://src/maps/dungeons/LightningDragonCave.gd",
	"res://src/maps/dungeons/ShadowDragonCave.gd",
]


func _signs(path: String) -> Array:
	var lore: Variant = (load(path) as GDScript).get_script_constant_map().get("_LORE", {})
	var out: Array = []
	for level in (lore as Dictionary):
		for entry in lore[level]:
			out.append({"at": "%s f%s" % [path.get_file(), level], "text": str(entry.get("text", ""))})
	return out


func test_no_two_lore_signs_in_the_dragon_caves_say_the_same_thing() -> void:
	var seen := {}
	var repeats: Array = []
	var total := 0
	for path in CAVES:
		var signs: Array = _signs(path)
		assert_gt(signs.size(), 3, "CONTROL: %s has its _LORE signs" % path.get_file())
		for s in signs:
			total += 1
			if seen.has(s.text):
				repeats.append("%s repeats %s: %s" % [s.at, seen[s.text], s.text])
			else:
				seen[s.text] = s.at
	assert_gt(total, 15, "CONTROL: the four caves' signs were read")
	assert_eq(repeats, [], "a cave sign copied from another floor or cave")


## The Fire cave's sign said "A lever" beside a pressure plate that starts a fight (2026-12-27); the lever is across the floor.
func test_a_sign_beside_a_plate_does_not_call_it_a_lever() -> void:
	var beside := 0
	for path in CAVES + ["res://src/maps/dungeons/CastleHarmonia.gd", "res://src/maps/dungeons/ContrarianDepths.gd"]:
		var cave: Object = (load(path) as GDScript).new()
		var lore: Dictionary = (load(path) as GDScript).get_script_constant_map().get("_LORE", {})
		for floor_num in lore:
			for entry in lore[floor_num]:
				var near := {"S": INF, "L": INF}
				var rows: Array = cave.floor_layouts[floor_num]
				for y in rows.size():
					for x in str(rows[y]).length():
						var ch: String = str(rows[y])[x]
						if near.has(ch):
							near[ch] = minf(near[ch], (entry["pos"] as Vector2).distance_to(Vector2(x, y)))
				if near["S"] > 2.0 or near["L"] <= near["S"]:
					continue
				beside += 1
				assert_false(str(entry["text"]).to_lower().contains("lever"), "%s floor %d: '%s' stands beside a plate" % [path.get_file(), floor_num, entry["text"]])
		cave.free()
	assert_gt(beside, 1, "CONTROL: some signs stand beside a plate (%d)" % beside)
