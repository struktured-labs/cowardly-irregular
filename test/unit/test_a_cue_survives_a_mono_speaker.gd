extends GutTest

## A phone or a cheap TV plays left plus right. Eight cues cancelled that way until 2026-12-29: the W6 heal lost 9.8 dB,
## the EXP bar's top tick 7.9, Game Over's defeat 4.4. GUT cannot do DSP, so tools/mono_safe_cue.py --write measures
## every stereo cue with the sha256 of the bytes it measured, and this holds the line in godot.

const BASELINE := "res://test/fixtures/sfx_mono_baseline.json"
const MANIFEST := "res://data/sfx_manifest.json"
const TOOL := "run `python3 tools/mono_safe_cue.py --write` (and mono_safe_cue.py <git take> <out> on any cue over the line)"


func _baseline() -> Dictionary:
	var raw := FileAccess.get_file_as_string(BASELINE)
	assert_ne(raw, "", "mono baseline missing — %s" % TOOL)
	var parsed: Variant = JSON.parse_string(raw)
	assert_true(parsed is Dictionary, "mono baseline did not parse")
	return parsed as Dictionary


func _sfx() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	assert_true(parsed is Dictionary, "manifest did not parse")
	return (parsed as Dictionary).get("sfx", {})


## Channel count from the Vorbis identification header (first page, byte 39); 0 when the bytes are not that header.
func _channels(path: String) -> int:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 40 or b.slice(0, 4).get_string_from_ascii() != "OggS" or b[28] != 1:
		return 0
	if b.slice(29, 35).get_string_from_ascii() != "vorbis":
		return 0
	return b[39]


func test_the_channel_reader_tells_stereo_from_mono() -> void:
	# CONTROL for the coverage arm below: if this reader is wrong, that arm finds no stereo cue and passes on nothing.
	assert_eq(_channels("res://assets/audio/sfx/phase_select.ogg"), 2, "phase_select is a stereo cue")
	assert_eq(_channels("res://assets/audio/sfx/boss_line_skeleton_knight_20.ogg"), 1, "a voice line is mono")
	assert_eq(_channels("res://data/sfx_manifest.json"), 0, "a file that is not Ogg Vorbis reads as 0, not as a channel count")


func test_no_pinned_cue_loses_too_much_in_mono() -> void:
	var doc := _baseline()
	var cues: Dictionary = doc.get("cues", {})
	var limit := float(doc.get("loss_max_db", 0.0))
	assert_gt(cues.size(), 150, "baseline holds almost nothing — it was written against a broken scan")
	assert_eq(limit, 3.5, "the line moved; say why in the tool, not here")
	assert_true(cues.has("exp_bar_tick_ramp_hi"), "baseline lacks a known stereo cue — it is not the file we think")
	var over: Array = []
	for k in cues:
		var e := cues[k] as Dictionary
		if float(e.get("mono_loss_db", 99.0)) > limit and str(e.get("on_purpose", "")).strip_edges() == "":
			over.append("%s %.1f dB" % [k, float(e.get("mono_loss_db", 99.0))])
	assert_eq(over, [], "these cues cancel on a mono phone or TV and nobody wrote down why — %s" % TOOL)


func test_shipped_bytes_match_what_was_measured() -> void:
	var cues: Dictionary = _baseline().get("cues", {})
	var drifted: Array = []
	var checked := 0
	for k in cues:
		var path := "res://" + str((cues[k] as Dictionary).get("file", ""))
		if not FileAccess.file_exists(path):
			drifted.append("%s: file missing" % k)
			continue
		checked += 1
		if FileAccess.get_sha256(path) != str((cues[k] as Dictionary).get("sha256", "")):
			drifted.append(k)
	assert_gt(checked, 150, "hashed almost nothing — this guard would pass vacuously")
	assert_eq(drifted, [], "stereo cues changed since they were measured in mono — %s" % TOOL)


func test_every_stereo_cue_in_the_manifest_is_measured() -> void:
	# A new stereo cue lands unmeasured unless something asks; the header says stereo without any DSP.
	var cues: Dictionary = _baseline().get("cues", {})
	var sfx := _sfx()
	var stereo := 0
	var unmeasured: Array = []
	for k in sfx:
		var rel := str((sfx[k] as Dictionary).get("file", "")) if sfx[k] is Dictionary else ""
		if not rel.ends_with(".ogg") or not FileAccess.file_exists("res://" + rel):
			continue
		if _channels("res://" + rel) == 2:
			stereo += 1
			if not cues.has(k):
				unmeasured.append(k)
	assert_gt(stereo, 150, "found almost no stereo cue in the manifest — the header reader or the manifest read is broken")
	assert_eq(unmeasured, [], "stereo cues never measured in mono — %s" % TOOL)


func test_every_pinned_cue_is_still_in_the_manifest() -> void:
	var sfx := _sfx()
	assert_true(sfx.has("menu_select"), "manifest lacks a known-present key — not reading the file")
	var orphaned: Array = []
	for k in _baseline().get("cues", {}):
		if not sfx.has(k):
			orphaned.append(k)
	assert_eq(orphaned, [], "baseline pins cues the manifest no longer has — the pin protects nothing")
