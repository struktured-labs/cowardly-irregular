extends Control
class_name RebalanceReviewPanel

## RebalanceReviewPanel — surfaces NEEDS_REVIEW proposals from the
## rebalance daemon (tick 41-45) and lets the player Apply or Dismiss
## them.
##
## Bound to RebalanceDaemon's tick 48 data layer:
##   - reads pending[] filtered by status='needs_review'
##   - calls daemon.force_apply(idx) on Apply
##   - calls daemon.dismiss(idx) on Dismiss
##   - displays each proposal via daemon.format_for_review
##
## Input:
##   D-pad up/down — cycle proposals
##   A / Enter     — Apply current
##   North face / S — Dismiss current. NORTH, not a letter: that face prints Ⓨ on Xbox, Ⓧ on
##                    Switch and △ on PlayStation. This said "X / S key" until 2026-09-12,
##                    naming a button ui_cancel binds and whose arm was removed in .311.
##   B / Esc       — Close panel
##   TV remote     — Left dismisses, Right / up / down cycle: it has no north face and no S key

signal closed()

const BG_COLOR := Color(0.05, 0.05, 0.08, 0.85)
const PANEL_COLOR := Color(0.12, 0.12, 0.18)
const BORDER_LIGHT := Color(0.6, 0.6, 0.7)
const BORDER_SHADOW := Color(0.08, 0.08, 0.12)
const TEXT_COLOR := Color(0.95, 0.95, 0.95)
const HEADER_COLOR := Color(0.85, 0.75, 0.40)

## The authored sizes. Every box below is derived from the SCALED one, so 100% is byte-identical.
const HEADER_FONT := 18
const BODY_FONT := 14
const EMPTY_FONT := 16
const HINT_FONT := 14
## Gaps the shipped layout spends around the three fixed rows, kept so 100% reproduces exactly.
const PAD_SIDE := 20.0
const BODY_INSET := 24.0
const HEADER_TOP := 16.0
const HEADER_BOX := 28.0
const BODY_TOP_GAP := 12.0
const HINT_BOX := 20.0
const HINT_BOTTOM := 28.0
## The shipped body reserved panel_h - 124 and the hint sits 28 up: 124 - 56 - 20 - 8 leaves this gap.
const BODY_HINT_GAP := 40.0

## The keyboard's dismiss: the handler reads it and the legend names it.
const DISMISS_KEY := KEY_S

var _entries: Array = []   # [{idx: int, proposal: Dictionary}, ...]
var _selected_idx: int = 0
var _proposal_label: RichTextLabel
var _hint_label: Label
var _empty_label: Label
var _header_label: Label


## A row's box: the authored height until the scaled font outgrows it, then the font plus the padding
## the authored box spent. One expression, so 100% cannot drift from the shipped look.
static func _row_box(base_font: int, authored_box: float) -> float:
	return maxf(authored_box, float(TextScale.scaled(base_font)) + authored_box - float(base_font))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_refresh()
	PadCaptionRefresh.watch(self, _refresh_legend_for_pad)  # the legend names Apply, Dismiss and Close


## In place: the legend's row is a fixed box, and a rebuild would drop the proposal being read.
func _refresh_legend_for_pad() -> void:
	if _hint_label != null and is_instance_valid(_hint_label):
		_hint_label.text = _legend_text()


func _build_ui() -> void:
	# Backdrop
	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Center panel
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0 or vp.y <= 0:
		vp = Vector2(1280, 720)
	var panel_w: float = min(720.0, vp.x - 80)
	var panel_h: float = min(480.0, vp.y - 80)
	var panel_x: float = (vp.x - panel_w) / 2.0
	var panel_y: float = (vp.y - panel_h) / 2.0

	# Border (beveled — light top/left, shadow bottom/right)
	var border_light := ColorRect.new()
	border_light.color = BORDER_LIGHT
	border_light.position = Vector2(panel_x - 3, panel_y - 3)
	border_light.size = Vector2(panel_w + 6, panel_h + 6)
	add_child(border_light)
	var border_shadow := ColorRect.new()
	border_shadow.color = BORDER_SHADOW
	border_shadow.position = Vector2(panel_x - 1, panel_y - 1)
	border_shadow.size = Vector2(panel_w + 4, panel_h + 4)
	add_child(border_shadow)
	var panel_bg := ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.position = Vector2(panel_x, panel_y)
	panel_bg.size = Vector2(panel_w, panel_h)
	add_child(panel_bg)

	var header_h: float = _row_box(HEADER_FONT, HEADER_BOX)
	var hint_h: float = _row_box(HINT_FONT, HINT_BOX)
	## A Label grows down to its line height, so a box shorter than the face would centre 2px low at 200% (pixel face).
	var empty_h: float = maxf(_row_box(EMPTY_FONT, HEADER_BOX), float(UiFont.display().get_height(TextScale.scaled(EMPTY_FONT))))

	_header_label = Label.new()
	_header_label.text = "PENDING REBALANCE PROPOSALS"
	_header_label.add_theme_font_size_override("font_size", TextScale.scaled(HEADER_FONT))
	_header_label.add_theme_color_override("font_color", HEADER_COLOR)
	_header_label.position = Vector2(panel_x + PAD_SIDE, panel_y + HEADER_TOP)
	_header_label.size = Vector2(panel_w - PAD_SIDE * 2.0, header_h)
	add_child(_header_label)

	# The body starts below the header it actually has, and ends above the hint it actually has.
	var body_y: float = HEADER_TOP + header_h + BODY_TOP_GAP
	var body_h: float = panel_h - body_y - hint_h - (HINT_BOTTOM - HINT_BOX) - BODY_HINT_GAP
	_proposal_label = RichTextLabel.new()
	_proposal_label.bbcode_enabled = true
	_proposal_label.add_theme_color_override("default_color", TEXT_COLOR)
	_proposal_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(BODY_FONT))
	_proposal_label.position = Vector2(panel_x + BODY_INSET, panel_y + body_y)
	_proposal_label.size = Vector2(panel_w - BODY_INSET * 2.0, body_h)
	# The model's `reason` reaches here UNCAPPED (RebalanceDaemon:240 validates type, not length), and
	# this is the screen where a player decides whether to let it change the game's constants. With
	# scrolling off, a long proposal was silently cut at the box edge -- at every font size.
	_proposal_label.scroll_active = true
	_proposal_label.fit_content = false
	add_child(_proposal_label)

	_empty_label = Label.new()
	_empty_label.text = "No proposals waiting for review."
	_empty_label.add_theme_font_size_override("font_size", TextScale.scaled(EMPTY_FONT))
	_empty_label.add_theme_color_override("font_color", TEXT_COLOR)
	_empty_label.position = Vector2(panel_x + BODY_INSET, panel_y + (panel_h / 2.0) - empty_h / 2.0)
	_empty_label.size = Vector2(panel_w - BODY_INSET * 2.0, empty_h)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_empty_label)

	_hint_label = Label.new()
	_hint_label.text = _legend_text()
	_hint_label.add_theme_font_size_override("font_size", TextScale.scaled(HINT_FONT))
	_hint_label.add_theme_color_override("font_color", TEXT_COLOR)
	_hint_label.position = Vector2(panel_x + BODY_INSET, panel_y + panel_h - HINT_BOTTOM - (hint_h - HINT_BOX))
	_hint_label.size = Vector2(panel_w - BODY_INSET * 2.0, hint_h)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint_label)


## Re-read the daemon's pending[] and rebuild the local entry list.
## Called on open + after each apply/dismiss.
	# Right-click closes, matching the convention on 29 other screens.
	MenuMouseHelper.add_right_click_cancel(self, func() -> void:
		closed.emit()
		queue_free())

func _refresh() -> void:
	_entries.clear()
	var daemon = _get_daemon()
	if daemon == null:
		_proposal_label.visible = false
		_empty_label.text = "(no rebalance daemon found)"
		_empty_label.visible = true
		return
	for i in range(daemon.pending.size()):
		var p: Dictionary = daemon.pending[i]
		if str(p.get("status", "")) == "needs_review":
			_entries.append({"idx": i, "proposal": p})
	if _entries.is_empty():
		_proposal_label.visible = false
		_empty_label.text = "No proposals waiting for review."
		_empty_label.visible = true
		return
	if _selected_idx >= _entries.size():
		_selected_idx = _entries.size() - 1
	if _selected_idx < 0:
		_selected_idx = 0
	_empty_label.visible = false
	_proposal_label.visible = true
	_render_current()


func _render_current() -> void:
	var daemon = _get_daemon()
	if daemon == null or _entries.is_empty():
		return
	var p: Dictionary = _entries[_selected_idx]["proposal"]
	var body: String = daemon.format_for_review(p)
	var header: String = "[color=#%s][%d / %d][/color]\n\n" % [
		HEADER_COLOR.to_html(false),
		_selected_idx + 1, _entries.size()]
	_proposal_label.text = header + body


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		closed.emit()
		queue_free()
		get_viewport().set_input_as_handled()
		return
	if _entries.is_empty():
		return
	if KeyLabel.remote_pressed(event, KEY_LEFT):
		_dismiss_current()
		get_viewport().set_input_as_handled()
		return
	# MenuNav, not a raw read: the stick's Y axis carries no echo flag, so one push moved the review cursor 5 rows (measured: dpad 1, stick 5).
	var nav: String = MenuNav.step(event)
	if nav == "ui_down" or nav == "ui_right":
		_cycle(1)
		get_viewport().set_input_as_handled()
	elif nav == "ui_up" or nav == "ui_left":
		_cycle(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_apply_current()
		get_viewport().set_input_as_handled()
	elif _is_dismiss_event(event):
		_dismiss_current()
		get_viewport().set_input_as_handled()


## The footer legend. Dismiss is DERIVED like its two neighbours — it was the frozen literal
## "[S]", a KEYBOARD key, sitting between two correctly-derived tokens. Measured per family:
## north is Ⓨ on Xbox, Ⓧ on Switch, △ on PlayStation, so no single letter is right anywhere but
## one pad, and a Switch player was told to press S for the only control their pad has.
func _legend_text() -> String:
	var accept: String = InputProfileManager.hint_for_action("ui_accept")
	var cancel: String = InputProfileManager.hint_for_action("ui_cancel")
	# button_name_for_index returns "" with NO pad — it refuses to name one, so the caller names
	# the KEY. Dismiss is a raw JOY_BUTTON_Y read, not a bound action, so this is the safe helper.
	var dismiss: String = InputProfileManager.button_name_for_index(JOY_BUTTON_Y)
	if dismiss == "":
		dismiss = "←" if KeyLabel.remote_only() else OS.get_keycode_string(DISMISS_KEY)
	return "↑/↓ Cycle    %s Apply    %s Dismiss    %s Close" % [accept, dismiss, cancel]


## Detect a dismiss input. Custom action 'rebalance_dismiss' if it
## exists (project might add it later); falls back to KEY_S / KEY_X
## so the panel works on any default key map.
func _is_dismiss_event(event: InputEvent) -> bool:
	if InputMap.has_action("rebalance_dismiss") and event.is_action_pressed("rebalance_dismiss"):
		return true
	if event is InputEventKey and event.pressed and not event.is_echo():
		var k: int = (event as InputEventKey).keycode
		# X REMOVED 2026-09-11: ui_cancel binds X and its branch above RETURNS, so this arm was
		# unreachable — and the legend promised X would dismiss ONE entry while it closed the
		# whole panel. S is the only keyboard dismiss.
		if k == DISMISS_KEY:
			return true
	if event is InputEventJoypadButton and event.pressed:
		# Y button on Xbox-style pads = JOY_BUTTON_Y (3). Used as
		# Dismiss so it doesn't collide with A=Apply / B=Close.
		if (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
			return true
	return false


func _cycle(delta: int) -> void:
	if _entries.is_empty():
		return
	_selected_idx = (_selected_idx + delta) % _entries.size()
	if _selected_idx < 0:
		_selected_idx += _entries.size()
	_render_current()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _apply_current() -> void:
	var daemon = _get_daemon()
	if daemon == null or _entries.is_empty():
		return
	var orig_idx: int = int(_entries[_selected_idx]["idx"])
	var result: String = daemon.force_apply(orig_idx)
	var last: Dictionary = daemon.applied[-1] if daemon.applied.size() > 0 else {}
	# A clamped proposal still returns APPLY_APPLIED, so success means "moved", not "accepted".
	var moved: int = daemon.applied_moved_count(last) if result == daemon.APPLY_APPLIED else 0
	if SoundManager:
		var sfx_key: String = "menu_error"
		if result == daemon.APPLY_APPLIED:
			sfx_key = "menu_select" if moved > 0 else "menu_move"
		SoundManager.play_ui(sfx_key)
	if Toast:
		if result == daemon.APPLY_APPLIED:
			Toast.show(self, daemon.summarize_applied(last), Toast.SUCCESS_COLOR if moved > 0 else Toast.DEFAULT_COLOR)
		else:
			# A refused apply buzzed and said nothing, and _refresh then dropped the proposal.
			Toast.show(self, "Not applied — %s." % _reject_reason(daemon, orig_idx), Toast.WARNING_COLOR)
	_refresh()


## The daemon's own reason. A bad index annotates no proposal, so that case needs its own wording.
func _reject_reason(daemon, idx: int) -> String:
	if daemon != null and idx >= 0 and idx < daemon.pending.size():
		var why: String = str((daemon.pending[idx] as Dictionary).get("reject_reason", ""))
		if why != "":
			return why
	return "this proposal could not be applied"


func _dismiss_current() -> void:
	var daemon = _get_daemon()
	if daemon == null or _entries.is_empty():
		return
	var orig_idx: int = int(_entries[_selected_idx]["idx"])
	daemon.dismiss(orig_idx)
	if SoundManager:
		SoundManager.play_ui("menu_cancel")
	_refresh()


func _get_daemon():
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return null
	if not ("rebalance_daemon" in gs):
		return null
	return gs.rebalance_daemon
