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
