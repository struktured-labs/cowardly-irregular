extends GutTest

## #502 music-driven battle mechanics: aggro lean, crit shift, damage skew, Muse cameo.
## Every arm opts in with MusicMechanics.enabled_override = 1 (they are off under GUT by default)
## and pins the "audible" track with forced_stem, so nothing depends on what SoundManager plays.

const MANIFEST := "res://data/music_manifest.json"
const INTENSE := "__test_intense"
const MELLOW := "__test_mellow"
const NEUTRAL := "__test_neutral"

var _was_party: Array
var _was_foes: Array


func before_each() -> void:
	MusicMechanics.reset_for_tests()
	MuseSystem.reset_for_tests()
	MusicMechanics.enabled_override = 1
	MusicMechanics.force_cameo_override = 0
	var tracks: Dictionary = MusicMechanics.moods()
	tracks[INTENSE] = {"intensity": 1.0, "instrument": "brass"}
	tracks[MELLOW] = {"intensity": -1.0, "instrument": "bells"}
	tracks[NEUTRAL] = {"intensity": 0.05, "instrument": "strings"}
	_was_party = BattleManager.player_party
	_was_foes = BattleManager.enemy_party


func after_each() -> void:
	BattleManager._booked_how = ""
	BattleManager.player_party = _was_party
	BattleManager.enemy_party = _was_foes
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()
	MuseSystem.reset_for_tests()


func _latch(stem: String) -> void:
	MusicMechanics.forced_stem = stem
	MusicMechanics.latch_round()


## The bed has one solo, on this instrument.
func _song(instrument: String) -> void:
	MusicRhythm.tracks()
	MusicRhythm._tracks["probe"] = {"solos": [{"start": 10.0, "end": 14.0, "beats": 8, "instrument": instrument}]}
	MusicRhythm.set_clock_for_tests(func(): return {"stem": "probe", "position_s": 2.0, "pitch_scale": 1.0, "length_s": 50.0})


func _body(who: String, hp: int = 500) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 1000, "max_mp": 99, "attack": 40, "defense": 10, "magic": 40, "magic_defense": 5, "speed": 10})
	add_child_autofree(c)
	c.current_hp = hp
	c.is_alive = true
	return c


# ── data table ──

func test_every_battle_track_in_the_manifest_has_a_mood_row() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))["tracks"]
	var rows: Dictionary = MusicMechanics.moods()
	var missing: Array = []
	for id in manifest:
		var e: Dictionary = manifest[id]
		if not (str(id).begins_with("battle_") or str(id).begins_with("boss_") or str(id).begins_with("danger")) or e.get("stinger", false):
			continue
		var stem: String = str(e.get("file", "")).get_file().get_basename()
		if not rows.has(stem):
			missing.append(stem)
	assert_eq(missing, [], "run tools/gen_music_mechanics_moods.py after adding battle music")


func test_every_row_is_in_range() -> void:
	for stem in MusicMechanics.moods():
		var row: Dictionary = MusicMechanics.moods()[stem]
		assert_between(float(row["intensity"]), -1.0, 1.0, stem)


func test_very_few_battle_tracks_are_mellow() -> void:
	var mellow := 0
	var total := 0
	for stem in MusicMechanics.moods():
		if str(stem).begins_with("__test"):
			continue
		total += 1
		if float(MusicMechanics.moods()[stem]["intensity"]) < 0.0:
			mellow += 1
	assert_lt(float(mellow) / float(total), 0.2, "Carmelo: very few battle songs should be passive")


func test_one_roster_every_instrument_family_brings_a_real_muse() -> void:
	assert_false(MusicMechanics.table().has("muses"), "the roster lives only in data/muses.json, never twice")
	var known := ["regen", "attack_up", "magic_up", "blind", "silence", "defense_down", "attack_down", "speed_down", "heal", "sleep"]
	for family in MusicMechanics.table()["instrument_muse"]:
		var m := MusicMechanics.muse_for_instrument(str(family))
		assert_false(m.is_empty(), "%s maps to a roster Muse" % family)
		assert_has(known, str(m.get("status", "")), "%s: status MuseSystem.apply knows" % family)
		assert_ne(str(m.get("line", "")), "", "%s: every Muse says something when it appears" % family)


# ── latch / no flicker ──

func test_mood_latches_and_an_unknown_track_keeps_it() -> void:
	MusicMechanics.forced_stem = INTENSE
	assert_true(MusicMechanics.latch_round(), "first latch reports a change")
	assert_false(MusicMechanics.latch_round(), "same track: no change, no repeat log")
	MusicMechanics.forced_stem = "victory_medieval_stinger_or_silence"
	assert_false(MusicMechanics.latch_round(), "a stinger/victory/unknown bed does not reset the mood")
	assert_eq(MusicMechanics.intensity(), 1.0)
	MusicMechanics.forced_stem = ""
	assert_false(MusicMechanics.latch_round(), "silence keeps it too")
	MusicMechanics.forced_stem = MELLOW
	assert_true(MusicMechanics.latch_round(), "a new battle track changes it")
	assert_eq(MusicMechanics.intensity(), -1.0)


func test_begin_battle_forgets_the_last_mood() -> void:
	_latch(INTENSE)
	MusicMechanics.begin_battle()
	assert_eq(MusicMechanics.intensity(), 0.0)


func test_deadzone_and_off_switch_give_zero() -> void:
	_latch(NEUTRAL)
	assert_eq(MusicMechanics.intensity(), 0.0, "inside the deadzone is neutral")
	_latch(INTENSE)
	MusicMechanics.enabled_override = 0
	assert_eq(MusicMechanics.intensity(), 0.0, "off means no effect")
	assert_eq(MusicMechanics.crit_shift(), 0.0)


# ── crit ──

func test_crit_shift_follows_the_music() -> void:
	var step: float = float(MusicMechanics.balance("crit_max_shift", 0.05))
	_latch(INTENSE)
	assert_almost_eq(MusicMechanics.crit_shift(), step, 0.0001)
	_latch(MELLOW)
	assert_almost_eq(MusicMechanics.crit_shift(), -step, 0.0001)


func test_live_crit_chance_moves_with_the_music_and_never_goes_negative() -> void:
	var hero := _body("Hero")
	MusicMechanics.enabled_override = 0
	var base: float = float(BattleManager._calculate_crit_chance(hero))
	MusicMechanics.enabled_override = 1
	_latch(INTENSE)
	assert_almost_eq(float(BattleManager._calculate_crit_chance(hero)), minf(base + MusicMechanics.crit_shift(), DamageRules.crit_cap()), 0.0001)
	_latch(MELLOW)
	var low: float = float(BattleManager._calculate_crit_chance(hero))
	assert_almost_eq(low, maxf(0.0, base + MusicMechanics.crit_shift()), 0.0001)
	assert_true(low >= 0.0)


# ── damage skew ──

func test_neutral_roll_is_the_plain_uniform_roll() -> void:
	_latch(NEUTRAL)
	for u in [0.0, 0.25, 0.5, 0.9, 1.0]:
		assert_almost_eq(MusicMechanics.skewed_roll(0.85, 1.15, u), lerpf(0.85, 1.15, u), 0.00001)


func test_intense_skews_high_mellow_low_inside_the_same_range() -> void:
	_latch(INTENSE)
	var hi := MusicMechanics.skewed_roll(0.85, 1.15, 0.5)
	_latch(MELLOW)
	var lo := MusicMechanics.skewed_roll(0.85, 1.15, 0.5)
	assert_gt(hi, 1.0)
	assert_lt(lo, 1.0)
	for stem in [INTENSE, MELLOW]:
		_latch(stem)
		assert_almost_eq(MusicMechanics.skewed_roll(0.85, 1.15, 0.0), 0.85, 0.00001, "no new floor")
		assert_almost_eq(MusicMechanics.skewed_roll(0.85, 1.15, 1.0), 1.15, 0.00001, "no new ceiling")


# ── aggro ──

func test_intense_music_turns_a_passive_enemy_turn_into_an_attack() -> void:
	_latch(INTENSE)
	assert_eq(MusicMechanics.aggro_lean("defer", "", false, 0.0), "attack")
	assert_eq(MusicMechanics.aggro_lean("ability", "healing", false, 0.0), "attack")
	assert_eq(MusicMechanics.aggro_lean("ability", "magic", false, 0.0), "", "offence is left alone")
	assert_eq(MusicMechanics.aggro_lean("attack", "", false, 0.0), "")
	assert_eq(MusicMechanics.aggro_lean("defer", "", false, 0.99), "", "only aggro_chance of the time")


func test_mellow_music_turns_a_plain_attack_into_a_default() -> void:
	_latch(MELLOW)
	assert_eq(MusicMechanics.aggro_lean("attack", "", false, 0.0), "defer")
	assert_eq(MusicMechanics.aggro_lean("defer", "", false, 0.0), "")
	assert_eq(MusicMechanics.aggro_lean("ability", "magic", false, 0.0), "", "abilities are left alone")


func test_bosses_lean_less() -> void:
	_latch(INTENSE)
	assert_almost_eq(MusicMechanics.aggro_chance(true), MusicMechanics.aggro_chance(false) * float(MusicMechanics.balance("aggro_boss_scale", 0.5)), 0.0001)


func test_live_ai_lean_reaches_battle_manager() -> void:
	var foe := _body("Slime")
	var hero := _body("Hero")
	BattleManager.player_party = [hero]
	BattleManager.enemy_party = [foe]
	MusicMechanics.table()["balance"]["aggro_max_shift"] = 1.0
	_latch(MELLOW)
	var out: Dictionary = BattleManager._apply_music_aggro(foe, {"type": "attack", "combatant": foe, "target": hero}, [hero], true)
	assert_eq(out.get("type"), "defer", "mellow at full strength holds the foe back")
	_latch(INTENSE)
	out = BattleManager._apply_music_aggro(foe, {"type": "defer", "combatant": foe}, [hero], true)
	assert_eq(out.get("type"), "attack", "intense at full strength makes it swing")
	assert_eq(out.get("target"), hero)
	out = BattleManager._apply_music_aggro(hero, {"type": "defer", "combatant": hero}, [foe], true)
	assert_eq(out.get("type"), "defer", "party members are never leaned")


# ── cameo ──

func test_cameo_respects_min_round_chance_cap_and_bard() -> void:
	_latch(INTENSE)
	_song("brass")
	var chance: float = float(MusicMechanics.balance("cameo_chance_per_round", 0.12))
	var min_round: int = int(MusicMechanics.balance("cameo_min_round", 2))
	assert_true(MusicMechanics.roll_cameo(min_round - 1, false, 0.0).is_empty(), "not before cameo_min_round")
	assert_true(MusicMechanics.roll_cameo(min_round, false, chance + 0.001).is_empty(), "roll above chance: none")
	assert_false(MusicMechanics.roll_cameo(min_round, true, chance + 0.001).is_empty(), "a Bard raises the odds")
	MusicMechanics.note_muse_appeared()  # what BattleManager._muse_appear does when it lands
	assert_true(MusicMechanics.roll_cameo(min_round + 1, true, 0.0).is_empty(), "once per battle")
	MusicMechanics.begin_battle()
	_latch(INTENSE)
	var muse := MusicMechanics.roll_cameo(min_round, false, 0.0)
	assert_eq(muse.get("id"), "brava", "brass leads, so Brava plays")


func test_forced_cameo_ignores_the_roll() -> void:
	_latch(MELLOW)
	_song("bells")
	MusicMechanics.force_cameo_override = 1
	assert_eq(MusicMechanics.roll_cameo(99, false, 0.999).get("id"), "dolce")


func test_cameo_effects_land_through_the_one_muse_path() -> void:
	var hero := _body("Hero", 100)
	var foe := _body("Foe")
	var boss := _body("Boss")
	boss.set_meta("is_boss", true)
	BattleManager.player_party = [hero]
	BattleManager.enemy_party = [foe]
	watch_signals(BattleManager)
	BattleManager.apply_music_cameo(MusicMechanics.muse_for_instrument("bells"))
	assert_true(hero.has_status("regen"), "Dolce: regen on the party, the story effect")
	assert_signal_emitted_with_parameters(BattleManager, "muse_answered", ["dolce", [hero]])
	BattleManager.apply_music_cameo(MusicMechanics.muse_for_instrument("brass"))
	assert_true(hero.active_buffs.any(func(b): return str(b.get("stat")) == "attack"), "Brava: a real attack buff, not an inert status")
	BattleManager.apply_music_cameo(MusicMechanics.muse_for_instrument("piano"))
	assert_gt(hero.current_hp, 100, "Rubato heals")
	BattleManager.apply_music_cameo(MusicMechanics.muse_for_instrument("flute"))
	assert_true(foe.has_status("blind"), "Glissy blinds the foes")
	BattleManager.enemy_party = [boss]
	BattleManager.apply_music_cameo(MuseSystem.muse("caesura"))
	assert_false(boss.has_status("silence"), "a boss is not silenced")
	assert_true(boss.active_debuffs.any(func(b): return str(b.get("stat")) == "defense"), "its guard drops instead")


func test_a_muse_appearance_uses_up_the_cameo() -> void:
	_latch(INTENSE)
	_song("brass")
	MusicMechanics.force_cameo_override = 1
	var hero := _body("Hero")
	BattleManager.player_party = [hero]
	BattleManager.enemy_party = []
	BattleManager._booked_how = ""
	BattleManager.turbo_mode = false
	BattleManager._book_muse("petition")
	assert_true(MusicMechanics.roll_cameo(99, true, 0.0).is_empty(), "a petition answer this battle means no extra cameo on top")


func test_muses_follow_the_music_kill_switch() -> void:
	MusicMechanics.enabled_override = 0
	assert_false(MuseSystem.is_enabled(), "COWIR_MUSIC_MECHANICS=0 / enabled:false turns the Muses off too")
	MusicMechanics.enabled_override = 1
	assert_true(MuseSystem.is_enabled())


func test_off_under_gut_by_default() -> void:
	MusicMechanics.enabled_override = -1
	assert_false(MusicMechanics.is_enabled(), "existing exact-number tests stay deterministic")


## The log strip holds two lines, and a fight on a neutral song opened by spending one on "neutral - no sway, crit +0%" (cowir-sprites' real shots, 2026-12-24).
func test_the_music_speaks_only_when_it_sways_the_fight() -> void:
	var heard: Array = []
	var ear := func(line: String) -> void:
		if line.contains("Music:"):
			heard.append(line)
	BattleManager.battle_log_message.connect(ear)
	var said := func(stem: String) -> int:
		heard.clear()
		MusicMechanics.forced_stem = stem
		BattleManager._music_mechanics_round_start()
		return heard.size()
	MusicMechanics.begin_battle()
	assert_eq(said.call(NEUTRAL), 0, "a neutral opening has nothing to say")
	assert_eq(MusicMechanics.latched_stem(), NEUTRAL, "CONTROL: the song was heard all the same")
	assert_eq(said.call(INTENSE), 1, "foes press the attack")
	assert_string_contains(str(heard), "crit +5%")
	assert_eq(said.call(NEUTRAL), 1, "and it says when that is over")
	assert_eq(said.call(MELLOW), 1, "foes hang back")
	BattleManager.battle_log_message.disconnect(ear)
