extends GutTest

## One character, one spelling, in every scene that gives them a line.
## 2026-12-06 cowir-story: world2_fragment_tempo spoke as "Tempo of Rush Hour" while its intro, its defeat
## and monsters.json say "Tempo of the Rush Hour". The name box read differently, and the voice did too:
## CutsceneDialogue hashes the line's speaker into the blip pitch (_load_voice_blip(..., entry.speaker)),
## so the same boss talked at a different pitch in its last scene.

const DIRS := ["res://data/cutscenes/", "res://data/quests/"]


## "The Tempo of the Rush Hour" -> "tempo of rush hour": the case and a "the" are all two spellings ever differ by here.
func _norm(s: String) -> String:
	var words: Array = []
	for w in s.to_lower().split(" ", false):
		if w != "the":
			words.append(w)
	return " ".join(words)


## Speakers of spoken lines only (a dict carrying "text"); a party_pop step's own `speaker` is a job key, not a name.
func _collect(node: Variant, file: String, out: Dictionary) -> void:
	if node is Dictionary:
		var d: Dictionary = node
		if d.get("speaker") is String and d.has("text"):
			var s: String = d["speaker"]
			var group: Dictionary = out.get(_norm(s), {})
			var files: Array = group.get(s, [])
			if not files.has(file):
				files.append(file)
			group[s] = files
			out[_norm(s)] = group
		for v in d.values():
			_collect(v, file, out)
	elif node is Array:
		for v in node:
			_collect(v, file, out)


## One message per character spelled more than one way.
func _splits(groups: Dictionary) -> Array:
	var out: Array = []
	for k in groups:
		var spellings: Dictionary = groups[k]
		if spellings.size() > 1:
			out.append("%s" % [spellings])
	return out


func test_every_speaker_is_spelled_one_way_across_scenes() -> void:
	var groups := {}
	var files := 0
	for dir in DIRS:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"):
				continue
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
			assert_not_null(parsed, "%s parses" % f)
			_collect(parsed, f, groups)
			files += 1
	assert_gt(files, 100, "FLOOR: the cutscene and quest files were read (%d)" % files)
	assert_gt(groups.size(), 100, "FLOOR: speakers were collected (%d)" % groups.size())
	assert_true(groups.has("tempo of rush hour"), "CONTROL: the boss this guard was written for is in the corpus")
	assert_eq(_splits(groups), [], "a character's name box (and voice pitch) must not change between scenes")


func test_the_rule_sees_a_name_spelled_two_ways() -> void:
	var g := {}
	_collect({"lines": [{"speaker": "Tempo of the Rush Hour", "text": "a"}]}, "intro", g)
	_collect({"lines": [{"speaker": "Tempo of Rush Hour", "text": "b"}]}, "fragment", g)
	assert_eq(_splits(g).size(), 1, "a dropped 'the' is caught")
	var same := {}
	_collect({"lines": [{"speaker": "Rogue", "text": "a"}, {"speaker": "Rogue", "text": "b"}]}, "x", same)
	assert_eq(_splits(same).size(), 0, "one spelling passes")
	var step := {}
	_collect({"steps": [{"type": "party_pop", "speaker": "rogue", "lines": [{"speaker": "Rogue", "text": "a"}]}]}, "x", step)
	assert_eq(_splits(step).size(), 0, "a party_pop step's job key is not a second spelling")
