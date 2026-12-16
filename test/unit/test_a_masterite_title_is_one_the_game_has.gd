extends GutTest

## A "Warden/Tempo/Arbiter/Curator of <Name>" in a scene or the bag must be a Masterite the game has, read from boss_dialogue.json.
## 2026-12-16 cowir-story: six strings named the design doc's "Warden/Tempo of the Mainspring"; W3 shipped The Standing Order and The Grand Schedule instead.

const CUTSCENES := "res://data/cutscenes"
const ITEMS := "res://data/items.json"
const BOSSES := "res://data/boss_dialogue.json"
const ITEM_FIELDS := ["name", "description", "flavor"]


## Every Masterite display name of the "<archetype> of ..." form.
func _titles() -> Array:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(BOSSES))
	var bosses: Dictionary = doc.get("bosses", doc) if doc is Dictionary else {}
	var out: Array = []
	for id in bosses:
		if not str(id).begins_with("masterite_") or not (bosses[id] is Dictionary):
			continue
		var name := str((bosses[id] as Dictionary).get("display_name", ""))
		if name.contains(" of "):
			out.append(name)
	return out


## Each "<archetype> of [the ]<Capital>" in `text` that does not begin a name in `titles`.
func _unknown(text: String, titles: Array) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("\\b(?:Warden|Tempo|Arbiter|Curator) of (?:the )?[A-Z]")
	for m in re.search_all(text):
		var known := false
		for t in titles:
			if text.substr(m.get_start(), (t as String).length()) == t:
				known = true
				break
		if not known:
			out.append(text.substr(m.get_start(), 40))
	return out


func _strings(o, out: Array) -> void:
	if o is String:
		out.append(o)
	elif o is Dictionary:
		for v in o.values():
			_strings(v, out)
	elif o is Array:
		for v in o:
			_strings(v, out)


## [source, text] for every cutscene string and every item's name, description and flavour.
func _corpus() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(CUTSCENES):
		if not f.ends_with(".json"):
			continue
		var all: Array = []
		_strings(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES.path_join(f))), all)
		for s in all:
			out.append([f.get_basename(), s])
	var items = JSON.parse_string(FileAccess.get_file_as_string(ITEMS))
	if items is Dictionary:
		for id in items:
			if not (items[id] is Dictionary):
				continue
			for field in ITEM_FIELDS:
				out.append(["items.%s.%s" % [id, field], str((items[id] as Dictionary).get(field, ""))])
	return out


func test_the_title_reader_knows_a_real_one_from_an_invented_one() -> void:
	var titles := _titles()
	assert_eq(titles.size(), 20, "FLOOR: 20 of the 24 Masterites have an '<archetype> of ...' name (W3 steampunk's four do not)")
	assert_eq(_unknown("The Warden of the Mainspring was the same shape.", titles).size(), 1, "CONTROL: an invented title is caught")
	assert_eq(_unknown("the Warden of Routine's paddle, and the Tempo of the Shift", titles), [], "CONTROL: real titles pass, possessive too")
	assert_eq(_unknown("a curator of nothing in particular", titles), [], "CONTROL: a lowercase common noun is not a title")


func test_every_masterite_title_in_a_scene_or_the_bag_is_one_the_game_has() -> void:
	var titles := _titles()
	var judged := 0
	var bad: Array = []
	var re := RegEx.create_from_string("\\b(?:Warden|Tempo|Arbiter|Curator) of (?:the )?[A-Z]")
	for pair in _corpus():
		judged += re.search_all(str(pair[1])).size()
		for u in _unknown(str(pair[1]), titles):
			bad.append("%s: %s" % [pair[0], u])
	assert_gt(judged, 300, "FLOOR: the corpus names Masterites by title (%d read)" % judged)
	assert_eq(bad, [], "a scene or item names a Masterite the game does not have")
