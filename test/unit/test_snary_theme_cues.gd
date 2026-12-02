extends GutTest

## Snary's theme (cowir-music, lane/music-snary-theme: id theme_snary, assets/audio/music/theme_snary.ogg, one looping ogg) is cued where Snary is featured: his join scene and his two W1 party chats.
## The cue is the ordinary play_music step. The Director fades the world bed at entry and hands it back at the end, so no scene owes a restore step and no new flag is needed (every one of these scenes already plays once).
## The track may reach main after this wiring does, so the fallback is pinned too: no manifest entry, or an entry whose file is absent from the build, keeps the world bed and never crashes.

const TRACK := "theme_snary"
const SCENES := ["world1_companion_join", "world1_chat_companion_stitches", "world1_chat_companion_loyal"]
const STAND_IN_BED := "overworld_medieval"

## Stands in for a build that lacks the file: the id is in the manifest, the OGG did not ship.
class AbsentDirector extends "res://src/cutscene/CutsceneDirector.gd":
	func _cue_is_available(_track: String) -> bool:
		return false

var _saved_entry: Variant = null
var _had_entry: bool = false


func before_each() -> void:
	SoundManager.stop_music()
	SoundManager._load_music_manifest()
	_had_entry = SoundManager._music_manifest.has(TRACK)
	_saved_entry = SoundManager._music_manifest.get(TRACK, null)
	SoundManager._music_cache.erase(TRACK)


func after_each() -> void:
	SoundManager.stop_music()
	if _had_entry:
		SoundManager._music_manifest[TRACK] = _saved_entry
	else:
		SoundManager._music_manifest.erase(TRACK)
	SoundManager._music_cache.erase(TRACK)


func _scene(id: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
	assert_true(parsed is Dictionary, "%s parses" % id)
	return parsed if parsed is Dictionary else {}


func _index_of(steps: Array, type: String) -> int:
	for i in steps.size():
		if str((steps[i] as Dictionary).get("type", "")) == type:
			return i
	return -1


func _director(absent: bool = false) -> Node:
	var d: Node = AbsentDirector.new() if absent else load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	d._music_stopped_by_step = false
	d._pre_cutscene_music = {}
	return d


func test_each_snary_scene_cues_the_theme_before_anyone_speaks() -> void:
	for id in SCENES:
		var steps: Array = _scene(id).get("steps", [])
		var cue := -1
		for i in steps.size():
			var s: Dictionary = steps[i]
			if str(s.get("type", "")) == "play_music" and str(s.get("track", "")) == TRACK:
				cue = i
				break
		assert_gt(cue, -1, "%s cues %s" % [id, TRACK])
		assert_lt(cue, _index_of(steps, "dialogue"), "%s: the theme starts before the first spoken line" % id)


func test_a_snary_scene_hands_the_world_bed_back() -> void:
	## A keep_music scene is never faded or restored, and a stop_music would leave its own silence standing: either breaks the "prior BGM comes back" contract.
	for id in SCENES:
		var scene := _scene(id)
		assert_false(bool(scene.get("keep_music", false)), "%s fades the bed and restores it at the end" % id)
		assert_eq(_index_of(scene.get("steps", []), "stop_music"), -1, "%s has no stop_music of its own" % id)
		assert_false(scene.has("music_after"), "%s names no replacement area bed" % id)


func test_the_theme_is_cued_only_in_the_scenes_this_lane_wired() -> void:
	var dir := DirAccess.open("res://data/cutscenes")
	var cued: Array = []
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var scene: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s" % f))
		if not (scene is Dictionary):
			continue
		for s in (scene as Dictionary).get("steps", []):
			if s is Dictionary and str(s.get("track", "")) == TRACK:
				cued.append(f.get_basename())
	cued.sort()
	var want: Array = SCENES.duplicate()
	want.sort()
	assert_eq(cued, want, "theme_snary is cued in exactly the scenes this lane wired; a new cue is a story decision")


func test_a_cue_wired_ahead_of_the_manifest_keeps_the_world_bed() -> void:
	SoundManager._music_manifest.erase(TRACK)
	var d := _director()
	d._pre_cutscene_music = {"track": "title", "area": "", "playing": true}  # what play_cutscene captured before the entry fade
	d._step_play_music({"type": "play_music", "track": TRACK})
	assert_true(SoundManager._music_playing, "the world bed is back instead of dead air")
	assert_eq(SoundManager._current_music, "title", "and it is the bed that was playing")


func test_a_cue_whose_file_did_not_ship_keeps_the_world_bed() -> void:
	SoundManager._music_manifest[TRACK] = {"file": "assets/audio/music/theme_snary.ogg"}
	var d := _director(true)
	d._pre_cutscene_music = {"track": "title", "area": "", "playing": true}
	d._step_play_music({"type": "play_music", "track": TRACK})
	assert_eq(SoundManager._current_music, "title", "an absent OGG never replaces the bed with silence")
	assert_true(SoundManager._music_playing)


func test_a_cue_with_the_theme_in_the_build_plays_it() -> void:
	## Stand-in: the manifest id points at a shipped bed's file, so this proves the step reaches play_music under THIS id. The real file arrives with lane/music-snary-theme.
	var stand_in: Variant = SoundManager._music_manifest.get(STAND_IN_BED)
	assert_true(stand_in is Dictionary, "CONTROL: %s is a manifest bed" % STAND_IN_BED)
	SoundManager._music_manifest[TRACK] = stand_in
	var d := _director()
	d._pre_cutscene_music = {"track": "title", "area": "", "playing": true}
	d._step_play_music({"type": "play_music", "track": TRACK})
	assert_eq(SoundManager._current_music, TRACK, "the Snary cue plays when its track is in the build")
	assert_true(SoundManager._music_playing)


func test_an_authored_stop_still_beats_the_fallback() -> void:
	SoundManager._music_manifest.erase(TRACK)
	var d := _director()
	d._pre_cutscene_music = {"track": "title", "area": "", "playing": true}
	d._step_stop_music({"type": "stop_music"})
	d._step_play_music({"type": "play_music", "track": TRACK})
	assert_false(SoundManager._music_playing, "a scene that asked for silence first keeps it")
