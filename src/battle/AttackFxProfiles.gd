class_name AttackFxProfiles
extends RefCounted
## Per-class ATTACK STYLE: what a plain attack draws on top of its weapon spark, keyed by job id in
## data/attack_fx_profiles.json. Data only — the drawing is AttackSignatureFx, the hook is
## BattleScene._play_class_attack_fx. Tune by editing the JSON; extend to abilities by keying more ids.
##
## ⛔ OVERLAY ONLY. Nothing here reaches an actor's sprite texture or frames (the party's art is the
## artist's own work). ⛔ PACING AND BALANCE STAY OUT: a profile may not carry hit-stop, stage hold,
## damage, hit counts or speed (FORBIDDEN_KEYS) — those are Carmelo's ruling, not a VFX knob.

const PATH := "res://data/attack_fx_profiles.json"
## The five starter classes must each resolve their OWN profile (a missing one silently fell to "plain").
const STARTER_CLASSES: Array[String] = ["fighter", "mage", "cleric", "rogue", "bard"]
const SIGNATURES: Array[String] = ["heavy_slash", "twin_streak", "arcane_glyph", "holy_ring", "sound_ripple", "plain"]
## An attack holds the stage for at least 0.62 s (BattleScene._on_action_executing) and makes contact
## ~0.17 s in, so an overlay that is gone 0.45 s after contact can never outlive its own turn.
const OVERLAY_BUDGET_SEC := 0.45
## Ceiling on a class's extra camera trauma (BattleScene.HIT_TRAUMA tops out at 0.65 on its own).
const MAX_SHAKE_BONUS := 0.35
## Ceiling on the target's white-out hold — a shader parameter only, it holds no timer the turn waits on.
const MAX_FLASH_HOLD := 0.08
## Ceiling on a full-screen tint's alpha; it is skipped entirely under Reduce Flashes.
const MAX_SCREEN_TINT := 0.15
const FORBIDDEN_KEYS: Array[String] = ["hitstop", "hit_stop", "hold", "presentation_hold", "damage", "power", "hits", "hit_count", "time_scale", "speed", "lunge"]
## BattleJuice.Tier, by value (FULL 0 · REDUCED 1 · MINIMAL 2 · OFF 3), so this stays a plain static class.
const TIER_FULL := 0
const TIER_OFF := 3

static var _cache: Dictionary = {}


static func load_profiles(path: String = PATH) -> Dictionary:
	if path == PATH and not _cache.is_empty():
		return _cache
	var out: Dictionary = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary and (parsed as Dictionary).get("profiles", null) is Dictionary:
			out = (parsed as Dictionary)["profiles"]
	if path == PATH:
		_cache = out
	return out


static func clear_cache() -> void:
	_cache = {}


## A job's profile (a copy, with "id" naming which entry answered), else "default", else a plain one.
static func profile_for(job_id: String, profiles: Dictionary = {}) -> Dictionary:
	var table: Dictionary = profiles if not profiles.is_empty() else load_profiles()
	var key: String = job_id if table.has(job_id) else "default"
	var p: Dictionary = (table.get(key, {"signature": "plain"}) as Dictionary).duplicate(true)
	p["id"] = key
	return p


## The job id that styles a combatant's plain attack; "" for monsters and anything jobless.
static func job_id_of(c: Object) -> String:
	if c == null or not is_instance_valid(c):
		return ""
	if c.has_meta("monster_type"):
		return ""
	if not ("job" in c):
		return ""
	var job: Variant = c.get("job")
	if job is Dictionary:
		return str((job as Dictionary).get("id", ""))
	return ""


static func color_of(profile: Dictionary, key: String, fallback: Color = Color.WHITE) -> Color:
	var raw: String = str(profile.get(key, ""))
	return Color.from_string(raw, fallback) if raw != "" else fallback


## Seconds from contact until the last stroke of this profile is gone.
static func overlay_seconds(profile: Dictionary) -> float:
	var strokes: int = maxi(1, int(profile.get("strokes", 1)))
	return float(profile.get("stagger", 0.0)) * float(strokes - 1) + float(profile.get("freeze", 0.0)) + float(profile.get("life", 0.2))


## The class's extra camera trauma for a hit of weight `w`. Zero when Screen Shake is off, below the FULL
## tier (2x+, turbo, the console keep their own quieter feel), and for a chip hit under `from` (the scene
## passes its HIT_TRAUMA_FROM: a hit that doesn't matter stays as quiet as it always was).
static func shake_amount(profile: Dictionary, w: float, tier: int, shake_on: bool, from: float = 0.10) -> float:
	if not shake_on or tier != TIER_FULL or w < from:
		return 0.0
	var bonus: float = clampf(float(profile.get("shake_bonus", 0.0)), 0.0, MAX_SHAKE_BONUS)
	return bonus * (0.5 + 0.5 * clampf(w, 0.0, 1.0))


## The white-out hold on the struck target; none under Reduce Flashes.
static func flash_hold(profile: Dictionary, flashes_reduced: bool) -> float:
	if flashes_reduced:
		return 0.0
	return clampf(float(profile.get("flash_hold", 0.0)), 0.0, MAX_FLASH_HOLD)


## The full-screen tint's alpha; none under Reduce Flashes or below FULL.
static func screen_tint(profile: Dictionary, tier: int, flashes_reduced: bool) -> float:
	if flashes_reduced or tier != TIER_FULL:
		return 0.0
	return clampf(float(profile.get("screen_tint", 0.0)), 0.0, MAX_SCREEN_TINT)


## Particles in the class's burst; Reduce Flashes caps it like the weapon burst (BattleScene caps that at 12).
static func burst_count(profile: Dictionary, tier: int, flashes_reduced: bool) -> int:
	var n: int = int(profile.get("burst_count", 0))
	if tier != TIER_FULL:
		n = mini(n, 6)
	if flashes_reduced:
		n = mini(n, 8)
	return maxi(n, 0)


## The Screen Shake setting (GameState.screen_shake_enabled), read the way BattleJuice reads it.
static func shake_allowed() -> bool:
	return not (GameState and "screen_shake_enabled" in GameState and not GameState.screen_shake_enabled)


## The Reduce Flashes setting (GameState.reduce_flashes).
static func flashes_reduced() -> bool:
	return bool(GameState.reduce_flashes) if (GameState and "reduce_flashes" in GameState) else false


## Everything wrong with a profile table, as readable lines; empty = sound. The tests and the
## loader's callers share it, so a removed or mistyped class reds with its name.
static func problems(profiles: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for job in STARTER_CLASSES:
		if not profiles.has(job):
			out.append("%s has no profile (it would fall back to 'default')" % job)
			continue
		var p: Dictionary = profiles[job]
		var key: String = "%s|%s" % [str(p.get("signature", "")), str(p.get("color", ""))]
		if seen.has(key):
			out.append("%s draws exactly what %s draws (%s)" % [job, seen[key], key])
		seen[key] = job
		if str(p.get("signature", "plain")) == "plain":
			out.append("%s is plain — a starter class must have a signature" % job)
	for id in profiles.keys():
		var p2: Variant = profiles[id]
		if not (p2 is Dictionary):
			out.append("%s is not an object" % id)
			continue
		var prof: Dictionary = p2
		if not SIGNATURES.has(str(prof.get("signature", ""))):
			out.append("%s: unknown signature '%s'" % [id, str(prof.get("signature", ""))])
		for k in FORBIDDEN_KEYS:
			if prof.has(k):
				out.append("%s carries '%s' — pacing/balance is not a VFX knob" % [id, k])
		if overlay_seconds(prof) > OVERLAY_BUDGET_SEC + 0.0001:
			out.append("%s overlay lasts %.3f s > budget %.2f s" % [id, overlay_seconds(prof), OVERLAY_BUDGET_SEC])
		if float(prof.get("shake_bonus", 0.0)) > MAX_SHAKE_BONUS or float(prof.get("shake_bonus", 0.0)) < 0.0:
			out.append("%s shake_bonus out of [0, %.2f]" % [id, MAX_SHAKE_BONUS])
		if float(prof.get("flash_hold", 0.0)) > MAX_FLASH_HOLD:
			out.append("%s flash_hold over %.2f" % [id, MAX_FLASH_HOLD])
		if float(prof.get("screen_tint", 0.0)) > MAX_SCREEN_TINT:
			out.append("%s screen_tint over %.2f" % [id, MAX_SCREEN_TINT])
	return out
