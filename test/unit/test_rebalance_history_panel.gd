extends GutTest

## tick 54: rebalance applied-history panel. Read-only diegetic
## surface — the "what did the AI change for me" view the directive
## memo explicitly called for.
##
## Pins:
##   - Panel exists with class_name + closed signal
##   - Iterates daemon.applied[] (most recent first)
##   - Uses daemon.summarize_applied for per-entry summary line
##   - Distinguishes APPLIED / DISMISSED / NO-CHANGE / REJECTED /
##     APPLIED-MANUAL by colored tag
##   - SettingsMenu surfaces action row when count > 0
##   - Open helper guards missing autoload

const PANEL := "res://src/ui/RebalanceHistoryPanel.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const DAEMON := "res://src/llm/RebalanceDaemon.gd"


func _read(p: String) -> String:
	var t: String = FileAccess.get_file_as_string(p)
	assert_ne(t, "", "Expected %s to be readable" % p)
	return t


func _body_of(file_path: String, func_name: String) -> String:
	var src := _read(file_path)
	var idx := src.find("func " + func_name)
	assert_gt(idx, -1, func_name + " must exist in " + file_path)
	var next_fn := src.find("\nfunc ", idx + 1)
	return src.substr(idx, next_fn - idx) if next_fn > -1 else src.substr(idx)


func test_panel_declares_class_and_signal() -> void:
	var src := _read(PANEL)
	assert_true(src.contains("class_name RebalanceHistoryPanel"),
		"panel must declare class_name for SettingsMenu's loader")
	assert_true(src.contains("signal closed()"),
		"panel must emit closed so SettingsMenu clears _rebalance_history_open")


func test_panel_reads_applied_log() -> void:
	# This is the audit trail surface — has to actually read applied[].
	var src := _read(PANEL)
	assert_true(src.contains("daemon.applied"),
		"panel must read daemon.applied[] — that's the log being surfaced")


func test_panel_uses_daemon_summary_formatter() -> void:
	# Same formatter as the toast — single source of truth.
	var src := _read(PANEL)
	assert_true(src.contains("summarize_applied"),
		"panel must use daemon.summarize_applied for the per-entry summary line")


func test_panel_distinguishes_status_tags() -> void:
	# The audit trail must distinguish auto-applied from dismissed
	# from no-change. Without distinct tags, it's just a wall of
	# 'something happened' that the player can't act on.
	var src := _read(PANEL)
	for tag in ["[APPLIED]", "[DISMISSED]", "[NO-CHANGE]", "[REJECTED]", "[APPLIED-MANUAL]"]:
		assert_true(src.contains(tag),
			"panel must use a distinct tag for the %s status — colored audit trail beats homogenous 'something happened'" % tag)


func test_panel_iterates_most_recent_first() -> void:
	# Recent entries are what the player wants to see. Reverse
	# iteration of applied[] is the contract.
	var src := _read(PANEL)
	assert_true(src.contains("applied.size() - 1, -1, -1"),
		"panel must iterate applied[] from end-to-start (most recent first)")


func test_panel_uses_relative_when_formatter() -> void:
	# 'X min ago' reads more diegetically than a unix timestamp. Pin
	# the relative-time formatter so a future refactor doesn't switch
	# to raw timestamps.
	var src := _read(PANEL)
	assert_true(src.contains("min ago") or src.contains("sec ago") or src.contains("hr ago"),
		"panel must format timestamps as relative ('X min ago') — diegetic surface, not log file")


func test_settings_menu_adds_action_only_when_count_gt_zero() -> void:
	# Don't pollute the menu for users who never use the daemon.
	var src := _read(SETTINGS)
	assert_true(src.contains("history_count > 0"),
		"action row must be gated on count > 0 — don't show 'history' when there is none")
	assert_true(src.contains("\"Rebalance History\""),
		"action label must be 'Rebalance History'")
	assert_true(src.contains("\"rebalance_history\""),
		"action id must be 'rebalance_history'")


func test_dispatcher_routes_history_id() -> void:
	var src := _read(SETTINGS)
	assert_true(src.contains("item[\"id\"] == \"rebalance_history\""),
		"dispatcher must handle the rebalance_history action id")
	assert_true(src.contains("_open_rebalance_history()"),
		"dispatcher must call _open_rebalance_history")


func test_settings_menu_has_history_open_state() -> void:
	var src := _read(SETTINGS)
	assert_true(src.contains("_rebalance_history_open"),
		"SettingsMenu must declare _rebalance_history_open and include it in the submenu gate")


func test_count_helper_guards_missing_autoload() -> void:
	var body := _body_of(SETTINGS, "_get_rebalance_applied_count")
	assert_true(body.contains("not GameState"),
		"count helper must guard missing GameState — returns 0 for boot edge")
	assert_true(body.contains("rebalance_daemon"),
		"count helper must guard missing daemon field")


## tick 56: Active Modifiers header section


func test_panel_renders_active_modifiers_section() -> void:
	# The history shows CHANGES; the modifiers header shows current
	# steady-state. Both are needed — without the header the player
	# sees "exp_multiplier +5%" applied last week but doesn't know
	# whether it's still in effect.
	var src := _read(PANEL)
	assert_true(src.contains("var _modifiers_label"),
		"panel must declare _modifiers_label for the active-modifiers section")
	assert_true(src.contains("_render_active_modifiers"),
		"panel must have a _render_active_modifiers method")


func test_active_modifiers_uses_allowed_constants_list() -> void:
	# Mirror the daemon's safelist so the panel can't accidentally
	# surface a constant the daemon doesn't touch (or miss one that
	# IS).
	var src := _read(PANEL)
	assert_true(src.contains("ALLOWED_CONSTANTS"),
		"_render_active_modifiers must read the daemon's ALLOWED_CONSTANTS list — single source of truth")


func test_active_modifiers_hides_defaults_only_surfaces_divergent() -> void:
	# If every game_constant is at 1.0, surfacing them clutters the
	# panel. Pin that the renderer skips ~1.0 values.
	var src := _read(PANEL)
	assert_true(src.contains("abs(v - 1.0) < 0.001"),
		"active-modifiers renderer must skip values at default (1.0) — only surface divergent multipliers")


func test_active_modifiers_colors_signed_percentage() -> void:
	# Easier (green +) vs harder (amber -) reading at a glance.
	var src := _read(PANEL)
	assert_true(src.contains("APPLIED_COLOR if pct >= 0 else DISMISSED_COLOR"),
		"active-modifiers must color the multiplier by direction — green for boost, amber for cut")


func test_active_modifiers_empty_state_says_all_defaults() -> void:
	# Empty state must explicitly say "all defaults" — not be blank.
	var src := _read(PANEL)
	assert_true(src.contains("(all defaults)"),
		"empty state must surface '(all defaults)' so the player knows the daemon HASN'T modified anything yet")


## A history row printed "trigger=level_up"; it must name each trigger the daemon logs in the player's words.
func test_a_history_row_names_its_trigger_in_words() -> void:
	var daemon = load("res://src/llm/RebalanceDaemon.gd").new()
	assert_true(daemon.has_method("trigger_words"), "RebalanceDaemon.trigger_words is gone, so the row falls back to the raw token")
	var consts: Dictionary = load("res://src/llm/RebalanceDaemon.gd").get_script_constant_map()
	var logged: Array = [str(consts.get("RESET_TRIGGER", "?RESET_TRIGGER"))]
	for k in consts:
		if str(k).begins_with("TRIGGER_"):
			logged.append(str(consts[k]))
	assert_gt(logged.size(), 5, "CONTROL: the TRIGGER_ consts and RESET_TRIGGER must be found")
	var panel = load("res://src/ui/RebalanceHistoryPanel.gd").new()
	for trigger in logged:
		var row: String = panel._format_entry({"status": "applied", "ts": 0, "trigger": trigger}, daemon)
		var word: String = str(daemon.trigger_words(trigger)) if daemon.has_method("trigger_words") else "?"
		assert_ne(word, trigger if trigger.contains("_") else "?", "no player word for '%s'" % trigger)
		assert_true(row.contains("from %s" % word), "the row must say where '%s' came from in words: %s" % [trigger, row])
		if trigger.contains("_"):
			assert_false(row.contains(trigger), "the raw token '%s' leaked into a history row: %s" % [trigger, row])
	panel.free()


## A reset is logged with verdict "no_change", so its row credited the AI with the player's own decision.
func test_a_players_reset_is_not_put_in_the_ais_mouth() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	var daemon = load("res://src/llm/RebalanceDaemon.gd").new()
	var allowed: Array = load("res://src/llm/RebalanceDaemon.gd").get_script_constant_map().get("ALLOWED_CONSTANTS", [])
	assert_gt(allowed.size(), 0, "CONTROL: ALLOWED_CONSTANTS must be found")
	var kept: Dictionary = gs.game_constants.duplicate(true)
	gs.game_constants[allowed[0]] = 1.1
	daemon.reset_to_defaults()
	gs.game_constants = kept
	assert_eq(daemon.applied.size(), 1, "CONTROL: the reset must log one entry")
	var entry: Dictionary = daemon.applied[0] if daemon.applied.size() == 1 else {}
	var panel = load("res://src/ui/RebalanceHistoryPanel.gd").new()
	var row: String = panel._format_entry(entry, daemon)
	assert_true(row.contains("[RESET]"), "CONTROL: this must be the reset row: %s" % row)
	assert_false(row.contains("The AI said"), "the player reset the modifiers, the AI said nothing: %s" % row)
	var nudge: Dictionary = {"status": "applied", "ts": 0, "trigger": "party_wipe", "verdict": "nudge_easier", "confidence": 0.8}
	assert_true(panel._format_entry(nudge, daemon).contains("The AI said"), "CONTROL: a real proposal still quotes the AI")
	panel.free()


## The header read "Currently Active: exp_multiplier +10%"; the built panel must name each dial in words.
func test_the_active_header_names_each_dial_in_words() -> void:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	assert_not_null(gs.get("rebalance_daemon"), "CONTROL: the panel reads its words from GameState.rebalance_daemon")
	var dials: Array = load("res://src/llm/RebalanceDaemon.gd").get_script_constant_map().get("ALLOWED_CONSTANTS", [])
	assert_gt(dials.size(), 2, "CONTROL: ALLOWED_CONSTANTS must be found")
	var kept: Dictionary = gs.game_constants.duplicate(true)
	for dial in dials:
		gs.game_constants[dial] = 1.1
	var panel = load("res://src/ui/RebalanceHistoryPanel.gd").new()
	add_child_autofree(panel)
	panel._render_active_modifiers()
	var header: String = panel._modifiers_label.text
	gs.game_constants = kept
	assert_eq(header.count("+10%"), dials.size(), "CONTROL: every dial must be in the header: %s" % header)
	for dial in dials:
		assert_false(header.contains(str(dial)), "'%s' leaked into the active header: %s" % [dial, header])
