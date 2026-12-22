extends GutTest

## tick 48: review-layer data API. Surfaces NEEDS_REVIEW proposals to
## the (forthcoming) review panel:
##   force_apply(idx)      — player consents, bypass confidence+band gates
##   dismiss(idx)          — player rejects, move to history with
##                           status='dismissed' (not silent deletion)
##   needs_review_count()  — badge count for the settings menu
##   format_for_review()   — multi-line display string for the panel

const DAEMON_PATH := "res://src/llm/RebalanceDaemon.gd"

## force_apply writes through the LIVE GameState autoload, and the suite is one process: these arms
## halved exp_multiplier for every file that ran after this one. Restored after EACH arm, abort-proof.
var _constants_at_start: Dictionary = {}


func before_all() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if gs != null:
		_constants_at_start = gs.game_constants.duplicate(true)


func after_each() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	if gs != null:
		gs.game_constants.clear()
		gs.game_constants.merge(_constants_at_start.duplicate(true))


func _make_daemon():
	return load(DAEMON_PATH).new()


func _append_pending(daemon, verdict: String, confidence: float, deltas: Array, status: String) -> int:
	daemon.pending.append({
		"trigger": "manual",
		"ts": 0,
		"context_summary": "test",
		"status": status,
		"verdict": verdict,
		"confidence": confidence,
		"deltas": deltas,
		"reason": "test reason",
	})
	return daemon.pending.size() - 1


func test_force_apply_respects_safelist_even_with_consent() -> void:
	# CRITICAL invariant: player consent does NOT unlock arbitrary
	# constants. The LLM's hallucinated 'boss_hp_multiplier' must
	# still be rejected even if the player clicks "Apply".
	var daemon = _make_daemon()
	var idx: int = _append_pending(daemon, "nudge_easier", 0.5, [
		{"constant": "boss_hp_multiplier", "multiplier": 0.9, "reason": "x"}
	], "needs_review")
	var result: String = daemon.force_apply(idx)
	assert_eq(result, daemon.APPLY_REJECTED,
		"force_apply must STILL reject unsafelisted constants — consent doesn't unlock arbitrary writes")


func test_force_apply_bypasses_confidence_gate() -> void:
	# Low-confidence proposal — try_auto_apply would route to
	# NEEDS_REVIEW. force_apply must apply it if GameState is present
	# (or fall back to REJECTED if not, but never NEEDS_REVIEW —
	# force_apply doesn't return that result).
	var daemon = _make_daemon()
	var idx: int = _append_pending(daemon, "nudge_easier", 0.2, [
		{"constant": "exp_multiplier", "multiplier": 1.05, "reason": "x"}
	], "needs_review")
	var result: String = daemon.force_apply(idx)
	# Either APPLY_APPLIED (GameState present) or APPLY_REJECTED
	# (GameState absent in test env). Critically NOT NEEDS_REVIEW.
	assert_ne(result, daemon.APPLY_NEEDS_REVIEW,
		"force_apply must never return NEEDS_REVIEW — that's the auto-apply state, not the consent path")


func test_force_apply_bypasses_out_of_band_multiplier() -> void:
	# Out-of-band multiplier (0.5 = -50%) — try_auto_apply routes to
	# review. force_apply with safelisted constant should apply (or
	# REJECT if GameState absent).
	var daemon = _make_daemon()
	var idx: int = _append_pending(daemon, "nudge_easier", 0.9, [
		{"constant": "exp_multiplier", "multiplier": 0.5, "reason": "x"}
	], "needs_review")
	var result: String = daemon.force_apply(idx)
	assert_ne(result, daemon.APPLY_NEEDS_REVIEW,
		"force_apply must accept out-of-band multipliers (player saw and confirmed)")


func test_dismiss_moves_to_applied_with_status() -> void:
	# Dismiss is NOT silent deletion — proposal lands in applied[] so
	# the history surface can show "you rejected 3 proposals this
	# session". Helps the player understand what the daemon is doing.
	var daemon = _make_daemon()
	var idx: int = _append_pending(daemon, "nudge_easier", 0.5, [
		{"constant": "exp_multiplier", "multiplier": 1.05, "reason": "x"}
	], "needs_review")
	var ok: bool = daemon.dismiss(idx)
	assert_true(ok, "dismiss must return true for a valid idx")
	assert_eq(daemon.pending.size(), 0,
		"dismissed proposals must leave pending[]")
	assert_eq(daemon.applied.size(), 1,
		"dismissed proposals must land in applied[] (history, not silent delete)")
	assert_eq(str(daemon.applied[0].get("status", "")), "dismissed",
		"applied[] entry must record status='dismissed' so history surface can distinguish from applied")


func test_dismiss_bad_idx_returns_false() -> void:
	var daemon = _make_daemon()
	assert_false(daemon.dismiss(-1), "negative idx must return false")
	assert_false(daemon.dismiss(99), "out-of-range idx must return false")


func test_needs_review_count_filters_by_status() -> void:
	# Only proposals with status='needs_review' count. 'proposed',
	# 'awaiting_llm', 'stub', etc. are pending-but-not-actionable.
	var daemon = _make_daemon()
	_append_pending(daemon, "nudge_easier", 0.9, [], "needs_review")
	_append_pending(daemon, "nudge_easier", 0.9, [], "awaiting_llm")
	_append_pending(daemon, "nudge_easier", 0.9, [], "needs_review")
	_append_pending(daemon, "nudge_easier", 0.9, [], "stub")
	assert_eq(daemon.needs_review_count(), 2,
		"needs_review_count must filter by status — 2 of the 4 pending in this setup")


func test_format_for_review_includes_verdict_confidence_deltas() -> void:
	# Display string for the review panel. Pin the key data points
	# so a future formatter rewrite doesn't accidentally hide info.
	var daemon = _make_daemon()
	var prop: Dictionary = {
		"trigger": "party_wipe",
		"verdict": "nudge_easier",
		"confidence": 0.8,
		"reason": "Three wipes in a row",
		"deltas": [
			{"constant": "exp_multiplier", "multiplier": 1.10, "reason": "more XP per win"},
		],
	}
	var msg: String = daemon.format_for_review(prop)
	assert_true(msg.contains("make it easier"),
		"display must show the verdict, in the player's words")
	assert_true(msg.contains("80%") or msg.contains("80 %"),
		"display must show confidence as percentage")
	assert_true(msg.contains("a party wipe"),
		"display must show what triggered the proposal, in the player's words")
	assert_true(msg.contains("Three wipes in a row"),
		"display must surface the LLM's reason")
	assert_true(msg.contains("XP rate"),
		"display must list what each delta moves, in the player's words")
	assert_true(msg.contains("+10%"),
		"display must format delta multipliers as signed percentages")


func test_format_for_review_handles_empty_deltas() -> void:
	# verdict='no_change' produces a proposal with empty deltas.
	# Display must NOT silently render as malformed.
	var daemon = _make_daemon()
	var prop: Dictionary = {
		"trigger": "boss_defeat",
		"verdict": "no_change",
		"confidence": 0.95,
		"reason": "Curve looks right",
		"deltas": [],
	}
	var msg: String = daemon.format_for_review(prop)
	assert_true(msg.contains("no concrete deltas") or msg.contains("(no"),
		"empty deltas must surface as an explicit note — silent omission would look like a bug to the user")


## The panel printed "Trigger: level_up"; every trigger the daemon defines needs a player word.
func test_every_trigger_reads_in_the_players_words() -> void:
	var daemon = _make_daemon()
	var consts: Dictionary = load(DAEMON_PATH).get_script_constant_map()
	var triggers: Array = []
	for k in consts:
		if str(k).begins_with("TRIGGER_"):
			triggers.append(str(consts[k]))
	assert_gt(triggers.size(), 4, "CONTROL: the TRIGGER_ consts must be found")
	var words: Dictionary = consts.get("WORDS_FOR_TRIGGER", {})
	assert_false(words.is_empty(), "RebalanceDaemon.WORDS_FOR_TRIGGER is gone, so the panel prints raw tokens again")
	for trigger in triggers:
		assert_true(words.has(trigger), "WORDS_FOR_TRIGGER has no player word for '%s'" % trigger)
		var msg: String = daemon.format_for_review({"trigger": trigger, "verdict": "nudge_easier", "confidence": 0.5, "deltas": []})
		assert_true(msg.contains("Came from: %s" % str(words.get(trigger, "?"))),
			"the review text must name '%s' in words: %s" % [trigger, msg])
		if trigger.contains("_"):
			assert_false(msg.contains(trigger), "the raw token '%s' leaked into the review text: %s" % [trigger, msg])


## Each gate try_auto_apply holds a proposal at must be the reason the panel gives.
func test_a_held_proposal_says_why_it_waits() -> void:
	var daemon = _make_daemon()
	assert_true(daemon.has_method("held_because"), "RebalanceDaemon.held_because is gone, so the panel cannot say why a proposal waits")
	var cases := [
		{"name": "no-evidence trigger", "trigger": "level_up", "confidence": 0.9, "mult": 1.05, "says": "level-up"},
		{"name": "low confidence", "trigger": "party_wipe", "confidence": 0.5, "mult": 1.05, "says": "50% sure"},
		{"name": "past the band", "trigger": "party_wipe", "confidence": 0.9, "mult": 1.30, "says": "+30%"},
	]
	for c in cases:
		var idx: int = _append_pending(daemon, "nudge_easier", float(c["confidence"]),
			[{"constant": "exp_multiplier", "multiplier": float(c["mult"]), "reason": "x"}], "pending")
		daemon.pending[idx]["trigger"] = str(c["trigger"])
		assert_eq(daemon.try_auto_apply(idx), daemon.APPLY_NEEDS_REVIEW, "CONTROL: %s must be held by the real gate" % c["name"])
		var msg: String = daemon.format_for_review(daemon.pending[idx])
		assert_true(msg.contains("Waiting for you because") and msg.contains(str(c["says"])),
			"a proposal held for %s must say so: %s" % [c["name"], msg])
	var passes: Dictionary = {"trigger": "party_wipe", "verdict": "nudge_easier", "confidence": 0.9,
		"deltas": [{"constant": "exp_multiplier", "multiplier": 1.05}]}
	if daemon.has_method("held_because"):
		assert_eq(daemon.held_because(passes), "", "a proposal every gate passes must not claim a reason to wait")


## Both panels printed the schema token ("nudge_easier"); every verdict the LLM may return needs words.
func test_every_verdict_reads_in_the_players_words() -> void:
	var daemon = _make_daemon()
	assert_true(daemon.has_method("verdict_words"), "RebalanceDaemon.verdict_words is gone, so the panels print schema tokens")
	var schema: Dictionary = load(DAEMON_PATH).get_script_constant_map().get("REBALANCE_SCHEMA", {})
	var verdicts: Array = schema.get("verdict", [])
	assert_eq(verdicts.size(), 3, "CONTROL: the verdict enum must be read from REBALANCE_SCHEMA")
	var panel = load("res://src/ui/RebalanceHistoryPanel.gd").new()
	for verdict in verdicts:
		var word: String = str(daemon.verdict_words(verdict)) if daemon.has_method("verdict_words") else str(verdict)
		assert_ne(word, str(verdict), "no player word for the verdict '%s'" % verdict)
		var review: String = daemon.format_for_review({"trigger": "party_wipe", "verdict": verdict, "confidence": 0.8, "deltas": []})
		var row: String = panel._format_entry({"status": "applied", "ts": 0, "trigger": "party_wipe", "verdict": verdict, "confidence": 0.8}, daemon)
		for pair in [["review", review], ["history", row]]:
			assert_true(str(pair[1]).contains(word), "the %s text must say '%s' for %s: %s" % [pair[0], word, verdict, pair[1]])
			assert_false(str(pair[1]).contains(str(verdict)), "the token '%s' leaked into the %s text: %s" % [verdict, pair[0], pair[1]])
	panel.free()


## The review, the toast and the reset line all printed "exp_multiplier"; every dial the AI may turn needs words.
func test_every_dial_reads_in_the_players_words() -> void:
	var daemon = _make_daemon()
	assert_true(daemon.has_method("constant_words"), "RebalanceDaemon.constant_words is gone, so the panels print constant names")
	var dials: Array = load(DAEMON_PATH).get_script_constant_map().get("ALLOWED_CONSTANTS", [])
	assert_gt(dials.size(), 2, "CONTROL: the dials must be read from ALLOWED_CONSTANTS")
	for dial in dials:
		var word: String = str(daemon.constant_words(dial)) if daemon.has_method("constant_words") else str(dial)
		assert_ne(word, str(dial), "no player word for the dial '%s'" % dial)
		var moved: Array = [{"constant": dial, "before": 1.0, "after": 1.05, "multiplier": 1.05}]
		var stuck: Array = [{"constant": dial, "before": 1.15, "after": 1.15, "multiplier": 1.05}]
		var texts: Dictionary = {
			"review": daemon.format_for_review({"trigger": "party_wipe", "verdict": "nudge_easier", "confidence": 0.8, "deltas": [{"constant": dial, "multiplier": 1.05, "reason": "x"}]}),
			"toast": daemon.summarize_applied({"verdict": "nudge_easier", "applied_changes": moved}),
			"limit": daemon.summarize_applied({"verdict": "nudge_easier", "applied_changes": stuck}),
			"reset": daemon.summarize_applied({"status": "reset", "applied_changes": moved}),
		}
		for where in texts:
			assert_true(str(texts[where]).contains(word), "the %s text must say '%s': %s" % [where, word, texts[where]])
			assert_false(str(texts[where]).contains(str(dial)), "'%s' leaked into the %s text: %s" % [dial, where, texts[where]])


## Runs LAST (GUT keeps source order): the file must hand the next one the constants it was given.
func test_the_file_leaves_game_constants_as_it_found_them() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	assert_not_null(gs, "FIXTURE: the force_apply arms write through the GameState autoload")
	assert_true(_constants_at_start.has("exp_multiplier"),
		"FIXTURE: exp_multiplier must exist, or force_apply writes nothing and this arm cannot fail")
	assert_eq(gs.game_constants.get("exp_multiplier"), _constants_at_start.get("exp_multiplier"),
		"a force_apply arm leaked its write into every later test file")
