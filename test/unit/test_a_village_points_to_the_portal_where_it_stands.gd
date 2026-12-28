extends GutTest

## A W1 village line that gives the World Portal (or its gate) a compass direction gives the one the W1 map does, from that village.
## 2026-12-12 cowir-story: Ironhaven's Koss and Mysterious Stranger sent the player south to it; the portal stands 84 cells due west of Ironhaven.

const MAP_PNG := "res://data/maps/overworld_w1.png"
const WORLD := "medieval"
const PORTAL := "P"
const VILLAGE_DIR := "res://src/maps/villages/"
const CUTSCENE_DIR := "res://data/cutscenes/"
## Village id -> its W1 map landmark char (data/maps/map_palette.json worlds.medieval.landmarks).
const VILLAGES := {"harmonia": "V", "frosthold": "W", "eldertree": "E", "grimhollow": "G", "sandrift": "D", "ironhaven": "I"}
const COMPASS := "(?i)\\b(north|south|east|west)(ern|ward)?\\b"


func _first(rows: Array, ch: String) -> Vector2:
	for y in rows.size():
		var x := (rows[y] as String).find(ch)
		if x >= 0:
			return Vector2(x, y)
	return Vector2(-1, -1)


## The compass word for `to` as seen from `from`, by its dominant axis.
func _word(from: Vector2, to: Vector2) -> String:
	var d := to - from
	if absf(d.y) >= absf(d.x):
		return "north" if d.y < 0 else "south"
	return "west" if d.x < 0 else "east"


## Every string literal in the village script and its world1_<village>* cutscenes.
func _village_lines(village: String) -> Array:
	var out: Array = []
	var lit := RegEx.create_from_string("\"([^\"\\n]{8,})\"")
	var paths: Array = [VILLAGE_DIR + village.capitalize() + "Village.gd"]
	for f in DirAccess.get_files_at(CUTSCENE_DIR):
		if f.begins_with("world1_" + village) and f.ends_with(".json"):
			paths.append(CUTSCENE_DIR + f)
	for p in paths:
		for m in lit.search_all(FileAccess.get_file_as_string(p)):
			out.append(m.get_string(1))
	return out


## A village's own gate, by the words its people use for it; not the way to World 2.
const OWN_GATE := {"sandrift": "by the south gate"}


## Lines that name the portal or a gate and give it a compass word.
func _placing(lines: Array) -> Array:
	var names := RegEx.create_from_string("(?i)\\b(portal|gate)\\b")
	var compass := RegEx.create_from_string(COMPASS)
	return lines.filter(func(t): return names.search(t) != null and compass.search(t) != null)


## One message per placing line whose compass word is not `want`.
func _wrong_way(village: String, lines: Array, want: String) -> Array:
	var out: Array = []
	var compass := RegEx.create_from_string(COMPASS)
	for t in _placing(lines):
		if OWN_GATE.has(village) and str(t).contains(OWN_GATE[village]):
			continue
		for m in compass.search_all(t):
			if m.get_string(1).to_lower() != want:
				out.append("%s: '%s' says %s; the portal stands %s of %s" % [village, t, m.get_string(0), want, village])
	return out


func test_a_village_points_to_the_portal_where_it_stands() -> void:
	var rows: Array = MapImageLoader.load_rows(MAP_PNG, WORLD)
	var portal := _first(rows, PORTAL)
	assert_gte(portal.x, 0.0, "FLOOR: the World Portal is on the W1 map")
	var located := 0
	var judged := 0
	var wrong: Array = []
	for v in VILLAGES:
		var at := _first(rows, VILLAGES[v])
		if at.x < 0:
			continue
		located += 1
		var lines := _village_lines(v)
		judged += _placing(lines).size()
		wrong.append_array(_wrong_way(v, lines, _word(at, portal)))
	assert_eq(located, VILLAGES.size(), "FLOOR: every W1 village is on the map")
	assert_gte(judged, 4, "FLOOR: village lines placing the portal are judged (%d)" % judged)
	assert_eq(wrong, [], "a village gives the portal the direction the map does")


func test_the_rule_sees_a_wrong_direction() -> void:
	assert_eq(_wrong_way("v", ["The portal to the south..."], "west").size(), 1, "a southern portal is caught")
	assert_eq(_wrong_way("v", ["I've seen what lies beyond the southern gate."], "west").size(), 1, "a southern gate is caught")
	assert_eq(_wrong_way("v", ["The portal to the west..."], "west").size(), 0, "the map's direction passes")
	assert_eq(_wrong_way("v", ["The road east is quieter."], "west").size(), 0, "a line naming no portal or gate is not judged")
	assert_eq(_word(Vector2(162, 116), Vector2(78, 114)), "west", "CONTROL: Ironhaven to the portal is west")
