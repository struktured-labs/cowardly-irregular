extends GutTest

## A boss with a recorded voice speaks every cutscene line in its name; nothing checked this, so 491 Masterite scene lines went unvoiced unnoticed (sfx, 2026-11-30).
## test_a_voiced_boss_has_no_silent_line guards the battle panel; this guards the scenes, through SoundManager's own lookup.

const CUTSCENES := "res://data/cutscenes"
## Speakers whose scene lines are rendered but held off a branch, each with the reason; an entry reds once its lines are all voiced.
const HELD := {
	"Warden of Routine": "web-tier ruling pending (sfx 29463)",
	"Tempo of the Rush Hour": "web-tier ruling pending (sfx 29463)",
	"Arbiter of the Grade": "web-tier ruling pending (sfx 29463)",
	"Curator of the Budget": "web-tier ruling pending (sfx 29463)",
	"Warden of the Assembly Line": "web-tier ruling pending (sfx 29463)",
	"Tempo of the Shift": "web-tier ruling pending (sfx 29463)",
	"Arbiter of Efficiency": "web-tier ruling pending (sfx 29463)",
	"Curator of the Pipeline": "web-tier ruling pending (sfx 29463)",
	"The Standing Order": "web-tier ruling pending (sfx 29463)",
	"The Grand Schedule": "web-tier ruling pending (sfx 29463)",
	"The Tolerance Limit": "web-tier ruling pending (sfx 29463)",
	"The Requisition": "web-tier ruling pending (sfx 29463)",
	"Warden of the Firewall": "web-tier ruling pending (sfx 29463)",
	"Tempo of the Clock Cycle": "web-tier ruling pending (sfx 29463)",
	"Arbiter of the Benchmark": "web-tier ruling pending (sfx 29463)",
	"Curator of the Memory Pool": "web-tier ruling pending (sfx 29463)",
	"Warden of Form": "web-tier ruling pending (sfx 29463)",
	"Tempo of Sequence": "web-tier ruling pending (sfx 29463)",
	"Arbiter of Function": "web-tier ruling pending (sfx 29463)",
	"Curator of Entropy": "web-tier ruling pending (sfx 29463)",
}


func _voiced_speakers() -> Array:
	SoundManager._load_sfx_manifest()
	var out: Array = []
	for key in SoundManager._sfx_manifest:
		var e = SoundManager._sfx_manifest[key]
		if str(key).begins_with("boss_line_") and e is Dictionary and e.has("line"):
			var s := str(e.get("speaker", ""))
			if s != "" and not out.has(s):
				out.append(s)
	return out


func _is_voiced(speaker: String, voices: Array) -> bool:
	for v in voices:
		if SoundManager.speaks_as(str(v), speaker):
			return true
	return false


func _walk(node: Variant, where: String, voices: Array, out: Array) -> void:
	if node is Dictionary:
		var spk := str(node.get("speaker", "")).strip_edges()
		var text = node.get("text")
		if text is String and str(text).strip_edges() != "" and _is_voiced(spk, voices):
			out.append([spk, str(text), where])
		for v in node.values():
			_walk(v, where, voices, out)
	elif node is Array:
		for v in node:
			_walk(v, where, voices, out)


## [speaker, text, file] for every cutscene line spoken in a voiced boss's name.
func _scene_lines() -> Array:
	var voices := _voiced_speakers()
	var out: Array = []
	for f in DirAccess.get_files_at(CUTSCENES):
		if not f.ends_with(".json"):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES.path_join(f)))
		_walk(parsed, f, voices, out)
	return out


func test_the_scan_finds_voiced_scene_lines() -> void:
	var lines := _scene_lines()
	assert_gt(lines.size(), 100, "CONTROL: only %d voiced-boss scene lines found; the arms below would judge almost nothing" % lines.size())


func test_every_voiced_boss_scene_line_has_its_clip() -> void:
	var silent: Array = []
	for l in _scene_lines():
		if HELD.has(l[0]):
			continue
		if SoundManager.voiced_line_clip(l[0], l[1]) == "":
			silent.append("%s: %s (%s)" % [l[0], str(l[1]).left(60), l[2]])
	assert_gt(_scene_lines().size(), 0, "FLOOR: no scene lines to judge")
	assert_eq(silent, [], "a voiced boss speaks these scene lines with no recording, so they play as blips between voiced ones")


func test_a_held_speaker_still_has_something_held() -> void:
	var unrecorded := {}
	var voices := _voiced_speakers()
	for l in _scene_lines():
		if SoundManager.voiced_line_clip(l[0], l[1]) == "":
			unrecorded[l[0]] = true
	var stale: Array = []
	for spk in HELD:
		if not _is_voiced(spk, voices) or not unrecorded.has(spk):
			stale.append(spk)
	assert_gt(_scene_lines().size(), 0, "FLOOR: no scene lines to judge")
	assert_eq(stale, [], "HELD names a speaker with nothing left to hold (all voiced, or no longer a voiced boss); remove the entry")
