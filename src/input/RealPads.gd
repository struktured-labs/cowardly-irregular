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
## Test seam: {device id: {"name": String, "known": bool}} stands in for the hardware; null reads Input.
static var fake_devices = null


static func ids() -> Array[int]:
	var out: Array[int] = []
	for id in (fake_devices.keys() if fake_devices != null else Input.get_connected_joypads()):
		if counts(id):
			out.append(id)
	return out


static func none() -> bool:
	return ids().is_empty()


static func name_of(id: int) -> String:
	return str(fake_devices[id]["name"]) if fake_devices != null else Input.get_joy_name(id)


static func counts(id: int) -> bool:
	if not KeyLabel.tv_remote:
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
