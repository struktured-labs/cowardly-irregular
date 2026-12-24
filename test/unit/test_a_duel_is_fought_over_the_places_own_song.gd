extends GutTest

## The five spotlight scenes ran 370-560 words in dead air before the duel, and the map's song walked back in at full level over the quiet after it (2026-12-23).
## Now: the place's song until the duel, silence for the first lines after it, then the same song slowly up.

const DUELS := ["fighter_ch2", "cleric_ch1", "rogue_ch3", "mage_ch3", "bard_ch7"]
const BED := "title"

var _d: Node


func before_each() -> void:
	SoundManager.stop_music()
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)


func after_each() -> void:
	SoundManager.stop_music()
	SoundManager._slow_entry_until_msec = 0


func _scene(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_spotlight_%s.json" % id))


func _said(step: Dictionary) -> bool:
	return step["type"] in ["narration", "dialogue"]


func test_each_duel_has_its_song_its_silence_and_its_return() -> void:
	for id in DUELS:
		var scene := _scene(id)
		assert_true(bool(scene.get("place_music", false)), "%s keeps the place's song" % id)
		var kinds: Array = scene["steps"].map(func(s): return s["type"])
		var duel := kinds.find("battle")
		assert_gt(duel, 0, "CONTROL: %s has its duel" % id)
		assert_eq(kinds[duel + 1], "stop_music", "%s: silence straight after it" % id)
		var back := kinds.find("resume_music")
		assert_gt(back, duel, "%s: and the song returns" % id)
		assert_gt(scene["steps"].slice(duel, back).filter(_said).size(), 0, "%s: not before a line is said into the quiet" % id)
		assert_gt(scene["steps"].slice(back).filter(_said).size(), 0, "%s: with something left to say over it" % id)


func test_the_song_stays_and_is_remembered() -> void:
	SoundManager.play_music(BED)
	var data := {"place_music": true, "steps": []}
	assert_false(_d._should_fade_music_for(data), "nothing fades it")
	assert_true(_d._keeps_the_place(data))
	assert_true(_d._should_fade_music_for({"steps": []}), "CONTROL: an ordinary scene still does")


func test_stopped_and_brought_back_it_comes_up_slowly() -> void:
	SoundManager.play_music(BED)
	_d._pre_cutscene_music = _d._world_bed_snapshot()
	_d._step_stop_music({})
	await _until(func(): return not SoundManager._music_playing)
	assert_false(SoundManager._music_playing, "CONTROL: it went quiet")
	_d._step_resume_music({"fade": 30.0})
	await _until(func(): return SoundManager._music_playing)
	assert_eq(str(SoundManager._current_music), BED, "the same song")
	for i in 5:
		await get_tree().process_frame
	assert_lt(SoundManager._music_player.volume_db, SoundManager._music_base_db - 10.0, "and it is still far down on the way up")
	SoundManager.stop_music()
	SoundManager.play_music("battle_medieval")
	assert_eq(SoundManager._slow_entry_until_msec, 0, "the slow entry was for that one song only")


func test_a_rebuilt_map_does_not_break_the_silence() -> void:
	SoundManager.play_area_music("harmonia_village")
	assert_false(SoundManager.armed_area_state().is_empty(), "CONTROL: the map's song is armed, not started")
	_d._step_stop_music({})
	assert_eq(SoundManager.armed_area_state(), {}, "and does not walk in over the quiet")
	for i in 10:
		await get_tree().process_frame
	assert_false(SoundManager._music_playing)


func _until(done: Callable) -> void:
	for i in 300:
		if done.call():
			return
		await get_tree().process_frame
