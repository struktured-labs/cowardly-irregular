class_name MusicRhythm
extends RefCounted
## Beat-timed crits (Carmelo 2026-12-10): a player attack CONFIRMED on the battle music's beat gets a small crit bonus.
##
## Per-track timing is measured data in assets/audio/music_rhythm.json (cowir-music owns it): bpm, offset_ms (first
## downbeat), beats_per_bar, optional tempo_map [[start_s, bpm], ...] for tracks that drift, downbeat_confidence.
## The global knobs are MusicMechanics balance keys rhythm_* so they sit with the rest of #502's numbers.
##
## DESIGN DECISIONS (provisional, Carmelo playtests):
## - Sampled at the moment the player CONFIRMS the command, not when the hit lands, so animation speed is irrelevant.
## - Only player-controlled members, only physical attacks and physical abilities. Off under autobattle by default.
## - Position = stream position + time since the last mix - output latency (latency_comp), all converted to stream
##   time with the bed's pitch_scale (danger speeds a bed up to 1.15, so a real-time window is window_ms * pitch).
## - Loop-aware: near the end of a loop the first beat of the next pass counts too.
## - A downbeat only counts where downbeat_confidence >= rhythm_downbeat_min_confidence (bars are unreliable), or, in a song
##   below that, inside one of its bar_stretches [[from_s, to_s, phase_beats], ...]: where the mix and the separated
##   drums, bass and chords put the bar on the same beat for 12 bars or more. Elsewhere in such a song only the beat pays.
## - No track row, no bpm, or nothing playing: no window, bonus 0, no error.
## - Follows MusicMechanics.is_enabled (table, env COWIR_MUSIC_MECHANICS=0, forced off under GUT unless a test opts in).

const TABLE_PATH := "res://assets/audio/music_rhythm.json"

static var _tracks: Dictionary = {}
static var _clock: Callable = Callable()


static func tracks() -> Dictionary:
	if _tracks.is_empty():
		var text := FileAccess.get_file_as_string(TABLE_PATH)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		var rows: Variant = (parsed as Dictionary).get("tracks", {}) if parsed is Dictionary else {}
		_tracks = rows if rows is Dictionary else {}
	return _tracks


static func set_clock_for_tests(clock: Callable) -> void:
	_clock = clock


static func reset_for_tests() -> void:
	_tracks = {}
	_clock = Callable()
	_offsets.clear()
	suggested_delay_ms = 0


static func is_enabled(autobattle: bool = false) -> bool:
	if not MusicMechanics.is_enabled(autobattle):
		return false
	if not bool(MusicMechanics.balance("rhythm_enabled", true)):
		return false
	if autobattle and not bool(MusicMechanics.balance("rhythm_autobattle", false)):
		return false
	return true


## {stem, position_s, pitch_scale, length_s} of the audible bed, or {}.
static func clock() -> Dictionary:
	if _clock.is_valid():
		var c: Variant = _clock.call()
		return c if c is Dictionary else {}
	var loop := Engine.get_main_loop()
	var sm: Node = (loop as SceneTree).root.get_node_or_null("SoundManager") if loop is SceneTree else null
	if sm == null or not sm.has_method("playing_track_clock"):
		return {}
	var c2: Dictionary = sm.playing_track_clock()
	if c2.is_empty():
		return c2
	## Audio clock correction (real seconds), applied in stream time below.
	var lag := AudioServer.get_time_since_last_mix()
	if bool(MusicMechanics.balance("rhythm_latency_comp", true)):
		lag -= AudioServer.get_output_latency()
	c2["correction_s"] = lag
	return c2


## Beats elapsed since offset at stream time t_ms, following tempo_map when present. Also returns the local bpm.
static func _beats_at(row: Dictionary, t_ms: float) -> Vector2:
	var offset := float(row.get("offset_ms", 0.0))
	var segs: Array = []
	var tm: Variant = row.get("tempo_map", null)
	if tm is Array and not (tm as Array).is_empty():
		for s in tm:
			if s is Array and (s as Array).size() >= 2 and float(s[1]) > 0.0:
				segs.append(Vector2(float(s[0]) * 1000.0, float(s[1])))
	if segs.is_empty():
		var bpm := float(row.get("bpm", 0.0))
		return Vector2((t_ms - offset) * bpm / 60000.0, bpm)
	## Integrate bpm from 0 to t, then subtract the beats before offset.
	var integrate := func(x: float) -> Vector2:
		var beats := 0.0
		var local := float(segs[0].y)
		for i in segs.size():
			var start: float = 0.0 if i == 0 else float(segs[i].x)
			var end: float = float(segs[i + 1].x) if i + 1 < segs.size() else INF
			if x <= start:
				break
			local = float(segs[i].y)
			beats += (minf(x, end) - start) * local / 60000.0
		if x < 0.0:
			beats = x * float(segs[0].y) / 60000.0
		return Vector2(beats, local)
	var at_t: Vector2 = integrate.call(t_ms)
	var at_off: Vector2 = integrate.call(offset)
	return Vector2(at_t.x - at_off.x, at_t.y)


## Distance in stream ms from t_ms to the nearest grid line every `per` beats (1/subdivision for beats, bpb for bars).
## The bar's first beat (in beats from the row's own first) of the clear stretch holding t_s, or -1 outside every stretch.
static func _stretch_phase(row: Dictionary, t_s: float) -> float:
	var stretches: Variant = row.get("bar_stretches", [])
	for s in (stretches if stretches is Array else []):
		if s is Array and (s as Array).size() >= 3 and t_s >= float(s[0]) and t_s < float(s[1]):
			return float(s[2])
	return -1.0


## As _distance_ms, with the bar starting `phase` beats after the row's own first beat.
static func _distance_ms_from(row: Dictionary, t_ms: float, per: float, phase: float) -> float:
	var b := _beats_at(row, t_ms)
	if b.y <= 0.0:
		return INF
	var units := (b.x - phase) / per
	return absf(units - roundf(units)) * per * 60000.0 / b.y


static func _distance_ms(row: Dictionary, t_ms: float, per: float) -> float:
	var b := _beats_at(row, t_ms)
	if b.y <= 0.0:
		return INF
	var units := b.x / per
	return absf(units - roundf(units)) * per * 60000.0 / b.y


## Loop-aware distance: this pass's grid, the next pass's first line, and the previous pass's last line (0 = no loop).
static func _wrapped_distance_ms(row: Dictionary, t_ms: float, per: float, length_ms: float) -> float:
	var d := _distance_ms(row, t_ms, per)
	if length_ms <= 0.0:
		return d
	var start := _beats_at(row, 0.0)
	if start.y > 0.0:
		var u0 := start.x / per
		var first_ms := (ceilf(u0) - u0) * per * 60000.0 / start.y
		d = minf(d, (length_ms - t_ms) + first_ms)
	var end := _beats_at(row, length_ms)
	if end.y > 0.0:
		var ul := end.x / per
		var last_back_ms := (ul - floorf(ul)) * per * 60000.0 / end.y
		d = minf(d, t_ms + last_back_ms)
	return d


## The beat judgement at a clock sample: {kind: "downbeat"|"beat"|"", bonus, miss_ms}. Pure, so tests pin it.
static func judge(stem: String, position_s: float, pitch_scale: float = 1.0, length_s: float = 0.0, correction_s: float = 0.0) -> Dictionary:
	var none := {"kind": "", "bonus": 0.0, "miss_ms": INF}
	var row: Variant = tracks().get(stem, null)
	if not (row is Dictionary) or float((row as Dictionary).get("bpm", 0.0)) <= 0.0 or position_s < 0.0:
		return none
	var r := row as Dictionary
	var pitch := maxf(pitch_scale, 0.01)
	var t := (position_s + correction_s * pitch) * 1000.0
	var sub := maxi(1, int(MusicMechanics.balance("rhythm_subdivision", 1)))
	var bpb := maxf(1.0, float(r.get("beats_per_bar", 4)))
	var length_ms := length_s * 1000.0
	if length_ms <= 0.0:
		length_ms = float(r.get("length_s", 0.0)) * 1000.0
	if length_ms > 0.0:
		t = fposmod(t, length_ms)
	var beat_d := _wrapped_distance_ms(r, t, 1.0 / float(sub), length_ms)
	var bar_d := _wrapped_distance_ms(r, t, bpb, length_ms)
	## Windows are REAL milliseconds; stream time runs pitch times faster.
	var beat_win := float(MusicMechanics.balance("rhythm_window_ms", 80)) * pitch
	var bar_win := float(MusicMechanics.balance("rhythm_downbeat_window_ms", 110)) * pitch
	var bar_ok := float(r.get("downbeat_confidence", 0.0)) >= float(MusicMechanics.balance("rhythm_downbeat_min_confidence", 0.8))
	if not bar_ok:
		var phase := _stretch_phase(r, t / 1000.0)
		if phase >= 0.0:
			bar_ok = true
			bar_d = _distance_ms_from(r, t, bpb, phase)
	if bar_ok and bar_d <= bar_win:
		return {"kind": "downbeat", "bonus": float(MusicMechanics.balance("rhythm_downbeat_bonus", 0.15)), "miss_ms": bar_d / pitch}
	if beat_d <= beat_win:
		return {"kind": "beat", "bonus": float(MusicMechanics.balance("rhythm_beat_bonus", 0.08)), "miss_ms": beat_d / pitch}
	return {"kind": "", "bonus": 0.0, "miss_ms": beat_d / pitch}


## The judgement right now, from the live (or injected) clock. {} kind when off. The player answers what they HEAR, so late speakers
## (Settings, Sound Delay) are taken off here and only here: a Muse's entrance and her solo's lift are the game's own, on one clock.
static func judge_now(autobattle: bool = false) -> Dictionary:
	if not is_enabled(autobattle):
		return {"kind": "", "bonus": 0.0, "miss_ms": INF}
	var c := clock()
	if c.is_empty():
		return {"kind": "", "bonus": 0.0, "miss_ms": INF}
	return judge(str(c.get("stem", "")), float(c.get("position_s", -1.0)), float(c.get("pitch_scale", 1.0)), float(c.get("length_s", 0.0)), float(c.get("correction_s", 0.0)) - GameState.sound_delay_ms / 1000.0)


## A TV or wireless speakers play late by the SAME amount every time, and a player who answers what they hear lands late by that amount.
## A press at random is late by anything: twelve in a row this close together, this far behind, is not chance.
const LATE_PRESSES := 12
const LATE_SPREAD_MS := 45.0
const LATE_FROM_MS := 70.0
const LATE_STEP_MS := 50
static var _offsets: Array[float] = []
## What Settings > Sound Delay should be set to, 0 when there is nothing to say. The tip reads it.
static var suggested_delay_ms: int = 0


## Real ms from the nearest beat to a press now, late is positive; INF with no beat to miss.
static func press_offset_ms() -> float:
	if not is_enabled(false):
		return INF
	var c := clock()
	var row: Variant = tracks().get(str(c.get("stem", "")), null)
	if not (row is Dictionary) or float((row as Dictionary).get("bpm", 0.0)) <= 0.0 or float(c.get("position_s", -1.0)) < 0.0:
		return INF
	var pitch := maxf(float(c.get("pitch_scale", 1.0)), 0.01)
	var heard := float(c["position_s"]) + (float(c.get("correction_s", 0.0)) - GameState.sound_delay_ms / 1000.0) * pitch
	var b := _beats_at(row, heard * 1000.0)
	return (b.x - roundf(b.x)) * 60000.0 / (b.y * pitch) if b.y > 0.0 else INF


## Counts one press by hand. True when the last twelve say the speakers are late; suggested_delay_ms then holds the setting to try.
static func speakers_seem_late(offset_ms: float) -> bool:
	if not is_finite(offset_ms):
		return false
	_offsets.append(offset_ms)
	if _offsets.size() > LATE_PRESSES:
		_offsets.pop_front()
	if _offsets.size() < LATE_PRESSES:
		return false
	var mean := 0.0
	for o in _offsets:
		mean += o / LATE_PRESSES
	var spread := 0.0
	for o in _offsets:
		spread += (o - mean) * (o - mean) / LATE_PRESSES
	if mean < LATE_FROM_MS or sqrt(spread) > LATE_SPREAD_MS:
		return false
	suggested_delay_ms = GameState.sound_delay_ms + int(roundf(mean / LATE_STEP_MS)) * LATE_STEP_MS
	_offsets.clear()
	return suggested_delay_ms <= 250


## The audible bed as the player hears it now, {stem, position_s, pitch_scale} with the latency taken off, or {} when there is nothing to hear.
static func heard_now() -> Dictionary:
	var c := clock()
	if float(c.get("position_s", -1.0)) < 0.0 or (not _clock.is_valid() and not SoundManager.music_can_be_heard()):
		return {}
	var pitch := maxf(float(c.get("pitch_scale", 1.0)), 0.01)
	return {"stem": str(c.get("stem", "")), "position_s": float(c["position_s"]) + float(c.get("correction_s", 0.0)) * pitch, "pitch_scale": pitch}


## Solos closer than this are one appearance: she rests between two of her own, and hands over to another's.
const ACT_GAP_S := 3.0

## The next run of solos in `stem` whose first note comes after `pos`: one act per Muse in a row, [] when the song has none left this pass.
## An act: {instrument, entry (first note, a pick-up included), start (its first beat, where she lands), end, beats, parts [[from, to, index in solos], ...]}.
static func acts_ahead(stem: String, pos: float) -> Array:
	var row: Variant = tracks().get(stem, null)
	var solos: Variant = (row as Dictionary).get("solos", []) if row is Dictionary else []
	var acts: Array = []
	if not (solos is Array):
		return acts
	for i in (solos as Array).size():
		var s: Variant = solos[i]
		if not (s is Dictionary) or MusicMechanics.muse_for_instrument(str(s.get("instrument", ""))).is_empty():
			continue
		var start := float(s.get("start", 0.0))
		var end := float(s.get("end", start))
		var entry := minf(start, float(s.get("pickup", start)))
		if entry <= pos or end <= start:
			continue
		if not acts.is_empty() and entry - float(acts[-1]["end"]) > ACT_GAP_S:
			break
		if not acts.is_empty() and acts[-1]["instrument"] == str(s["instrument"]):
			acts[-1]["end"] = end
			acts[-1]["parts"].append([entry, end, i])
			continue
		acts.append({"instrument": str(s["instrument"]), "entry": entry, "start": start, "end": end, "beats": int(s.get("beats", 0)), "parts": [[entry, end, i]]})
	return acts


## Beats to a bar of the audible bed, 4 when it does not say.
static func bar_now() -> int:
	var row: Variant = tracks().get(str(clock().get("stem", "")), null)
	return maxi(1, int((row as Dictionary).get("beats_per_bar", 4))) if row is Dictionary else 4


## Where the audible bed is on its own beat grid: (beats since the first, real seconds a beat takes). (0, 0) with no row, no bed, or nothing to hear.
static func beats_now() -> Vector2:
	var c := clock()
	var row: Variant = tracks().get(str(c.get("stem", "")), null)
	if not (row is Dictionary) or float(c.get("position_s", -1.0)) < 0.0:
		return Vector2.ZERO
	if not _clock.is_valid() and not SoundManager.music_can_be_heard():
		return Vector2.ZERO
	var pitch := maxf(float(c.get("pitch_scale", 1.0)), 0.01)
	var b := _beats_at(row, (float(c["position_s"]) + float(c.get("correction_s", 0.0)) * pitch) * 1000.0)
	return Vector2(b.x, 60.0 / (b.y * pitch)) if b.y > 0.0 else Vector2.ZERO


## crit_shift + beat bonus, capped at music_crit_total_cap (DamageRules.crit_cap() still applies after).
static func music_crit_total(crit_shift: float, beat_bonus: float) -> float:
	if beat_bonus <= 0.0:
		return crit_shift
	return minf(crit_shift + beat_bonus, float(MusicMechanics.balance("music_crit_total_cap", 0.15)))


## Solos closer together than this are one passage: cutting the last one off means the run is owed whole.
const SOLO_RUN_GAP_S := 3.0


## Where the next fight should pick a song up, given where the last one left it (both in stream seconds, so danger's speed-up
## doesn't matter). On a beat. A passage that was cut off, or is less than lead_in_s away, is given back whole with lead_in_s
## before it: time for a Muse booked as the fight opens to come on. One more than reach_s away is brought as near, or a song
## with one late solo (battle_ghost's is at 1:43) would need five fights to get there. Past the last one, only an ending
## shorter than reach_s is played out: battle_snake's solo is at 0:14, with 2:21 behind it. 0.0 = from the top: no solos, a drifting tempo, or too near the end.
static func resume_point(row: Dictionary, left_at_s: float, length_s: float, lead_in_s: float = 4.0, reach_s: float = 30.0) -> float:
	var solos: Array = row.get("solos", [])
	var bpm := float(row.get("bpm", 0.0))
	if solos.is_empty() or bpm <= 0.0 or not bool(row.get("steady", false)) or left_at_s <= 0.0:
		return 0.0
	var beat := 60.0 / bpm
	var offset := float(row.get("offset_ms", 0.0)) / 1000.0
	var at := offset + floorf((left_at_s - offset) / beat) * beat
	var run_start := -1.0
	var run_enters := 0.0
	var run_end := 0.0
	for i in solos.size() + 1:
		var solo: Dictionary = solos[i] if i < solos.size() else {}
		var enters: float = float(solo.get("pickup", solo.get("start", INF)))
		if run_start >= 0.0 and enters - run_end >= SOLO_RUN_GAP_S:
			var ahead := at <= run_enters - lead_in_s
			if ahead and run_enters - at <= reach_s:
				break
			if ahead or left_at_s < run_end:
				at = run_start - ceilf((lead_in_s + run_start - run_enters) / beat) * beat
				break
			run_start = -1.0
		if solo.is_empty():
			if length_s - at > reach_s:
				return 0.0
			break
		if run_start < 0.0:
			run_start = float(solo["start"])
			run_enters = enters
		run_end = float(solo["end"])
	return at if at > 0.0 and at < length_s - 1.0 else 0.0
