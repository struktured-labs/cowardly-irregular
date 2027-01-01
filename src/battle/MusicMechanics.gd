class_name MusicMechanics
extends RefCounted
## Music-driven battle mechanics (issue #502, built 2026-12-07 by cowir-music).
##
## The battle music that is ACTUALLY AUDIBLE (SoundManager.playing_track_stem(), the file stem of the
## live player, which a crossfade hands over in one step) sets a battle MOOD each round:
##   intensity -1.0 (mellow) .. +1.0 (intense), and a lead instrument family.
## The mood drives four mechanics, every number in data/music_mechanics.json "balance":
##   1. Aggro lean   - intense music nudges enemies off Default/support turns into attacks; mellow music
##                     nudges plain enemy attacks into Default. A horizontal shift on the AI's own pick,
##                     never a rewrite (scripted boss beats, cadences and ultimates are untouched).
##   2. Crit shift   - intense music adds crit chance, mellow music removes it, for EVERY combatant
##                     (weather, not a party buff). Still under DamageRules.crit_cap(), never below 0.
##   3. Damage skew  - the existing variance roll leans toward its high end on intense tracks and its
##                     low end on mellow ones. Same range, so no new max or min hit.
##   4. Muse cameo   - rarely (once per battle by default) a little musician for the lead instrument
##                     appears and applies a small party-helping effect.
##
## DESIGN DECISIONS (made by the music lane; Carmelo asked for no design questions):
## - LATCHED PER ROUND. The mood is read at round start and held for the whole round, so a crossfade,
##   a stinger or a danger-bed swap mid-round can never flicker it. A stinger, victory bed, silence or any
##   track not in the table keeps the previous mood instead of resetting it.
## - SPEED-INDEPENDENT. Every effect is per round or per action, never per second, so battle speed and
##   64x autobattle give the same odds per turn (the Bravely Default song-buff exploit can't happen).
##   They stay on under autobattle; "active_in_autobattle": false turns them off there.
## - WEATHER FOR EVERYONE. Aggro, crit and skew apply to both sides. Cameos only ever help the party.
##   A Bard in the party makes a cameo more likely (cameo_bard_multiplier).
## - BOSSES lean at aggro_boss_scale strength, and a status cameo on a boss becomes a defense-down.
## - DEADZONE. |intensity| under mood_deadzone counts as neutral: no lean, no shift.
## - SHELVED IN #502 AND NOT BUILT: per-song stingers, muse lore. Beat-timed crits are MusicRhythm.gd (2026-12-10).
## - AGGRESSION (2026-12-10): enemies only. The AI's own pick is kept with chance factor/max(factors) and otherwise
##   swapped to the other side (attack <-> Default), which re-weights offense by 1 +/- a*aggr_offense_weight. Enemy
##   damage x (1 + a*aggr_damage_max). Bosses at aggro_boss_scale. Runs before the intensity aggro lean, which stays.
## - ONE Muse system: the roster, effects and the muse_answered event are MuseSystem's (data/muses.json).
##   A cameo and a Bard's petition share them; any appearance uses up the per-battle cameo.
##
## Off switches: "enabled": false in the table, env COWIR_MUSIC_MECHANICS=0, or MusicMechanics.enabled_override = 0.
## Debug: env COWIR_FORCE_CAMEO=1 makes a cameo fire on the first eligible round.

const TABLE_PATH := "res://data/music_mechanics.json"
## Per-stem moods, outside data/ so a mood row never reads as a bed consumer (test_every_authored_bed_has_a_consumer).
const MOODS_PATH := "res://assets/audio/battle_moods.json"

static var _table: Dictionary = {}
static var _moods: Dictionary = {}
## Test/debug: when set, used instead of the audible stem.
static var forced_stem: String = ""
## -1 follow table/env, 0 force off, 1 force on.
static var enabled_override: int = -1
## -1 follow env, 0 never force, 1 force a cameo on the first eligible round.
static var force_cameo_override: int = -1
static var _latched_stem: String = ""
static var _latched: Dictionary = {}
static var _cameos_this_battle: int = 0


static func table() -> Dictionary:
	if _table.is_empty():
		var text := FileAccess.get_file_as_string(TABLE_PATH)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		_table = parsed if parsed is Dictionary else {"enabled": false}
	return _table


## stem -> {intensity, instrument, ...}. Mutable so tests can add rows.
static func moods() -> Dictionary:
	if _moods.is_empty():
		var text := FileAccess.get_file_as_string(MOODS_PATH)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		var rows: Variant = (parsed as Dictionary).get("moods", {}) if parsed is Dictionary else {}
		_moods = rows if rows is Dictionary else {}
	return _moods


static func balance(key: String, fallback: Variant) -> Variant:
	return (table().get("balance", {}) as Dictionary).get(key, fallback)


static func is_enabled(autobattle: bool = false) -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	## Under GUT the mechanics are OFF unless a test opts in (enabled_override = 1): thousands of existing
	## tests pin exact crit/damage/AI numbers, and a battle bed left playing by an earlier test must not move them.
	if _under_gut():
		return false
	if OS.get_environment("COWIR_MUSIC_MECHANICS") == "0":
		return false
	if not bool(table().get("enabled", true)):
		return false
	if autobattle and not bool(balance("active_in_autobattle", true)):
		return false
	return true


static func _under_gut() -> bool:
	for a in OS.get_cmdline_args():
		if str(a).ends_with("gut_cmdln.gd"):
			return true
	return false


static func _sound_manager() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("SoundManager")
	return null


## The stem audibly playing now ("" when silent or unknown).
static func audible_stem() -> String:
	if forced_stem != "":
		return forced_stem
	var sm := _sound_manager()
	if sm != null and sm.has_method("playing_track_stem"):
		return str(sm.playing_track_stem())
	return ""


## {intensity, instrument, id} for a stem, or {} when the stem is not a mood-bearing battle track.
static func mood_for_stem(stem: String) -> Dictionary:
	var row: Variant = moods().get(stem, null)
	return (row as Dictionary) if row is Dictionary else {}


## Call at battle start: forget the last battle's mood and cameo count.
static func begin_battle() -> void:
	_latched_stem = ""
	_latched = {}
	_cameos_this_battle = 0


## Call at round start. Returns true when the latched mood CHANGED (so the caller logs it once).
static func latch_round() -> bool:
	var stem := audible_stem()
	var mood := mood_for_stem(stem)
	if mood.is_empty() or stem == _latched_stem:
		return false   # stinger / victory / silence / same track: keep what we had, no flicker
	_latched_stem = stem
	_latched = mood
	return true


static func latched_stem() -> String:
	return _latched_stem


static func latched_instrument() -> String:
	return str(_latched.get("instrument", ""))


## Raw latched intensity, deadzoned to 0, and 0 when off.
static func intensity(autobattle: bool = false) -> float:
	if not is_enabled(autobattle) or _latched.is_empty():
		return 0.0
	var i := clampf(float(_latched.get("intensity", 0.0)), -1.0, 1.0)
	if absf(i) < float(balance("mood_deadzone", 0.15)):
		return 0.0
	return i


static func mood_label(i: float) -> String:
	if i > 0.0:
		return "intense"
	if i < 0.0:
		return "mellow"
	return "neutral"


## What the music does to this fight, in the words the log uses, or "" when it does nothing. The foes' half is read from what moves
## THEM: Glacius's song is mellow by its words and still drives her on, and the line used to say that foes hang back.
static func sway_line(autobattle: bool = false) -> String:
	var i := intensity(autobattle)
	var a := aggression(autobattle)
	if i == 0.0 and a == 0.0:
		return ""
	var label := mood_label(i) if i != 0.0 else ("driving" if a > 0.0 else "gentle")
	var foes := "foes press the attack" if a > 0.0 else ("foes hang back" if a < 0.0 else "foes unmoved")
	return "%s - %s" % [label, foes] + (", crit %+d%%" % int(round(crit_shift(autobattle) * 100.0)) if i != 0.0 else "")


## Additive crit chance from the music (negative on mellow tracks).
static func crit_shift(autobattle: bool = false) -> float:
	return intensity(autobattle) * float(balance("crit_max_shift", 0.05))


## A variance roll in [lo, hi] skewed toward hi on intense music and lo on mellow. u is the uniform roll.
static func skewed_roll(lo: float, hi: float, u: float, autobattle: bool = false) -> float:
	var e := clampf(1.0 - intensity(autobattle) * float(balance("damage_skew_strength", 0.5)), 0.25, 4.0)
	return lerpf(lo, hi, pow(clampf(u, 0.0, 1.0), e))


## The chance an eligible enemy action gets leaned this round.
static func aggro_chance(is_boss: bool, autobattle: bool = false) -> float:
	var p := absf(intensity(autobattle)) * float(balance("aggro_max_shift", 0.25))
	if is_boss:
		p *= float(balance("aggro_boss_scale", 0.5))
	return clampf(p, 0.0, 1.0)


## What an enemy action should become: "attack", "defer", or "" (leave it).
## action_type is the action's "type"; ability_kind is the ability row's "type" for an "ability" action.
static func aggro_lean(action_type: String, ability_kind: String, is_boss: bool, roll: float, autobattle: bool = false) -> String:
	var i := intensity(autobattle)
	if i == 0.0 or roll >= aggro_chance(is_boss, autobattle):
		return ""
	## A row whose aggression says the opposite was corrected by hand; the mood its words were read as must not pull against it.
	if i * aggression(autobattle) < 0.0:
		return ""
	if i > 0.0:
		var passive := action_type == "defer" or (action_type == "ability" and ability_kind in ["healing", "support", "buff"])
		return "attack" if passive else ""
	return "defer" if action_type == "attack" else ""


## ---- Monster aggression (Carmelo 2026-12-10): enemies only, from the mood row's "aggression" else its intensity ----

## Latched aggression -1..1, deadzoned like intensity, and 0 when off.
static func aggression(autobattle: bool = false) -> float:
	if not is_enabled(autobattle) or _latched.is_empty():
		return 0.0
	var a := clampf(float(_latched.get("aggression", _latched.get("intensity", 0.0))), -1.0, 1.0)
	if absf(a) < float(balance("mood_deadzone", 0.15)):
		return 0.0
	return a


static func _scaled_aggression(is_boss: bool, autobattle: bool) -> float:
	var a := aggression(autobattle)
	return a * float(balance("aggro_boss_scale", 0.5)) if is_boss else a


## True for an enemy pick that hurts the party: an attack, a damage ability, or a support ability aimed at foes (a debuff).
static func is_offensive_pick(action_type: String, ability_kind: String, target_type: String) -> bool:
	if action_type == "attack":
		return true
	if action_type != "ability":
		return false
	if ability_kind in ["physical", "magic"]:
		return true
	return ability_kind == "support" and (target_type == "single_enemy" or target_type.contains("enemies"))


## The weight factor on an offensive (or defensive) enemy choice: 1 +/- a * aggr_offense_weight, floored so nothing hits zero.
static func offense_weight_factor(offensive: bool, is_boss: bool, autobattle: bool = false) -> float:
	var a := _scaled_aggression(is_boss, autobattle) * float(balance("aggr_offense_weight", 0.40))
	return maxf(float(balance("aggr_weight_floor", 0.1)), 1.0 + a if offensive else 1.0 - a)


## Chance the AI's pick survives the re-weighting: its factor over the larger of the two, so the favoured side always stays.
static func aggression_keep_chance(offensive: bool, is_boss: bool, autobattle: bool = false) -> float:
	var mine := offense_weight_factor(offensive, is_boss, autobattle)
	var other := offense_weight_factor(not offensive, is_boss, autobattle)
	return clampf(mine / maxf(mine, other), 0.0, 1.0)


## What an enemy pick becomes under the music's aggression: "attack", "defer" or "" (keep it).
static func aggression_swap(action_type: String, ability_kind: String, target_type: String, is_boss: bool, roll: float, autobattle: bool = false) -> String:
	if aggression(autobattle) == 0.0:
		return ""
	if not (action_type in ["attack", "defer", "ability"]):
		return ""
	var offensive := is_offensive_pick(action_type, ability_kind, target_type)
	if roll < aggression_keep_chance(offensive, is_boss, autobattle):
		return ""
	return "defer" if offensive else "attack"


## Enemy outgoing damage factor: 1 + a * aggr_damage_max (bosses at aggro_boss_scale).
static func enemy_damage_factor(is_boss: bool, autobattle: bool = false) -> float:
	return maxf(0.0, 1.0 + _scaled_aggression(is_boss, autobattle) * float(balance("aggr_damage_max", 0.08)))


## The Muse (MuseSystem roster row, with "id" and "family") whose cameo this instrument family brings, or {}.
static func muse_for_instrument(family: String) -> Dictionary:
	var muse_id := str((table().get("instrument_muse", {}) as Dictionary).get(family, ""))
	var out := MuseSystem.muse(muse_id) if muse_id != "" else {}
	if not out.is_empty():
		out["family"] = family
	return out


## Who the song playing can bring on: the Muse of its first solo that a Muse holds, or {}. Who really comes, and when, is the solo MuseCue waits for.
## struktured: a Muse must be the instrument you hear, so a song without such a solo brings nobody.
static func muse_of_the_song() -> Dictionary:
	var row: Variant = MusicRhythm.tracks().get(str(MusicRhythm.clock().get("stem", "")), {})
	var solos: Variant = (row as Dictionary).get("solos", []) if row is Dictionary else []
	for s in (solos if solos is Array else []):
		var m := muse_for_instrument(str(s.get("instrument", "")))
		if not m.is_empty():
			return m
	return {}


## One a battle, cameos and answered petitions together, so a Bard cannot chain them.
static func a_muse_has_come() -> bool:
	return _cameos_this_battle >= int(balance("cameo_max_per_battle", 1))


## Any Muse appearance (a petition answer too) uses up this battle's cameo, so a Muse never doubles up.
static func note_muse_appeared() -> void:
	_cameos_this_battle += 1


static func _force_cameo() -> bool:
	if force_cameo_override >= 0:
		return force_cameo_override == 1
	return OS.get_environment("COWIR_FORCE_CAMEO") == "1"


## Roll this round's cameo. Returns the muse row or {}. Applying it counts against the per-battle cap.
static func roll_cameo(round_num: int, has_bard: bool, roll: float, autobattle: bool = false) -> Dictionary:
	if not is_enabled(autobattle) or _latched.is_empty():
		return {}
	if round_num < int(balance("cameo_min_round", 2)):
		return {}
	if a_muse_has_come():
		return {}
	var chance := float(balance("cameo_chance_per_round", 0.12))
	if has_bard:
		chance *= float(balance("cameo_bard_multiplier", 1.5))
	if not _force_cameo() and roll >= chance:
		return {}
	## The caller books her, which spends the battle's one (BattleManager._book_muse).
	return muse_of_the_song()


## Test helper: drop the cached table and all state.
static func reset_for_tests() -> void:
	_table = {}
	_moods = {}
	forced_stem = ""
	enabled_override = -1
	force_cameo_override = -1
	begin_battle()
