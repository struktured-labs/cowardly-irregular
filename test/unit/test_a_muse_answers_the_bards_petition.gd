extends GutTest

## #502: any of four Bard songs may call a Muse, and the song PLAYING decides who comes (struktured 2026-12-23), never the spell.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const MUSE_SRC := "res://src/battle/MuseSystem.gd"

var _guard
var _answers: Array = []


func _unit(n: String, job_id: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 500, "max_mp": 200, "attack": 20, "defense": 20, "magic": 20, "magic_defense": 20, "speed": 10})
	c.job = {"id": job_id}
	add_child_autofree(c)
	return c


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	MuseSystem.reset_for_tests()
	MusicMechanics.reset_for_tests()
	MusicMechanics.forced_lead = "bells"
	_answers = []
	MuseSystem.enabled_override = 0
	MuseSystem.forced_roll = -1.0
	BattleManager.muse_answered.connect(_on_answer)


func after_each() -> void:
	if BattleManager.muse_answered.is_connected(_on_answer):
		BattleManager.muse_answered.disconnect(_on_answer)
	MuseSystem.enabled_override = 0
	MuseSystem.forced_roll = -1.0
	MusicMechanics.reset_for_tests()
	_guard.restore()


func _on_answer(muse_id: String, targets: Array) -> void:
	_answers.append([muse_id, targets.size()])


## A bard (or a fighter in the bard's place) sings Lullaby at a slime while a cleric stands beside them.
func _sing(singer_job: String, spell: String = "lullaby") -> Array:
	var singer := _unit("Singer", singer_job)
	var ally := _unit("Ally", "cleric")
	var slime := _unit("Slime", "")
	BattleManager.player_party.assign([singer, ally] as Array[Combatant])
	BattleManager.enemy_party.assign([slime] as Array[Combatant])
	BattleManager.turbo_mode = true
	var ability: Dictionary = JobSystem.get_ability(spell)
	await BattleManager._execute_ability_resolve(singer, spell, ability, str(ability.get("type", "song")), [slime])
	return [singer, ally, slime]


## Merged 2026-12-09 with the music lane: the Muses follow the music-mechanics kill switch (on in game, OFF under GUT).
func test_the_feature_follows_the_kill_switch_and_is_off_under_gut() -> void:
	var src := FileAccess.get_file_as_string(MUSE_SRC)
	assert_true(src.contains("return MusicMechanics.is_enabled(autobattle)"), "MuseSystem follows the music-mechanics switch")
	MuseSystem.enabled_override = -1
	assert_false(MuseSystem.is_enabled(), "OFF under GUT unless a test opts in")
	MuseSystem.enabled_override = 0
	MuseSystem.forced_roll = 0.0
	var field: Array = await _sing("bard")
	assert_false(field[0].has_status("regen"), "OFF: a sure roll still brings no Muse")
	assert_eq(_answers.size(), 0, "OFF: nothing answered")


func test_under_bells_dolce_answers_with_regen_on_the_party() -> void:
	MuseSystem.enabled_override = 1
	MuseSystem.forced_roll = 0.0
	var field: Array = await _sing("bard")
	assert_true(field[0].has_status("regen"), "the Bard is in Dolce's regen")
	assert_true(field[1].has_status("regen"), "so is the rest of the party")
	assert_false(field[2].has_status("regen"), "the enemy is not")
	assert_eq(_answers, [["dolce", 2]], "Dolce answered once, for both party members")


func test_only_a_bard_has_pull() -> void:
	MuseSystem.enabled_override = 1
	MuseSystem.forced_roll = 0.0
	var field: Array = await _sing("fighter")
	assert_false(field[1].has_status("regen"), "a non-Bard singing Lullaby gets no Muse")
	assert_eq(_answers.size(), 0, "nothing answered")


func test_a_missed_roll_is_no_answer() -> void:
	MuseSystem.enabled_override = 1
	var chance := float(MuseSystem.petition()["chance"])
	assert_between(chance, 0.0, 1.0, "the chance is a probability")
	MuseSystem.forced_roll = chance
	var field: Array = await _sing("bard")
	assert_false(field[1].has_status("regen"), "a roll at the chance misses")
	assert_eq(_answers.size(), 0, "nothing answered")


func test_every_muse_names_a_status_the_game_already_applies() -> void:
	var known := ["regen", "attack_up", "magic_up", "blind", "silence", "defense_down", "speed_down", "heal", "sleep"]
	var all := MuseSystem.roster()
	assert_gt(all.size(), 0, "floor: the roster loaded")
	for id in all:
		var m: Dictionary = all[id]
		assert_true(str(m.get("status", "")) in known, "%s's status %s is one the game already has" % [id, m.get("status")])
	assert_eq(MuseSystem.petition().get("songs", []).size(), 4, "floor: four songs can call")
	for song in MuseSystem.petition()["songs"]:
		assert_false(JobSystem.get_ability(str(song)).is_empty(), "%s is a real ability" % song)


func test_every_muse_says_which_side_it_touches() -> void:
	var all := MuseSystem.roster()
	assert_gt(all.size(), 0, "floor: the roster loaded")
	for id in all:
		assert_true(str(all[id].get("target", "")) in ["party", "enemies"], "%s names party or enemies" % id)


## Riff is physical, not a song: a petition is only heard if its ability type reaches _muse_answer (cowir-story 31246).
func test_every_petition_takes_a_path_that_asks_the_muse() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	var start := src.find("func _execute_ability_resolve(")
	assert_gt(start, -1, "floor: the resolver exists")
	var body := src.substr(start, src.find("\nfunc ", start + 10) - start)
	var heard := {}
	for arm in ["\"physical\":", "\"support\", \"song\", \"status\":"]:
		var at := body.find(arm)
		var next_arm := body.find("\n\t\t\"", at + arm.length())
		if at > -1 and body.substr(at, next_arm - at).contains("_muse_answer("):
			for t in arm.replace(":", "").replace("\"", "").split(", "):
				heard[t] = true
	assert_true(heard.has("song"), "CONTROL: the song arm asks the Muse")
	for song in MuseSystem.petition()["songs"]:
		var type := str(JobSystem.get_ability(str(song)).get("type", ""))
		assert_true(heard.has(type), "%s is type %s, which asks the Muse" % [song, type])


func test_the_song_picks_the_muse_and_the_spell_does_not() -> void:
	MuseSystem.enabled_override = 1
	MuseSystem.forced_roll = 0.0
	var leads: Dictionary = MusicMechanics.table()["instrument_muse"]
	assert_eq(leads.size(), 7, "CONTROL: seven instruments have a Muse")
	for lead in leads:
		MusicMechanics.forced_lead = lead
		var came := {}
		for spell in MuseSystem.petition()["songs"]:
			MusicMechanics.begin_battle()
			_answers.clear()
			await _sing("bard", spell)
			assert_eq(_answers.size(), 1, "%s over a %s lead is answered" % [spell, lead])
			came[_answers[0][0] if not _answers.is_empty() else ""] = true
		assert_eq(came.keys(), [str(leads[lead])], "all four spells bring the %s Muse" % lead)


func test_a_song_no_muse_holds_brings_nobody() -> void:
	MuseSystem.enabled_override = 1
	MuseSystem.forced_roll = 0.0
	for lead in ["synth", "guitar", "strings", "organ"]:
		MusicMechanics.forced_lead = lead
		await _sing("bard", "riff")
	assert_eq(_answers, [], "no Muse comes for an instrument she is not holding")


func test_one_muse_a_battle() -> void:
	MuseSystem.enabled_override = 1
	MuseSystem.forced_roll = 0.0
	await _sing("bard")
	await _sing("bard", "discord")
	assert_eq(_answers.size(), 1, "a Bard cannot chain them")
	MusicMechanics.begin_battle()
	await _sing("bard")
	assert_eq(_answers.size(), 2, "the next battle starts fresh")
