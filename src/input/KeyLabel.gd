class_name KeyLabel
extends RefCounted

## An action's keyboard keys, read off InputMap with no autoload, so a fallback can ask it. Five hand-written fallback
## letters still named the pre-2026-09-29 layout ("X" for cancel, "Z" for confirm; it is X = Confirm, Z = Back since).


## On Android TV the keyboard is a remote: OK arrives as Enter and Back as Escape. A var so a test can stand in for the TV.
static var tv_remote: bool = OS.has_feature("android")
const REMOTE_NAMES := {KEY_ENTER: "OK", KEY_ESCAPE: "Back"}


## A TV with no pad: only OK, Back and the d-pad exist.
static func remote_only() -> bool:
	return tv_remote and Input.get_connected_joypads().is_empty()


## A fresh press of one of the remote's d-pad keys. By key, not action: ui_left also binds the stick, which bursts.
static func remote_pressed(event: InputEvent, key: Key) -> bool:
	return remote_only() and event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == key


## What a player calls Escape here.
static func escape_name() -> String:
	return REMOTE_NAMES[KEY_ESCAPE] if tv_remote else "Esc"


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
