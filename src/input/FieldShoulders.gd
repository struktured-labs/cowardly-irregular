extends RefCounted
class_name FieldShoulders

## L and R on the field, and both together (struktured 2026-12-24). One shoulder acts when it is LET GO, so a player whose
## two fingers land apart never opens Party Chat or the companion on the way to Auto-Heal. Both act at once, on the second.

const LEFT := "l"
const RIGHT := "r"
const BOTH := "both"
## Let go after both were down: nothing more happens.
const SPENT := "spent"

var _down: Dictionary = {}  # side -> device
var _spent := false


## Feed it every pad button, whatever the game is doing. `field_open`: the field would take a press right now.
func read(event: InputEventJoypadButton, field_open: bool) -> String:
	var side := side_of(event)
	if side == "":
		return ""
	if event.pressed:
		if not field_open:
			forget()
			return ""
		_down[side] = event.device
		if _spent or _down.size() < 2 or _down[LEFT] != _down[RIGHT]:
			return ""
		_spent = true
		return BOTH
	var began_here := _down.has(side)
	var was_spent := _spent
	_down.erase(side)
	if _down.is_empty():
		_spent = false
	if not began_here:
		return ""
	if was_spent:
		return SPENT
	return side if field_open else ""


## A pad unplugged or a window left mid-press never sends its release.
func forget() -> void:
	_down.clear()
	_spent = false


static func side_of(event: InputEvent) -> String:
	if event.is_action("party_chat"):
		return LEFT
	return RIGHT if InputMap.has_action(CompanionAskMenu.ACTION) and event.is_action(CompanionAskMenu.ACTION) else ""


## Both shoulders as this pad prints them; plain "L + R" with no pad attached.
static func caption() -> String:
	var l := ""
	var r := ""
	if InputProfileManager:
		l = InputProfileManager.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER)
		r = InputProfileManager.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER)
	return "%s + %s" % [l if l != "" else "L", r if r != "" else "R"]
