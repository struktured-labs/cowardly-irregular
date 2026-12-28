extends GutTest

## A song with solos plays as a pair, and a pair has no file path. Code that reads the path straight off the player gets "" for
## it and quietly answers for some other song: the victory letters fell back to the victory bed's key (cowir-adhoc 38816).

const SONG := "battle_slime"
const LIFTED := "res://assets/audio/music_solo/battle_slime.ogg"


func after_each() -> void:
	SoundManager.stop_music()
	SoundManager._solo_song_left_at.clear()


func test_the_victory_letters_know_a_wrapped_song() -> void:
	SoundManager.play_music(SONG)
	var pair := AudioStreamSynchronized.new()
	pair.stream_count = 2
	pair.set_sync_stream(0, SoundManager.bed_of(SoundManager._music_player.stream))
	pair.set_sync_stream(1, load(LIFTED))
	SoundManager._music_player.stream = pair
	SoundManager._music_player.play(5.0)
	assert_eq(pair.resource_path, "", "CONTROL: the pair itself has no path")
	var overlay := VictoryOverlay.new()
	autofree(overlay)
	assert_eq(overlay._letters_under_key(), SONG)


## Every line that takes a path off a music player, whatever the local name for it, must go through bed_of. The tests too:
## two of them called Mordaine's fight silent the day her song got a solo.
func test_nothing_reads_the_path_off_a_music_player() -> void:
	var direct := RegEx.create_from_string("(_music_player(_b)?|\\bmp)\\.stream\\)?\\.resource_path")
	assert_not_null(direct.search("str(SoundManager._music_player.stream.resource_path)"), "CONTROL: the old spelling is caught")
	var files: Array[String] = []
	_walk("res://src", files)
	var game := files.size()
	_walk("res://test/unit", files)
	files.erase((get_script() as Script).resource_path)
	assert_gt(game, 300, "VOID: walked only %d scripts of the game" % game)
	assert_gt(files.size() - game, 1000, "VOID: walked only %d tests" % (files.size() - game))
	var readers := 0
	var wrong: Array[String] = []
	for path in files:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			if line.contains("bed_of(") and line.contains(".resource_path"):
				readers += 1
			elif direct.search(line) != null:
				wrong.append("%s: %s" % [path.get_file(), line.strip_edges()])
	assert_gte(readers, 3, "VOID: SoundManager's own three readers were not seen")
	assert_eq(wrong, [] as Array[String], "ask SoundManager.playing_track_stem(), or bed_of(stream)")


func _walk(dir: String, into: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			into.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(d), into)
