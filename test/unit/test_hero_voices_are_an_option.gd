extends GutTest

## Hero voice acting, as an option (struktured 2026-11-29: voice acting for the heroes' text dialogue, "at least as an
## option"). Built on the path the bosses already use: a recorded line is a manifest entry carrying `speaker` + `line`,
## found by SoundManager.voiced_line_clip from what the panel shows, played on _line_player with the slot-0 dialogue
## duck. This file guards what is NEW: the Voice bus + Voice Volume, the Hero Voices toggle (off by default), and the
## silent no-op for a hero line whose clip is missing.
##
## ⛔ NO COMMITTED VOICE ASSET. Hero rendering is on hold until struktured confirms scope, so every recorded hero line
## here is a STUB: a manifest entry injected for the test, its stream a test tone generated in memory and seeded into
## SoundManager's stream cache (the cache is consulted before load(), so nothing is read from disk).

const STUB_KEY := "hero_line_mage_9999"
const STUB_MISSING_KEY := "hero_line_cleric_9998"
const STUB_SPEAKER := "Mage"
const STUB_LINE := "Test tone, not a line anyone wrote: the Mage clears his throat."
const MISSING_SPEAKER := "Cleric"
const MISSING_LINE := "Test entry whose clip is missing on disk."
const UNRECORDED_LINE := "No manifest entry exists for this test line at all."

var _saved_wedged: bool = false
var _saved_hero: bool = false


func _tone(seconds: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(sin(TAU * 440.0 * i / rate) * 3000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	return s


func before_each() -> void:
	_saved_wedged = SoundManager._audio_mixer_wedged
	_saved_hero = SoundManager.hero_voices_enabled
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	SoundManager.duck_music_for_dialogue(false)
	SoundManager._load_sfx_manifest()
	SoundManager._sfx_manifest[STUB_KEY] = {"file": "assets/audio/sfx/%s.ogg" % STUB_KEY, "speaker": STUB_SPEAKER, "line": STUB_LINE}
	SoundManager._sfx_stream_cache[STUB_KEY] = _tone(1.5)
	## A clip that failed to load is cached as null; that is the state a missing file leaves, without the load error.
	SoundManager._sfx_manifest[STUB_MISSING_KEY] = {"file": "assets/audio/sfx/%s.ogg" % STUB_MISSING_KEY, "speaker": MISSING_SPEAKER, "line": MISSING_LINE}
	SoundManager._sfx_stream_cache[STUB_MISSING_KEY] = null
	SoundManager._sfx_cooldowns.erase(STUB_KEY)


func after_each() -> void:
	SoundManager.stop_voiced_line()
	SoundManager.duck_music_for_dialogue(false)
	for k in [STUB_KEY, STUB_MISSING_KEY]:
		SoundManager._sfx_manifest.erase(k)
		SoundManager._sfx_stream_cache.erase(k)
		SoundManager._sfx_cooldowns.erase(k)
	SoundManager.hero_voices_enabled = _saved_hero
	SoundManager._audio_mixer_wedged = _saved_wedged


func _boss_line() -> Array:
	for key in SoundManager._sfx_manifest:
		if str(key).begins_with("boss_line_"):
			var e: Dictionary = SoundManager._sfx_manifest[key]
			return [str(e["speaker"]), str(e["line"])]
	return ["", ""]


func test_the_voice_bus_exists_and_reaches_master() -> void:
	var idx := AudioServer.get_bus_index(SoundManager.VOICE_BUS)
	assert_ne(idx, -1, "SoundManager must create the Voice bus")
	assert_eq(AudioServer.get_bus_send(idx), &"Master", "Voice is its own slider, not a sub-mix of SFX")


func test_every_spoken_line_player_is_on_the_voice_bus() -> void:
	assert_eq(str(SoundManager._voice_player.bus), SoundManager.VOICE_BUS, "battle quips are speech")
	assert_eq(str(SoundManager._line_player.bus), SoundManager.VOICE_BUS, "recorded and live dialogue lines are speech")


func test_the_voice_volume_moves_the_bus_and_zero_mutes_it() -> void:
	var idx := AudioServer.get_bus_index(SoundManager.VOICE_BUS)
	var restore := AudioServer.get_bus_volume_db(idx)
	var was_muted := AudioServer.is_bus_mute(idx)
	SoundManager.set_voice_volume(1.0)
	var loud := AudioServer.get_bus_volume_db(idx)
	SoundManager.set_voice_volume(0.25)
	assert_lt(AudioServer.get_bus_volume_db(idx), loud, "lowering Voice Volume must lower the Voice bus")
	assert_false(AudioServer.is_bus_mute(idx))
	SoundManager.set_voice_volume(0.0)
	assert_true(AudioServer.is_bus_mute(idx), "Voice Volume at zero must be silent")
	AudioServer.set_bus_volume_db(idx, restore)
	AudioServer.set_bus_mute(idx, was_muted)


func test_hero_voices_ship_off() -> void:
	## Source, not the live autoload value: a loaded settings.json may have switched the running game's option on.
	assert_true(FileAccess.get_file_as_string("res://src/meta/GameState.gd").contains("var hero_voices_enabled: bool = false"),
		"Hero Voices must ship OFF")
	assert_true(FileAccess.get_file_as_string("res://src/audio/SoundManager.gd").contains("var hero_voices_enabled: bool = false"),
		"SoundManager's gate must start OFF")


func test_a_hero_is_recognised_by_job_name_any_case_and_others_are_not() -> void:
	for s in ["Mage", "fighter", " Cleric ", "ROGUE", "Bard"]:
		assert_true(SoundManager.is_hero_speaker(s), "%s is a party job" % s)
	for s in ["Cave Rat King", "Mordaine", "Elder Theron", "", "???"]:
		assert_false(SoundManager.is_hero_speaker(s), "%s is not a hero" % s)


func test_a_hero_line_key_is_found_by_speaker_and_text() -> void:
	assert_eq(SoundManager.voiced_line_clip(STUB_SPEAKER, STUB_LINE), STUB_KEY, "the hero_line_ entry is reached the way boss lines are")
	assert_eq(SoundManager.voiced_line_clip(STUB_SPEAKER, "  " + STUB_LINE + " "), STUB_KEY, "whitespace the panel adds does not matter")
	assert_eq(SoundManager.voiced_line_clip("Rogue", STUB_LINE), "", "another speaker saying the same words is not this clip")


func test_with_hero_voices_off_a_recorded_hero_line_keeps_its_blips() -> void:
	SoundManager.hero_voices_enabled = false
	assert_eq(SoundManager.play_voiced_line(STUB_SPEAKER, STUB_LINE, self), 0.0, "off means no audio: the panel types with blips")
	assert_false(SoundManager.is_voiced_line_playing())
	assert_false(SoundManager.is_music_ducked_for_dialogue(), "an unplayed line must not duck the music")


func test_with_hero_voices_on_the_hero_speaks_and_the_music_ducks() -> void:
	SoundManager.hero_voices_enabled = true
	var sec := SoundManager.play_voiced_line(STUB_SPEAKER, STUB_LINE, self)
	assert_almost_eq(sec, 1.5, 0.05, "the clip reports its length so the panel suppresses blips")
	assert_true(SoundManager.is_voiced_line_playing())
	assert_eq(SoundManager._line_player.stream, SoundManager._sfx_stream_cache[STUB_KEY], "it plays the hero's clip on the line player")
	assert_true(SoundManager.is_music_ducked_for_dialogue(), "a spoken line ducks the music (slot 0)")


func test_advance_or_skip_stops_the_line_and_hands_the_music_back() -> void:
	SoundManager.hero_voices_enabled = true
	SoundManager.play_voiced_line(STUB_SPEAKER, STUB_LINE, self)
	assert_true(SoundManager.is_voiced_line_playing(), "PREMISE: the line is playing")
	var other := Node.new()
	SoundManager.stop_voiced_line(other)
	other.free()
	assert_true(SoundManager.is_voiced_line_playing(), "another panel advancing must not cut this one")
	SoundManager.stop_voiced_line(self)
	assert_false(SoundManager.is_voiced_line_playing(), "this panel advancing stops its line")
	assert_false(SoundManager.is_music_ducked_for_dialogue())


func test_the_cutscene_panel_stops_the_line_on_advance_and_on_close() -> void:
	var src := FileAccess.get_file_as_string("res://src/cutscene/CutsceneDialogue.gd")
	var stop_then_play := "SoundManager.stop_voiced_line(self)\n\t\t_line_voice_sec = SoundManager.play_voiced_line("
	assert_true(src.contains(stop_then_play), "each new line stops the previous recording before playing its own")
	var finish := src.substr(src.find("func _finish_dialogue()"), 400)
	assert_true(finish.contains("SoundManager.stop_voiced_line(self)"), "skipping/closing the conversation stops the line")


func test_a_hero_line_with_a_missing_clip_is_a_silent_no_op() -> void:
	SoundManager.hero_voices_enabled = true
	assert_eq(SoundManager.voiced_line_clip(MISSING_SPEAKER, MISSING_LINE), STUB_MISSING_KEY, "PREMISE: the entry exists")
	assert_eq(SoundManager.play_voiced_line(MISSING_SPEAKER, MISSING_LINE, self), 0.0, "a missing file plays nothing")
	assert_false(SoundManager.is_voiced_line_playing())
	assert_false(SoundManager.is_music_ducked_for_dialogue(), "and ducks nothing")


func test_a_hero_line_with_no_entry_is_a_silent_no_op() -> void:
	SoundManager.hero_voices_enabled = true
	assert_eq(SoundManager.play_voiced_line("Fighter", UNRECORDED_LINE, self), 0.0)
	assert_false(SoundManager.is_voiced_line_playing())
	assert_false(SoundManager.is_music_ducked_for_dialogue())


func test_a_boss_line_is_not_gated_by_hero_voices() -> void:
	SoundManager.hero_voices_enabled = false
	var b := _boss_line()
	assert_ne(b[0], "", "PREMISE: the manifest carries boss lines")
	assert_gt(SoundManager.play_voiced_line(b[0], b[1], self), 0.0, "bosses spoke before this option and still do")


func test_turning_hero_voices_off_mid_line_silences_the_hero() -> void:
	SoundManager.hero_voices_enabled = true
	SoundManager.play_voiced_line(STUB_SPEAKER, STUB_LINE, self)
	assert_true(SoundManager.is_voiced_line_playing(), "PREMISE: the line is playing")
	SoundManager.set_hero_voices_enabled(false)
	assert_false(SoundManager.is_voiced_line_playing(), "switching the option off stops the hero now")
	assert_false(SoundManager.is_music_ducked_for_dialogue())


func test_turning_hero_voices_off_leaves_a_boss_speaking() -> void:
	var b := _boss_line()
	SoundManager.play_voiced_line(b[0], b[1], self)
	assert_true(SoundManager.is_voiced_line_playing(), "PREMISE: the boss line is playing")
	SoundManager.set_hero_voices_enabled(false)
	assert_true(SoundManager.is_voiced_line_playing(), "the hero toggle must not cut a boss")


func test_the_settings_persist_and_the_menu_offers_them() -> void:
	var save_src := FileAccess.get_file_as_string("res://src/save/SaveSystem.gd")
	for k in ["voice_volume", "hero_voices_enabled"]:
		assert_true(save_src.contains("settings[\"%s\"] = GameState.%s" % [k, k]), "%s must be saved" % k)
		assert_true(save_src.contains("settings.has(\"%s\")" % k), "%s must be loaded" % k)
	var menu_src := FileAccess.get_file_as_string("res://src/ui/SettingsMenu.gd")
	assert_true(menu_src.contains("\"id\": \"voice_volume\""), "Settings must offer Voice Volume")
	assert_true(menu_src.contains("\"id\": \"hero_voices_enabled\""), "Settings must offer Hero Voices")
