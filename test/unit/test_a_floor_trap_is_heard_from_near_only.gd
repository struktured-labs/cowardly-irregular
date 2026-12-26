extends GutTest

## The dragon caves' traps repeat every two or three seconds: heard as you walk up to one, silent across the floor, and never at a menu sound's cost.

const KEYS := ["spike_warn", "spike_up", "dart_fire", "trap_hurt", "vent_hiss"]


func before_each() -> void:
	SoundManager._sfx_cooldowns.clear()


func test_every_trap_sound_has_its_recording() -> void:
	SoundManager.voiced_line_clip("", "")
	for key in KEYS:
		var path := "res://" + str((SoundManager._sfx_manifest.get(key, {}) as Dictionary).get("file", "missing"))
		assert_true(ResourceLoader.exists(path), "%s has its recording" % key)
		if not ResourceLoader.exists(path):
			continue
		var clip: AudioStream = load(path)
		assert_between(clip.get_length(), 0.2, 1.8, "%s is over before the trap comes round again" % key)


func test_it_fades_with_distance_and_stops() -> void:
	var near: float = SoundManager.trap_cue_db(0.0)
	assert_eq(SoundManager.trap_cue_db(1.5), near, "beside it is as loud as on it")
	assert_lt(SoundManager.trap_cue_db(5.0), near - 6.0, "five tiles off is clearly softer")
	assert_eq(SoundManager.trap_cue_db(9.0), -INF, "across the floor it is not heard")
	var next: int = SoundManager._beat_next
	assert_false(SoundManager.play_trap_cue("spike_up", 9.0), "out of hearing plays nothing")
	assert_eq(SoundManager._beat_next, next, "and takes no voice")


func test_it_leaves_the_menu_voice_alone() -> void:
	SoundManager.play_ui("menu_select")
	var stream: AudioStream = SoundManager._ui_player.stream
	assert_not_null(stream, "CONTROL: the menu voice is in use")
	var voice: AudioStreamPlayer = SoundManager._beat_players[SoundManager._beat_next % SoundManager._beat_players.size()]
	assert_true(SoundManager.play_trap_cue("spike_up", 4.0), "in hearing it plays")
	assert_eq(SoundManager._ui_player.stream, stream, "and the menu sound is still the menu's")
	assert_ne(voice.stream, stream, "on a voice of its own")
	assert_almost_eq(voice.volume_db, SoundManager.trap_cue_db(4.0), 0.01, "at the level of its distance")


class Ear extends DungeonTraps:
	var heard: Array = []
	func _sound(key: String, tiles_away: float) -> void:
		heard.append([key, tiles_away])


func _walk_a_cycle(spec: Dictionary, from: Vector2) -> Array:
	var ear := Ear.new()
	autofree(ear)
	ear._traps = [spec]
	for t in range(0, DungeonTraps.cycle_ms(spec), 16):
		ear._hear(from, float(t), float(t + 16))
	return ear.heard


func test_each_trap_speaks_once_as_it_warns_and_once_as_it_strikes() -> void:
	var want := {"spikes": ["spike_warn", "spike_up"], "dart": ["spike_warn", "dart_fire"], "vent": ["vent_hiss"]}
	for kind in DungeonTraps.KINDS:
		var heard := _walk_a_cycle({"kind": kind, "cells": [[4, 1], [5, 1], [6, 1]], "stagger": 250}, Vector2(9.5, 1.5))
		assert_eq(heard.map(func(h): return h[0]), want[kind], "%s: one sound per change, not one per cell" % kind)
		for h in heard:
			assert_almost_eq(float(h[1]), 3.0, 0.01, "%s: heard from its nearest cell" % kind)


func test_the_sounds_a_trap_names_are_all_recorded() -> void:
	SoundManager.voiced_line_clip("", "")
	for kind in DungeonTraps.KINDS:
		for key in [DungeonTraps.HIT_CUE[kind]] + (DungeonTraps.STATE_CUE[kind] as Dictionary).values():
			assert_true(SoundManager._sfx_manifest.has(key), "%s names %s" % [kind, key])
