extends GutTest

## Sound Delay helps only a player who knows the TV is late, and by how much. Twelve presses that all land the same bit behind the
## beat say both. Presses at random, presses on time and a loose hand must never bring the tip.

const SONG := "__beat_120"
const Menu := preload("res://src/ui/SettingsMenu.gd")

var _was_delay: int


func before_each() -> void:
	_was_delay = GameState.sound_delay_ms
	GameState.sound_delay_ms = 0
	MusicMechanics.enabled_override = 1
	MusicRhythm.reset_for_tests()
	MusicRhythm.tracks()[SONG] = {"bpm": 120.0, "offset_ms": 0, "beats_per_bar": 4, "downbeat_confidence": 0.1}


func after_each() -> void:
	GameState.sound_delay_ms = _was_delay
	MusicMechanics.enabled_override = -1
	MusicRhythm.reset_for_tests()


## Presses `late` ms after a beat, give or take `loose`. The answer after the last one.
func _press(times: int, late: float, loose: float) -> bool:
	var said := false
	for i in times:
		var at := 2.0 + i * 0.5 + (late + (loose if i % 2 == 0 else -loose)) / 1000.0
		MusicRhythm.set_clock_for_tests(func(): return {"stem": SONG, "position_s": at, "pitch_scale": 1.0, "length_s": 0.0})
		said = MusicRhythm.speakers_seem_late(MusicRhythm.press_offset_ms()) or said
	return said


func test_a_steady_lag_is_noticed_and_measured() -> void:
	assert_false(_press(MusicRhythm.LATE_PRESSES - 1, 150.0, 20.0), "eleven are not enough")
	assert_true(_press(1, 150.0, 20.0), "the twelfth says it")
	assert_eq(MusicRhythm.suggested_delay_ms, 150, "and by how much")
	assert_true(Menu.SOUND_DELAY_PRESETS.has(MusicRhythm.suggested_delay_ms), "a value the setting has")


func test_taking_the_advice_ends_it() -> void:
	_press(MusicRhythm.LATE_PRESSES, 150.0, 20.0)
	GameState.sound_delay_ms = MusicRhythm.suggested_delay_ms
	assert_false(_press(MusicRhythm.LATE_PRESSES, 150.0, 20.0), "with the delay set the same presses are on the beat")


func test_good_time_on_good_speakers_says_nothing() -> void:
	assert_false(_press(40, 25.0, 20.0), "a hand is always a little late")


func test_presses_at_random_say_nothing() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 943
	var said := 0
	for i in 20000:
		if MusicRhythm.speakers_seem_late(rng.randf_range(-250.0, 250.0)):
			said += 1
	assert_eq(said, 0, "a player who does not follow the music is never told their speakers are late")


func test_no_song_no_verdict() -> void:
	MusicRhythm.set_clock_for_tests(func(): return {})
	assert_false(is_finite(MusicRhythm.press_offset_ms()))
	for i in 20:
		assert_false(MusicRhythm.speakers_seem_late(MusicRhythm.press_offset_ms()))


func test_the_tip_names_the_number() -> void:
	MusicRhythm.suggested_delay_ms = 200
	var said := TutorialHints.resolve_tokens(str(TutorialHints.HINTS["late_speakers"]["body"]))
	assert_string_contains(said, "Sound Delay: try 200 ms")
	assert_false(said.contains("{"), "no raw token reaches the player")


func test_the_fight_listens() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	assert_string_contains(src, "speakers_seem_late.connect(_on_speakers_seem_late)")
	assert_string_contains(src, "TutorialHints.show(self, \"late_speakers\")")
