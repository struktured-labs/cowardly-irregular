class_name KeyLabel
extends RefCounted

## An action's keyboard keys, read off InputMap with no autoload, so a fallback can ask it. Five hand-written fallback
## letters still named the pre-2026-09-29 layout ("X" for cancel, "Z" for confirm; it is X = Confirm, Z = Back since).


## On Android TV the keyboard is a remote: OK arrives as Enter and Back as Escape. A var so a test can stand in for the TV.
static var tv_remote: bool = OS.has_feature("android")
const REMOTE_NAMES := {KEY_ENTER: "OK", KEY_ESCAPE: "Back"}


## A TV with no pad: only OK, Back and the d-pad exist.
static func remote_only() -> bool:
	return tv_remote and RealPads.none()


const REMOTE_DPAD := {KEY_UP: JOY_BUTTON_DPAD_UP, KEY_DOWN: JOY_BUTTON_DPAD_DOWN, KEY_LEFT: JOY_BUTTON_DPAD_LEFT, KEY_RIGHT: JOY_BUTTON_DPAD_RIGHT}


## A fresh press of one of the remote's d-pad keys, sent as an arrow key or a d-pad button. Not by action: ui_left also binds the stick, which bursts.
static func remote_pressed(event: InputEvent, key: Key) -> bool:
	if not remote_only() or not event.is_pressed() or event.is_echo():
		return false
	if event is InputEventJoypadButton:
		return event.button_index == REMOTE_DPAD.get(key, -1)
	return event is InputEventKey and event.keycode == key


## Left/Right on a remote as -1/+1, else 0: its way to do what a pad's shoulders do on a screen where they are free.
static func remote_step(event: InputEvent) -> int:
	return int(remote_pressed(event, KEY_RIGHT)) - int(remote_pressed(event, KEY_LEFT))


## What a player calls Escape here.
static func escape_name() -> String:
	return REMOTE_NAMES[KEY_ESCAPE] if tv_remote else "Esc"


const MOUSE_WORDS := ["Click", "RClick", "Wheel", "Mouse-wheel"]


## A finished prompt as a TV shows it: no mouse, "Enter"/"Esc" as OK/Back (gone beside a real pad's button), nothing twice.
## With only a remote, a hint for the shoulder pair (Page, Member) goes too: it has no such buttons. Elsewhere, unchanged.
## arrows_page: the screen pages with a remote's Left/Right (MenuPaging.remote_page), so its page hint says so.
static func on_tv(text: String, arrows_page := false) -> String:
	if not tv_remote:
		return text
	var remote := remote_only()
	var out := text.replace(" or Mouse-wheel/Click", "")
	out = RegEx.create_from_string("(?<![/\\s])\\s+(R?Click:\\s?\\S+|\\(hover to preview\\))").sub(out, "", true)
	var runs := RegEx.create_from_string("[^\\s\\[\\]():/]+(\\s*/\\s*[^\\s\\[\\]():/]+)+")
	var done := ""
	var at := 0
	for m in runs.search_all(out):
		done += out.substr(at, m.get_start() - at) + _tv_run(m.get_string(), remote)
		at = m.get_end()
	out = done + out.substr(at)
	if remote:
		var pair := "%s/%s" % [first_key("battle_defer", "Q"), first_key("battle_advance", "W")]
		if arrows_page:
			out = RegEx.create_from_string("\\[?" + pair + "\\]?(:\\s?| to | )([Pp]age)").sub(out, "←→$1$2", true)
		out = RegEx.create_from_string("\\s*\\[?" + pair + "\\]?(:\\s?| to | )\\S+").sub(out, "", true)
	return out


## One "a/b/c" run of names for the same press.
static func _tv_run(run: String, remote: bool) -> String:
	var kept: Array[String] = []
	var keys: Array[String] = []
	for raw in run.split("/"):
		var word := raw.strip_edges()
		if word in MOUSE_WORDS:
			continue
		if word in ["Enter", "Esc", "Escape"]:
			keys.append(REMOTE_NAMES[KEY_ENTER if word == "Enter" else KEY_ESCAPE])
		elif not kept.has(word):
			kept.append(word)
	if kept.is_empty() or remote:
		for name in keys:
			if not kept.has(name):
				kept.append(name)
	return "/".join(kept)


## Every key bound to `action`, or on a TV just the remote's button when it has one, joined " / ", or "—" when it has none.
static func all_keys(action: String) -> String:
	if not InputMap.has_action(action):
		return "—"
	# Escape opens the field menu without being in its binding (OverworldMenu.is_toggle_event).
	if tv_remote and action == "ui_field_menu":
		return escape_name()
	var labels: Array[String] = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var ke := ev as InputEventKey
			# keycode (the printed key) over physical_keycode, so a player reads "L", not an OS code.
			var kc: Key = ke.keycode if ke.keycode != 0 else ke.physical_keycode
			if kc == 0:
				continue
			if tv_remote and REMOTE_NAMES.has(kc):
				return REMOTE_NAMES[kc]
			var name := OS.get_keycode_string(kc)
			if name != "":
				labels.append(name)
	return " / ".join(labels) if labels.size() > 0 else "—"


## The first key bound to `action`; `meaning` (e.g. "Back") when no key is, never a guessed letter.
static func first_key(action: String, meaning: String) -> String:
	var all := all_keys(action)
	return meaning if all == "—" else all.split(" / ")[0]
