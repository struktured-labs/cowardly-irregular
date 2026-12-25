extends GutTest

## Music-driven combat intensity (Carmelo 2026-12-10): monster aggression per track, and beat-timed player crits.
## Every arm opts in with MusicMechanics.enabled_override = 1 and pins the track and clock, so nothing hears SoundManager.

const INTENSE := "__aggr_intense"
const MELLOW := "__aggr_mellow"
const NEUTRAL := "__aggr_neutral"
const OVERRIDE := "__aggr_override"
const BEAT := "__beat_120"
const BEAT_BARS := "__beat_120_bars"
const DRIFT := "__beat_drift"

var _was_party: Array
var _was_foes: Array
var _was_round: int


func before_each() -> void:
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()
	MusicMechanics.enabled_override = 1
	MusicMechanics.force_cameo_override = 0
	var moods: Dictionary = MusicMechanics.moods()
	moods[INTENSE] = {"intensity": 1.0, "instrument": "drums"}
	moods[MELLOW] = {"intensity": -1.0, "instrument": "bells"}
	moods[NEUTRAL] = {"intensity": 0.05, "instrument": "strings"}
	moods[OVERRIDE] = {"intensity": 1.0, "aggression": -1.0, "instrument": "piano"}
	var tracks: Dictionary = MusicRhythm.tracks()
	## 120 bpm: a beat every 500 ms from offset 60 ms, so beats at 60, 560, 1060, 1560 ...
	tracks[BEAT] = {"bpm": 120.0, "offset_ms": 60, "beats_per_bar": 4, "downbeat_confidence": 0.1}
	tracks[BEAT_BARS] = {"bpm": 120.0, "offset_ms": 60, "beats_per_bar": 4, "downbeat_confidence": 0.9}
	## 120 bpm for the first second, then 60 bpm: beats at 0, 500, 1000, 2000, 3000.
	tracks[DRIFT] = {"bpm": 120.0, "offset_ms": 0, "beats_per_bar": 4, "downbeat_confidence": 0.1, "tempo_map": [[0.0, 120.0], [1.0, 60.0]]}
	_was_party = BattleManager.player_party
	_was_foes = BattleManager.enemy_party
	_was_round = BattleManager.current_round


func after_each() -> void:
	BattleManager.player_party = _was_party
	BattleManager.enemy_party = _was_foes
	BattleManager.current_round = _was_round
	BattleManager._beat_bonus.clear()
	MusicMechanics.reset_for_tests()
	MusicRhythm.reset_for_tests()


func _latch(stem: String) -> void:
	MusicMechanics.forced_stem = stem
	MusicMechanics.latch_round()


func _body(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 1000, "max_mp": 99, "attack": 40, "defense": 10, "magic": 40, "magic_defense": 5, "speed": 10})
	add_child_autofree(c)
	c.is_alive = true
	return c


func _clock(stem: String, pos_s: float, pitch: float = 1.0, length_s: float = 0.0) -> void:
	MusicRhythm.set_clock_for_tests(func(): return {"stem": stem, "position_s": pos_s, "pitch_scale": pitch, "length_s": length_s})


# ── aggression ──

func test_aggression_reads_its_own_field_else_intensity_and_respects_the_deadzone() -> void:
	_latch(INTENSE)
	assert_eq(MusicMechanics.aggression(), 1.0, "no aggression field: intensity is the aggression")
	_latch(OVERRIDE)
	assert_eq(MusicMechanics.aggression(), -1.0, "an aggression field wins over intensity")
	_latch(NEUTRAL)
	assert_eq(MusicMechanics.aggression(), 0.0, "inside mood_deadzone counts as neutral")


func test_offense_weight_scales_per_track_and_bosses_lean_half() -> void:
	var w: float = float(MusicMechanics.balance("aggr_offense_weight", 0.4))
	_latch(INTENSE)
	assert_almost_eq(MusicMechanics.offense_weight_factor(true, false), 1.0 + w, 0.0001, "intense: offense up")
	assert_almost_eq(MusicMechanics.offense_weight_factor(false, false), 1.0 - w, 0.0001, "intense: defense down")
	var boss_scale: float = float(MusicMechanics.balance("aggro_boss_scale", 0.5))
	assert_almost_eq(MusicMechanics.offense_weight_factor(true, true), 1.0 + w * boss_scale, 0.0001, "a boss leans at aggro_boss_scale")
	_latch(MELLOW)
	assert_almost_eq(MusicMechanics.offense_weight_factor(true, false), 1.0 - w, 0.0001, "mellow: offense down")
	assert_almost_eq(MusicMechanics.offense_weight_factor(false, false), 1.0 + w, 0.0001, "mellow: defense up")
	_latch(NEUTRAL)
	assert_eq(MusicMechanics.offense_weight_factor(true, false), 1.0, "neutral: no change")


func test_the_weight_floor_keeps_every_choice_possible() -> void:
	var b: Dictionary = MusicMechanics.table()["balance"]
	b["aggr_offense_weight"] = 5.0
	_latch(INTENSE)
	assert_eq(MusicMechanics.offense_weight_factor(false, false), float(b.get("aggr_weight_floor", 0.1)), "floored, never zero")
	assert_gt(MusicMechanics.aggression_keep_chance(false, false), 0.0, "a defensive pick can still survive")


func test_the_swap_keeps_the_favoured_side_and_reweights_the_other() -> void:
	_latch(INTENSE)
	var keep: float = MusicMechanics.aggression_keep_chance(false, false)
	var w: float = float(MusicMechanics.balance("aggr_offense_weight", 0.4))
	assert_almost_eq(keep, (1.0 - w) / (1.0 + w), 0.0001, "a defensive pick survives with its weight over the offensive one")
	assert_eq(MusicMechanics.aggression_swap("attack", "", "", false, 0.999), "", "intense never talks an enemy out of attacking")
	assert_eq(MusicMechanics.aggression_swap("defer", "", "", false, keep + 0.01), "attack", "a Default past the keep chance becomes an attack")
	assert_eq(MusicMechanics.aggression_swap("defer", "", "", false, keep - 0.01), "", "inside the keep chance it stays")
	assert_eq(MusicMechanics.aggression_swap("ability", "support", "single_enemy", false, 0.999), "", "a debuff on the party counts as offense")
	assert_eq(MusicMechanics.aggression_swap("ability", "healing", "single_ally", false, 0.999), "attack", "a heal counts as defense")
	_latch(MELLOW)
	assert_eq(MusicMechanics.aggression_swap("attack", "", "", false, 0.999), "defer", "mellow talks an attack down")
	_latch(NEUTRAL)
	assert_eq(MusicMechanics.aggression_swap("defer", "", "", false, 0.999), "", "neutral leaves every pick")


func test_enemy_damage_scales_with_aggression_and_the_party_is_untouched() -> void:
	var dmax: float = float(MusicMechanics.balance("aggr_damage_max", 0.08))
	var foe := _body("Foe")
	var boss := _body("Boss")
	boss.set_meta("is_boss", true)
	var hero := _body("Hero")
	BattleManager.enemy_party = [foe, boss]
	BattleManager.player_party = [hero]
	_latch(INTENSE)
	assert_eq(BattleManager._apply_music_aggression_damage(foe, 1000), int(round(1000 * (1.0 + dmax))), "intense: enemy hits harder")
	assert_eq(BattleManager._apply_music_aggression_damage(boss, 1000), int(round(1000 * (1.0 + dmax * float(MusicMechanics.balance("aggro_boss_scale", 0.5))))), "a boss at half strength")
	assert_eq(BattleManager._apply_music_aggression_damage(hero, 1000), 1000, "the party is never scaled")
	_latch(MELLOW)
	assert_eq(BattleManager._apply_music_aggression_damage(foe, 1000), int(round(1000 * (1.0 - dmax))), "mellow: enemy hits softer")


func test_the_enemy_ai_hook_applies_the_swap() -> void:
	var foe := _body("Foe")
	var hero := _body("Hero")
	BattleManager.enemy_party = [foe]
	BattleManager.player_party = [hero]
	var b: Dictionary = MusicMechanics.table()["balance"]
	b["aggr_offense_weight"] = 50.0  # floor the defensive side so the swap is near certain
	b["aggr_weight_floor"] = 0.0001
	b["aggro_max_shift"] = 0.0  # take the older intensity lean out of the picture
	_latch(INTENSE)
	var swapped := 0
	for i in 40:
		var out: Dictionary = BattleManager._apply_music_aggro(foe, {"type": "defer", "combatant": foe}, [hero], true)
		if str(out.get("type", "")) == "attack":
			swapped += 1
	assert_gt(swapped, 30, "the AI hook turns Defaults into attacks under intense aggression (got %d/40)" % swapped)


# ── beat window ──

func test_a_confirm_just_inside_the_window_is_on_beat_and_just_outside_is_not() -> void:
	var win: float = float(MusicMechanics.balance("rhythm_window_ms", 80))
	var on := MusicRhythm.judge(BEAT, (560.0 + win - 1.0) / 1000.0)
	assert_eq(str(on["kind"]), "beat", "1 ms inside the window")
	assert_eq(float(on["bonus"]), float(MusicMechanics.balance("rhythm_beat_bonus", 0.08)))
	var early := MusicRhythm.judge(BEAT, (560.0 - win + 1.0) / 1000.0)
	assert_eq(str(early["kind"]), "beat", "early counts too")
	var off := MusicRhythm.judge(BEAT, (560.0 + win + 1.0) / 1000.0)
	assert_eq(str(off["kind"]), "", "1 ms outside the window")
	assert_eq(float(off["bonus"]), 0.0)


func test_a_downbeat_needs_a_confident_bar() -> void:
	var t := (2060.0 + 100.0) / 1000.0  # 100 ms after bar 2's downbeat: outside the beat window, inside the downbeat one
	assert_eq(str(MusicRhythm.judge(BEAT_BARS, t)["kind"]), "downbeat", "a confident bar gives the downbeat bonus")
	assert_eq(float(MusicRhythm.judge(BEAT_BARS, t)["bonus"]), float(MusicMechanics.balance("rhythm_downbeat_bonus", 0.15)))
	assert_eq(str(MusicRhythm.judge(BEAT, t)["kind"]), "", "an unconfident bar gives nothing that far from the beat")
	assert_eq(str(MusicRhythm.judge(BEAT_BARS, 0.56)["kind"]), "beat", "an off-bar beat is a plain beat")


func test_the_window_is_real_time_when_danger_speeds_the_bed_up() -> void:
	var win: float = float(MusicMechanics.balance("rhythm_window_ms", 80))
	## 90 ms of stream time is outside 80 ms at pitch 1, but at pitch 1.15 it is 78 ms of real time.
	var t := (560.0 + 90.0) / 1000.0
	assert_eq(str(MusicRhythm.judge(BEAT, t, 1.0)["kind"]), "", "control: outside at normal pitch")
	assert_eq(str(MusicRhythm.judge(BEAT, t, 1.15)["kind"]), "beat", "inside once the faster bed is converted to real time")
	assert_lt(90.0 / 1.15, win)


func test_the_first_beat_of_the_next_loop_counts_at_the_wrap() -> void:
	## Loop 1.7 s: beats at 60 .. 1560, and the next pass's first at 1700 + 60. 1.69 s is 130 ms from 1560.
	assert_eq(str(MusicRhythm.judge(BEAT, 1.69, 1.0, 0.0)["kind"]), "", "control: without the loop it is off-beat")
	assert_eq(str(MusicRhythm.judge(BEAT, 1.69, 1.0, 1.7)["kind"]), "beat", "with the loop the coming beat counts")
	assert_eq(str(MusicRhythm.judge(BEAT, 1.70 + 0.56 - 0.01, 1.0, 1.7)["kind"]), "beat", "a position past the length wraps")


func test_latency_compensation_moves_the_sample() -> void:
	var t := 0.70  # 140 ms after the beat at 560
	assert_eq(str(MusicRhythm.judge(BEAT, t)["kind"]), "", "control")
	assert_eq(str(MusicRhythm.judge(BEAT, t, 1.0, 0.0, -0.1)["kind"]), "beat", "100 ms of output latency pulls it back onto the beat")


func test_a_drifting_track_follows_its_tempo_map() -> void:
	assert_eq(str(MusicRhythm.judge(DRIFT, 2.0)["kind"]), "beat", "the 60 bpm section's beat")
	assert_eq(str(MusicRhythm.judge(DRIFT, 2.5)["kind"]), "", "where a plain 120 bpm grid would put a beat, the map says there is none")


func test_missing_data_is_a_quiet_no_op() -> void:
	assert_eq(str(MusicRhythm.judge("__no_such_track", 0.5)["kind"]), "", "no row")
	MusicRhythm.tracks()["__no_bpm"] = {"bpm": 0, "offset_ms": 0}
	assert_eq(str(MusicRhythm.judge("__no_bpm", 0.5)["kind"]), "", "no bpm")
	MusicRhythm.set_clock_for_tests(func(): return {})
	assert_eq(str(MusicRhythm.judge_now()["kind"]), "", "nothing playing")


func test_the_music_crit_total_is_capped() -> void:
	var cap: float = float(MusicMechanics.balance("music_crit_total_cap", 0.15))
	assert_almost_eq(MusicRhythm.music_crit_total(0.05, 0.15), cap, 0.0001, "shift + downbeat capped")
	assert_almost_eq(MusicRhythm.music_crit_total(0.05, 0.0), 0.05, 0.0001, "no beat: the shift is untouched")
	assert_almost_eq(MusicRhythm.music_crit_total(-0.05, 0.08), 0.03, 0.0001, "a mellow shift still counts against the beat")


func test_a_confirm_on_the_beat_stamps_the_party_member_for_this_round_only() -> void:
	var hero := _body("Hero")
	var foe := _body("Foe")
	BattleManager.player_party = [hero]
	BattleManager.enemy_party = [foe]
	BattleManager.current_round = 3
	_clock(BEAT, 0.56)
	BattleManager._stamp_beat(hero, true)
	assert_eq(BattleManager._beat_bonus_for(hero), float(MusicMechanics.balance("rhythm_beat_bonus", 0.08)), "stamped at confirm")
	BattleManager._stamp_beat(foe, true)
	assert_eq(BattleManager._beat_bonus_for(foe), 0.0, "enemies never get it")
	BattleManager.current_round = 4
	assert_eq(BattleManager._beat_bonus_for(hero), 0.0, "it expires with the round")
	BattleManager.current_round = 3
	BattleManager._stamp_beat(hero, false)
	assert_eq(BattleManager._beat_bonus_for(hero), 0.0, "a non-physical command clears it")
	_clock(BEAT, 0.70)
	BattleManager._stamp_beat(hero, true)
	assert_eq(BattleManager._beat_bonus_for(hero), 0.0, "off the beat: nothing")


## Press on the beat, Go Back, hand the hero to autobattle: the rule's strike kept the bonus of the press that was taken back (cowir-music 39480).
func test_go_back_takes_the_beat_back_too() -> void:
	var hero := _body("Hero")
	var next_up := _body("Next")
	var was := [BattleManager.selection_order.duplicate(), BattleManager.selection_index, BattleManager.current_combatant, BattleManager.current_state, BattleManager.pending_actions.duplicate()]
	BattleManager.player_party = [hero, next_up]
	BattleManager.enemy_party = [_body("Foe")]
	BattleManager.current_round = 3
	BattleManager.selection_order.assign([hero, next_up])
	BattleManager.selection_index = 1
	BattleManager.current_combatant = next_up
	BattleManager.current_state = BattleManager.BattleState.PLAYER_SELECTING
	BattleManager.pending_actions.assign([{"type": "attack", "combatant": hero}])
	_clock(BEAT, 0.56)
	BattleManager._stamp_beat(hero, true)
	var stamped: float = BattleManager._beat_bonus_for(hero)
	BattleManager.go_back_to_previous_player()
	var back_on: Combatant = BattleManager.current_combatant
	var kept: float = BattleManager._beat_bonus_for(hero)
	BattleManager.selection_order.assign(was[0])
	BattleManager.selection_index = was[1]
	BattleManager.current_combatant = was[2]
	BattleManager.current_state = was[3]
	BattleManager.pending_actions.assign(was[4])
	assert_gt(stamped, 0.0, "CONTROL: the press landed on the beat")
	assert_eq(back_on, hero, "CONTROL: Go Back returned to the hero")
	assert_eq(kept, 0.0, "a press taken back pays nothing")


func test_the_beat_bonus_reaches_the_crit_chance() -> void:
	var hero := _body("Hero")
	hero.speed = 0
	BattleManager.player_party = [hero]
	var base: float = BattleManager._calculate_crit_chance(hero, 0.0)
	var on: float = BattleManager._calculate_crit_chance(hero, 0.08)
	assert_almost_eq(on - base, 0.08, 0.0001, "the bonus adds to crit chance (base %.3f)" % base)


func test_rhythm_is_off_under_gut_and_with_the_music_switch() -> void:
	_clock(BEAT, 0.56)
	MusicMechanics.enabled_override = -1
	assert_eq(str(MusicRhythm.judge_now()["kind"]), "", "off under GUT unless a test opts in")
	MusicMechanics.enabled_override = 0
	assert_eq(str(MusicRhythm.judge_now()["kind"]), "", "the music kill switch (env COWIR_MUSIC_MECHANICS=0 lands here) turns it off")
	MusicMechanics.enabled_override = 1
	assert_eq(str(MusicRhythm.judge_now()["kind"]), "beat", "control: on when opted in")
	assert_eq(str(MusicRhythm.judge_now(true)["kind"]), "", "off under autobattle by default")


func test_an_off_or_neutral_bed_draws_no_extra_random_number_for_aggression() -> void:
	## #502's intensity lean always draws one number; aggression must add none unless the bed leans, or seeded battles shift.
	var foe := _body("Foe")
	var hero := _body("Hero")
	BattleManager.enemy_party = [foe]
	BattleManager.player_party = [hero]
	seed(0xBEA7)
	randf()
	var after_one := randf()
	for mode in ["off", "neutral"]:
		MusicMechanics.enabled_override = 0 if mode == "off" else 1
		_latch(NEUTRAL)
		seed(0xBEA7)
		BattleManager._apply_music_aggro(foe, {"type": "defer", "combatant": foe}, [hero], true)
		assert_eq(randf(), after_one, "%s: the hook draws exactly #502's one number, no more" % mode)
	MusicMechanics.enabled_override = 1
	var bal: Dictionary = MusicMechanics.table()["balance"]
	bal["aggr_offense_weight"] = 0.0001  # leaning but never swapping, so only the extra draw differs
	bal["aggro_max_shift"] = 0.0
	_latch(INTENSE)
	seed(0xBEA7)
	BattleManager._apply_music_aggro(foe, {"type": "defer", "combatant": foe}, [hero], true)
	assert_ne(randf(), after_one, "CONTROL: a leaning bed draws its own roll, so the arms above are not blind")
