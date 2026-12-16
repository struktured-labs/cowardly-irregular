extends GutTest

## When a scene counts the Masterites (ten or more, not "two Masterites" met so far), it states the number the game has for what that scene can know.
## 2026-12-16 cowir-story: four lines said "twenty-two", the design doc's count with a two-boss W3. W3 shipped four: 20 before W6 is played, 24 in all.

## What each counting scene can know: "built" = the five worlds before W6 (said before W6's four are met), "all" = every world.
const SCOPE := {"world5_chapter4": "built", "world6_chapter2": "built", "world6_chapter3": "all"}

const CUTSCENES := "res://data/cutscenes"
const BOSSES := "res://data/boss_dialogue.json"
const UNITS := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9}
const TEENS := {"ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19}
const TENS := {"twenty": 20, "thirty": 30, "forty": 40}


## The number a "<number> Masterites" phrase states, or -1 if it states none.
func _stated(phrase: String) -> int:
	var w := phrase.to_lower().strip_edges()
	if w.is_valid_int():
		return int(w)
	if TEENS.has(w):
		return TEENS[w]
	var parts := w.replace(" ", "-").split("-")
	if parts.size() == 1 and TENS.has(parts[0]):
		return TENS[parts[0]]
	if parts.size() == 2 and TENS.has(parts[0]) and UNITS.has(parts[1]):
		return TENS[parts[0]] + UNITS[parts[1]]
	return UNITS.get(w, -1)


## Every count of ten or more Masterites in `text`.
func _counts(text: String) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("(?i)\\b(\\d+|(?:twenty|thirty|forty)(?:[- ](?:one|two|three|four|five|six|seven|eight|nine))?|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen)\\s+masterites\\b")
	for m in re.search_all(text):
		var n := _stated(m.get_string(1))
		if n >= 10:
			out.append(n)
	return out


## {"built": masterites outside W6, "all": every masterite} from boss_dialogue.json.
func _totals() -> Dictionary:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(BOSSES))
	var bosses: Dictionary = doc.get("bosses", doc) if doc is Dictionary else {}
	var out := {"built": 0, "all": 0}
	for id in bosses:
		if str(id).begins_with("masterite_"):
			out["all"] += 1
			if not str(id).ends_with("_abstract"):
				out["built"] += 1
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


func test_the_count_reader_reads_a_count() -> void:
	assert_eq(_counts("across five worlds and twenty-two Masterites and four masks"), [22], "CONTROL: a spelled count is read")
	assert_eq(_counts("Twenty-four Masterites. Six worlds."), [24], "CONTROL: a capitalised count is read")
	assert_eq(_counts("all 22 Masterites"), [22], "CONTROL: a digit count is read")
	assert_eq(_counts("Two Masterites. Different worlds, different roles."), [], "CONTROL: a few met so far is not a count of them all")


func test_every_count_of_the_masterites_is_the_number_its_scene_can_know() -> void:
	var totals := _totals()
	assert_eq(totals, {"built": 20, "all": 24}, "FLOOR: boss_dialogue.json defines 4 archetypes x 6 worlds, 4 of them in W6")
	var judged := 0
	var bad: Array = []
	for f in DirAccess.get_files_at(CUTSCENES):
		if not f.ends_with(".json"):
			continue
		var scene := f.get_basename()
		var all: Array = []
		_strings(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES.path_join(f))), all)
		for s in all:
			for n in _counts(s):
				judged += 1
				if not SCOPE.has(scene):
					bad.append("%s counts %d Masterites but SCOPE does not say what it can know: %s" % [scene, n, s.substr(0, 90)])
				elif n != totals[SCOPE[scene]]:
					bad.append("%s says %d, its scope '%s' is %d: %s" % [scene, n, SCOPE[scene], totals[SCOPE[scene]], s.substr(0, 90)])
	assert_gte(judged, 4, "FLOOR: the scenes that count the Masterites are read (%d counts)" % judged)
	assert_eq(bad, [], "a scene counts a number of Masterites it cannot know")
