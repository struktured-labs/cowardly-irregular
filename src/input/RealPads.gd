class_name RealPads
extends RefCounted

## Which connected joypads a player is holding. Every "is a pad connected?" in src/ asks here.
## A TV remote registers as gamepads: with nothing paired, the TCL lists 'BT_RC923A_B2 Consumer Control', 'virtual-remote'
## and 'virtual-search' (grokbot's logcat, 2026-12-22), so prompts named LB and every remote route was off.
## On Android a device counts if Godot has a mapping for it, or once it presses a button no remote has. Elsewhere all count.

## Not the d-pad (a remote may send it), Start/Select, or a stick: that remote reports an axis of its own.
const PAD_ONLY_BUTTONS := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y,
	JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]

static var _proven: Dictionary = {}
## The on-screen touch pad answers as one Nintendo pad while it is shown and nothing real is connected, so every prompt names
## the buttons under the player's thumbs. Its presses carry this device id, far above any the engine hands out.
const TOUCH_ID := 90
const TOUCH_NAME := "On-screen pad (Nintendo Switch layout)"
static var touch_pad := false
## What each on-screen button is called right now ({JoyButton: word}); a prompt says the word instead of the letter.
static var touch_words: Dictionary = {}
## Test seam: {device id: {"name": String, "known": bool}} stands in for the hardware; null reads Input.
static var fake_devices = null


## On a TV both can be there at once, so the one pressed last is the one in hand. struktured's remote, 2026-12-25: with a pad
## still connected the game would name L and R at a player holding neither.
static var remote_in_hand := false
## A stick pushed this far is a hand on the pad; drift is not.
const HAND_PUSH := 0.5
const REMOTE_KEYS := [KEY_ENTER, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
const REMOTE_DPAD := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]


## Feed every event here on a TV; true when the other thing was picked up. Back is no evidence: Android may send it for a pad's button.
static func changed_hands(event: InputEvent) -> bool:
	if not KeyLabel.tv_remote:
		return false
	var remote := remote_in_hand
	if event is InputEventKey and event.pressed and event.keycode in REMOTE_KEYS:
		remote = true
	elif event is InputEventJoypadButton and event.pressed:
		if counts(event.device):
			remote = false
		elif event.button_index in REMOTE_DPAD:
			remote = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= HAND_PUSH and counts(event.device):
		remote = false
	if remote == remote_in_hand:
		return false
	var before := ids()
	remote_in_hand = remote
	return ids() != before


static func ids() -> Array[int]:
	var out: Array[int] = []
	if KeyLabel.tv_remote and remote_in_hand:
		return [TOUCH_ID] as Array[int] if touch_pad else out
	for id in (fake_devices.keys() if fake_devices != null else Input.get_connected_joypads()):
		if counts(id):
			out.append(id)
	if out.is_empty() and touch_pad:
		out.append(TOUCH_ID)
	return out


## The on-screen pad is all the player has: prompts leave out keys, and say what the buttons say.
static func touch_only() -> bool:
	return touch_pad and ids() == [TOUCH_ID]


static func none() -> bool:
	return ids().is_empty()


static func name_of(id: int) -> String:
	if id == TOUCH_ID:
		return TOUCH_NAME
	return str(fake_devices[id]["name"]) if fake_devices != null else Input.get_joy_name(id)


static func counts(id: int) -> bool:
	if not KeyLabel.tv_remote or id == TOUCH_ID:
		return true
	if bool(fake_devices[id]["known"]) if fake_devices != null else Input.is_joy_known(id):
		_proven[id] = true
	return _proven.has(id)


## Feed every event here on a TV; true the moment one proves its device is a pad.
static func saw(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton) or not event.pressed or not (event.button_index in PAD_ONLY_BUTTONS):
		return false
	if counts(event.device):
		return false
	_proven[event.device] = true
	return true


## A device left. True if it had counted, so its leaving matters.
static func forget(id: int) -> bool:
	return _proven.erase(id) or not KeyLabel.tv_remote
