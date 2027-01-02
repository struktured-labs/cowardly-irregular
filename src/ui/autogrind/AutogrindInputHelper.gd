extends RefCounted
class_name AutogrindInputHelper

## Shared input classification for AutogrindMonitor/AutogrindDashboard.
## Both panels react to the same controller/keyboard shortcuts, so we route
## events to named actions here to avoid duplicating the dispatch table.
##
## Returns one of: "pause", "adjust_rules", "exit", "tier_cycle", or "".
static func classify_event(event: InputEvent) -> String:
	var remote := remote_action(event)
	if remote != "":
		return "" if remote == "turbo" else remote  # turbo is GameLoop's on every device
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_BACK:
				return "pause"
			JOY_BUTTON_START:
				return "adjust_rules"
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				# event.device, not 0: the chord means "both shoulders on the pad that SENT this".
				# With two pads attached the player's may not be index 0 — GamepadFilter's own
				# docstring records that happening here, a second pad enumerating first.
				if Input.is_joy_button_pressed(event.device, JOY_BUTTON_LEFT_SHOULDER) \
						and Input.is_joy_button_pressed(event.device, JOY_BUTTON_RIGHT_SHOULDER):
					return "tier_cycle"
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		return "exit"
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_P:
				return "pause"
			KEY_R:
				return "adjust_rules"
			KEY_T:
				return "tier_cycle"
	return ""


## A TV remote has none of the keys below, and its arrows do nothing else while a grind runs. Left out: Rules, whose editor
## needs more buttons, and Pause, which hands back the field, where every button a remote has is taken and none could resume.
const REMOTE_KEYS := {"tier_cycle": KEY_RIGHT, "turbo": KEY_UP}
const REMOTE_NAMES := {"tier_cycle": "Right", "turbo": "Up", "exit": "Back"}


static func remote_action(event: InputEvent) -> String:
	for action_name in REMOTE_KEYS:
		if KeyLabel.remote_pressed(event, REMOTE_KEYS[action_name]):
			return action_name
	return ""


## "<button>: <label>", or "" for a control this device does not have.
static func footer_row(action_name: String, label: String, device_name: String = "") -> String:
	var hint := hint_for(action_name, device_name)
	return "%s: %s" % [hint, label] if hint != "" else ""


## The KEY this classifier binds for each action — the single place the fallbacks are written down,
## so a footer legend cannot name a key classify_event does not accept.
## The KEYBOARD key each action offers. "exit" is only the fallback: stop_keys() reads ui_cancel's real keys.
const ACTION_KEYS := {"pause": "P", "adjust_rules": "R", "tier_cycle": "T", "exit": "Z"}

## ⛔ THE TIER CONTROL'S PLAYER-FACING NAME, OWNED HERE BECAUSE IT WAS COPIED INTO FIVE SURFACES.
## The BUTTON was already owned by this file; the LABEL was not, so on 2026-09-17 two surfaces were
## corrected to "Dashboard" and three kept saying "Tier" for the same key — the HUD strip and the F1
## table against AutogrindDashboard, AutogrindMonitor and BattleScene's grind console.
##
## "Dashboard" is the correct name: GrindTier is {ACCELERATED, DASHBOARD}, cycle_tier() toggles the
## two, and GameLoop logs "Dashboard shown (Tier 2)" at the other end of the same call. "Tier" names
## the MECHANISM rather than the outcome, and is what sent one lane to "fix" a correct caption.
static func tier_control_label() -> String:
	return "Dashboard"

## Keys GameLoop's AUTOGRIND branch owns that classify_event does NOT accept. Kept out of
## ACTION_KEYS on purpose: that const promises it names only keys this classifier binds, and turbo
## is dispatched by GameLoop (raw JOY_BUTTON_Y / KEY_Y), never here.
const BRANCH_KEYS := {"turbo": "Y"}


## The button token a legend should print for one of classify_event's actions, resolved against the
## pad in the player's hands. It lives HERE, beside the dispatch table, because both footers named
## "Select" and "Start" — the SNES vocabulary — for raw indices 4 and 6, which no Xbox, PlayStation
## or Switch pad carries, and told a keyboard player nothing at all about P/R/T.
static func hint_for(action_name: String, device_name: String = "") -> String:
	if device_name == "" and KeyLabel.remote_only():
		return str(REMOTE_NAMES.get(action_name, ""))
	if action_name == "exit":
		# ui_cancel is a face button: hint_for_action already names it per family AND falls back to
		# the key, so "exit" needs no branch of its own here.
		var ipm := _profile_manager()
		## ⛔ The fallback was the literal "B" — a NINTENDO/SNES name, in the one helper whose own
		## docstring says it exists because footers "named 'Select' and 'Start' — the SNES vocabulary".
		## Only reachable with no InputProfileManager (absent autoload / bare instance), so no player
		## saw it, but it is the same defect this file was written to remove and it would print "B" to
		## every family the moment it became live. The keyboard key is the honest answer when nothing
		## is known about the pad, and it now comes from ACTION_KEYS rather than from a literal here.
		return str(ipm.hint_for_action("ui_cancel", device_name)) if ipm else str(ACTION_KEYS.get("exit", ""))
	var pad := _pad_token(action_name, device_name)
	return pad if pad != "" else str(ACTION_KEYS.get(action_name, ""))


static func _pad_token(action_name: String, device_name: String = "") -> String:
	var ipm := _profile_manager()
	if ipm == null:
		return ""
	match action_name:
		"pause":
			return str(ipm.button_name_for_index(JOY_BUTTON_BACK, device_name))
		"adjust_rules":
			return str(ipm.button_name_for_index(JOY_BUTTON_START, device_name))
		"tier_cycle":
			# Both shoulders, each named by the family: L+R · LB+RB · L1+R1.
			var l: String = str(ipm.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER, device_name))
			var r: String = str(ipm.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER, device_name))
			return "%s+%s" % [l, r] if l != "" and r != "" else ""
	return ""


## Static context, so the SettingsMenu idiom needs the tree reached explicitly.
static func _profile_manager() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree and loop.root:
		var n: Node = loop.root.get_node_or_null("/root/InputProfileManager")
		if n and n.has_method("button_name_for_index") and n.has_method("hint_for_action"):
			return n
	return null


## The F1 reference's WHILE AUTOGRINDING rows, resolved against the pad in the player's hands.
## ⛔ These describe GameLoop's `LoopState.AUTOGRIND` branch, NOT classify_event above. While a grind
## runs, AutogrindUI sets `visible = false` and nothing calls `_show_monitor()`, so the dispatch table
## in this file is not the live surface -- that branch is. The reference was written against this file
## and advertised two controls the branch did not have: "Back (Minus): Pause" (pause was KEY_P only
## there -- index 4 is now bound, so the row keeps a pad cell) and "Start (Plus): Adjust rules", which
## is bound on neither device and whose signal GameLoop never connects. It also called turbo's button
## the "west face" when JOY_BUTTON_Y is the NORTH face, and named stop "B", which is the south face's
## Nintendo letter -- Xbox prints A there and PlayStation prints Cross.
const REFERENCE_PAD_NONE := "—"
const REFERENCE_COL := 18


## `device_name` is the test hook the rest of this lane uses: both helpers below take the pad path
## when given one, so a guard can pin the Xbox/PlayStation/Switch rendering with no pad attached.
static func grind_reference_rows(device_name: String = "", sep: String = "") -> String:
	if device_name == "" and KeyLabel.remote_only():
		var remote_rows := ""
		for row in [["tier_cycle", "Toggle the analytics dashboard"], ["turbo", "Turbo — run it faster"], ["exit", "Stop grinding and return"]]:
			remote_rows += ("%s%s%s\n" % [REMOTE_NAMES[row[0]], sep, row[1]]) if sep != "" else "%-*s%s\n" % [REFERENCE_COL, REMOTE_NAMES[row[0]], row[1]]
		return remote_rows
	var ipm := _profile_manager()
	# No pad, no pad cell: naming one family's button to a player holding another IS the defect.
	var pad_ok: bool = ipm != null and (device_name != "" or not RealPads.none())
	var turbo: String = str(ipm.button_name_for_index(JOY_BUTTON_Y, device_name)) if pad_ok else ""
	var l: String = str(ipm.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER, device_name)) if pad_ok else ""
	var r: String = str(ipm.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER, device_name)) if pad_ok else ""
	var stop: String = str(ipm.hint_for_action("ui_cancel", device_name)) if pad_ok else ""
	# By ACTION, so the cell follows a Controls rebind the way the handler does. A raw index here
	# would keep printing "Back" after the player moved the button.
	var pause: String = str(ipm.hint_for_action("battle_toggle_auto", device_name)) if pad_ok else ""
	# From the ACTION, not hint_for("adjust_rules") which resolves the raw JOY_BUTTON_START: the
	# LIVE grind branch binds ui_menu, so after a rebind the raw form would name the wrong button to
	# the player reading this. The dashboard keeps the raw index deliberately — it is modal.
	var rules: String = str(ipm.hint_for_action("ui_menu", device_name)) if pad_ok else ""
	var tier: String = ("%s+%s" % [l, r]) if l != "" and r != "" else ""
	var rows: Array = [
		[_reference_cell(pause), str(ACTION_KEYS["pause"]), "[color=lime]Pause / resume the grind[/color]"],
		# "Cycle monster tier" until 2026-09-17 — the one occurrence of that phrase in the tree, and
		# there is no monster tier: GrindTier is {ACCELERATED, DASHBOARD}. It is what sent me to
		# "fix" the HUD's correct "Dashboard" label into a wrong one.
		[_reference_cell(tier), str(ACTION_KEYS["tier_cycle"]), "Toggle the analytics dashboard"],
		# Was REFERENCE_PAD_NONE with the note "a pad cell here would be dead half the time" -- true
		# while the AUTOGRIND branch bound only KEY_R. It now binds JOY_BUTTON_START there too, the
		# same index classify_event maps for the dashboard, so the cell is live on both tiers.
		[_reference_cell(rules), str(ACTION_KEYS["adjust_rules"]), "Adjust rules mid-grind"],
		[_reference_cell(turbo), "Y", "Turbo — run it faster"],
		[_reference_cell(stop), stop_keys(), "Stop grinding and return"],
	]
	var out := ""
	for row in rows:
		out += (sep.join(PackedStringArray(row)) + "\n") if sep != "" else "%-*s%-*s%s\n" % [REFERENCE_COL, row[0], REFERENCE_COL, row[1], row[2]]
	return out


## Every keyboard key ui_cancel binds, read off InputMap; said "X / Esc" after X became Confirm (2026-09-29).
static func stop_keys() -> String:
	var ipm := _profile_manager()
	var label: String = str(ipm.get_action_key_label("ui_cancel")) if ipm and ipm.has_method("get_action_key_label") else ""
	return label if label != "" and label != "—" else "%s / Esc" % str(ACTION_KEYS["exit"])


## The one-line legend GameLoop's AUTOGRIND overlay prints, and it lives beside grind_reference_rows
## so the strip and the F1 table cannot name different buttons for the same control.
##
## ⛔ PAUSE IS BY ACTION, NOT hint_for("pause"). That path resolves the RAW JOY_BUTTON_BACK, while
## GameLoop's branch dispatches pause on the battle_toggle_auto ACTION — a raw index keeps printing
## "Back" after a Controls rebind moves it. Same reasoning grind_reference_rows records.
## 📌 "Dashboard" IS THE CORRECT LABEL AND I BRIEFLY CHANGED IT TO "Tier", WHICH WAS WRONG.
## GrindTier is {ACCELERATED, DASHBOARD} and cycle_tier() toggles between the two, so T shows the
## analytics dashboard — GameLoop logs "Dashboard shown (Tier 2)" at the other end of the same call.
## There is no monster tier in this path. @cowir-adhoc caught the inversion before it folded.
static func grind_hud_strip(device_name: String = "") -> String:
	var ipm := _profile_manager()
	var pad_ok: bool = ipm != null and (device_name != "" or not RealPads.none())
	# button_name_for_index returns "" with no pad BY DESIGN — naming one family's button to a
	# keyboard player is the defect this file exists to remove, so the key is the honest answer.
	var turbo: String = str(ipm.button_name_for_index(JOY_BUTTON_Y, device_name)) if pad_ok else str(BRANCH_KEYS["turbo"])
	if device_name == "" and KeyLabel.remote_only():
		return "%s: Turbo    %s: %s    %s: Exit" % [REMOTE_NAMES["turbo"], REMOTE_NAMES["tier_cycle"], tier_control_label(), REMOTE_NAMES["exit"]]
	var pause: String = pause_hint(device_name)
	var tier: String = hint_for("tier_cycle", device_name)
	var exit_tok: String = hint_for("exit", device_name)
	return "%s: Turbo    %s: Dashboard    %s: Pause    %s: Exit" % [turbo, tier, pause, exit_tok]


## The grind's pause/resume button: the pad's battle_toggle_auto when a pad is in hand, else the P key GameLoop binds.
static func pause_hint(device_name: String = "") -> String:
	var ipm := _profile_manager()
	var pad_ok: bool = ipm != null and (device_name != "" or not RealPads.none())
	var pad: String = str(ipm.hint_for_action("battle_toggle_auto", device_name)) if pad_ok else ""
	return pad if pad != "" else str(ACTION_KEYS["pause"])


static func _reference_cell(token: String) -> String:
	return token if token != "" else REFERENCE_PAD_NONE

