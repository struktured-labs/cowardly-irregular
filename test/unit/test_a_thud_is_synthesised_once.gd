extends GutTest

## The crit and kill thud is the same samples every time, yet each hit recomputed thousands of them in GDScript (cowir-battle 37919).

const Manager := preload("res://src/audio/SoundManager.gd")
const RATE := 22050

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = Manager._thud_cache
	Manager._thud_cache = {}


func after_each() -> void:
	Manager._thud_cache = _saved


## The loop as it stood before the cache, sample for sample.
func _reference(samples: int, freq: float, dur: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(samples):
		var t = float(i) / RATE
		var f = freq * pow(0.5, t * 10)
		var envelope = pow(1.0 - (t / dur), 2)
		var sample = sin(t * f * TAU) * envelope
		out.append(Vector2(sample, sample) * 0.4)
	return out


func _frames(freq: float, dur: float) -> PackedVector2Array:
	return Manager._thud_frames(int(RATE * dur), freq, RATE, dur)


func test_the_crit_and_the_kill_sound_exactly_as_before() -> void:
	for thud in [[Manager.CRIT_THUD_FREQ, Manager.CRIT_THUD_DURATION], [Manager.DEATH_THUD_FREQ, Manager.DEATH_THUD_DURATION]]:
		var want := _reference(int(RATE * thud[1]), thud[0], thud[1])
		assert_gt(want.size(), 3000, "PREMISE: a thud is thousands of samples")
		assert_true(_frames(thud[0], thud[1]) == want, "%s Hz: the first thud differs from the old loop" % thud[0])
		assert_true(_frames(thud[0], thud[1]) == want, "%s Hz: the replayed thud differs from the old loop" % thud[0])
	assert_eq(Manager._thud_cache.size(), 2, "the crit and the kill are two thuds, not one")


func test_a_second_thud_is_replayed_not_recomputed() -> void:
	var made := _frames(Manager.CRIT_THUD_FREQ, Manager.CRIT_THUD_DURATION)
	assert_gt(made.size(), 0, "CONTROL: the first one was made")
	var key: String = Manager._thud_cache.keys()[0]
	Manager._thud_cache[key] = PackedVector2Array([Vector2.ONE])
	assert_eq(_frames(Manager.CRIT_THUD_FREQ, Manager.CRIT_THUD_DURATION).size(), 1, "the second thud must come from the cache; a full one here was recomputed")


func test_a_bending_pitch_cannot_grow_the_cache_without_end() -> void:
	for i in 40:
		assert_eq(_frames(180.0 + i, 0.1).size(), 2205, "every pitch still gets its full thud")
	assert_eq(Manager._thud_cache.size(), Manager.THUD_CACHE_LIMIT)


func test_a_crit_thud_reaches_the_player_whole() -> void:
	var empty := AudioStreamPlayer.new()
	empty.stream = AudioStreamGenerator.new()
	(empty.stream as AudioStreamGenerator).mix_rate = RATE
	add_child_autofree(empty)
	empty.play()
	var room: int = (empty.get_stream_playback() as AudioStreamGeneratorPlayback).get_frames_available()
	assert_gt(room, 6174, "PREMISE: the buffer holds the longest thud, so push_buffer never refuses it")
	SoundManager.play_crit_thud()
	assert_true(SoundManager._sub_player.playing, "the thud plays")
	var left: int = (SoundManager._sub_player.get_stream_playback() as AudioStreamGeneratorPlayback).get_frames_available()
	assert_lt(left, room - 1000, "the samples reached the player; an unchanged buffer means they were made and dropped")
	SoundManager._sub_player.stop()
