extends GutTest

## Party members speak a short prerendered line on a big Advance.
## Full bank (or five actions) always talks; 3–4 action Advances stay at 20%
## plus a two-Advance cooldown; one- and two-action Advances and enemy Advances
## stay silent. One line per Advance, and a second bark will not cut a line that's already playing.
## The Fighter's lines are text-only here: his voice stays ElevenLabs Harry
## (2026-10-29), and new paid spend was not used.

const BM := preload("res://src/battle/BattleManager.gd")


func _pc(job_id: String, pname: String = "") -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = pname if pname != "" else job_id.capitalize()
	c.is_alive = true
	c.job = {"id": job_id}
	return c


func _bm_with(c: Combatant) -> Node:
	var bm = BM.new()
	add_child_autofree(bm)
	bm.player_party.append(c)
	return bm


func _attacks(n: int) -> Array:
	var out: Array = []
	for _i in n:
		out.append({"type": "attack"})
	return out


func test_full_bank_always_talks_exactly_once() -> void:
	var c := _pc("cleric")
	var bm := _bm_with(c)
	var heard: Array = []
	bm.advance_trash_talk.connect(func(who, line): heard.append([who, str(line)]))
	bm._execute_advance(c, {"actions": _attacks(5), "full_bank": true})
	assert_eq(heard.size(), 1, "a full bank must talk exactly once")
	assert_eq(heard[0][0], c, "the speaker must be the advancing party member")
	assert_true(BM.ADVANCE_TRASH_TALK["cleric"].has(heard[0][1]),
		"the line must come from the Cleric's Advance pool")


func test_five_actions_without_the_flag_still_always_talks() -> void:
	var c := _pc("mage")
	var bm := _bm_with(c)
	var heard: Array = []
	bm.advance_trash_talk.connect(func(_who, line): heard.append(str(line)))
	bm._execute_advance(c, {"actions": _attacks(5), "full_bank": false})
	assert_eq(heard.size(), 1, "five actions must talk even if full_bank is unset")
	assert_true(BM.ADVANCE_TRASH_TALK["mage"].has(heard[0]))


func test_small_advance_stays_silent() -> void:
	var c := _pc("rogue")
	var bm := _bm_with(c)
	var heard: Array = []
	bm.advance_trash_talk.connect(func(_w, _l): heard.append(1))
	bm._execute_advance(c, {"actions": _attacks(1)})
	bm._execute_advance(c, {"actions": _attacks(2)})
	# Forced roll would still be refused: chance is zero.
	bm._maybe_emit_advance_trash_talk(c, 2, false, 0.0)
	assert_eq(heard.size(), 0, "a 1- or 2-action Advance must not talk")


func test_three_and_four_action_advances_are_rate_limited() -> void:
	assert_eq(BM.advance_trash_talk_chance(3, false), 0.2)
	assert_eq(BM.advance_trash_talk_chance(4, false), 0.2)
	assert_eq(BM.advance_trash_talk_chance(5, false), 1.0)
	assert_eq(BM.advance_trash_talk_chance(4, true), 1.0)
	assert_eq(BM.advance_trash_talk_chance(2, false), 0.0)
	assert_eq(BM.advance_trash_talk_chance(2, true), 1.0)
	var c := _pc("bard")
	var bm := _bm_with(c)
	var heard: Array = []
	bm.advance_trash_talk.connect(func(_w, _l): heard.append(1))
	bm._maybe_emit_advance_trash_talk(c, 3, false, 0.5)
	assert_eq(heard.size(), 0, "a 0.5 roll must miss the 20% 3-action gate")
	bm._maybe_emit_advance_trash_talk(c, 3, false, 0.0)
	assert_eq(heard.size(), 1, "a 0.0 roll must pass the 20% 3-action gate exactly once")
	bm._maybe_emit_advance_trash_talk(c, 4, false, 0.0)
	assert_eq(heard.size(), 1, "a follow-up 3-4 action Advance is cooled down so it does not nag")
	bm._maybe_emit_advance_trash_talk(c, 5, true, 0.0)
	assert_eq(heard.size(), 2, "a full bank still talks through the cooldown")


func test_enemies_stay_silent_even_on_a_full_bank() -> void:
	var enemy := _pc("fighter", "Cave Rat")
	var bm = BM.new()
	add_child_autofree(bm)
	bm.enemy_party.append(enemy)
	var heard: Array = []
	bm.advance_trash_talk.connect(func(_w, _l): heard.append(1))
	bm._execute_advance(enemy, {"actions": _attacks(5), "full_bank": true})
	bm._maybe_emit_advance_trash_talk(enemy, 5, true, 0.0)
	assert_eq(heard.size(), 0, "an enemy Advance must never trash-talk")


func test_speculator_no_longer_says_all_in() -> void:
	var lines: Array = BM.ADVANCE_TRASH_TALK["speculator"]
	assert_gt(lines.size(), 0, "CONTROL: speculator still has lines")
	for line in lines:
		var low: String = str(line).to_lower()
		assert_false("all in" in low, "speculator must not say All in! or a close paraphrase: %s" % line)
		assert_ne(str(line), "I'm going all in!")
	assert_true(lines.has("Conviction trade!"), "the replaced first line should still be original")
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	assert_false('ADVANCE_TRASH_TALK' in src and src.contains("\"All in!\""),
		"All in! must be gone from ADVANCE_TRASH_TALK")
	# Narrower: the old first-line shape is gone.
	assert_false(src.contains("\"speculator\": [\"All in!\""),
		"the old speculator first line must be replaced")


func test_starter_advance_lines_are_short_and_original() -> void:
	for job_id in ["fighter", "cleric", "mage", "rogue", "bard"]:
		var lines: Array = BM.ADVANCE_TRASH_TALK[job_id]
		assert_true(lines.size() >= 2 and lines.size() <= 4,
			"%s must have 2–4 Advance lines" % job_id)
		for line in lines:
			var t: String = str(line)
			assert_false("all in" in t.to_lower(), "%s line is too close to the cited example: %s" % [job_id, t])
			assert_lte(t.length(), 48, "%s line should stay short enough to speak: %s" % [job_id, t])


func test_renamed_character_still_uses_the_job_speaker() -> void:
	var c := _pc("cleric", "Sister V")
	assert_eq(BM.advance_trash_talk_speaker(c), "Cleric")


func test_prerendered_clips_exist_for_the_four_free_voices() -> void:
	for job_id in ["cleric", "mage", "rogue", "bard"]:
		var speaker: String = job_id.capitalize()
		var found: int = 0
		for line in BM.ADVANCE_TRASH_TALK[job_id]:
			var key: String = SoundManager.voiced_line_clip(speaker, str(line))
			assert_ne(key, "", "%s %s must have a prerendered clip" % [speaker, line])
			assert_true(FileAccess.file_exists(str(SoundManager._sfx_manifest[key]["file"])),
				"%s clip must be on disk" % key)
			found += 1
		assert_eq(found, BM.ADVANCE_TRASH_TALK[job_id].size())


func test_fighter_has_text_but_no_new_elevenlabs_clip() -> void:
	## Documented skip: Fighter stays ElevenLabs Harry; no new paid spend this lane.
	var c := _pc("fighter")
	var bm := _bm_with(c)
	var heard: Array = []
	bm.advance_trash_talk.connect(func(_w, line): heard.append(str(line)))
	bm._execute_advance(c, {"actions": _attacks(5), "full_bank": true})
	assert_eq(heard.size(), 1, "the Fighter still talks in the bubble and log")
	for line in BM.ADVANCE_TRASH_TALK["fighter"]:
		assert_eq(SoundManager.voiced_line_clip("Fighter", str(line)), "",
			"no new Fighter Advance recording should have shipped without a Harry render")


func test_a_full_bank_voices_the_line_once() -> void:
	var job_id := "cleric"
	var line: String = str(BM.ADVANCE_TRASH_TALK[job_id][0])
	var key: String = SoundManager.voiced_line_clip("Cleric", line)
	assert_ne(key, "", "PREMISE: a Cleric Advance clip is recorded")
	var saved_wedged: bool = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	if SoundManager._voice_player:
		SoundManager._voice_player.stop()
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	var c := _pc(job_id)
	scene._on_advance_trash_talk(c, line)
	assert_true(SoundManager.is_voiced_line_playing(), "a full-bank line must speak")
	var playing = SoundManager._line_player.stream if SoundManager._line_player else null
	var expected = load(str(SoundManager._sfx_manifest[key]["file"]))
	assert_not_null(playing, "the line player must hold the Advance clip")
	assert_not_null(expected, "CONTROL: the Advance clip must load")
	assert_eq(playing.resource_path, expected.resource_path, "the playing clip must be this Advance line")
	SoundManager.stop_voiced_line(scene)
	SoundManager._audio_mixer_wedged = saved_wedged


func test_a_second_bark_does_not_overlap_a_playing_line() -> void:
	var cleric_line: String = str(BM.ADVANCE_TRASH_TALK["cleric"][0])
	var bard_line: String = str(BM.ADVANCE_TRASH_TALK["bard"][0])
	var cleric_key: String = SoundManager.voiced_line_clip("Cleric", cleric_line)
	var bard_key: String = SoundManager.voiced_line_clip("Bard", bard_line)
	assert_ne(cleric_key, "", "PREMISE: Cleric clip")
	assert_ne(bard_key, "", "PREMISE: Bard clip")
	var saved_wedged: bool = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	if SoundManager._voice_player:
		SoundManager._voice_player.stop()
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	var cleric := _pc("cleric")
	var bard := _pc("bard")
	scene._on_advance_trash_talk(cleric, cleric_line)
	assert_true(SoundManager.is_voiced_line_playing(), "PREMISE: the first line is speaking")
	var first_path: String = str(SoundManager._line_player.stream.resource_path)
	scene._on_advance_trash_talk(bard, bard_line)
	assert_true(SoundManager.is_voiced_line_playing(), "the first line must keep playing")
	assert_eq(str(SoundManager._line_player.stream.resource_path), first_path,
		"a second Advance bark must not cut a line that's already playing")
	var expected_bard = load(str(SoundManager._sfx_manifest[bard_key]["file"]))
	assert_ne(first_path, expected_bard.resource_path, "CONTROL: the two clips are different")
	SoundManager.stop_voiced_line(scene)
	SoundManager._audio_mixer_wedged = saved_wedged
