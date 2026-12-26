extends GutTest

## A World 1 boss comes up at twice its battle size in its introduction; until 2026-12-24 only Pyrroth made a sound there, and not while he rose.

const CUES := {
	"pyrroth": "pyrroth_rise", "glacius": "glacius_rise", "voltharion": "voltharion_rise",
	"umbraxis": "umbraxis_rise", "cartographer_wraith": "cartographer_rise", "rat_king": "rat_king_rise",
}


func _steps(id: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_%s_intro.json" % id))["steps"]


func test_each_rises_to_a_sound_of_its_own() -> void:
	SoundManager.voiced_line_clip("", "")
	for id in CUES:
		var steps := _steps(id)
		var at := -1
		for i in steps.size():
			if steps[i]["type"] == "show_figure":
				at = i
				break
		assert_gt(at, 0, "CONTROL: %s rises" % id)
		if at <= 0:
			continue
		assert_eq(str(steps[at - 1].get("sfx", "")), CUES[id], "%s: the cue starts with the figure, so its peak meets the last of the rise" % id)
		var e: Dictionary = SoundManager._sfx_manifest.get(CUES[id], {})
		var clip: AudioStream = load("res://" + str(e.get("file", "missing"))) if ResourceLoader.exists("res://" + str(e.get("file", "missing"))) else null
		assert_not_null(clip, "%s has its recording" % CUES[id])
		if clip != null:
			assert_between(clip.get_length(), float(steps[at]["appear"]) + 0.3, 3.0, "%s outlasts the rise and does not run on under the talk" % CUES[id])


func test_no_scene_borrows_anothers_rise() -> void:
	var seen := {}
	for id in CUES:
		assert_false(seen.has(CUES[id]), "one boss, one sound")
		seen[CUES[id]] = true
		var here := 0
		for s in _steps(id):
			here += int(str(s.get("sfx", "")).ends_with("_rise"))
		assert_eq(here, 1, "%s: once" % id)
