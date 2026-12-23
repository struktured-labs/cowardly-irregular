## RebalanceDaemon — proposes LLM-guided game_constants adjustments
## based on recent EventLog signals.
##
## Per user directive 2026-06-22 ("the game needs to be constantly
## attempting to rebalance itself using the llm as guidance"), the
## daemon listens for high-signal events (party wipes, boss defeats)
## and asks the LLM whether the game's difficulty needs a nudge.
##
## Trust tier (per the directive):
##   - The LLM PROPOSES adjustments — small game_constants deltas
##     (exp_multiplier ±5%, gold_multiplier ±5%, encounter_rate
##     ±10%, etc).
##   - The daemon applies small proposals automatically when their
##     confidence is high and they're within the safe-delta cap.
##   - Larger proposals are surfaced as PENDING for the player to
##     review (UI lands in a follow-up tick).
##
## Full pipeline (ticks 41-49):
##   consider()         (tick 41) creates a proposal record with
##                                status='stub'. Pure-sync.
##   request_llm_proposal (tick 43) fills the proposal from the LLM,
##                                  status flows stub → awaiting_llm →
##                                  proposed | failed_*. Async.
##   try_auto_apply     (tick 45) routes by safety check:
##                                  status → applied | applied_no_change
##                                          | needs_review | rejected
##   force_apply        (tick 48) player-consent path. Still enforces
##                                ALLOWED_CONSTANTS.
##   dismiss            (tick 48) move to applied[] with
##                                status='dismissed'.
##
## State lives on GameState (var rebalance_daemon: RebalanceDaemon)
## so save/load can persist the pending + applied histories without
## an extra autoload.

class_name RebalanceDaemon
extends RefCounted

## Every line consider() writes to the player's log, as a value a test can count.
signal logged(line: String)

## Trigger types — what kind of event provoked a rebalance consideration.
## Match EventLog.TYPE_* constants where there's overlap so the daemon
## can be wired without translation.
const TRIGGER_PARTY_WIPE := "party_wipe"
const TRIGGER_BOSS_DEFEAT := "boss_defeat"
const TRIGGER_AREA_ENTERED := "area_entered"
const TRIGGER_LEVEL_UP := "level_up"
const TRIGGER_MANUAL := "manual"
## Throttled only by EACH OTHER: a boss win's own level_up claimed the window and its boss_defeat was dropped (11 in his logs).
const SIGNIFICANT_TRIGGERS: Array[String] = [TRIGGER_PARTY_WIPE, TRIGGER_BOSS_DEFEAT]

## What each trigger MEANS, spelled out for the model. The prompt used to carry the bare name, so the model invented
## the implication: his saves hold XP boosts applied for entering Eldertree Hollow and Sandrift and for a level-up,
## each at exactly the 0.7 auto-apply threshold. Progress is not a difficulty signal; only the evidence is.
const EVENT_MEANINGS := {
	TRIGGER_PARTY_WIPE: "The whole party was defeated. This is the strongest sign the game may be TOO HARD here.",
	TRIGGER_BOSS_DEFEAT: "The party beat a boss. That is evidence they CAN handle this part of the game; it is never by itself a reason to make anything easier or more generous.",
	TRIGGER_AREA_ENTERED: "The player walked into a new area. That says nothing about difficulty by itself: judge ONLY from the recent events, and choose no_change unless they show the party struggling or coasting.",
	TRIGGER_LEVEL_UP: "A party member levelled up, so the party just got STRONGER. That is progress, not a difficulty problem: making the game easier or more generous because of it compounds the gain. Choose no_change unless the recent events show a real problem.",
	TRIGGER_MANUAL: "The player asked for a review of the difficulty curve. Judge from the recent events.",
}


## Schema the LLM response must match. LLMService._guard_json validates
## required keys + type/enum constraints; deeper delta-level validation
## happens in the apply path (tick 44+).
##
## verdict — overall direction. 'no_change' means LLM thinks the curve
## is fine; daemon records the proposal but applies zero deltas.
## confidence — LLM's self-assessment (0.0-1.0). Used by the apply
## layer to decide auto-apply vs surface-for-review.
## deltas — the actual adjustments. Each entry is { constant: String,
## multiplier: float, reason: String }. Schema validates Array; per-
## entry checks happen later.
## reason — short prose explanation for the diegetic "what did the AI
## change for me" surface.
## `deltas` is checked in request_llm_proposal, not here: a no_change reply may leave it out, and the guard would drop it.
const REBALANCE_SCHEMA: Dictionary = {
	"verdict":    ["nudge_easier", "nudge_harder", "no_change"],
	"confidence": "float",
	"reason":     "String",
}


## What the server constrains the reply to. Built from the guard above it had no `deltas`, so a nudge could not say what it moved.
static func wire_schema() -> Dictionary:
	var delta := {
		"type": "object",
		"properties": {"constant": {"enum": ALLOWED_CONSTANTS}, "multiplier": {"type": "number"}, "reason": {"type": "string"}},
		"required": ["constant", "multiplier", "reason"],
	}
	return {
		"type": "object",
		"properties": {
			"verdict": {"enum": REBALANCE_SCHEMA["verdict"]},
			"confidence": {"type": "number"},
			"deltas": {"type": "array", "maxItems": 1, "items": delta},
			"reason": {"type": "string"},
		},
		"required": ["verdict", "confidence", "deltas", "reason"],
	}


## Safe multiplier band. Deltas outside [SAFE_DELTA_MIN, SAFE_DELTA_MAX]
## go into the review queue instead of auto-applying. Tunable so a
## settings panel can be more/less conservative later.
const SAFE_DELTA_MIN: float = 0.85
const SAFE_DELTA_MAX: float = 1.15

## Triggers that say nothing about difficulty by themselves (EVENT_MEANINGS); a nudge from one is never applied unasked.
const NO_EVIDENCE_TRIGGERS: Array[String] = [TRIGGER_LEVEL_UP, TRIGGER_AREA_ENTERED]

## The recent events that can show the curve is off; without one, a trigger that is no evidence itself leaves nothing to judge.
const EVIDENCE_EVENTS: Array[String] = [EventLog.TYPE_PARTY_WIPE, EventLog.TYPE_BOSS_DEFEAT]

## Confidence threshold for auto-apply. Below this and the proposal
## goes to review even if deltas are in the safe band.
const AUTO_APPLY_CONFIDENCE: float = 0.7

## The trigger a player's own reset is logged under; not a TRIGGER_ const because nothing fires it.
const RESET_TRIGGER := "manual_reset"

## The player's words for each trigger; the review panel showed the raw token ("level_up").
const WORDS_FOR_TRIGGER := {
	RESET_TRIGGER: "your reset",
	TRIGGER_PARTY_WIPE: "a party wipe",
	TRIGGER_BOSS_DEFEAT: "a boss win",
	TRIGGER_LEVEL_UP: "a level-up",
	TRIGGER_AREA_ENTERED: "entering a new area",
	TRIGGER_MANUAL: "a manual request",
}

## CUMULATIVE bound, measured 2026-09-10. SAFE_DELTA_MIN/MAX bound ONE application
## and nothing bounded the total, so applies compound: at the band edge 10 reach
## 4.05x the authored value, 20 reach 16.37x, 50 reach 1083x — and downward 50
## reach 0.0003x, which makes grinding impossible. The dials are exp_multiplier /
## gold_multiplier / encounter_rate, the whole economy, and game_constants
## persists to the save. Triggers are area-entered, party-wipe, boss-defeat and
## level-up, so twenty applications is an ordinary playthrough.
##
## Deliberately the SAME authored pair, applied to total drift from the AUTHORED
## DEFAULT rather than to a single step — a bound from the contract
## (GameState.DEFAULT_GAME_CONSTANTS) rather than from whatever the value happens
## to be, so it cannot be walked outward one application at a time. Widening the
## daemon's reach is one edit here and struktured's call, not mine.
const CUMULATIVE_DELTA_MIN: float = SAFE_DELTA_MIN
const CUMULATIVE_DELTA_MAX: float = SAFE_DELTA_MAX


## Safelist of game_constants the daemon is allowed to nudge. Anything
## outside this list gets rejected at apply time — no surprise edits
## to story flags, save corruption, or anything load-bearing.
const ALLOWED_CONSTANTS: Array[String] = [
	"exp_multiplier",
	"gold_multiplier",
	"encounter_rate",
]

## Cap on how many proposals we'll hold pending review. Older proposals
## get dropped (oldest first) — same ring pattern as EventLog.
const PENDING_CAP: int = 20

## Cap on applied-history retention. Useful for the "what did the AI
## change for me last hour" diegetic surface.
const APPLIED_CAP: int = 50

## Minimum seconds between consider() calls regardless of trigger.
## Without this, a flurry of TYPE_AREA_ENTERED events could spam the
## LLM. Set on the daemon instance so a future settings panel can
## tune the cadence.
var min_consideration_interval_sec: float = 60.0

var pending: Array[Dictionary] = []
var applied: Array[Dictionary] = []
var _last_consideration_ts: int = 0
## When a SIGNIFICANT trigger was last considered; session-only, so the first after a load always goes through.
var _last_significant_ts: int = 0


## Public entry point. GameLoop calls this from party_wipe / boss_defeat
## / level_up handlers (and any future trigger site). Returns true if
## the trigger was actually considered, false if it was throttled by
## the cadence guard.
##
## SYNCHRONOUS — records a proposal with status='stub' and returns.
## GameLoop's _kick_off_rebalance_fetch.call_deferred then awaits
## request_llm_proposal which flips the status through awaiting_llm →
## proposed | failed_*.
## Triggers refused by the throttle since the last consideration. A party levelling together sent five in one second,
## each its own log line (45 of one 7,481-line play log); the first is printed, the rest are counted.
var throttled_since_last: int = 0


func consider(trigger_type: String, context: Dictionary) -> bool:
	var now: int = int(Time.get_unix_time_from_system())
	var significant: bool = trigger_type in SIGNIFICANT_TRIGGERS
	var since: int = _last_significant_ts if significant else _last_consideration_ts
	var elapsed: int = now - since
	# A FUTURE-dated stamp is not a baseline. last_consideration_ts persists in the
	# save and is WALL CLOCK, so loading a save written under a clock that is ahead
	# makes this subtraction negative — and `< interval` then throttles for the
	# whole offset. Measured: 6h ahead (an ordinary dual-boot RTC mismatch) disables
	# the daemon for six hours of play; a badly wrong clock disables it for a year.
	# from_dict's max(0, raw_ts) guards a NEGATIVE stored value and not a future one.
	# Same shape as the conversation-reward backstop fixed 2026-09-10: a signed
	# subtraction thresholded in one direction only.
	if elapsed < 0:
		elapsed = int(min_consideration_interval_sec)
	if since > 0 and elapsed < int(min_consideration_interval_sec):
		throttled_since_last += 1
		if significant:
			_log("[REBALANCE] held %s: %ds since the last one was considered (needs %ds)" % [
				trigger_type, elapsed, int(min_consideration_interval_sec)])
		elif throttled_since_last == 1:
			_log("[REBALANCE] throttled (%ds since last) — trigger=%s; further throttled triggers are counted" % [
				elapsed, trigger_type])
		return false
	_last_consideration_ts = now
	if significant:
		_last_significant_ts = now
	if throttled_since_last > 1:
		_log("[REBALANCE] %d triggers were throttled since the last consideration" % throttled_since_last)
	throttled_since_last = 0
	# Stub proposal — what the LLM-driven version will eventually return.
	# Recorded so the pending UI (later tick) has something to display
	# and so tests can assert the daemon was reached.
	var proposal: Dictionary = {
		"trigger": trigger_type,
		"ts": now,
		"context_summary": _summarize_context(context),
		"status": "stub",  # request_llm_proposal flips to awaiting_llm → proposed
		"deltas": [],
		"boss_fight": bool(context.get("boss_fight", false)),
	}
	pending.append(proposal)
	while pending.size() > PENDING_CAP:
		pending.pop_front()
	_log("[REBALANCE] considered trigger=%s context=%s (awaiting LLM proposal)"
		% [trigger_type, proposal["context_summary"]])
	return true


func _log(line: String) -> void:
	print(line)
	logged.emit(line)


## A boss wall is beaten by grinding (struktured, Rat King no-nerf ruling); a wipe there must never cut encounters.
static func boss_safe_deltas(deltas: Array, boss_fight: bool) -> Array:
	if not boss_fight:
		return deltas
	return deltas.filter(func(d): return not (d is Dictionary and str(d.get("constant", "")) == "encounter_rate" and float(d.get("multiplier", 1.0)) < 1.0))


## Build the LLM prompt for a rebalance consideration. Public so tests
## (and a future debug overlay) can inspect what the daemon would send
## without firing a real call.
func build_prompt(trigger_type: String, context: Dictionary, recent_events: Array = []) -> String:
	var lines: Array[String] = []
	lines.append("You are the difficulty curator for a JRPG. Most events need no change; nudge only when the evidence below shows the curve is genuinely off.")
	lines.append("")
	lines.append("EVENT: %s" % trigger_type)
	var meaning: String = str(EVENT_MEANINGS.get(trigger_type, ""))
	if meaning != "":
		lines.append("WHAT THIS EVENT MEANS: %s" % meaning)
	lines.append("CONTEXT:")
	for key in context.keys():
		var v_str: String = str(context[key])
		if v_str.length() > 200:
			v_str = v_str.substr(0, 197) + "..."
		lines.append("  %s: %s" % [str(key), v_str])
	if recent_events.size() > 0:
		lines.append("")
		lines.append("RECENT EVENTS (oldest first):")
		for ev in recent_events:
			if ev is Dictionary:
				lines.append("  [%s] %s" % [str(ev.get("type", "?")), str(ev.get("summary", "?"))])
	lines.append("")
	lines.append("Propose at most ONE small adjustment to game constants. Stay subtle (±15% max). If the curve looks fine, choose 'no_change'.")
	lines.append("")
	lines.append("Allowed constants:")
	lines.append("  exp_multiplier   (XP gain rate)")
	lines.append("  gold_multiplier  (gold drop rate)")
	lines.append("  encounter_rate   (random encounter frequency)")
	lines.append("")
	lines.append("Respond with JSON ONLY matching this shape:")
	lines.append("  { \"verdict\": \"nudge_easier\" | \"nudge_harder\" | \"no_change\",")
	lines.append("    \"confidence\": 0.0-1.0,")
	lines.append("    \"deltas\": [ { \"constant\": <name>, \"multiplier\": 0.85-1.15, \"reason\": <short string> } ],")
	lines.append("    \"reason\": \"short overall explanation for the player\" }")
	return "\n".join(lines)


## Async: ask the LLM to fill in a pending proposal. Caller is a Node
## that can await — see GameLoop's wipe / boss-defeat handlers.
## The line a player's log gets for each outcome. A `print` is invisible to a unit test, so the
## MESSAGE is a value and only the printing is untestable -- the five exits cannot drift apart, and a
## sixth outcome arriving without a line is a visible "" rather than a silent omission.
static func outcome_line(trigger: String, status: String, proposal: Dictionary = {}) -> String:
	match status:
		"failed_no_tree":
			return "[REBALANCE] %s produced no proposal — no scene tree" % trigger
		"failed_unavailable":
			return "[REBALANCE] %s produced no proposal — no LLM backend reachable" % trigger
		"failed_dialogue_off":
			return "[REBALANCE] %s produced no proposal — Dynamic Dialogue is off in Settings, and the daemon asks through it" % trigger
		"failed_fallback":
			return "[REBALANCE] %s produced no proposal — %s" % [trigger, fallback_cause(str(proposal.get("fail_reason", "")), str(proposal.get("fail_detail", "")))]
		"failed_bad_index":
			return "[REBALANCE] produced no proposal — index %d is outside pending[%d]" % [
				int(proposal.get("idx", -1)), int(proposal.get("pending", 0))]
		"proposed":
			var deltas: Variant = proposal.get("deltas", [])
			var n_deltas: int = (deltas as Array).size() if deltas is Array else 0
			return "[REBALANCE] %s -> %s (confidence %.0f%%, %d delta(s))" % [
				trigger, str(proposal.get("verdict", "?")),
				float(proposal.get("confidence", 0.0)) * 100.0, n_deltas]
	return ""


## True when the model has something to judge: the trigger itself is evidence, or a recent event is.
static func worth_asking(trigger: String, recent_events: Array) -> bool:
	if trigger not in NO_EVIDENCE_TRIGGERS:
		return true
	return recent_events.any(func(ev): return ev is Dictionary and str((ev as Dictionary).get("type", "")) in EVIDENCE_EVENTS)


## Drops a proposal the model could only answer "no_change" (9 of 9 in his 12-18 and 12-21 logs), so the one request slot stays free for dialogue.
func skip_if_nothing_to_judge(proposal_idx: int, recent_events: Array) -> bool:
	if proposal_idx < 0 or proposal_idx >= pending.size():
		return false
	var trigger: String = str(pending[proposal_idx].get("trigger", ""))
	if worth_asking(trigger, recent_events):
		return false
	# Marked, not removed: a boss win queued in the same frame is waiting on its own index. Only the tail is safe to drop.
	pending[proposal_idx]["status"] = "skipped"
	while not pending.is_empty() and str(pending.back().get("status", "")) == "skipped":
		pending.pop_back()
	_log("[REBALANCE] %s: no wipe or boss win lately, so the model was not asked" % trigger)
	return true


## Why a proposal fell back; his .760 log blamed "the model's reply" for a request a scene change had cancelled.
static func fallback_cause(reason: String, detail: String = "") -> String:
	match reason:
		"request failed or cancelled":
			if detail != "":
				return "the model never answered: %s" % detail
			return "the request was cancelled, failed or timed out before the model answered"
		"no ready backend", "backend cannot produce JSON":
			return "no backend could answer (%s)" % reason
		"deltas not a list":
			return "the model's list of changes was missing or not a list"
	return "the model's reply was not usable"


## Returns true on success (proposal updated with deltas), false if
## the proposal idx is invalid OR LLM unavailable OR fallback was hit.
func request_llm_proposal(proposal_idx: int, recent_events: Array = []) -> bool:
	if proposal_idx < 0 or proposal_idx >= pending.size():
		# The only exit that said nothing. consider() has already promised "awaiting LLM proposal".
		print(outcome_line("", "failed_bad_index", {"idx": proposal_idx, "pending": pending.size()}))
		return false
	var proposal: Dictionary = pending[proposal_idx]
	var trigger: String = str(proposal.get("trigger", ""))
	var context_summary: String = str(proposal.get("context_summary", ""))
	# Reconstruct minimal context for the prompt — full context was
	# summarized to a string at consider() time. The summary is enough
	# for the LLM to react; richer context is a future ehancement.
	var ctx: Dictionary = {"summary": context_summary}
	var boss_fight: bool = bool(proposal.get("boss_fight", false))
	if boss_fight:
		ctx["boss_fight"] = "yes: grinding is how this wall is meant to be beaten, so do NOT lower encounter_rate"
	var prompt: String = build_prompt(trigger, ctx, recent_events)
	proposal["status"] = "awaiting_llm"
	proposal["prompt_chars"] = prompt.length()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		proposal["status"] = "failed_no_tree"
		print(outcome_line(str(trigger), str(proposal["status"]), proposal))
		return false
	var svc: Node = tree.root.get_node_or_null("LLMService")
	# is_available() is false for the toggle too; a toggle is not an unreachable server.
	if svc != null and "llm_enabled" in svc and not bool(svc.llm_enabled):
		proposal["status"] = "failed_dialogue_off"
		print(outcome_line(str(trigger), str(proposal["status"]), proposal))
		return false
	if svc == null or not svc.has_method("complete_json") or not svc.is_available():
		proposal["status"] = "failed_unavailable"
		print(outcome_line(str(trigger), str(proposal["status"]), proposal))
		return false
	var fallback: Variant = null
	var report: Dictionary = {}
	var result: Variant = await svc.complete_json(prompt, REBALANCE_SCHEMA, fallback, {"report": report, "wire_schema": wire_schema(), "outlives_scene_change": true})
	if not (result is Dictionary):
		proposal["status"] = "failed_fallback"
		proposal["fail_reason"] = str(report.get("reason", ""))
		proposal["fail_detail"] = str(report.get("detail", ""))
		print(outcome_line(str(trigger), str(proposal["status"]), proposal))
		return false
	var r: Dictionary = result as Dictionary
	## A nudge must say what it moves; "nothing to change" needs no list (his .758 log: three right answers dropped as unusable).
	var deltas: Variant = r.get("deltas", [] if str(r.get("verdict", "")) == "no_change" else null)
	if not (deltas is Array):
		proposal["status"] = "failed_fallback"
		proposal["fail_reason"] = "deltas not a list"
		print(outcome_line(str(trigger), str(proposal["status"]), proposal))
		return false
	_canonical_constants(deltas as Array)
	var kept: Array = boss_safe_deltas(deltas as Array, boss_fight)
	if kept.size() < (deltas as Array).size():
		_log("[REBALANCE] %s dropped an encounter_rate cut: a boss wall keeps its grind" % trigger)
	proposal["verdict"]    = str(r.get("verdict", "no_change")) if not (kept.is_empty() and not (deltas as Array).is_empty()) else "no_change"
	proposal["confidence"] = confidence_share(r.get("confidence", 0.0))
	proposal["deltas"]     = kept
	proposal["reason"]     = str(r.get("reason", ""))
	proposal["status"]     = "proposed"
	print(outcome_line(str(trigger), str(proposal["status"]), proposal))
	return true


## A confidence above 1 was given out of 100 ("40" is 40%, not 4000% that clears the auto-apply bar); anything outside 0..100 is no confidence.
static func confidence_share(said: Variant) -> float:
	var c: float = float(said) if (said is int or said is float or (said is String and (said as String).is_valid_float())) else 0.0
	if c > 1.0 and c <= 100.0:
		c /= 100.0
	return c if c >= 0.0 and c <= 1.0 else 0.0


## A delta naming a dial in its own case or separators ("EXP_MULTIPLIER", "gold multiplier") names that dial; anything else is left for the safelist to refuse.
static func _canonical_constants(deltas: Array) -> void:
	for d in deltas:
		if not (d is Dictionary) or not (d as Dictionary).has("constant"):
			continue
		var said: String = str(d["constant"]).strip_edges().to_lower().replace(" ", "_").replace("-", "_")
		for c in ALLOWED_CONSTANTS:
			if c == said:
				d["constant"] = c
				break


## Compress the context dict into a short string for logs + tests.
## Keeps the daemon decoupled from any specific event-data schema —
## context just gets summarized as best-effort key=value pairs.
func _summarize_context(context: Dictionary) -> String:
	var parts: Array[String] = []
	for key in context.keys():
		var v_str: String = str(context[key])
		if v_str.length() > 40:
			v_str = v_str.substr(0, 37) + "..."
		parts.append("%s=%s" % [str(key), v_str])
	return ", ".join(parts) if parts.size() > 0 else "(empty)"


## Result strings for try_auto_apply — keeps the caller's match arms
## stable even if the internal flow changes.
const APPLY_NO_CHANGE := "no_change"
const APPLY_APPLIED := "applied"
const APPLY_NEEDS_REVIEW := "needs_review"
const APPLY_REJECTED := "rejected"


## Try to auto-apply a proposal that's reached status='proposed'.
## Returns one of:
##   APPLY_NO_CHANGE   — verdict was 'no_change', nothing to apply,
##                       proposal logged into applied[] with empty deltas
##   APPLY_APPLIED     — all deltas were safe + confidence met threshold,
##                       written to game_constants and proposal moved to applied[]
##   APPLY_NEEDS_REVIEW — at least one delta was outside the safe band
##                        OR confidence was below threshold; proposal
##                        stays in pending[] with status='needs_review'
##                        for player UI to surface
##   APPLY_REJECTED    — proposal references an unsafe constant (not in
##                       ALLOWED_CONSTANTS), or proposal idx is invalid;
##                       proposal status set to 'rejected', NOT applied
##
## The caller is GameLoop's _kick_off_rebalance_fetch (after
## request_llm_proposal returns true). Settings UI will also call it
## when the player clicks "Apply" on a needs_review proposal.
func try_auto_apply(proposal_idx: int) -> String:
	if proposal_idx < 0 or proposal_idx >= pending.size():
		return APPLY_REJECTED
	var proposal: Dictionary = pending[proposal_idx]
	var verdict: String = str(proposal.get("verdict", ""))
	var confidence: float = float(proposal.get("confidence", 0.0))
	var deltas: Variant = proposal.get("deltas", [])
	if not (deltas is Array):
		proposal["status"] = "rejected"
		return APPLY_REJECTED
	# verdict='no_change' = LLM says the curve is fine. Move proposal
	# into applied[] for the diegetic log, but apply nothing.
	if verdict == "no_change":
		proposal["status"] = "applied_no_change"
		_move_to_applied(proposal_idx)
		return APPLY_NO_CHANGE
	# Reject malformed deltas before any other check — unknown
	# constants must never write into game_constants.
	for delta in deltas:
		if not (delta is Dictionary):
			proposal["status"] = "rejected"
			return APPLY_REJECTED
		var constant_name: String = str(delta.get("constant", ""))
		if constant_name not in ALLOWED_CONSTANTS:
			proposal["status"] = "rejected"
			return APPLY_REJECTED
	## A level-up or a new area is not evidence about difficulty, so a nudge from one waits for the player.
	if str(proposal.get("trigger", "")) in NO_EVIDENCE_TRIGGERS:
		proposal["status"] = "needs_review"
		return APPLY_NEEDS_REVIEW
	# Auto-apply gates: confidence + each multiplier in safe band.
	# Failing either sends the proposal to review, not rejection — the
	# constants ARE valid, just outside the auto-apply comfort zone.
	if confidence < AUTO_APPLY_CONFIDENCE:
		proposal["status"] = "needs_review"
		return APPLY_NEEDS_REVIEW
	for delta in deltas:
		var multiplier: float = float((delta as Dictionary).get("multiplier", 1.0))
		if multiplier < SAFE_DELTA_MIN or multiplier > SAFE_DELTA_MAX:
			proposal["status"] = "needs_review"
			return APPLY_NEEDS_REVIEW
	# All checks passed — apply the deltas to GameState.game_constants.
	var gs: Node = _resolve_game_state()
	if gs == null or not ("game_constants" in gs):
		# Can't apply without GameState — mark for review so the deltas
		# aren't lost.
		proposal["status"] = "needs_review"
		return APPLY_NEEDS_REVIEW
	var applied_changes: Array = []
	for delta in deltas:
		var d: Dictionary = delta
		var constant_name: String = str(d.get("constant", ""))
		var multiplier: float = float(d.get("multiplier", 1.0))
		if gs.game_constants.has(constant_name):
			var before: float = float(gs.game_constants[constant_name])
			var requested: float = before * multiplier
			var after: float = _clamp_to_authored_band(gs, constant_name, requested)
			gs.game_constants[constant_name] = after
			applied_changes.append({
				"constant":   constant_name,
				"before":     before,
				"after":      after,
				"multiplier": multiplier,
				"clamped":    not is_equal_approx(after, requested),
			})
	proposal["status"] = "applied"
	proposal["applied_changes"] = applied_changes
	_move_to_applied(proposal_idx)
	print("[REBALANCE] auto-applied %s — %s" % [str(proposal.get("verdict", "?")), summarize_applied(proposal)])
	return APPLY_APPLIED


## Force-apply a proposal that previously returned APPLY_NEEDS_REVIEW.
## Caller is the review UI — the player has explicitly seen the
## proposal's deltas and chosen to accept them. This bypasses the
## confidence + safe-band gates but STILL enforces the constant
## safelist — even with player consent, we don't let the LLM scribble
## into unknown game_constants keys.
##
## Returns APPLY_APPLIED on success, APPLY_REJECTED if the proposal
## references an unsafe constant or has malformed deltas.
## Refusal, recorded where the player can be told. The status and the reason are set together so a
## refused proposal cannot vanish from review without one.
func _reject(proposal: Dictionary, reason: String) -> String:
	proposal["status"] = "rejected"
	proposal["reject_reason"] = reason
	return APPLY_REJECTED


func force_apply(proposal_idx: int) -> String:
	if proposal_idx < 0 or proposal_idx >= pending.size():
		return APPLY_REJECTED
	var proposal: Dictionary = pending[proposal_idx]
	var deltas: Variant = proposal.get("deltas", [])
	if not (deltas is Array):
		return _reject(proposal, "the model's deltas were not a list")
	# Constant safelist still applies — player consent doesn't unlock
	# arbitrary writes.
	for delta in deltas:
		if not (delta is Dictionary):
			return _reject(proposal, "one of the model's deltas was malformed")
		var cname: String = str((delta as Dictionary).get("constant", ""))
		if cname not in ALLOWED_CONSTANTS:
			# request_llm_proposal checks deltas is an Array, not the names inside it, so a
			# model naming an unlisted constant reaches review and is refused only here.
			return _reject(proposal, "'%s' is not a dial this game lets the AI turn" % cname)
	var gs: Node = _resolve_game_state()
	if gs == null or not ("game_constants" in gs):
		return APPLY_REJECTED
	var applied_changes: Array = []
	for delta in deltas:
		var d: Dictionary = delta
		var constant_name: String = str(d.get("constant", ""))
		var multiplier: float = float(d.get("multiplier", 1.0))
		if gs.game_constants.has(constant_name):
			var before: float = float(gs.game_constants[constant_name])
			var requested: float = before * multiplier
			var after: float = _clamp_to_authored_band(gs, constant_name, requested)
			gs.game_constants[constant_name] = after
			applied_changes.append({
				"constant":   constant_name,
				"before":     before,
				"after":      after,
				"multiplier": multiplier,
				"clamped":    not is_equal_approx(after, requested),
			})
	proposal["status"] = "applied"
	proposal["applied_changes"] = applied_changes
	proposal["force_applied"] = true
	_move_to_applied(proposal_idx)
	print("[REBALANCE] applied on request %s — %s" % [str(proposal.get("verdict", "?")), summarize_applied(proposal)])
	return APPLY_APPLIED


## Dismiss a pending proposal without applying. Player has reviewed
## and rejected it. The proposal moves to applied[] with status
## 'dismissed' so the history surface shows it was considered — better
## than silent deletion when the player wants to know "what has the
## AI been proposing that I rejected".
##
## Returns true if a proposal was dismissed, false on bad idx.
func dismiss(proposal_idx: int) -> bool:
	if proposal_idx < 0 or proposal_idx >= pending.size():
		return false
	var proposal: Dictionary = pending[proposal_idx]
	proposal["status"] = "dismissed"
	_move_to_applied(proposal_idx)
	return true


## tick 57: reset every ALLOWED_CONSTANTS value back to 1.0 (default).
## Records the reset as an applied[] entry so the audit trail captures
## the player-initiated revert — better than silent restoration.
##
## Returns the dict of constants that actually changed: { name: before }.
## Empty dict when everything was already at default.
func reset_to_defaults() -> Dictionary:
	var gs: Node = _resolve_game_state()
	if gs == null or not ("game_constants" in gs):
		return {}
	var changed: Dictionary = {}
	for c in ALLOWED_CONSTANTS:
		if not gs.game_constants.has(c):
			continue
		var before: float = float(gs.game_constants[c])
		if abs(before - 1.0) < 0.001:
			continue
		gs.game_constants[c] = 1.0
		changed[c] = before
	if changed.is_empty():
		return {}
	# Record the reset so the history panel surfaces it. status='reset'
	# is a new entry type the history panel renders as a distinct tag.
	var applied_changes: Array = []
	for c in changed.keys():
		applied_changes.append({
			"constant":   c,
			"before":     float(changed[c]),
			"after":      1.0,
			"multiplier": 1.0 / float(changed[c]) if float(changed[c]) != 0.0 else 1.0,
		})
	var entry: Dictionary = {
		"trigger": RESET_TRIGGER,
		"ts": int(Time.get_unix_time_from_system()),
		"context_summary": "player reset",
		"status": "reset",
		"verdict": "no_change",
		"confidence": 1.0,
		"deltas": [],
		"reason": "Player reset all modifiers to defaults",
		"applied_changes": applied_changes,
	}
	applied.append(entry)
	while applied.size() > APPLIED_CAP:
		applied.pop_front()
	return changed


## Count of pending proposals with status='needs_review'. UI uses this
## for badge counts / "you have N proposals waiting" surface.
func needs_review_count() -> int:
	var c: int = 0
	for p in pending:
		if str(p.get("status", "")) == "needs_review":
			c += 1
	return c


## The player's words for each verdict; the panels showed the schema token ("nudge_easier").
const WORDS_FOR_VERDICT := {
	"nudge_easier": "make it easier",
	"nudge_harder": "make it harder",
	"no_change": "leave it as it is",
}


## The panels' wording for a verdict; the log keeps the token, which is what gets grepped.
func verdict_words(verdict: String) -> String:
	return str(WORDS_FOR_VERDICT.get(verdict, verdict))


## The player's words for each constant in ALLOWED_CONSTANTS; the toast and both panels printed "exp_multiplier".
const WORDS_FOR_CONSTANT := {
	"exp_multiplier": "XP rate",
	"gold_multiplier": "gold rate",
	"encounter_rate": "encounter rate",
}


## An unlisted name comes back as it is, so a refused proposal still shows what the model asked for.
func constant_words(constant_name: String) -> String:
	return str(WORDS_FOR_CONSTANT.get(constant_name, constant_name))


## One lookup for every surface that names a trigger, so the review and history panels cannot word it apart.
func trigger_words(trigger: String) -> String:
	return str(WORDS_FOR_TRIGGER.get(trigger, trigger))


## Why try_auto_apply sent this to review, in its gate order; "" for one it would have applied.
func held_because(proposal: Dictionary) -> String:
	if str(proposal.get("verdict", "")) == "no_change":
		return ""
	if str(proposal.get("trigger", "")) in NO_EVIDENCE_TRIGGERS:
		return "a level-up or a new area says nothing about difficulty, so its nudges never apply on their own."
	var confidence: float = float(proposal.get("confidence", 0.0))
	if confidence < AUTO_APPLY_CONFIDENCE:
		return "the AI was only %d%% sure; it applies on its own from %d%%." % [int(round(confidence * 100.0)), int(round(AUTO_APPLY_CONFIDENCE * 100.0))]
	var deltas: Variant = proposal.get("deltas", [])
	if deltas is Array:
		for delta in deltas:
			if not (delta is Dictionary):
				continue
			var mult: float = float((delta as Dictionary).get("multiplier", 1.0))
			if mult < SAFE_DELTA_MIN or mult > SAFE_DELTA_MAX:
				var pct: int = int(round((mult - 1.0) * 100.0))
				return "%s%d%% is a bigger change than it makes on its own (%d%% to +%d%%)." % [_sign(pct), pct, int(round((SAFE_DELTA_MIN - 1.0) * 100.0)), int(round((SAFE_DELTA_MAX - 1.0) * 100.0))]
	return ""


## Format a proposal for display in the review UI. Returns multi-line
## human-readable string (not Toast-sized — the review panel shows
## these in a scroll list, not in a toast).
func format_for_review(proposal: Dictionary) -> String:
	var lines: Array[String] = []
	var verdict: String = str(proposal.get("verdict", "?"))
	var confidence: float = float(proposal.get("confidence", 0.0))
	var trigger: String = str(proposal.get("trigger", "?"))
	lines.append("The AI says: %s (%.0f%% sure)" % [verdict_words(verdict), confidence * 100.0])
	lines.append("Came from: %s" % trigger_words(trigger))
	var held: String = held_because(proposal)
	if held != "":
		lines.append("Waiting for you because %s" % held)
	var reason: String = str(proposal.get("reason", ""))
	if reason != "":
		lines.append("Reason: %s" % reason)
	var deltas: Variant = proposal.get("deltas", [])
	if deltas is Array and (deltas as Array).size() > 0:
		lines.append("Proposed changes:")
		for delta in deltas:
			if delta is Dictionary:
				var d: Dictionary = delta
				var c_name: String = constant_words(str(d.get("constant", "?")))
				var mult: float = float(d.get("multiplier", 1.0))
				var pct: int = int(round((mult - 1.0) * 100.0))
				var sign: String = "+" if pct >= 0 else ""
				var c_reason: String = str(d.get("reason", ""))
				lines.append("  • %s %s%d%% (%s)" % [c_name, sign, pct, c_reason])
	else:
		lines.append("(no concrete deltas)")
	return "\n".join(lines)


## Build the human-readable line the diegetic "what did the AI change
## for me" surface shows. Public so the toast / settings UI can use
## the same formatter.
##
## ⚠️ REPORTS THE APPLIED CHANGE, NOT THE REQUESTED ONE. It used to read
## `multiplier` — the LLM's ask — while the write path clamps to the cumulative
## band. At the band edge, which is the steady state that band EXISTS to produce,
## a proposal moves the dial by nothing and the player got a success toast saying
## "exp_multiplier +10%". Measured: before 1.15, after 1.15, moved 0.0.
##
## `applied_changes` already carried `before`, `after` and a `clamped` flag; the
## flag was written at both apply sites and read NOWHERE in src/. The data to
## tell the truth was there, and only the formatter ignored it.
## ONE derivation of "did anything actually move" — the panel's colour and cue read this, so they cannot contradict the text summarize_applied words from the same rows.
func applied_moved_count(proposal: Dictionary) -> int:
	var moved: int = 0
	for c in proposal.get("applied_changes", []):
		var before: float = float(c.get("before", 0.0))
		var after: float = float(c.get("after", 0.0))
		if is_equal_approx(before, after) or is_zero_approx(before):
			continue
		moved += 1
	return moved


func summarize_applied(proposal: Dictionary) -> String:
	var verdict: String = str(proposal.get("verdict", ""))
	var status: String = str(proposal.get("status", ""))
	# tick 57: reset entries get their own framing — they're not LLM
	# proposals, they're player-initiated reverts.
	if status == "reset":
		var changes_r: Array = proposal.get("applied_changes", [])
		if changes_r.is_empty():
			return "Player reset: already at defaults."
		var names: Array[String] = []
		for c in changes_r:
			names.append(constant_words(str(c.get("constant", "?"))))
		return "Player reset: " + ", ".join(names) + " → 1.00"
	if verdict == "no_change":
		return "Auto-rebalance: no change needed."
	var changes: Array = proposal.get("applied_changes", [])
	if changes.is_empty():
		return "Auto-rebalance: proposed but no changes applied."
	# REPORT WHAT LANDED, not what was asked for. `multiplier` is the LLM's
	# request; the cumulative band can shrink or erase it at write time.
	var parts: Array[String] = []
	for c in changes:
		var name: String = constant_words(str(c.get("constant", "?")))
		var before: float = float(c.get("before", 0.0))
		var after: float = float(c.get("after", 0.0))
		if is_equal_approx(before, after) or is_zero_approx(before):
			parts.append("%s already at its safe limit" % name)
			continue
		var actual_pct: int = int(round((after / before - 1.0) * 100.0))
		var asked_pct: int = int(round((float(c.get("multiplier", 1.0)) - 1.0) * 100.0))
		var text: String = "%s %s%d%%" % [name, _sign(actual_pct), actual_pct]
		if actual_pct != asked_pct:
			text += " (limited from %s%d%%)" % [_sign(asked_pct), asked_pct]
		parts.append(text)
	if applied_moved_count(proposal) == 0:
		return "Auto-rebalance: no change — " + ", ".join(parts) + "."
	return "Auto-rebalance: " + ", ".join(parts)


## Shared sign prefix so the asked/actual pair cannot format differently.
func _sign(pct: int) -> String:
	return "+" if pct >= 0 else ""


func _move_to_applied(proposal_idx: int) -> void:
	var proposal: Dictionary = pending[proposal_idx]
	pending.remove_at(proposal_idx)
	applied.append(proposal)
	while applied.size() > APPLIED_CAP:
		applied.pop_front()


func _resolve_game_state() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameState")


## Save/load — daemon state rides on GameState's save dict so the
## pending review queue and applied history survive sessions.
func to_dict() -> Dictionary:
	return {
		"pending": pending.duplicate(true),
		"applied": applied.duplicate(true),
		"last_consideration_ts": _last_consideration_ts,
	}


func from_dict(data: Dictionary) -> void:
	## Tick 159: enforce PENDING_CAP / APPLIED_CAP on load so a
	## save written by an older version with looser caps (e.g.
	## APPLIED_CAP=100 if it gets reduced to 50 in a future build)
	## doesn't propagate oversized state. Drops OLDEST entries
	## (same ring semantics as consider/_move_to_applied at write
	## time). Also negative-coerce the timestamp to prevent a
	## corrupted save from breaking min_consideration_interval_sec
	## arithmetic (now - past) when past is in the future.
	pending.clear()
	for entry in data.get("pending", []):
		if entry is Dictionary:
			pending.append(entry)
	while pending.size() > PENDING_CAP:
		pending.pop_front()
	applied.clear()
	for entry in data.get("applied", []):
		if entry is Dictionary:
			applied.append(entry)
	while applied.size() > APPLIED_CAP:
		applied.pop_front()
	var raw_ts: int = int(data.get("last_consideration_ts", 0))
	_last_consideration_ts = max(0, raw_ts)


## Hold a constant within CUMULATIVE_DELTA of its AUTHORED default.
##
## Falls back to the CURRENT value when the default is unknown, which refuses the
## change rather than permitting it: this persists to the save, so an unknown
## baseline that allows the write is the runaway direction of the same false zero
## the conversation-reward backstop had.
func _clamp_to_authored_band(gs: Node, constant_name: String, requested: float) -> float:
	if not ("DEFAULT_GAME_CONSTANTS" in gs):
		return float(gs.game_constants.get(constant_name, requested))
	var defaults: Dictionary = gs.DEFAULT_GAME_CONSTANTS
	if not defaults.has(constant_name):
		return float(gs.game_constants.get(constant_name, requested))
	var baseline: float = float(defaults[constant_name])
	return clampf(requested, baseline * CUMULATIVE_DELTA_MIN, baseline * CUMULATIVE_DELTA_MAX)
