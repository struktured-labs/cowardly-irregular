extends Control

## The full battle log's own input. It had none: a pad could open it and not scroll it, and the command menu behind it, asked
## first, still moved its cursor and took Confirm.

signal close_requested

const GROUP := "battle_full_log"
const LINES_PER_STEP := 3.0
## Above everything a battle draws on the same canvas: speech bubbles are at 95, the command menu at 100, damage numbers at 110.
const OVER_BATTLE_Z := 180

var scroller: ScrollContainer = null
var close_btn: Button = null
var _repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))


func _ready() -> void:
	add_to_group(GROUP)
	PadCaptionRefresh.watch(self, refresh_caption)
	refresh_caption()


## True while a log is up, for a menu that must not act behind it. One already closing no longer counts.
static func is_open(tree: SceneTree) -> bool:
	for n in tree.get_nodes_in_group(GROUP):
		if not n.is_queued_for_deletion():
			return true
	return false


func refresh_caption() -> void:
	if close_btn != null and is_instance_valid(close_btn):
		if RealPads.touch_only():
			close_btn.text = "✕ Close"  # a phone taps it and has no stick to click
			return
		var action := "ui_cancel" if KeyLabel.remote_only() else "battle_open_log"
		close_btn.text = "✕ Close (%s)" % (KeyLabel.first_key(action, "Back") if KeyLabel.remote_only() else InputProfileManager.hint_for_action(action))


func _process(delta: float) -> void:
	var held := _repeat.tick(delta)
	if held != "":
		step(1 if held == "ui_down" else -1)


func step(direction: int) -> void:
	if scroller != null and is_instance_valid(scroller):
		scroller.scroll_vertical += int(roundf(TextScale.scaled(16) * LINES_PER_STEP)) * direction


func _input(event: InputEvent) -> void:
	if TutorialHint.is_any_active() or is_queued_for_deletion() or event is InputEventMouse:
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if (event is InputEventKey and event.keycode >= KEY_F1 and event.keycode <= KEY_F12) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_RIGHT_STICK):
		return  # help and the function keys work anywhere
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return  # a held key scrolls through _process
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("battle_open_log"):
		close_requested.emit()
		return
	var nav := MenuNav.step(event)
	if nav == "ui_up" or nav == "ui_down":
		step(1 if nav == "ui_down" else -1)
