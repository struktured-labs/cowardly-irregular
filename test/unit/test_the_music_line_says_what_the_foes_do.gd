extends GutTest

## "Music: mellow - foes hang back" stood over Glacius and the fungoids while the same song made them strike more and harder: the line
## read the mood of the song's words, the foes follow a value somebody had corrected by hand. Judged on every song we ship.


func before_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicMechanics.enabled_override = 1


func after_each() -> void:
	MusicMechanics.reset_for_tests()


func _hear(stem: String) -> void:
	MusicMechanics.begin_battle()
	MusicMechanics.forced_stem = stem
	MusicMechanics.latch_round()


func test_the_words_match_the_foes_in_every_song() -> void:
	var wrong: Array[String] = []
	var pressed := 0
	var held := 0
	for stem: String in MusicMechanics.moods():
		_hear(stem)
		var line := MusicMechanics.sway_line()
		var harder := MusicMechanics.enemy_damage_factor(false)
		if line.contains("press") != (harder > 1.0) or line.contains("hang back") != (harder < 1.0):
			wrong.append("%s: '%s' at foe damage x%.3f" % [stem, line, harder])
		pressed += int(harder > 1.0)
		held += int(harder < 1.0)
	assert_gt(pressed, 10, "CONTROL: many songs drive the foes on")
	assert_gt(held, 0, "CONTROL: and some calm them")
	assert_eq(wrong, [] as Array[String])


func test_glacius_and_the_fungoids_press() -> void:
	for stem in ["boss_dragon_ice", "battle_mushroom"]:
		_hear(stem)
		assert_string_contains(MusicMechanics.sway_line(), "foes press the attack", stem)


func test_the_two_rules_never_pull_apart() -> void:
	var apart: Array[String] = []
	for stem: String in MusicMechanics.moods():
		_hear(stem)
		var drive := MusicMechanics.aggression()
		if drive > 0.0 and MusicMechanics.aggro_lean("attack", "", false, 0.0) == "defer":
			apart.append(stem + " drives the foes on and calms them")
		if drive < 0.0 and MusicMechanics.aggro_lean("defer", "", false, 0.0) == "attack":
			apart.append(stem + " calms the foes and riles them")
	assert_eq(apart, [] as Array[String])


func test_a_song_that_does_nothing_says_nothing() -> void:
	_hear("battle_slime")
	assert_eq(MusicMechanics.latched_stem(), "battle_slime", "CONTROL: it was heard")
	assert_eq(MusicMechanics.sway_line(), "")
