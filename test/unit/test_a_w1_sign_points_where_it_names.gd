extends GutTest

## A W1 signpost's arrow points toward the place it names, and a ⚠ warning stands near the cave it warns about.
## 2026-12-12 cowir-story: "↑ Whispering Cave" (due west), "→ World Portal" (the portal is south-west) and a Stormspire warning 50 cells from Stormspire, all from before the map was redrawn.

const SCENE := "res://src/exploration/OverworldScene.gd"
const MAP_PNG := "res://data/maps/overworld_w1.png"
const WORLD := "medieval"
const NEAR := 10.0
const COS_LIMIT := 0.38  ## within 67.5 degrees of the arrow
const ARROWS := {"←": Vector2(-1, 0), "→": Vector2(1, 0), "↑": Vector2(0, -1), "↓": Vector2(0, 1)}
## Words a W1 sign uses for a place -> that place's character on the map.
const NAMES := {
	"Harmonia": "V", "Whispering Cave": "C", "Eldertree": "E", "Frosthold": "W", "Grimhollow": "G",
	"Sandrift": "D", "Desert": "D", "Ironhaven": "I", "World Portal": "P", "Portal South": "P",
	"Glacial Sanctum": "1", "Abyssal Hollow": "2", "Stormspire": "3", "Infernal Grotto": "4",
	"Volcanic": "4", "Warren": "5",
}


## Sign cells (the authored frame) of every map character in NAMES.
func _places() -> Dictionary:
	var src := FileAccess.get_file_as_string(SCENE)
	var m := RegEx.create_from_string("const MAP_SCALE: int = (\\d+)").search(src)
	var scale := float(m.get_string(1)) if m != null else 0.0
	var rows: Array = MapImageLoader.load_rows(MAP_PNG, WORLD)
	var wanted := {}
	for ch in NAMES.values():
		wanted[ch] = true
	var out := {}
	if scale <= 0.0:
		return out
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if wanted.has(ch):
				if not out.has(ch):
					out[ch] = []
				(out[ch] as Array).append(Vector2(x, y) / scale)
	return out


## [pos, text] of every sign _place_signposts authors.
func _signs() -> Array:
	var src := FileAccess.get_file_as_string(SCENE)
	var start := src.find("func _place_signposts")
	if start < 0:
		return []
	var end := src.find("\nfunc ", start + 10)
	var body := src.substr(start, (end - start) if end > 0 else -1)
	var re := RegEx.create_from_string("\\{\"pos\": Vector2\\((\\d+), (\\d+)\\), \"text\": \"([^\"]+)\"")
	var out: Array = []
	for m in re.search_all(body):
		out.append([Vector2(int(m.get_string(1)), int(m.get_string(2))), m.get_string(3)])
	return out


func _nearest(at: Vector2, cells: Array) -> Vector2:
	var best: Vector2 = cells[0]
	for c in cells:
		if at.distance_to(c) < at.distance_to(best):
			best = c
	return best


## One message per arrow that points away from the place it names, or warning that stands far from its place.
func _misdirected(signs: Array, places: Dictionary) -> Array:
	var out: Array = []
	var seg_re := RegEx.create_from_string("([←→↑↓])\\s*([^←→↑↓]+)")
	for s in signs:
		var at: Vector2 = s[0]
		var text: String = s[1]
		if text.begins_with("⚠"):
			for n in NAMES:
				if text.contains(n) and places.has(NAMES[n]):
					var d := at.distance_to(_nearest(at, places[NAMES[n]]))
					if d > NEAR:
						out.append("'%s' at %s stands %d cells from %s" % [text, at, int(d), n])
			continue
		for m in seg_re.search_all(text):
			var dir: Vector2 = ARROWS[m.get_string(1)]
			for n in NAMES:
				if m.get_string(2).contains(n) and places.has(NAMES[n]):
					var to := _nearest(at, places[NAMES[n]]) - at
					if to.length() > 0.0 and dir.dot(to.normalized()) < COS_LIMIT:
						out.append("'%s' at %s points %s, but %s lies %s" % [text, at, m.get_string(1), n, to])
	return out


func _judged(signs: Array, places: Dictionary) -> int:
	var n := 0
	for s in signs:
		for name in NAMES:
			if (s[1] as String).contains(name) and places.has(NAMES[name]):
				n += 1
	return n


func test_every_w1_sign_points_where_it_names() -> void:
	var places := _places()
	var signs := _signs()
	assert_gte(places.size(), 12, "FLOOR: the named places are found on the W1 map (%d)" % places.size())
	assert_gte(signs.size(), 15, "FLOOR: the W1 signposts are read (%d)" % signs.size())
	assert_gte(_judged(signs, places), 15, "FLOOR: signs naming a place are judged")
	assert_eq(_misdirected(signs, places), [], "a W1 sign points toward the place it names")


func test_the_rule_sees_a_sign_pointing_away() -> void:
	var places := {"C": [Vector2(3, 20)], "3": [Vector2(10, 57)]}
	assert_eq(_misdirected([[Vector2(35, 20), "↑ Whispering Cave"]], places).size(), 1, "an arrow at right angles to the place is caught")
	assert_eq(_misdirected([[Vector2(35, 20), "→ Whispering Cave"]], places).size(), 1, "an arrow pointing away is caught")
	assert_eq(_misdirected([[Vector2(35, 20), "← Whispering Cave"]], places).size(), 0, "an arrow toward it passes")
	assert_eq(_misdirected([[Vector2(60, 58), "⚠ Stormspire — Lightning Dragon"]], places).size(), 1, "a warning far from its cave is caught")
	assert_eq(_misdirected([[Vector2(8, 57), "⚠ Stormspire — Lightning Dragon"]], places).size(), 0, "a warning beside its cave passes")
	assert_eq(_misdirected([[Vector2(11, 65), "↦ nothing this way"]], places).size(), 0, "a sign naming no place is not judged")
