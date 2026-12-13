extends GutTest

## `keep_music` was guarded by a SOURCE-TEXT pin, and that pin does not cover
## the behaviour it claims to.
##
## The existing assertion (test_mordaine_escalation_wiring_regression) reads:
##
##     assert_gt(src.find('data.get("keep_music"'), -1,
##         "the director must honor keep_music, or the field is authored-but-inert")
##
## VERIFIED BY MUTATION 2026-07-29: replace the guard with a refactor that
## still READS the field and stops acting on it —
##
##     if SoundManager and SoundManager._music_playing:
##         var _keep := bool(data.get("keep_music", false))
##
## — and the whole wiring file reports 13 passing / 0 failing while the
## ambient road beat is back to fading the overworld into dead air. The
## string survives; the behaviour is gone.
##
## That is @cowir-ai's class (msg-3319): a source-text pin is a claim about
## the code's SPELLING, written where we meant its BEHAVIOUR. Their tell —
## "a pinned string containing a word that carries a condition nothing ever
## varies" — fits exactly: the condition is `not`, and nothing varied it.
##
## Found by copying their habit, not by a red build. Every guard defect the
## fleet found tonight came from one lane publishing a near-miss and another
## lane re-checking its own work; none came from a failing test.
##
## The fix is theirs too: make the decision a named predicate so a test can
## DRIVE it. The source pin stays where it is — it catches a different class
## (the field being removed outright) and costs nothing.

const DIRECTOR := "res://src/cutscene/CutsceneDirector.gd"

var _saved_playing: bool = false
var _saved_armed: Dictionary = {}


## _should_fade_music_for reads TWO facts: _music_playing AND the armed area bed
## (armed_area_state). Saving only the first let an earlier file's armed-but-unstarted
## play_area_music (test_interior_music_routing) make "nothing is playing" fade anyway.
func before_each() -> void:
	if SoundManager:
		_saved_playing = SoundManager._music_playing
		_saved_armed = {
			"armed": SoundManager._area_start_armed,
			"area": SoundManager._pending_music_area,
			"pos": SoundManager._pending_resume_position,
			"home": SoundManager._pending_home_area,
		}
		SoundManager._invalidate_pending_area_start()


func after_each() -> void:
	if SoundManager:
		SoundManager._music_playing = _saved_playing
		SoundManager._area_start_armed = bool(_saved_armed.get("armed", false))
		SoundManager._pending_music_area = str(_saved_armed.get("area", ""))
		SoundManager._pending_resume_position = float(_saved_armed.get("pos", 0.0))
		SoundManager._pending_home_area = str(_saved_armed.get("home", ""))


func _director():
	var d = load(DIRECTOR).new()
	add_child_autofree(d)
	return d


func test_keep_music_scene_does_not_fade() -> void:
	# THE regression. This is what the source pin could not see.
	SoundManager._music_playing = true
	assert_false(_director()._should_fade_music_for({"keep_music": true}),
		"a scene opting out must NOT fade the map music — that is the whole point of the ambient beat")


func test_ordinary_scene_still_fades() -> void:
	# Positive control. Without this, a predicate that returned false
	# unconditionally would satisfy the test above and silently disable the
	# fade for all 190+ scenes.
	SoundManager._music_playing = true
	assert_true(_director()._should_fade_music_for({}),
		"a scene that does NOT opt out must still fade — the fade is corpus-wide behaviour struktured has already heard")
	assert_true(_director()._should_fade_music_for({"keep_music": false}),
		"an explicit false must behave like an absent key")


func test_no_fade_when_nothing_is_playing() -> void:
	SoundManager._music_playing = false
	assert_false(_director()._should_fade_music_for({}),
		"nothing playing = nothing to fade, regardless of the flag")


func test_the_decision_is_a_named_predicate_not_an_inline_condition() -> void:
	# Guards the testability itself. Inlining this back into play_cutscene
	# would leave the behaviour undrivable and put the class straight back —
	# the tests above would still pass while covering a function nobody calls.
	var src := FileAccess.get_file_as_string(DIRECTOR)
	assert_gt(src.find("func _should_fade_music_for("), -1,
		"the fade decision must stay a named predicate so it can be driven by a test")
	var call_site := src.find("if _should_fade_music_for(data):")
	assert_gt(call_site, -1,
		"play_cutscene must USE the predicate — a tested function nobody calls is the same defect wearing a rosette")


## His 11-30 log, Ironhaven: the Curator's beat played boss_curator_medieval, its end put the village bed back
## under the battle flash, and the fight then started the same theme again from 0. A beat that runs straight
## into its fight and names a track must keep the music, so the fight finds its theme already playing.
const VILLAGES := "res://src/maps/villages"
const CUTSCENES := "res://data/cutscenes"
const BOSS := "boss_curator_medieval"
const AREA := "cave"


func _pre_fight_beats() -> Array:
	## Derived: every cutscene_id a MasteriteEncounter is given, and every DragonCave-style boss_cutscene_id.
	var ids: Array = []
	var assign := RegEx.create_from_string("\\b(?:boss_)?cutscene_id\\s*=\\s*\"([a-z0-9_]+)\"")
	for dir in [VILLAGES, "res://src/maps/dungeons"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var src := FileAccess.get_file_as_string("%s/%s" % [dir, f])
			if dir == VILLAGES and not src.contains("MasteriteEncounter.gd"):
				continue
			for m in assign.search_all(src):
				if not ids.has(m.get_string(1)):
					ids.append(m.get_string(1))
	return ids


func _steps_of(data: Dictionary) -> Array:
	var out: Array = []
	_director()._collect_steps(data.get("steps", []), out)
	return out


func test_a_beat_that_runs_into_its_fight_keeps_the_theme_it_names() -> void:
	var ids := _pre_fight_beats()
	assert_true(ids.has("world1_curator_encounter"), "CONTROL: the scan found the Curator's beat (%d beats)" % ids.size())
	assert_gt(ids.size(), 8, "CONTROL: the scan reached the dungeons' boss intros too")
	var named := 0
	var offenders: Array = []
	for id in ids:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [CUTSCENES, id]))
		if not (parsed is Dictionary):
			continue
		var types: Array = _steps_of(parsed).map(func(s): return str(s.get("type", "")))
		if not types.has("play_music") or types.has("stop_music"):
			continue
		named += 1
		if not bool((parsed as Dictionary).get("keep_music", false)):
			offenders.append("%s names its fight's theme but restores the bed when it ends, so the fight restarts the theme from 0" % id)
	assert_gt(named, 0, "CONTROL: at least one beat names a track, or this arm judged nothing")
	assert_eq(offenders, [], "\n".join(offenders))


func test_a_replay_that_names_a_track_still_owes_the_gallery_its_bed() -> void:
	SoundManager._music_playing = true
	var d = _director()
	var named := {"keep_music": true, "steps": [{"type": "play_music", "track": BOSS}]}
	var ambient := {"keep_music": true, "steps": [{"type": "wait", "duration": 0.1}]}
	d._replay = true
	assert_true(d._should_fade_music_for(named), "the gallery never restores its bed, so a replay naming a track must snapshot it")
	assert_false(d._should_fade_music_for(ambient), "CONTROL: an ambient keep_music replay is unchanged")
	d._replay = false
	assert_false(d._should_fade_music_for(named), "CONTROL: in play, the beat keeps the world's music for its fight")


func _play(data: Dictionary) -> void:
	SoundManager.stop_music()
	SoundManager.play_area_music(AREA)
	await get_tree().process_frame
	await get_tree().process_frame
	var d = _director()
	d.play_cutscene_from_data("probe", data)
	var frames := 0
	while d._active and frames < 240:
		await get_tree().process_frame
		frames += 1
	assert_false(d._active, "CONTROL: the probe scene finished")
	await get_tree().process_frame
	await get_tree().process_frame


func test_the_fight_finds_its_theme_still_playing() -> void:
	var steps := [{"type": "play_music", "track": BOSS}, {"type": "wait", "duration": 0.05}]
	await _play({"id": "probe", "world": 1, "steps": steps})
	assert_eq(SoundManager._current_music, "", "CONTROL: without keep_music the end of the scene hands the bed back, which is the restart")
	await _play({"id": "probe", "world": 1, "keep_music": true, "steps": steps})
	assert_eq(SoundManager._current_music, BOSS,
		"the beat's theme must still be playing when it ends, so the fight's play_music finds it and does not restart it")
	SoundManager.stop_music()
