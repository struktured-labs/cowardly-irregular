extends GutTest
## Regression: .872 web crashed a Tesla tab right after a battle; SAMPLE playback decoded every music bed whole into tab memory.


func test_web_beds_stream() -> void:
	assert_eq(SoundManager.bed_playback_type(true), AudioServer.PLAYBACK_TYPE_STREAM)


func test_desktop_keeps_the_engine_default() -> void:
	assert_eq(SoundManager.bed_playback_type(false), AudioServer.PLAYBACK_TYPE_DEFAULT)


func after_each() -> void:
	SoundManager.apply_bed_playback(OS.has_feature("web"))


func test_every_bed_player_streams_on_web() -> void:
	SoundManager.apply_bed_playback(true)
	for p in [SoundManager._music_player, SoundManager._music_player_b, SoundManager._ambient_player]:
		assert_eq(p.playback_type, AudioServer.PLAYBACK_TYPE_STREAM, "%s streams on web" % p.name)


func test_setup_applies_the_rule() -> void:
	assert_true(FileAccess.get_file_as_string("res://src/audio/SoundManager.gd").contains('apply_bed_playback(OS.has_feature("web"))'), "player setup calls the rule")


func test_control_sfx_players_are_left_alone() -> void:
	SoundManager.apply_bed_playback(true)
	assert_eq(SoundManager._battle_player.playback_type, AudioServer.PLAYBACK_TYPE_DEFAULT, "SFX keep sample playback on web")
