extends GutTest

## Every hero_line_/boss_line_ recording speaks words some authored text still shows; an edit or split strands it silently.
## The reverse orphan audit exempts both prefixes, and only the Rat King had this arm (test_the_rat_king_speaks_his_lines).

## Stranded on purpose, each naming why; an entry that is reached again reds so the exemption cannot outlive its reason.
const KNOWN := {
	"hero_line_bard_0030": "world1_transition now names Mordaine's last page; the chart it quoted is only in optional party chats. cowir-main asked to keep the take (2026-12-23)",
	"hero_line_mage_0067": "world1_chapter9 now says \"the cave\", for the same reason; kept with it"}


func _walk(node: Variant, out: Dictionary) -> void:
	if node is String:
		for t in _shown_forms(node):
			out[t] = true
	elif node is Dictionary:
		for v in node.values():
			_walk(v, out)
	elif node is Array:
		for v in node:
			_walk(v, out)


## The texts one authored string can reach the voice as: whole, split on its first colon, and DialoguePrompts.spoken_line.
func _shown_forms(s: String) -> Array:
	var out: Array = [SoundManager.voiced_line_key("", s), SoundManager.voiced_line_key("", DialoguePrompts.spoken_line(s))]
	if ":" in s:
		out.append(SoundManager.voiced_line_key("", s.split(":", true, 1)[1]))
	return out


func _json_files(dir: String, out: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".json") and f != "sfx_manifest.json":
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		_json_files(dir.path_join(sub), out)


func _authored() -> Dictionary:
	var files: Array = []
	_json_files("res://data", files)
	var out: Dictionary = {}
	for f in files:
		_walk(JSON.parse_string(FileAccess.get_file_as_string(f)), out)
	return out


func _stranded(manifest: Dictionary, authored: Dictionary) -> Array:
	var out: Array = []
	for key in manifest:
		var e = manifest[key]
		if (str(key).begins_with("hero_line_") or str(key).begins_with("boss_line_")) and e is Dictionary and e.has("line"):
			if not authored.has(SoundManager.voiced_line_key("", str(e["line"]))):
				out.append(str(key))
	out.sort()
	return out


func _recordings() -> int:
	var n := 0
	for key in SoundManager._sfx_manifest:
		if str(key).begins_with("hero_line_") or str(key).begins_with("boss_line_"):
			n += 1
	return n


func test_every_recording_speaks_a_line_some_dialogue_still_shows() -> void:
	SoundManager.voiced_line_clip("", "")
	assert_gt(_recordings(), 1500, "PREMISE: the manifest must carry the hero and boss recordings, found %d" % _recordings())
	var stranded := _stranded(SoundManager._sfx_manifest, _authored())
	var unexplained: Array = stranded.filter(func(k): return not KNOWN.has(k))
	assert_eq(unexplained, [], "these recordings speak words no dialogue shows any more (edited or split after recording): re-record, re-point, or add to KNOWN with why: %s" % [unexplained])


func test_a_silence_has_no_recording() -> void:
	## Mordaine's "..." had a clip that said "Mm-hmm"; play_dialogue_box_line keeps such a line silent, so it was dead weight at best.
	assert_true(SoundManager.is_ellipsis_only_line("..."), "CONTROL: the panel treats this as a silence")
	SoundManager.voiced_line_clip("", "")
	var voiced: Array = []
	for key in SoundManager._sfx_manifest:
		var e = SoundManager._sfx_manifest[key]
		if e is Dictionary and SoundManager.is_ellipsis_only_line(str(e.get("line", ""))):
			voiced.append("%s heard as \"%s\"" % [key, e.get("whisper_heard", "?")])
	assert_eq(voiced, [], "a line that is only dots is a silence; a clip for it can only play by accident: %s" % [voiced])


func test_every_known_strand_is_still_stranded() -> void:
	SoundManager.voiced_line_clip("", "")
	var stranded := _stranded(SoundManager._sfx_manifest, _authored())
	var stale: Array = KNOWN.keys().filter(func(k): return not stranded.has(k))
	assert_eq(stale, [], "in KNOWN but gone from the manifest or reached again; drop them from KNOWN: %s" % [stale])


func test_a_boss_line_written_as_name_colon_text_is_reached() -> void:
	var authored: Dictionary = {}
	_walk({"intro": ["Pyrroth: ...Another group.", "Pyrroth: 'Burn.'"]}, authored)
	var m := {"boss_line_x_00": {"line": "...Another group."}, "boss_line_x_01": {"line": "Burn."}}
	assert_eq(_stranded(m, authored), [], "the first-colon split and spoken_line must both reach their recordings")


func test_an_edited_line_strands_its_recording() -> void:
	var authored: Dictionary = {}
	_walk({"steps": [{"speaker": "Mage", "text": "One. Two."}], "intro": ["Pyrroth: Freeze."]}, authored)
	var m := {"hero_line_x_0001": {"line": "One."}, "boss_line_x_00": {"line": "Burn."}, "voice_x": {"line": "Gone."}}
	assert_eq(_stranded(m, authored), ["boss_line_x_00", "hero_line_x_0001"], "a split hero line and a rewritten boss line are stranded; other prefixes are not this test's")


## voiced_line_clip plays the FIRST entry matching speaker and line, so a second take of one line never plays; bosses had this arm alone.
func test_every_hero_and_bark_recording_plays_as_itself() -> void:
	SoundManager.voiced_line_clip("", "")
	var seen := 0
	var shadowed: Array = []
	for key in SoundManager._sfx_manifest:
		var e = SoundManager._sfx_manifest[key]
		if (str(key).begins_with("hero_line_") or str(key).begins_with("voice_")) and e is Dictionary and e.has("line"):
			seen += 1
			var got := SoundManager.voiced_line_clip(str(e.get("speaker", "")), str(e["line"]))
			if got != str(key):
				shadowed.append("%s -> %s" % [key, got])
	assert_gt(seen, 900, "PREMISE: the manifest must carry the hero recordings and the line-carrying barks, found %d" % seen)
	assert_eq(shadowed, [], "these recordings never play: their own speaker and line reach another entry (a duplicate take, or a missing speaker): %s" % [shadowed])
