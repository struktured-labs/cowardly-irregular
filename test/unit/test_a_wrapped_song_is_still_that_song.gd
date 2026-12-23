extends GutTest

## A song with solos plays wrapped with its lifted copy. The beat clock, the danger lookup and "already playing?" all ask for
## the playing file's name, and a wrapper has none.

const SONG := "battle_slime"
const BED := "res://assets/audio/music/battle_slime.ogg"
const LIFTED := "res://assets/audio/music_solo/battle_slime.ogg"


func after_each() -> void:
	SoundManager.stop_music()


func _pair() -> AudioStreamSynchronized:
	var pair := AudioStreamSynchronized.new()
	pair.stream_count = 2
	pair.set_sync_stream(0, load(BED))
	pair.set_sync_stream(1, load(LIFTED))
	return pair


func test_the_lifted_copy_fits_its_bed() -> void:
	var bed: AudioStreamOggVorbis = load(BED)
	var lifted: AudioStreamOggVorbis = load(LIFTED)
	assert_not_null(lifted, "the lifted copy did not import")
	assert_almost_eq(lifted.get_length(), bed.get_length(), 0.0005, "a different length parts them at the first loop")
	assert_eq(lifted.loop, bed.loop)
	assert_eq(lifted.loop_offset, bed.loop_offset)


func test_a_wrapped_song_answers_to_its_own_name() -> void:
	SoundManager.play_music(SONG)
	assert_eq(SoundManager.playing_track_stem(), SONG, "CONTROL: unwrapped")
	SoundManager._music_player.stream = _pair()
	SoundManager._music_player.play(5.0)
	assert_eq(SoundManager.playing_track_stem(), SONG)
	assert_true(SoundManager.is_playing_track(SONG))
	assert_almost_eq(float(SoundManager.playing_track_clock()["length_s"]), 50.976, 0.01)


func test_an_ordinary_stream_and_an_empty_wrapper_are_themselves() -> void:
	var bed: AudioStream = load(BED)
	assert_eq(SoundManager.bed_of(bed), bed)
	assert_null(SoundManager.bed_of(null))
	var empty := AudioStreamSynchronized.new()
	assert_eq(SoundManager.bed_of(empty), empty)
