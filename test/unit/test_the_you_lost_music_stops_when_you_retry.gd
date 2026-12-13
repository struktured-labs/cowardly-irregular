extends GutTest

## Live play (struktured 2026-11-29 21:23 ET): "the you lost music continues
## playing as u restart rat battle, thats a bug."
##
## MEASURED in his godot.log on the play copy that night: a Cave Rat King wipe
## started game_over (manifest loop=true, 97s, "Fallen Heroes"), he hit Retry,
## GameLoop._start_battle_async spawned the fight again, and game_over was
## STILL the audible bed at "Cave Rat King appeared!" and through the intro
## lines. BattleScene only calls play_music("boss_rat_king") after "Battle
## commenced!", so the you-lost track scored the whole restart.
##
## The in-scene _restart_battle path already called stop_music(); GameLoop
## Retry (and diegetic retry) never did. Fix: _start_battle_async stops the
## game_over bed as soon as a new fight is actually starting. Spotlight duels
## skip play_music("game_over") already and are left alone.

const GL_PATH := "res://src/GameLoop.gd"
const RK := "boss_rat_king"


func after_each() -> void:
	SoundManager.stop_music()
	await get_tree().process_frame


## What the player would hear: any music player that is actually playing.
## A stopped player can still hold a stream, so .stream alone is the wrong read
## (see test_a_stop_is_not_undone_a_frame_later.gd).
func _audible() -> Array[String]:
	var stems: Array[String] = []
	for p in [SoundManager._music_player, SoundManager._music_player_b]:
		if p and p.playing and p.stream != null:
			var path: String = str(p.stream.resource_path)
			var stem: String = path.get_file().get_basename() if path != "" else str(SoundManager._current_music)
			if stem != "":
				stems.append(stem)
	return stems


func test_the_symbols_this_file_drives_exist() -> void:
	for m in ["play_music", "stop_music", "stop_if_current"]:
		assert_true(SoundManager.has_method(str(m)),
			"SoundManager.%s is gone — the arms below abort on it and score PASSING" % m)


func test_game_loop_stops_game_over_when_a_new_fight_starts() -> void:
	# THE LOAD-BEARING PIN. Every GameLoop retry (GameOverScreen Retry and a
	# diegetic_retry boss) funnels through _start_battle_async. If this call
	# moves or drops, the you-lost bed scores the restart again.
	var src: String = FileAccess.get_file_as_string(GL_PATH)
	assert_gt(src.length(), 1000, "CONTROL: read a real GameLoop.gd")
	var fn: int = src.find("func _start_battle_async")
	assert_gt(fn, -1, "_start_battle_async must exist")
	var nxt: int = src.find("\nfunc ", fn + 1)
	var body: String = src.substr(fn, nxt - fn if nxt > fn else 800)
	assert_string_contains(body, "stop_if_current(\"game_over\")",
		"_start_battle_async must stop the game_over bed before the new fight's intro")
	# After the world-transition early return, not instead of it: a suppressed
	# entry must not silence a game-over screen the fight never replaced.
	var early: int = body.find("world transition mid-dissolve")
	var stop_at: int = body.find("stop_if_current(\"game_over\")")
	assert_gt(early, -1, "CONTROL: the world-transition early return anchors the order")
	assert_gt(stop_at, early, "stop_if_current must run only after the early return, once a fight is actually starting")


func test_CONTROL_game_over_still_starts() -> void:
	SoundManager.play_music("game_over")
	assert_eq(str(SoundManager._current_music), "game_over",
		"CONTROL FAILED: play_music(\"game_over\") did not take the bed (got '%s'). The arms below measure nothing." % SoundManager._current_music)
	assert_true(SoundManager._music_playing, "CONTROL: game_over is not marked playing")
	assert_true("game_over" in _audible(),
		"CONTROL: game_over is not on an audible player (got %s)" % str(_audible()))


func test_stop_if_current_silences_game_over_on_both_players() -> void:
	SoundManager.play_music("game_over")
	assert_eq(str(SoundManager._current_music), "game_over", "PREMISE: game_over did not start")
	SoundManager.stop_if_current("game_over")
	assert_eq(str(SoundManager._current_music), "",
		"stop_if_current left _current_music as '%s'" % SoundManager._current_music)
	assert_false(SoundManager._music_playing, "stop_if_current left _music_playing true")
	assert_eq(_audible(), [] as Array[String],
		"game_over was still audible after stop_if_current: %s" % str(_audible()))


func test_CONTROL_a_fight_bed_is_not_killed() -> void:
	# A first Rat King fight carries nothing from game_over; stop_if_current
	# must not rip out boss_rat_king (or any other bed) if a battle entry
	# races after the theme has already started.
	SoundManager.play_music(RK)
	assert_eq(str(SoundManager._current_music), RK,
		"CONTROL FAILED: boss_rat_king did not start (got '%s')" % SoundManager._current_music)
	SoundManager.stop_if_current("game_over")
	assert_eq(str(SoundManager._current_music), RK,
		"stop_if_current(\"game_over\") stopped the Rat King theme — a first fight would go silent")
	assert_true(SoundManager._music_playing, "the fight bed was marked not playing")
	assert_true(RK in _audible() or SoundManager._music_player.stream != null,
		"the Rat King stream should still be on the player")


func test_a_retry_can_start_the_rat_king_theme_without_game_over() -> void:
	# The player sequence: wipe plays game_over, Retry stops it, the new
	# BattleScene later asks for boss_rat_king. After that call, game_over
	# must not be on either player.
	SoundManager.play_music("game_over")
	assert_eq(str(SoundManager._current_music), "game_over", "PREMISE: game_over did not start")
	SoundManager.stop_if_current("game_over")
	assert_eq(_audible(), [] as Array[String],
		"PREMISE: game_over was still audible going into the retry theme: %s" % str(_audible()))
	SoundManager.play_music(RK)
	assert_eq(str(SoundManager._current_music), RK,
		"the retry started '%s' instead of the Rat King theme" % SoundManager._current_music)
	assert_false("game_over" in _audible(),
		"game_over was still audible after the Rat King theme started: %s" % str(_audible()))
	assert_true(RK in _audible() or SoundManager._music_playing,
		"the Rat King theme did not start after the retry silence")
