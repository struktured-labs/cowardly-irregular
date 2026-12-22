extends GutTest

## voiced_line_clip walked every manifest entry and normalised every recorded line on each spoken line, and an
## unvoiced line walked all of them. The TCL TV runs GDScript on armv7, so that is a hitch per line in battle.

const STUB := "__voiced_index_stub__"


func after_each() -> void:
	SoundManager._sfx_manifest.erase(STUB)


## The walk this replaced: the first entry in manifest order wins.
func _by_walking(speaker: String, text: String) -> String:
	var want: String = SoundManager.voiced_line_key("", text)
	for key in SoundManager._sfx_manifest:
		var e: Variant = SoundManager._sfx_manifest[key]
		if e is Dictionary and e.has("line") and SoundManager.voiced_line_key("", str(e["line"])) == want \
				and SoundManager.speaks_as(str(e.get("speaker", "")), speaker):
			return str(key)
	return ""


func _voiced_keys() -> Array:
	SoundManager._load_sfx_manifest()
	return SoundManager._sfx_manifest.keys().filter(func(k: Variant) -> bool:
		var e: Variant = SoundManager._sfx_manifest[k]
		return e is Dictionary and e.has("line"))


func test_the_index_finds_what_the_walk_found() -> void:
	var keys: Array = _voiced_keys()
	assert_gt(keys.size(), 1000, "CONTROL: the manifest carries the voiced lines")
	var wrong: Array[String] = []
	for i in range(0, keys.size(), maxi(1, keys.size() / 50)):
		var e: Dictionary = SoundManager._sfx_manifest[keys[i]]
		var walked: String = _by_walking(str(e["speaker"]), str(e["line"]))
		assert_ne(walked, "", "CONTROL: %s is findable by the walk" % keys[i])
		if SoundManager.voiced_line_clip(str(e["speaker"]), str(e["line"])) != walked:
			wrong.append(str(keys[i]))
	assert_eq(wrong, [] as Array[String], "these lines would play another clip, or none")


func test_every_voiced_line_is_reachable() -> void:
	var lost: Array[String] = []
	for k in _voiced_keys():
		var e: Dictionary = SoundManager._sfx_manifest[k]
		if SoundManager.voiced_line_clip(str(e.get("speaker", "")), str(e["line"])) == "":
			lost.append(str(k))
	assert_eq(lost, [] as Array[String], "these recorded lines went silent")


func test_a_run_of_lines_builds_the_index_once() -> void:
	var e: Dictionary = SoundManager._sfx_manifest[_voiced_keys()[0]]
	SoundManager._voiced_line_index_size = -1
	var before: int = SoundManager._voiced_line_index_builds
	for i in range(20):
		assert_ne(SoundManager.voiced_line_clip(str(e["speaker"]), str(e["line"])), "")
		assert_eq(SoundManager.voiced_line_clip(str(e["speaker"]), "no one ever recorded this line %d" % i), "")
	assert_eq(SoundManager._voiced_line_index_builds - before, 1, "each line rebuilt the index, which is the walk again")


func test_an_entry_added_or_removed_later_is_seen() -> void:
	_voiced_keys()
	assert_eq(SoundManager.voiced_line_clip("Stub", "A line of my own."), "", "CONTROL: not there yet")
	SoundManager._sfx_manifest[STUB] = {"file": "x.ogg", "speaker": "Stub", "line": "A line of my own."}
	assert_eq(SoundManager.voiced_line_clip("Stub", "A line of my own."), STUB)
	SoundManager._sfx_manifest.erase(STUB)
	assert_eq(SoundManager.voiced_line_clip("Stub", "A line of my own."), "", "an erased entry is still answered")
