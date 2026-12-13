extends GutTest

## cowir-cutscenes 2026-11-29: CutsceneActor draws EMOTE_GLYPHS.get(kind, str(kind)), so a misspelt emote prints its raw word over the actor.

const DIR := "res://data/cutscenes"


func _walk(node, file: String, out: Array, counts: Dictionary) -> void:
	if node is Dictionary:
		if str(node.get("type", "")) == "emote":
			counts["emotes"] += 1
			var kind := str(node.get("emote", ""))
			if not CutsceneActor.EMOTE_GLYPHS.has(kind):
				out.append("%s: '%s'" % [file, kind])
		for v in node.values():
			_walk(v, file, out, counts)
	elif node is Array:
		for v in node:
			_walk(v, file, out, counts)


func test_every_authored_emote_has_a_glyph() -> void:
	var bad: Array = []
	var counts := {"files": 0, "emotes": 0}
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			counts["files"] += 1
			_walk(JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [DIR, f])), f, bad, counts)
	assert_gt(counts["files"], 100, "CONTROL: the walk read the cutscene corpus, got %d files" % counts["files"])
	assert_gt(counts["emotes"], 3, "CONTROL: the walk reached the authored emote steps, got %d" % counts["emotes"])
	assert_eq(bad, [], "an emote step names a kind CutsceneActor has no glyph for, so the actor shows the raw word: use one of %s" % str(CutsceneActor.EMOTE_GLYPHS.keys()))


func test_the_walk_flags_a_planted_emote() -> void:
	var bad: Array = []
	var counts := {"files": 0, "emotes": 0}
	_walk({"steps": [{"type": "emote", "id": "a", "emote": "exclaim"}, {"type": "branch", "then": [{"type": "emote", "id": "a", "emote": "surprised"}]}]}, "planted.json", bad, counts)
	assert_eq(bad, ["planted.json: 'surprised'"], "a nested unknown emote is named, a known one is not")
	assert_eq(counts["emotes"], 2, "both emote steps were reached")
