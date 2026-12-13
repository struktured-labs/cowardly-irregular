extends GutTest

## The Voice bus + Voice Volume (cowir-music, ported from lane/music-hero-voice c2b17b5b5 onto Voiced Dialogue).
## Speech rides its own bus to Master: Voice Volume reaches every spoken line, the music chain (MusicNight ->
## MusicDuck) never touches a voice, and the dialogue duck still lowers the MUSIC under a voiced line.
## No committed asset is needed: the voiced line is a stub entry whose stream is a test tone made in memory.

const STUB_KEY := "hero_line_mage_9999"
const STUB_SPEAKER := "Mage"
const STUB_LINE := "Test tone, not a line anyone wrote: the Mage clears his throat."
const MISSING_KEY := "hero_line_cleric_9998"
const MISSING_LINE := "Test entry whose clip is missing on disk."

var _saved_wedged: bool = false
var _saved_voiced: bool = false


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
	_saved_voiced = GameState.voiced_dialogue_enabled
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	SoundManager.duck_music_for_dialogue(false)
	SoundManager._load_sfx_manifest()
	SoundManager._sfx_manifest[STUB_KEY] = {"file": "assets/audio/sfx/%s.ogg" % STUB_KEY, "speaker": STUB_SPEAKER, "line": STUB_LINE}
	SoundManager._sfx_stream_cache[STUB_KEY] = _tone(1.5)
	## A clip that failed to load is cached as null: the state a missing file leaves, without the engine's load error.
	SoundManager._sfx_manifest[MISSING_KEY] = {"file": "assets/audio/sfx/%s.ogg" % MISSING_KEY, "speaker": "Cleric", "line": MISSING_LINE}
	SoundManager._sfx_stream_cache[MISSING_KEY] = null


func after_each() -> void:
	SoundManager.stop_voiced_line()
	SoundManager.duck_music_for_dialogue(false)
	for k in [STUB_KEY, MISSING_KEY]:
		SoundManager._sfx_manifest.erase(k)
		SoundManager._sfx_stream_cache.erase(k)
		SoundManager._sfx_cooldowns.erase(k)
	GameState.voiced_dialogue_enabled = _saved_voiced
	SoundManager._audio_mixer_wedged = _saved_wedged


func test_the_voice_bus_exists_and_goes_straight_to_master() -> void:
	var idx := AudioServer.get_bus_index(SoundManager.VOICE_BUS)
	assert_ne(idx, -1, "SoundManager must create the Voice bus")
	assert_eq(AudioServer.get_bus_send(idx), &"Master", "speech must not pass through MusicNight/MusicDuck or SFX")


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


func test_the_voice_slider_does_not_move_sfx_or_music() -> void:
	var sfx := AudioServer.get_bus_index(SoundManager.SFX_BUS)
	var duck := AudioServer.get_bus_index(SoundManager.MUSIC_DUCK_BUS)
	var sfx_db := AudioServer.get_bus_volume_db(sfx)
	var duck_db := AudioServer.get_bus_volume_db(duck) if duck != -1 else 0.0
	SoundManager.set_voice_volume(0.0)
	assert_eq(AudioServer.get_bus_volume_db(sfx), sfx_db, "Voice Volume must not touch SFX")
	if duck != -1:
		assert_eq(AudioServer.get_bus_volume_db(duck), duck_db, "Voice Volume must not touch the music chain")
	SoundManager.set_voice_volume(1.0)


func test_a_voiced_hero_line_plays_on_the_voice_bus_and_ducks_only_the_music() -> void:
	GameState.voiced_dialogue_enabled = true
	var sec := SoundManager.play_dialogue_box_line(STUB_SPEAKER, STUB_LINE, self)
	assert_almost_eq(sec, 1.5, 0.05, "the clip reports its length")
	assert_true(SoundManager.is_voiced_line_playing())
	assert_eq(str(SoundManager._line_player.bus), SoundManager.VOICE_BUS)
	assert_true(SoundManager.is_music_ducked_for_dialogue(), "the music ducks under the voice (slot 0)")
	SoundManager.stop_voiced_line(self)
	assert_false(SoundManager.is_voiced_line_playing(), "advance/skip stops the line")
	assert_false(SoundManager.is_music_ducked_for_dialogue(), "and hands the music back")


func test_voiced_dialogue_off_keeps_the_hero_silent() -> void:
	GameState.voiced_dialogue_enabled = false
	assert_eq(SoundManager.play_dialogue_box_line(STUB_SPEAKER, STUB_LINE, self), 0.0)
	assert_false(SoundManager.is_voiced_line_playing())
	assert_false(SoundManager.is_music_ducked_for_dialogue())


func test_a_missing_clip_is_a_silent_no_op() -> void:
	GameState.voiced_dialogue_enabled = true
	assert_eq(SoundManager.voiced_line_clip("Cleric", MISSING_LINE), MISSING_KEY, "PREMISE: the entry exists")
	assert_eq(SoundManager.play_dialogue_box_line("Cleric", MISSING_LINE, self), 0.0, "a missing file plays nothing")
	assert_false(SoundManager.is_voiced_line_playing())
	assert_false(SoundManager.is_music_ducked_for_dialogue(), "and ducks nothing")
	assert_eq(SoundManager.play_dialogue_box_line("Fighter", "No entry exists for this test line at all.", self), 0.0)
	assert_false(SoundManager.is_voiced_line_playing())


func test_voice_volume_persists_and_the_menu_offers_it() -> void:
	assert_true(FileAccess.get_file_as_string("res://src/meta/GameState.gd").contains("var voice_volume: int = 100"), "Voice Volume ships at 100")
	var save_src := FileAccess.get_file_as_string("res://src/save/SaveSystem.gd")
	assert_true(save_src.contains("settings[\"voice_volume\"] = GameState.voice_volume"), "voice_volume must be saved")
	assert_true(save_src.contains("SoundManager.set_voice_volume(GameState.voice_volume / 100.0)"), "and applied on load")
	var menu_src := FileAccess.get_file_as_string("res://src/ui/SettingsMenu.gd")
	assert_true(menu_src.contains("\"id\": \"voice_volume\""), "Settings must offer Voice Volume")
	assert_true(menu_src.contains("\"id\": \"voiced_dialogue\""), "cowir-main's Voiced Dialogue toggle stays")
