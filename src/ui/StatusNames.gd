extends RefCounted
class_name StatusNames

## Shared status-effect display helpers — tick 215.
##
## Same insight as tick 211's StatNames extraction. Four sites
## independently rendered status names — StatusMenu, BattleManager
## (×2), AutobattleGridEditor — some via `status.capitalize()` and
## some via `status.replace("_", " ").capitalize()`. Godot 4's
## capitalize() handles word boundaries on underscores so both
## produce identical output ("cannot_act" → "Cannot Act"), but the
## inconsistency invites bugs if future statuses need overrides
## (e.g. "regen" → "Regenerating") and only some sites pick up
## the change.
##
## DISPLAY_OVERRIDES lets us name specific statuses explicitly when
## .capitalize() doesn't produce the right phrasing. Empty by default
## — extend as content needs.

const DISPLAY_OVERRIDES := {
	# ice-family flavor alias — freeze mechanically maps to stun (see BattleManager),
	# but the log should read "Frozen" for the player.
	"freeze": "Frozen",
}


# Long-form display name. Status id (snake_case) → title-cased label, with explicit overrides taking precedence.
static func display(status_name: String) -> String:
	if status_name == "":
		return ""
	if DISPLAY_OVERRIDES.has(status_name):
		return DISPLAY_OVERRIDES[status_name]
	return status_name.capitalize()


## Row names every attack/defense/magic-defense move shares, so they never name the move the player saw (Battle Hymn's row is "Berserk").
const SHARED_BUFF_ROWS: Array[String] = ["Berserk", "Praesidium", "Velamen"]


## What a buff row is called when the player loses it: its own name, or "Attack Up" when the row is an internal id or a shared one.
static func buff_label(buff: Dictionary) -> String:
	var effect := str(buff.get("effect", ""))
	var is_id := effect == "" or effect.contains("_") or effect == effect.to_lower()
	if not is_id and not SHARED_BUFF_ROWS.has(effect):
		return effect
	var stat := str(buff.get("stat", ""))
	return "%s Up" % StatNames.display_name(stat) if stat != "" else display(effect if effect != "" else "buff")


## Comma-separated names for a menu line. Empty when nothing is on them.
static func list_line(effects: Array) -> String:
	var parts := PackedStringArray()
	for raw in effects:
		var name := display(str(raw))
		if name == "":
			continue
		parts.append(name)
	return ", ".join(parts)
