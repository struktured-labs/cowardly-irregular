extends GutTest

## Rat King lines that include a squeak were baked as TTS of the English word
## "squeak". The displayed text keeps the word; the voice path plays
## rat_king_squeak and speaks only the remaining words.

const SPEAKER := "Cave Rat King"
const SQUEAK_LINE := "SQUEAK."
const SQUEAK_BARK := "Squeeeak!"
const INTRO_LINE := "SQUEAK! (How DARE you mock the royal lineage!)"
const PETITION_LINE := "Petition denied. Permanently. Squeak."
const ROTATE_LINE := "Round and round the throne we go. Squeak."
const CHEESE_IT := "Cheese it!"
const MIXED_BARK := "Squeak! Mine!"

var _saved_wedged: bool = false


func before_each() -> void:
	_saved_wedged = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	SoundManager.last_vocal_sfx_key = ""
	SoundManager.last_vocal_sfx_at = ""
	SoundManager.stop_voiced_line()
	SoundManager.stop_voice()


func after_each() -> void:
	SoundManager.stop_voiced_line()
	SoundManager.stop_voice()
	SoundManager._audio_mixer_wedged = _saved_wedged


func _stream_path() -> String:
	if SoundManager._line_player == null or SoundManager._line_player.stream == null:
		return ""
	return str(SoundManager._line_player.stream.resource_path)


func test_a_pure_squeak_is_classified_as_the_rat_sfx() -> void:
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("SQUEAK."), "rat_king_squeak")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("Squeeeak!"), "rat_king_squeak")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("*squeak*"), "rat_king_squeak")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("SQUEAK SQUEAK!"), "rat_king_squeak")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("Squeak?!"), "rat_king_squeak")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("'SQUEAK.'"), "rat_king_squeak")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("Cave Rat King: SQUEAK."), "rat_king_squeak")
	assert_eq(DialoguePrompts.tts_text("SQUEAK."), "")
	assert_eq(DialoguePrompts.tts_text("Squeeeak!"), "")


func test_an_intro_line_keeps_its_words_and_strips_the_squeak() -> void:
	var plan: Dictionary = DialoguePrompts.vocal_sfx_plan(INTRO_LINE)
	assert_eq(str(plan.get("sfx", "")), "rat_king_squeak")
	assert_eq(str(plan.get("sfx_at", "")), "start")
	assert_eq(str(plan.get("spoken", "")), "How DARE you mock the royal lineage!")
	assert_eq(DialoguePrompts.tts_text(INTRO_LINE), "How DARE you mock the royal lineage!")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx(INTRO_LINE), "",
		"an intro line with real words is not a pure-squeak line")


func test_petition_denied_strips_the_trailing_squeak() -> void:
	var plan: Dictionary = DialoguePrompts.vocal_sfx_plan(PETITION_LINE)
	assert_eq(str(plan.get("sfx", "")), "rat_king_squeak")
	assert_eq(str(plan.get("sfx_at", "")), "end")
	assert_eq(str(plan.get("spoken", "")), "Petition denied. Permanently.")
	assert_eq(DialoguePrompts.tts_text("Cave Rat King: 'Petition denied. Permanently. Squeak.'"),
		"Petition denied. Permanently.")


func test_the_rotate_aggro_taunt_strips_the_trailing_squeak() -> void:
	var plan: Dictionary = DialoguePrompts.vocal_sfx_plan(ROTATE_LINE)
	assert_eq(str(plan.get("sfx", "")), "rat_king_squeak")
	assert_eq(str(plan.get("sfx_at", "")), "end")
	assert_eq(str(plan.get("spoken", "")), "Round and round the throne we go.")
	assert_eq(DialoguePrompts.tts_text("Cave Rat King: 'Round and round the throne we go. Squeak.'"),
		"Round and round the throne we go.")


func test_a_spoken_line_without_a_squeak_is_unchanged() -> void:
	assert_eq(DialoguePrompts.tts_text("Cheese it!"), "Cheese it!")
	assert_eq(DialoguePrompts.nonverbal_vocal_sfx("Cheese it!"), "")
	assert_eq(DialoguePrompts.vocal_sfx_plan("Cheese it!").get("sfx_at"), "none")
	assert_eq(DialoguePrompts.tts_text("Hiss!"), "Hiss!",
		"no hiss SFX is authored yet, so a hiss stays off this route")
	assert_eq(DialoguePrompts.tts_text(""), "")


func test_the_baked_squeak_clip_still_resolves_by_speaker_and_line() -> void:
	assert_eq(SoundManager.voiced_line_clip(SPEAKER, SQUEAK_LINE), "boss_line_cave_rat_king_09",
		"the lookup must still reach the baked key, so the orphan audit keeps working")
	assert_eq(SoundManager.voiced_line_clip(SPEAKER, SQUEAK_BARK), "boss_line_cave_rat_king_bark_windup_2")
	assert_eq(SoundManager.voiced_line_clip(SPEAKER, INTRO_LINE), "boss_line_cave_rat_king_00")
	assert_eq(SoundManager.voiced_line_clip(SPEAKER, PETITION_LINE), "boss_line_cave_rat_king_21")
	assert_eq(SoundManager.voiced_line_clip(SPEAKER, ROTATE_LINE), "boss_line_cave_rat_king_35")


func test_playing_a_pure_squeak_routes_to_the_sfx_not_the_tts_clip() -> void:
	assert_true(SoundManager._sfx_manifest.has("rat_king_squeak"),
		"CONTROL: rat_king_squeak must be in the manifest")
	var sec: float = SoundManager.play_voiced_line(SPEAKER, SQUEAK_LINE, self)
	assert_gt(sec, 0.0, "the squeak must actually play and report a length")
	assert_true(SoundManager.is_voiced_line_playing(), "the line player must be running the SFX")
	var path := _stream_path()
	assert_true(path.contains("rat_king_squeak"),
		"the playing stream must be the squeak SFX, got %s" % path)
	assert_false(path.contains("boss_line_cave_rat_king_09"),
		"the TTS clip that says the word 'squeak' must not play, got %s" % path)
	assert_eq(SoundManager.last_vocal_sfx_key, "rat_king_squeak")
	assert_eq(SoundManager.last_vocal_sfx_at, "only")
	SoundManager.stop_voiced_line(self)


func test_the_windup_squeak_bark_also_routes_to_the_sfx() -> void:
	var sec: float = SoundManager.play_voiced_line(SPEAKER, SQUEAK_BARK, self)
	assert_gt(sec, 0.0, "Squeeeak! must play as the SFX")
	var path := _stream_path()
	assert_true(path.contains("rat_king_squeak"),
		"the windup bark must use the squeak SFX, got %s" % path)
	assert_false(path.contains("boss_line_cave_rat_king_bark_windup_2"),
		"the TTS 'Squeeeak!' clip must not play, got %s" % path)
	SoundManager.stop_voiced_line(self)


func test_an_intro_line_plays_the_squeak_sfx_and_keeps_its_voice() -> void:
	var sec: float = SoundManager.play_voiced_line(SPEAKER, INTRO_LINE, self)
	assert_gt(sec, 0.0, "the intro line must still have voice")
	assert_eq(SoundManager.last_vocal_sfx_key, "rat_king_squeak")
	assert_eq(SoundManager.last_vocal_sfx_at, "start")
	var path := _stream_path()
	assert_true(path.contains("boss_line_cave_rat_king_00"),
		"the intro's remaining words must still play from the recorded clip, got %s" % path)
	assert_false(path.contains("rat_king_squeak"),
		"the line player holds the spoken remainder, not the SFX, got %s" % path)
	SoundManager.stop_voiced_line(self)


func test_petition_denied_plays_the_squeak_sfx_after_the_words() -> void:
	var sec: float = SoundManager.play_voiced_line(SPEAKER, PETITION_LINE, self)
	assert_gt(sec, 0.0, "Petition denied must still have voice")
	assert_eq(SoundManager.last_vocal_sfx_key, "rat_king_squeak")
	assert_eq(SoundManager.last_vocal_sfx_at, "end")
	var path := _stream_path()
	assert_true(path.contains("boss_line_cave_rat_king_21"),
		"the petition line must still play its recording, got %s" % path)
	SoundManager.stop_voiced_line(self)


func test_the_rotate_aggro_taunt_plays_the_squeak_sfx_after_the_words() -> void:
	var sec: float = SoundManager.play_voiced_line(SPEAKER, ROTATE_LINE, self)
	assert_gt(sec, 0.0, "the rotate-aggro taunt must still have voice")
	assert_eq(SoundManager.last_vocal_sfx_key, "rat_king_squeak")
	assert_eq(SoundManager.last_vocal_sfx_at, "end")
	var path := _stream_path()
	assert_true(path.contains("boss_line_cave_rat_king_35"),
		"the taunt must still play its recording, got %s" % path)
	SoundManager.stop_voiced_line(self)


func test_cheese_it_stays_a_spoken_voice_line() -> void:
	var key := SoundManager.voiced_line_clip(SPEAKER, CHEESE_IT)
	assert_ne(key, "", "CONTROL: Cheese it! must have a recording")
	var sec: float = SoundManager.play_voiced_line(SPEAKER, CHEESE_IT, self)
	assert_gt(sec, 0.0, "Cheese it! must still speak")
	assert_eq(SoundManager.last_vocal_sfx_key, "", "Cheese it! must not trigger the squeak SFX")
	var path := _stream_path()
	assert_true(path.contains("boss_line") or path.contains(key),
		"Cheese it! must play its voice clip, got %s" % path)
	assert_false(path.contains("rat_king_squeak"),
		"Cheese it! must not be replaced by the squeak SFX, got %s" % path)
	SoundManager.stop_voiced_line(self)


func test_a_mixed_squeak_bark_plays_sfx_and_keeps_its_words() -> void:
	var sec: float = SoundManager.play_voiced_line(SPEAKER, MIXED_BARK, self)
	assert_gt(sec, 0.0, "Squeak! Mine! still plays its recording")
	assert_eq(SoundManager.last_vocal_sfx_key, "rat_king_squeak")
	assert_eq(SoundManager.last_vocal_sfx_at, "start")
	var path := _stream_path()
	assert_false(path.contains("rat_king_squeak"),
		"the line player holds 'Mine!', not the SFX, got %s" % path)
	SoundManager.stop_voiced_line(self)


func test_live_tts_refuses_to_speak_the_word_squeak() -> void:
	assert_null(await VoiceService.synthesize("cave_rat_king", "SQUEAK.", 1.0),
		"live TTS must not speak a pure squeak, even if a clip is cached")
	assert_eq(DialoguePrompts.tts_text(PETITION_LINE), "Petition denied. Permanently.",
		"a mixed line's TTS input must drop the trailing squeak")
	assert_eq(DialoguePrompts.tts_text(INTRO_LINE), "How DARE you mock the royal lineage!")


func test_baked_spoken_fields_no_longer_contain_the_word_squeak() -> void:
	## After the clips are re-rendered, the manifest's spoken field is the TTS
	## remainder (or empty for a pure squeak). The displayed `line` keeps the word.
	var keys := [
		"boss_line_cave_rat_king_00",
		"boss_line_cave_rat_king_01",
		"boss_line_cave_rat_king_02",
		"boss_line_cave_rat_king_03",
		"boss_line_cave_rat_king_04",
		"boss_line_cave_rat_king_09",
		"boss_line_cave_rat_king_17",
		"boss_line_cave_rat_king_21",
		"boss_line_cave_rat_king_35",
		"boss_line_cave_rat_king_bark_low_hp_2",
		"boss_line_cave_rat_king_bark_party_wipe_1",
		"boss_line_cave_rat_king_bark_windup_0",
		"boss_line_cave_rat_king_bark_windup_2",
	]
	var still_spoken: Array = []
	for key in keys:
		assert_true(SoundManager._sfx_manifest.has(key), "CONTROL: %s must still be in the manifest" % key)
		var spoken := str((SoundManager._sfx_manifest[key] as Dictionary).get("spoken", ""))
		if "squeak" in spoken.to_lower() or "squeeeak" in spoken.to_lower():
			still_spoken.append("%s=%s" % [key, spoken])
	assert_eq(still_spoken, [], "these recordings still send the word 'squeak' to TTS: %s" % [still_spoken])
