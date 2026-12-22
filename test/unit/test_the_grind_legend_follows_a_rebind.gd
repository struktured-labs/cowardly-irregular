extends GutTest

## The grind's controller legend pinned "Exit" to the south circle and "Pause" to Select, but the
## grind acts on the ACTIONS ui_cancel and battle_toggle_auto, which Controls lets the player
## rebind. After a rebind the legend pointed at buttons that no longer did those things. Exit and
## Pause now sit on the action's bound button, and a shown legend rebuilds on bindings_changed.

const ACTIONS := ["ui_cancel", "battle_toggle_auto"]
var _saved := {}


func before_each() -> void:
	for a in ACTIONS:
		_saved[a] = InputMap.action_get_events(a).duplicate()


func after_each() -> void:
	for a in ACTIONS:
		InputMap.action_erase_events(a)
		for e in _saved[a]:
			InputMap.action_add_event(a, e)


func _bind_pad(action: String, button: int) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton:
			InputMap.action_erase_event(action, e)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _where(ctx: Dictionary, label: String) -> Array:
	var out: Array = []
	for id in ctx:
		if str(ctx[id]).contains(label):
			out.append(id)
	return out


## CONTROL: the standard bindings draw the legend exactly where it always was.
func test_the_default_bindings_keep_the_old_places() -> void:
	var ctx: Dictionary = ControllerOverlay.autogrind_context()
	assert_eq(_where(ctx, "Exit"), ["b"], "CONTROL: with ui_cancel on the south face, Exit is on the south circle")
	assert_eq(_where(ctx, "Pause"), ["select"], "CONTROL: with auto on Back, Pause is on Select")


func test_exit_moves_with_a_rebound_cancel() -> void:
	_bind_pad("ui_cancel", JOY_BUTTON_X)
	var ctx: Dictionary = ControllerOverlay.autogrind_context()
	assert_eq(_where(ctx, "Exit"), [ControllerOverlay.face_id_for(JOY_BUTTON_X)],
		"cancel was rebound to the west face and the legend still points Exit at the old button")
	assert_eq(_where(ControllerOverlay.autogrind_ludicrous_context(), "Exit"), [ControllerOverlay.face_id_for(JOY_BUTTON_X)],
		"the ludicrous legend's Exit is the ui_cancel action too")


func test_pause_moves_with_a_rebound_auto_and_shares_a_button() -> void:
	_bind_pad("battle_toggle_auto", JOY_BUTTON_LEFT_SHOULDER)
	var ctx: Dictionary = ControllerOverlay.autogrind_context()
	assert_eq(_where(ctx, "Pause"), ["l"], "auto was rebound to L and the legend still points Pause at Select")
	assert_true(str(ctx["l"]).contains("L+R"), "Pause landing on L must not erase the tier label it shares the button with")
	assert_false(ctx.has("select"), "Select no longer pauses, so it must not say Pause")


func test_a_shown_legend_rebuilds_on_a_rebind() -> void:
	var o := ControllerOverlay.new()
	add_child_autofree(o)
	o.set_context_source(ControllerOverlay.autogrind_context)
	assert_eq(_where(o._button_labels, "Exit"), ["b"], "CONTROL: the shown legend starts on the default")
	_bind_pad("ui_cancel", JOY_BUTTON_X)
	await get_tree().process_frame
	assert_eq(_where(o._button_labels, "Exit"), ["b"], "CONTROL: nothing rebuilds without the signal, so a change below is the rebind's")
	InputProfileManager.bindings_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_where(o._button_labels, "Exit"), [ControllerOverlay.face_id_for(JOY_BUTTON_X)],
		"the legend on screen kept Exit on the old button after a rebind")
