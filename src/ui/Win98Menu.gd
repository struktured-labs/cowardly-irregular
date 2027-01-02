extends Control
class_name Win98Menu

## Retro RPG Style Cascading Menu System
## Classic pixel-tile borders like FF/DQ style

signal item_selected(item_id: String, item_data: Variant)
signal menu_closed()
signal actions_submitted(actions: Array)  # For Advance mode - multiple actions
signal defer_requested()  # L button with no queue - defer turn
signal go_back_requested()  # B button at root to go back to previous player
## Advance-queue contract for battle (work order 2026-09-14). Emitted by the ROOT after EVERY queue
## mutation (queue, undo, cancel-all) and with 0 when a commit empties it. Always BEFORE
## actions_submitted/item_selected, never after: those dispatch turn end, and the next PC's menu can
## already exist by the time control comes back. A close emits 0 only if the last count was not 0.
signal queue_changed(count: int, max_size: int)
## TAP vs HOLD on the Auto row (struktured 2026-10-03): a tap runs auto, a hold past the
## threshold opens the rule editor for the combatant instead. Win98Menu has no scene access, so
## it emits the combatant and the caller (BattleCommandMenu) opens the editor.
signal auto_hold_editor_requested(combatant: Variant)
## A row that is not a queued action (the battle Formation cycle). The menu and any real queue stay.
signal turnless_row_activated(item_id: String, item_data: Variant)
## Root only: who the cursor's row would land on, as [{who, side, pos}]; empty once nothing is aimed at.
signal targets_hovered(aims: Array)
## Root only: row -> that list. The battle supplies it; a shop has none.
var aim_of_row: Callable
var _last_aim: Array = []
var _aimed_by: Win98Menu = null


## Get currently selected item ID (for hold detection)
func get_selected_item_id() -> String:
	if selected_index >= 0 and selected_index < menu_items.size():
		return menu_items[selected_index].get("id", "")
	return ""


func get_selected_item_data() -> Variant:
	if selected_index >= 0 and selected_index < menu_items.size():
		return menu_items[selected_index].get("data", null)
	return null

## Menu styling per character class - retro palette
const CHARACTER_STYLES = {
	"fighter": {
		"bg": Color(0.1, 0.1, 0.2),              # Dark blue
		"border": Color(0.9, 0.9, 1.0),          # White border
		"border_shadow": Color(0.3, 0.3, 0.5),   # Shadow
		"text": Color(1.0, 1.0, 1.0),
		"highlight_bg": Color(0.3, 0.3, 0.6),
		"highlight_text": Color(1.0, 1.0, 0.5),  # Yellow highlight
		"cursor": Color(1.0, 1.0, 1.0)
	},
	"cleric": {
		"bg": Color(0.15, 0.1, 0.2),             # Dark purple-pink
		"border": Color(1.0, 0.8, 0.9),          # Pink-white
		"border_shadow": Color(0.4, 0.2, 0.3),
		"text": Color(1.0, 0.95, 1.0),
		"highlight_bg": Color(0.4, 0.2, 0.4),
		"highlight_text": Color(1.0, 0.8, 1.0),
		"cursor": Color(1.0, 0.8, 0.9)
	},
	"rogue": {
		"bg": Color(0.1, 0.1, 0.1),              # Near black
		"border": Color(0.6, 0.5, 0.7),          # Muted purple
		"border_shadow": Color(0.2, 0.15, 0.25),
		"text": Color(0.9, 0.85, 1.0),
		"highlight_bg": Color(0.25, 0.2, 0.3),
		"highlight_text": Color(0.8, 1.0, 0.6),  # Green-ish
		"cursor": Color(0.6, 0.5, 0.7)
	},
	"mage": {
		"bg": Color(0.05, 0.0, 0.1),             # Deep purple-black
		"border": Color(0.5, 0.3, 0.7),          # Purple
		"border_shadow": Color(0.15, 0.1, 0.2),
		"text": Color(0.8, 0.7, 1.0),
		"highlight_bg": Color(0.2, 0.1, 0.3),
		"highlight_text": Color(1.0, 0.5, 0.5),  # Red-ish
		"cursor": Color(0.7, 0.4, 0.9)
	},
	"bard": {
		"bg": Color(0.12, 0.1, 0.02),            # Dark gold-brown
		"border": Color(0.85, 0.72, 0.2),        # Gold
		"border_shadow": Color(0.35, 0.28, 0.08),
		"text": Color(1.0, 0.95, 0.85),
		"highlight_bg": Color(0.4, 0.32, 0.1),
		"highlight_text": Color(1.0, 0.9, 0.4),  # Bright gold
		"cursor": Color(0.85, 0.72, 0.2)
	},
	# Tick 293: advanced + meta jobs were falling through to fighter's
	# blue scheme (see line 439 fallback). Same visual-voice gap as
	# tick 124's JOB_QUIP_COLORS fix. Each scheme anchors on the
	# JOB_QUIP_COLORS base color and modulates for menu palette
	# (dark bg, bright border, accent highlight).
	# ---- Advanced jobs ----
	"guardian": {
		"bg": Color(0.10, 0.09, 0.06),           # Dark bronze
		"border": Color(0.85, 0.78, 0.55),       # Bright bronze
		"border_shadow": Color(0.25, 0.22, 0.15),
		"text": Color(1.0, 0.95, 0.85),
		"highlight_bg": Color(0.30, 0.27, 0.18),
		"highlight_text": Color(1.0, 0.9, 0.55),
		"cursor": Color(0.85, 0.78, 0.55)
	},
	"ninja": {
		"bg": Color(0.05, 0.05, 0.08),           # Near black
		"border": Color(0.65, 0.65, 0.75),       # Shadow steel
		"border_shadow": Color(0.18, 0.18, 0.22),
		"text": Color(0.92, 0.92, 0.98),
		"highlight_bg": Color(0.20, 0.20, 0.28),
		"highlight_text": Color(0.85, 1.0, 0.85),
		"cursor": Color(0.65, 0.65, 0.75)
	},
	"summoner": {
		"bg": Color(0.05, 0.12, 0.12),           # Dark teal
		"border": Color(0.4, 0.9, 0.8),          # Bright teal
		"border_shadow": Color(0.10, 0.25, 0.22),
		"text": Color(0.85, 1.0, 0.95),
		"highlight_bg": Color(0.15, 0.35, 0.32),
		"highlight_text": Color(0.6, 1.0, 0.9),
		"cursor": Color(0.4, 0.9, 0.8)
	},
	"speculator": {
		"bg": Color(0.06, 0.12, 0.06),           # Dark forest
		"border": Color(0.4, 0.85, 0.4),         # Money green
		"border_shadow": Color(0.12, 0.25, 0.12),
		"text": Color(0.92, 1.0, 0.92),
		"highlight_bg": Color(0.18, 0.36, 0.18),
		"highlight_text": Color(1.0, 0.9, 0.4),  # Gold accent — market
		"cursor": Color(0.4, 0.85, 0.4)
	},
	# ---- Meta jobs ----
	"scriptweaver": {
		"bg": Color(0.0, 0.08, 0.04),            # Terminal black-green
		"border": Color(0.0, 0.95, 0.55),        # Neon green
		"border_shadow": Color(0.0, 0.22, 0.12),
		"text": Color(0.7, 1.0, 0.75),
		"highlight_bg": Color(0.0, 0.30, 0.15),
		"highlight_text": Color(0.85, 1.0, 0.7),
		"cursor": Color(0.0, 0.95, 0.55)
	},
	"time_mage": {
		"bg": Color(0.06, 0.08, 0.14),           # Twilight blue
		"border": Color(0.75, 0.88, 1.0),        # Pale chrono blue
		"border_shadow": Color(0.18, 0.22, 0.35),
		"text": Color(0.9, 0.95, 1.0),
		"highlight_bg": Color(0.22, 0.28, 0.45),
		"highlight_text": Color(1.0, 1.0, 0.9),
		"cursor": Color(0.75, 0.88, 1.0)
	},
	"necromancer": {
		"bg": Color(0.06, 0.02, 0.08),           # Crypt black
		"border": Color(0.65, 0.35, 0.75),       # Violet
		"border_shadow": Color(0.18, 0.08, 0.22),
		"text": Color(0.92, 0.85, 1.0),
		"highlight_bg": Color(0.25, 0.10, 0.32),
		"highlight_text": Color(0.85, 1.0, 0.7),
		"cursor": Color(0.65, 0.35, 0.75)
	},
	"bossbinder": {
		"bg": Color(0.10, 0.02, 0.04),           # Boss-arena red-black
		"border": Color(0.95, 0.25, 0.35),       # Boss-red
		"border_shadow": Color(0.30, 0.05, 0.10),
		"text": Color(1.0, 0.92, 0.92),
		"highlight_bg": Color(0.36, 0.10, 0.14),
		"highlight_text": Color(1.0, 1.0, 0.6),
		"cursor": Color(0.95, 0.25, 0.35)
	},
	"skiptrotter": {
		"bg": Color(0.10, 0.10, 0.02),           # Glitchy dark yellow
		"border": Color(0.95, 0.85, 0.35),       # Frame-skip yellow
		"border_shadow": Color(0.30, 0.26, 0.08),
		"text": Color(1.0, 1.0, 0.85),
		"highlight_bg": Color(0.35, 0.30, 0.10),
		"highlight_text": Color(0.65, 1.0, 0.65),  # Glitch green accent
		"cursor": Color(0.95, 0.85, 0.35)
	},
}

var style: Dictionary = CHARACTER_STYLES["fighter"]
var menu_items: Array = []
var selected_index: int = 0
var _scroll_offset: int = 0        # first visible row index
var _max_visible_rows: int = 0     # 0 = uncapped (menu fits)
## Pixels of the viewport bottom this menu must not cover. Shops set it so a long shelf stops above the description panel; battle leaves it 0.
var bottom_clearance: int = 0
var _items_base_y: float = 0.0
var submenu: Win98Menu = null
var parent_menu: Win98Menu = null
var anchor_position: Vector2 = Vector2.ZERO
var _character_class: String = "fighter"
var menu_title: String = ""
var expand_left: bool = true  # Submenus expand to the left (tree style)
var expand_up: bool = true  # Submenus expand upward (tree style)
var is_root_menu: bool = false  # Root menus can't be closed by clicking outside
var _can_close_on_click: bool = false  # Delay before accepting click-outside-to-close
var _can_accept_input: bool = false  # Delay before accepting keyboard input
var _submenu_timer: Timer = null  # Delay before expanding submenu
var _cursor_blink_timer: Timer = null  # Blinking cursor
var _cursor_visible: bool = true
var _audio_player: AudioStreamPlayer = null
var _target_highlight: Control = null  # Rectangle highlight around target
var _target_pulse_tween: Tween = null
var _pending_target_pos: Vector2 = Vector2.ZERO  # Target position for line
var _queued_actions: Array = []  # Actions queued via Advance mode
var _max_queue_size: int = 4  # Max actions (limited by AP)
## What the actor can spend across the queue ({"mp": N, "item:<id>": count}) and what one action costs.
## Empty = no budget, the old size-only rule, for every caller that never sets one.
var _queue_budget: Dictionary = {}
var _queue_cost_fn: Callable = Callable()
var _last_queue_emit: int = 0  # last count sent on queue_changed — close only owes a 0 if this is not 0
var _readout_shake: Tween = null
var _readout_base_x: float = 0.0
var _is_closing: bool = false  # Prevent double-close
## STATIC (2026-09-06): defer destroys the menu, so an instance debounce dies with it and the NEXT member's fresh menu accepts the tail of the same L2 squeeze — one press deferred two PCs.
static var _last_advance_ms: int = 0
static var _last_defer_ms: int = 0
static var _defer_axis_held: bool = false  # release-edge gate: an L2 analog ramp emits many pressed events with no echo flag
static var _advance_axis_held: bool = false  # same gate for R2 — the 4th advance auto-submits and opens the NEXT member's menu (struktured 2026-09-06 asked)
const ADVANCE_DEBOUNCE_MS: int = 120
const DEFER_DEBOUNCE_MS: int = 120
var _current_ap: int = 0  # Current AP for display
var _ap_label: Label = null  # AP display label
var _can_go_back: bool = false  # Whether B button can go to previous player
var battle_mode: bool = true  # Whether to show battle-specific UI (AP, advance/defer)
var _initial_selection_id: String = ""  # ID to pre-select when menu opens
var _submenu_memory: Dictionary = {}  # {menu_id: submenu_item_id} for command memory
var _l_button_pressed: bool = false  # Track if L button is held
var _l_button_press_time: float = 0.0  # When L was pressed
const L_HOLD_CONFIRM_TIME: float = 0.15  # Seconds to hold L for confirm (reduced for snappier response)
## Tap-vs-hold on Auto. Wall clock (Time.get_ticks_msec), not delta — battle runs at
## Engine.time_scale 0.25 by default and a scaled delta would make a real half-second feel like
## two to the player holding the button. Mirrors the L_HOLD_CONFIRM_TIME pattern above.
var _auto_hold_active: bool = false
var _auto_hold_start_ms: int = 0
var _auto_hold_row_idx: int = -1
const AUTO_HOLD_THRESHOLD_MS: int = 500
var _tooltip_label: Label = null  # Ability tooltip shown below menu
## The battle ability list's reading view (design 23190, v2 23219): AbilityZoomCard over a dimmed battle; Up/Down still step, Confirm is inert, Back un-zooms.
var _zoomed: bool = false
var _zoom_card: AbilityZoomCard = null
var _panel_fill: ColorRect = null

## Pixel tile size (scaled 1.5x for readability)
const TILE_SIZE = 6
const ITEM_HEIGHT = 24
const TARGET_REACH := Vector2(130, 130)  # how far from its middle a fighter still answers a click or a finger
const MENU_PADDING = 12
## How far a selected row's cursor and highlight reach past the row on each side; the row window keeps that room.
const ROW_OVERHANG := 4
## The row's left gutter at 100%, where the cursor glyph already fits.
const LABEL_GUTTER_MIN := 10
const CURSOR_GLYPH := "▶"
## Hard ceiling so a tall menu SCROLLS instead of running off the bottom of the screen.
## struktured playtest 2026-08-22: "bard menu is cutoff on bottom" — Bard ran 10-11 rows and
## menu_height had no cap, so _clamp_to_screen computed a negative y, hit its `y < 0` branch,
## and pinned the panel at y=10 with the tail off-screen. Repositioning cannot fit a menu
## taller than the viewport; only capping can.
const MENU_SCREEN_MARGIN = 24
## Cost suffixes render as their OWN right-aligned span, not concatenated into the name
## (struktured 2026-08-22: the cost "should be colorized differently or stylized from the
## other text"). Dimmer than the name so the eye reads NAME first; red when unaffordable,
## which makes a greyed row self-explanatory without a message.
const COST_COLOR := Color(0.65, 0.78, 0.95, 0.85)
const COST_COLOR_UNAFFORDABLE := Color(0.92, 0.45, 0.45, 0.95)
const COST_COLUMN_WIDTH = 46
## Row copy is drawn at these sizes (TextScale.scaled). Width used to be measured at a hardcoded 11.
const ROW_LABEL_FONT := 16
const COST_LABEL_FONT := 14
var _cost_column_width: int = COST_COLUMN_WIDTH
## A row's "badge" (e.g. NEW on a just-picked-up item) is its own span right of the name, measured like the cost.
var _badge_column_width: int = 0
## 0 = half the viewport. A submenu sets this so it can sit left of its parent without covering the enemy panel.
var _width_cap: int = 0

## struktured 2026-08-22: "the main battle menu for ap layer can prob be more translucent
## not just prev ones, unclear though we need to play test it" — he flagged it as UNCERTAIN,
## so this is one named number to move rather than a value to agonise over.
## 0.55 is deliberately the SAME alpha cowir-cutscenes gave the speech bubbles the same
## night; two independently-chosen values would read as sloppy, one reads as a house style.
## BORDERS STAY OPAQUE ON PURPOSE: the frame is what keeps the menu legible over the Mode 7
## floor and bright battle backgrounds. A menu you cannot read is worse than one that covers
## scenery, and fading the border is what costs legibility, not fading the fill.
const PANEL_ALPHA := 0.55
const OVERLAP_PANEL_ALPHA := 1.0
const SUBMENU_DELAY = 0.12  # Delay before submenu expands


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Make menu input independent of battle speed (Engine.time_scale)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_to_group("win98_menus")
	_setup_timers()
	_setup_audio()
	# The hint bar derives its tokens, but only when _update_ap_label runs — an AP change. A pad
	# that sleeps mid-battle left it naming Ⓑ and LB while the Toast said "keyboard still works".
	# Godot drops this connection when the node frees, so per-menu instances need no teardown.
	if InputProfileManager and not InputProfileManager.input_device_changed.is_connected(_on_input_device_changed):
		InputProfileManager.input_device_changed.connect(_on_input_device_changed)
	# Don't call _build_menu() here - setup() will call it with proper data
	# This prevents a race condition when setup() is called immediately after add_child()
	# Ensure we can receive input
	focus_mode = Control.FOCUS_ALL
	grab_focus()


func _on_input_device_changed(_connected: bool) -> void:
	if is_instance_valid(self) and not _is_closing:
		_update_hint_bar()
		# The ability list's "Zoom" chip and its card's "Back" name a button too; re-derive them with the bar.
		if is_ability_list() and _tooltip_label and is_instance_valid(_tooltip_label):
			_update_tooltip()


var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))


func _process(delta: float) -> void:
	# Guard against running on freed node
	if not is_instance_valid(self) or _is_closing:
		return
	# Self-heal the release-edge gate: a release that lands BETWEEN menus (no _input alive) would stick it and cost a press.
	if Win98Menu._defer_axis_held and not Input.is_action_pressed("battle_defer"):
		Win98Menu._defer_axis_held = false
	if Win98Menu._advance_axis_held and not Input.is_action_pressed("battle_advance"):
		Win98Menu._advance_axis_held = false
	# Tap-vs-hold on Auto, same early spot as the L-hold below (before the nav guard can bail).
	if _auto_hold_active:
		if selected_index != _auto_hold_row_idx:
			# Cursor moved off Auto mid-hold (e.g. a stray nav repeat) — cancel silently, no action.
			_cancel_auto_hold()
		elif not Input.is_action_pressed("ui_accept"):
			var row_idx := _auto_hold_row_idx
			var elapsed_ms := Time.get_ticks_msec() - _auto_hold_start_ms
			_cancel_auto_hold()
			if elapsed_ms < AUTO_HOLD_THRESHOLD_MS:
				_run_auto_tap(row_idx)
		else:
			var elapsed_ms := Time.get_ticks_msec() - _auto_hold_start_ms
			if elapsed_ms >= AUTO_HOLD_THRESHOLD_MS:
				var row_idx := _auto_hold_row_idx
				_cancel_auto_hold()
				_trigger_auto_hold_editor(row_idx)
			else:
				_set_auto_hold_progress(_auto_hold_row_idx, float(elapsed_ms) / float(AUTO_HOLD_THRESHOLD_MS))
	# Hold-to-commit reads BEFORE the nav guard below: a submenu arms the ROOT's timer, and with one open the guard returned first.
	if _l_button_pressed and battle_mode:
		var hold_time = Time.get_ticks_msec() / 1000.0 - _l_button_press_time
		if hold_time >= L_HOLD_CONFIRM_TIME:
			_l_button_pressed = false
			_confirm_turn_with_queue()
			return
	# Hold-to-repeat. Only up/down: left/right enter and exit submenus here, so repeating
	# them would thrash the player in and out on a single hold.
	# ⛔ SAME GUARDS AS THE PRESS PATH. This polls Input directly, so it reaches none of
	# _input's refusals on its own: measured, a 2s hold inside an open submenu stepped the
	# PARENT 22 times and re-ran _auto_expand_submenu on every one.
	if _nav_is_blocked():
		_nav_repeat.reset()
		return
	var repeat_action := _nav_repeat.tick(delta)
	if repeat_action == "ui_up":
		_nav_step(-1)
	elif repeat_action == "ui_down":
		_nav_step(1)


func _exit_tree() -> void:
	"""Cleanup when removed from tree"""
	# Stop timers to prevent pending callbacks
	if _submenu_timer and is_instance_valid(_submenu_timer):
		_submenu_timer.stop()
	if _cursor_blink_timer and is_instance_valid(_cursor_blink_timer):
		_cursor_blink_timer.stop()
	_cleanup_target_highlight()
	_cleanup_tooltip()
	if submenu and is_instance_valid(submenu):
		submenu.queue_free()
		submenu = null
	# Root menu leaving (turn submitted/cancelled) — restore the default
	# hint so queue-context text never lingers into execution.
	if parent_menu == null:
		var label := _find_hint_label()
		if label != null:
			label.text = idle_hint_text()


func _setup_timers() -> void:
	"""Setup timers for animations"""
	# Submenu delay timer - independent of battle speed
	_submenu_timer = Timer.new()
	_submenu_timer.one_shot = true
	_submenu_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_submenu_timer.timeout.connect(_on_submenu_timer_timeout)
	add_child(_submenu_timer)

	# Cursor blink timer - independent of battle speed
	_cursor_blink_timer = Timer.new()
	_cursor_blink_timer.wait_time = 0.3
	_cursor_blink_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_cursor_blink_timer.timeout.connect(_on_cursor_blink)
	add_child(_cursor_blink_timer)
	_cursor_blink_timer.start()

	# Target highlight (styled rectangle around selected target)
	_setup_target_highlight()


func _setup_target_highlight() -> void:
	"""Create a styled rectangle highlight for target selection"""
	_target_highlight = Control.new()
	_target_highlight.z_index = 99
	_target_highlight.visible = false
	_target_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Add as sibling so it's not clipped by menu bounds
	call_deferred("_add_target_highlight_to_parent")


func _add_target_highlight_to_parent() -> void:
	"""Add target highlight as sibling for proper rendering"""
	if _target_highlight and get_parent():
		get_parent().add_child(_target_highlight)


func _announce_aim(aims: Array) -> void:
	var root := _get_root_menu()
	root._aimed_by = self if not aims.is_empty() else null
	var who: Array = aims.map(func(a): return a["who"])
	if who == root._last_aim:
		return
	root._last_aim = who
	root.targets_hovered.emit(aims)


func _aims_of(item: Dictionary) -> Array:
	var root := _get_root_menu()
	return root.aim_of_row.call(item) if root.aim_of_row.is_valid() else []


## The row that takes everyone (battle's one-or-all spells), or -1.
func _everyone_index() -> int:
	for i in menu_items.size():
		var data = menu_items[i].get("data", null)
		if data is Dictionary and bool(data.get("target_all", false)):
			return i
	return -1


## Left/Right flips One and All here. Not where those directions already have a job: a remote's Right, or the Left/Right Confirm setting.
func _can_flip() -> bool:
	return battle_mode and _everyone_index() >= 0 and menu_items.size() > 1 and not _left_right_confirm_enabled() and not remote_only()


var _one_index: int = -1


func _flip_one_and_all() -> void:
	var all := _everyone_index()
	if selected_index != all:
		_one_index = selected_index
		selected_index = all
	else:
		selected_index = _one_index if _one_index >= 0 and _one_index < menu_items.size() and _one_index != all else _opening_index()
	SoundManager.play_ui("menu_aim_all" if selected_index == all else "menu_aim_one")
	_update_selection()


## One more frame of the same shape around every other target.
func _frame_everyone(spots: Array) -> void:
	_build_target_highlight_box(spots[0])
	var frame: Node = _target_highlight.duplicate(0)
	for spot in spots.slice(1):
		var more: Control = frame.duplicate(0)
		more.visible = true
		more.modulate = Color.WHITE
		more.position = spot - spots[0]
		_target_highlight.add_child(more)
	frame.free()
	_target_highlight.visible = true
	_set_chain_dim(true)


func _update_target_highlight() -> void:
	"""Update target highlight rectangle around selected target"""
	if not (submenu and is_instance_valid(submenu)):
		_announce_aim(_aims_of(menu_items[selected_index]) if selected_index >= 0 and selected_index < menu_items.size() else [])
	if not _target_highlight or not is_instance_valid(_target_highlight):
		return

	# Get current item data
	if selected_index < 0 or selected_index >= menu_items.size():
		_target_highlight.visible = false
		_set_chain_dim(false)
		return

	var item = menu_items[selected_index]
	var item_data = item.get("data", null)

	# Check if item has target position
	var target_pos = Vector2.ZERO
	if item_data is Dictionary and item_data.has("target_pos"):
		target_pos = item_data.get("target_pos", Vector2.ZERO)

	if item_data is Dictionary and bool(item_data.get("target_all", false)):
		var spots: Array = _aims_of(item).map(func(a): return a["pos"]).filter(func(p): return p != Vector2.ZERO)
		if not spots.is_empty():
			_pending_target_pos = spots[0]
			_frame_everyone(spots)
			return

	if target_pos == Vector2.ZERO:
		_target_highlight.visible = false
		_set_chain_dim(false)
		_pending_target_pos = Vector2.ZERO
		return

	_pending_target_pos = target_pos

	# Build the highlight box around target
	_build_target_highlight_box(target_pos)
	_target_highlight.visible = true
	_set_chain_dim(true)


func _build_target_highlight_box(target_pos: Vector2) -> void:
	"""Build a styled rectangle with pointer around the target"""
	# Clear existing children
	for child in _target_highlight.get_children():
		child.queue_free()

	# Box dimensions (around sprite)
	var box_width = 90
	var box_height = 70
	var border_width = 3

	# Position centered on target (offset down to account for sprite anchor)
	var box_pos = target_pos - Vector2(box_width / 2, box_height / 2 - 5)
	_target_highlight.position = box_pos
	_target_highlight.size = Vector2(box_width, box_height)

	# Colors matching menu style
	var border_color = style.get("cursor", Color(1.0, 1.0, 0.3))
	var corner_color = border_color.lightened(0.3)

	# Top border
	var top = ColorRect.new()
	top.color = border_color
	top.position = Vector2(border_width, 0)
	top.size = Vector2(box_width - border_width * 2, border_width)
	_target_highlight.add_child(top)

	# Bottom border
	var bottom = ColorRect.new()
	bottom.color = border_color
	bottom.position = Vector2(border_width, box_height - border_width)
	bottom.size = Vector2(box_width - border_width * 2, border_width)
	_target_highlight.add_child(bottom)

	# Left border
	var left = ColorRect.new()
	left.color = border_color
	left.position = Vector2(0, border_width)
	left.size = Vector2(border_width, box_height - border_width * 2)
	_target_highlight.add_child(left)

	# Right border
	var right = ColorRect.new()
	right.color = border_color
	right.position = Vector2(box_width - border_width, border_width)
	right.size = Vector2(border_width, box_height - border_width * 2)
	_target_highlight.add_child(right)

	# Corner tiles (brighter)
	var corners = [
		Vector2(0, 0),  # Top-left
		Vector2(box_width - border_width, 0),  # Top-right
		Vector2(0, box_height - border_width),  # Bottom-left
		Vector2(box_width - border_width, box_height - border_width)  # Bottom-right
	]
	for corner_pos in corners:
		var corner = ColorRect.new()
		corner.color = corner_color
		corner.position = corner_pos
		corner.size = Vector2(border_width, border_width)
		_target_highlight.add_child(corner)

	# Add pointer arrow at top pointing down
	var pointer = Label.new()
	pointer.text = "▼"
	pointer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pointer.position = Vector2(box_width / 2 - 8, -18)
	pointer.add_theme_color_override("font_color", border_color)
	pointer.add_theme_font_size_override("font_size", TextScale.scaled(24))
	_target_highlight.add_child(pointer)
	_start_target_pulse()


func _start_target_pulse() -> void:
	# Breathing cursor: one looping tween that survives selection rebuilds, killed on hide
	if _target_pulse_tween and _target_pulse_tween.is_valid():
		return
	if not _target_highlight or not is_instance_valid(_target_highlight):
		return
	if BattleJuice.battle_tier() >= BattleJuice.Tier.MINIMAL or not BattleJuice.flag("target_pulse"):
		return
	_target_pulse_tween = create_tween().set_loops()
	_target_pulse_tween.tween_property(_target_highlight, "modulate:a", 0.72, 0.45).set_trans(Tween.TRANS_SINE)
	_target_pulse_tween.tween_property(_target_highlight, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)


func _update_tooltip() -> void:
	"""Show or hide ability tooltip below the menu for the selected item"""
	var tooltip_text = ""
	if selected_index >= 0 and selected_index < menu_items.size():
		tooltip_text = menu_items[selected_index].get("tooltip", "")

	_parent_tooltip_gives_way(tooltip_text != "" or (parent_menu is Win98Menu and is_instance_valid(parent_menu) and parent_menu._stepped_aside))
	if tooltip_text == "" or _rows_over_description:
		if _tooltip_label and is_instance_valid(_tooltip_label):
			_tooltip_label.visible = false
		return

	if not _tooltip_label or not is_instance_valid(_tooltip_label):
		_tooltip_label = Label.new()
		_tooltip_label.name = "TooltipLabel"
		_tooltip_label.add_theme_font_size_override("font_size", TextScale.scaled(description_px()))
		_tooltip_label.add_theme_color_override("font_color", style.get("text", Color.WHITE).lightened(0.2))
		_tooltip_label.z_index = z_index + 2
		_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# struktured 2026-10-03: the description "is hard to read" -- it floated bare over sky and grass with double-spaced lines.
		_tooltip_label.add_theme_stylebox_override("normal", _tooltip_backing())
		_tooltip_label.add_theme_constant_override("line_spacing", FontFallbacks.line_spacing_correction(_tooltip_label.get_theme_font("font"), TextScale.scaled(description_px())))
		call_deferred("_add_tooltip_to_parent")

	_tooltip_label.text = tooltip_text
	_tooltip_label.visible = true
	_place_zoom_chip()
	if _zoomed:
		_tooltip_label.visible = false
		_refresh_zoom_card()
		return
	_tooltip_label.add_theme_font_size_override("font_size", TextScale.scaled(description_px()))
	_tooltip_label.position = Vector2(position.x, position.y + size.y + 4)
	_tooltip_label.size = Vector2(maxi(int(size.x), 160), 0)  # height fits the wrapped text


## One description at a time: "Everyone at once" stood half over the spell's own line. The parent's comes back when this one goes.
func _parent_tooltip_gives_way(mine: bool) -> void:
	if not battle_mode or parent_menu == null or not is_instance_valid(parent_menu):
		return
	var theirs = parent_menu._tooltip_label
	if theirs != null and is_instance_valid(theirs):
		theirs.visible = not mine and theirs.text != "" and not parent_menu._zoomed


## The menu's own panel colours behind the description, so it reads over any battlefield.
func _tooltip_backing() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var bg: Color = style.get("bg", Color(0.1, 0.1, 0.2))
	## Opaque with its list when that list rests on its parent, so no parent row reads through the description (cowir-main 26913).
	sb.bg_color = Color(bg.r, bg.g, bg.b, 1.0 if _fill_alpha >= 1.0 else 0.88)
	sb.border_color = Color(style.get("border", Color.WHITE), 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


## A battle SUBMENU listing abilities (rows ability_menu_<id>). The root carries quick-slot rows with the same ids, and must stay Repeat's.
func is_ability_list() -> bool:
	if not battle_mode or parent_menu == null:
		return false
	for item in menu_items:
		if str(item.get("id", "")).begins_with("ability_menu_"):
			return true
	return false


func is_zoomed() -> bool:
	return _zoomed


## The derived button that zooms, riding the description's top-right corner on the ability list only.
func _place_zoom_chip() -> void:
	var chip := _tooltip_label.get_node_or_null("ZoomChip") as Label
	if not is_ability_list():
		if chip:
			chip.queue_free()
		return
	if chip == null:
		chip = Label.new()
		chip.name = "ZoomChip"
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_color_override("font_color", style.get("text", Color.WHITE).darkened(0.15))
		_tooltip_label.add_child(chip)
	chip.add_theme_font_size_override("font_size", TextScale.scaled(14))
	chip.text = "%s: Zoom" % AbilityZoom.hint()
	chip.anchor_left = 1.0
	chip.anchor_right = 1.0
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.offset_right = 0.0
	chip.offset_top = -float(TextScale.scaled(14)) - 8.0


func _toggle_zoom() -> void:
	var on := not _zoomed
	if on and str(menu_items[selected_index].get("tooltip", "") if selected_index >= 0 and selected_index < menu_items.size() else "") == "":
		return
	_zoomed = on
	if not on:
		_free_zoom_card()
	print("[ZOOM] %s on '%s' row %s" % ["in" if on else "out", menu_title, str(menu_items[selected_index].get("id", "")) if selected_index >= 0 and selected_index < menu_items.size() else "?"])
	if SoundManager:
		SoundManager.play_ui("menu_expand" if on else "menu_close")
	_update_tooltip()


## The card for the highlighted ability, as the acting combatant would cast it; built on the first zoom, re-filled on every step.
func _refresh_zoom_card() -> void:
	if selected_index < 0 or selected_index >= menu_items.size():
		return
	var row: Dictionary = menu_items[selected_index]
	if _zoom_card == null or not is_instance_valid(_zoom_card):
		_zoom_card = AbilityZoomCard.new(style)
		_zoom_card.z_index = z_index + 20
		(get_parent() if get_parent() else self).add_child(_zoom_card)
	var bm = get_tree().root.get_node_or_null("BattleManager") if is_inside_tree() else null
	_zoom_card.show_for(str(row.get("id", "")).trim_prefix("ability_menu_"), str(row.get("tooltip", "")), bm.current_combatant if bm else null)


func zoom_card() -> AbilityZoomCard:
	return _zoom_card if _zoom_card and is_instance_valid(_zoom_card) else null


func _free_zoom_card() -> void:
	if _zoom_card and is_instance_valid(_zoom_card):
		_zoom_card.queue_free()
	_zoom_card = null


func _add_tooltip_to_parent() -> void:
	"""Add tooltip as sibling for correct rendering"""
	if _tooltip_label and is_instance_valid(_tooltip_label) and get_parent():
		get_parent().add_child(_tooltip_label)


## THREE nodes in this chain are SIBLINGS rather than children — the tooltip, the target highlight
## and the submenu are each added to get_parent() for draw order — so NONE of them inherits this
## menu's `visible`. Hiding the menu alone left a tooltip and a target box over the battlefield.
## The submenu stays the caller's business: it is force_closed, which is not the same as hidden.
func set_chain_visible(v: bool) -> void:
	visible = v
	if _tooltip_label and is_instance_valid(_tooltip_label):
		## Empty text is how _update_tooltip says "this row has none" — do not resurrect it.
		_tooltip_label.visible = v and _tooltip_label.text != ""
	if _target_highlight and is_instance_valid(_target_highlight):
		_target_highlight.visible = v


func _fade_target_highlight(on_complete: Callable = Callable()) -> void:
	"""Fade out the target highlight with animation"""
	if not _target_highlight or not is_instance_valid(_target_highlight):
		if on_complete.is_valid():
			on_complete.call()
		return

	if not _target_highlight.visible:
		if on_complete.is_valid():
			on_complete.call()
		return

	var tween = create_tween()
	# Multiply duration by time_scale to keep consistent real-time speed
	tween.tween_property(_target_highlight, "modulate:a", 0.0, 0.15 * Engine.time_scale).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func():
		if is_instance_valid(_target_highlight):
			_target_highlight.visible = false
			_set_chain_dim(false)
			_target_highlight.modulate.a = 1.0  # Reset for next use
		if on_complete.is_valid():
			on_complete.call()
	)


func _setup_audio() -> void:
	"""Setup audio for menu sounds (now uses SoundManager)"""
	# Legacy audio player no longer needed - SoundManager handles all sounds
	pass


func _play_move_sound() -> void:
	"""Play sound when moving between menu items"""
	SoundManager.play_ui("menu_move")


func _play_select_sound() -> void:
	"""Play sound when selecting an item"""
	SoundManager.play_ui("menu_select")


func _play_expand_sound() -> void:
	"""Play sound when submenu expands"""
	SoundManager.play_ui("menu_expand")


func _play_advance_sound(depth: int = 1) -> void:
	"""Play sound when queueing an action (Advance mode)"""
	## cowir-sfx's WALK-DOWN, taken over my own escalation branch (2026-09-10). Mine sent presses
	## above rung 3 to the non-job flourish cues, which fixed the flat top and LOST the per-job voice
	## at exactly the depths that matter most. Theirs walks down to the highest rung each job
	## actually has: a 3-rung job behaves exactly as before, a 5-rung job gets all five, and no job
	## ever falls through to the arcade credit for want of a key it was never going to have.
	# Per-job escalation ladder (struktured-approved, all 5 starters: fighter/cleric/rogue/mage/bard); jobs without a ladder key fall back to the arcade credit.
	# Walk DOWN to the highest rung this job actually has, rather than clamping to a fixed 3.
	# The cap was 4 and the clamp was 3, so press 4 always replayed the press-3 "full ham" cue;
	# struktured made it SOMETIMES 5 (2026-09-09) and ruled "we need a new sound for 4th time you
	# advance". A fixed clamp of 5 would have been WORSE than the old one for any job whose ladder
	# is short — the key would miss and drop to the arcade credit, losing that job's voice entirely.
	# Walking down means a job with 3 rungs behaves exactly as before and a job with 5 gets all 5.
	var rung := clampi(depth, 1, 5)
	var key := ""
	while rung >= 1:
		var candidate := "advance_%s_%d" % [_character_class, rung]
		if SoundManager._sfx_manifest.has(candidate):
			key = candidate
			break
		rung -= 1
	# 9 of 14 jobs have no per-job ladder and repeated ONE flat credit at every press, full bank included.
	if key == "":
		var generic := clampi(depth, 1, 5)
		while generic >= 1:
			var fallback := "advance_generic_%d" % generic
			if SoundManager._sfx_manifest.has(fallback):
				key = fallback
				break
			generic -= 1
	if key != "":
		SoundManager.play_battle(key)
	else:
		SoundManager.play_battle("advance_queue")


func _play_undo_sound() -> void:
	"""Play sound when undoing a queued action"""
	# Battle channel, not UI: on play_ui this sat ~20 dB under the press it undoes.
	SoundManager.play_advance_state("advance_undo")


func _play_defer_sound() -> void:
	"""Play sound when deferring"""
	SoundManager.play_ui("defer")


## Back on the first menu of a round had nowhere to go and was silent; it now says "can't do that".
func _refuse_go_back() -> void:
	SoundManager.play_ui("menu_error")


func _play_cancel_sound() -> void:
	"""Play sound when canceling"""
	SoundManager.play_ui("menu_cancel")


func _on_cursor_blink() -> void:
	"""Toggle cursor visibility for blink effect"""
	_cursor_visible = not _cursor_visible
	_update_cursor_visibility()


func _update_cursor_visibility() -> void:
	"""Update cursor visibility in current selection"""
	var container = _get_items_container()
	if not container:
		return

	for i in range(container.get_child_count()):
		var row = container.get_child(i)
		var cursor = row.get_node_or_null("Cursor")
		if cursor and i == selected_index:
			cursor.visible = _cursor_visible


func _on_submenu_timer_timeout() -> void:
	"""Called when submenu delay timer fires"""
	if selected_index < 0 or selected_index >= menu_items.size():
		return

	var item = menu_items[selected_index]
	if item.has("submenu") and not _row_blocked(item):
		_do_open_submenu(selected_index, item)


func setup(title: String, items: Array, pos: Vector2, character_class: String = "fighter") -> void:
	"""Setup the menu with items and position"""
	_character_class = character_class
	menu_title = title
	menu_items = items
	anchor_position = pos
	selected_index = _opening_index()

	# Tick 293: now covers all 14 jobs; fighter remains the
	# defensive default for unknown / modded job ids.
	if CHARACTER_STYLES.has(character_class):
		style = CHARACTER_STYLES[character_class]
	else:
		style = CHARACTER_STYLES["fighter"]

	if is_inside_tree():
		_build_menu()


## Opening cursor: first enabled row that is a real use. A leading full-HP potion target is skipped when a later ally can still be helped; an all-no-op list stays on the first enabled row so confirm can say why.
func _opening_index() -> int:
	var fallback := 0
	var have_fallback := false
	for i in range(menu_items.size()):
		var item: Dictionary = menu_items[i]
		if bool(item.get("disabled", false)):
			continue
		## A row that hands the turn away (Auto: this turn / Trust) is never the OPENING cursor: mashing
		## confirm through the first menu autobattled (demo playthrough 2026-11-03). Still reachable by moving.
		if bool(item.get("skip_default", false)):
			continue
		var data = item.get("data", null)
		if data is Dictionary and bool(data.get("target_all", false)):
			continue  # a one-or-all spell opens on one target
		if not have_fallback:
			fallback = i
			have_fallback = true
		if str(item.get("reject_reason", "")) == "":
			return i
	if not have_fallback:
		for i in range(menu_items.size()):
			if not bool(menu_items[i].get("disabled", false)):
				return i
	return fallback


func _row_label_font_size() -> int:
	return TextScale.scaled(ROW_LABEL_FONT)


func _cost_label_font_size() -> int:
	return TextScale.scaled(COST_LABEL_FONT)


func _menu_font() -> Font:
	if is_inside_tree():
		var themed := get_theme_font(&"font")
		if themed:
			return themed
	return ThemeDB.fallback_font


func _text_px(text: String, font_size: int) -> int:
	var font := _menu_font()
	if font == null:
		return 0
	return ceili(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)


## The lines `text` takes when a Label wraps it AUTOWRAP_WORD_SMART in `width` px.
func _wrapped_line_count(text: String, width: int, font_size: int) -> int:
	var font := _menu_font()
	if font == null or width <= 0:
		return 1
	var para := TextParagraph.new()
	para.add_string(text, font, font_size)
	para.width = float(width)
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	return maxi(1, para.get_line_count())


## Height of the line a Label draws. get_height() adds leading the row does not use (34px at 16px, which would grow the default 24px row).
func _drawn_line_height(font_size: int) -> int:
	var font := _menu_font()
	if font == null:
		return font_size
	return ceili(font.get_string_size("Ag", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).y)


## 16px art at 2x. Rows that carry an icon grow to this so the glyph matches the line.
const ICON_PX := 32


func _menu_has_icons() -> bool:
	for item in menu_items:
		if str(item.get("icon_id", "")) != "":
			return true
	return false


## Height kept free under a floored list for its description box (the tallest row tooltip at this width + the gap); 0 with no tooltips.
var _description_room: int = 0
const MIN_COMMAND_ROWS := 4
## The description's one size: the room under a list is measured at it and the label draws at it (13 measured the 1x step for 2x text).
static func description_px() -> int:
	return maxi(14, UiFont.body_px())
## The room under this menu went to its rows, so no description is drawn over the hero choosing.
var _rows_over_description: bool = false


func _description_room_for(menu_w: int) -> int:
	var font: Font = get_theme_font("font", "Label")
	if font == null:
		return 0
	var px: int = TextScale.scaled(description_px())
	var text_w: float = float(maxi(menu_w, 160)) - 16.0
	var tallest := 0.0
	for item in menu_items:
		var tip := str(item.get("tooltip", ""))
		if tip != "":
			tallest = maxf(tallest, font.get_multiline_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, text_w, px).y)
	return 0 if tallest <= 0.0 else int(ceil(tallest)) + 8 + 4


## Lines a row's name may take: 2 where a name is wider than the list is allowed, so it wraps and is never cut to a stub.
var _row_lines: int = 1
## A list whose names must read whole (the battle Ability list): it may grow over its parent and wraps before it cuts. Other lists keep the shipped gap and ellipsis.
var _names_whole: bool = false


## Lines each row's own name takes, so a short name keeps its one-line row beside a wrapped long one (cowir-main 27037). Empty = every row one line.
var _row_line_counts: Array[int] = []
## The scrolled window's height: the tallest run of whole rows that fits the room, so the panel never resizes as it scrolls.
var _window_px: int = 0


## The tallest row's height.
func _row_height() -> int:
	return _line_row_height() + (_row_lines - 1) * _drawn_line_height(_row_label_font_size())


## Row tops measured ONCE per build (size rows+1): re-measuring the font per row made a 40-row nav step cost ~15 ms (probe2, 27170).
var _row_tops: Array[int] = []


func _row_tops_current() -> bool:
	return _row_tops.size() == menu_items.size() + 1


func _row_height_at(index: int) -> int:
	if _row_tops_current() and index >= 0 and index < menu_items.size():
		return _row_tops[index + 1] - _row_tops[index]
	var lines: int = _row_line_counts[index] if index >= 0 and index < _row_line_counts.size() else 1
	return _line_row_height() + (lines - 1) * _drawn_line_height(_row_label_font_size())


## Where row `index` starts, measured from the first row.
func _row_top(index: int) -> int:
	if _row_tops_current():
		return _row_tops[clampi(index, 0, menu_items.size())]
	var y := 0
	for i in mini(index, menu_items.size()):
		y += _row_height_at(i)
	return y


## The whole rows a window starting at `first` can show inside `px`.
func _rows_fitting_from(first: int, px: int) -> int:
	var used := 0
	var n := 0
	for i in range(first, menu_items.size()):
		used += _row_height_at(i)
		if used > px:
			break
		n += 1
	return maxi(1, n)


## A one-line row: the height every row had before names could wrap. Icons are sized from it.
func _line_row_height() -> int:
	var text_h := maxi(maxi(ITEM_HEIGHT, TextScale.touch_row_px), _drawn_line_height(_row_label_font_size()))
	if _menu_has_icons():
		return maxi(text_h, ICON_PX)
	return text_h


## 2x when the row can hold it. The slot is reserved in the width measure so the name does not lose pixels.
func _icon_side() -> int:
	var room := _line_row_height()
	if room >= ICON_PX:
		return ICON_PX
	return mini(room, maxi(_drawn_line_height(_row_label_font_size()), 16))


## Room left of a row's icon and label: the cursor glyph grows with Text Size and must not reach the first letter.
func _label_gutter() -> int:
	return maxi(LABEL_GUTTER_MIN, _text_px(CURSOR_GLYPH, _cursor_font_size()) - ROW_OVERHANG + 2)


func _cursor_font_size() -> int:
	return TextScale.scaled(15)


func _icon_advance(item: Dictionary) -> int:
	if str(item.get("icon_id", "")) == "":
		return 0
	return _icon_side() + 4


func _effective_width_cap(viewport_width: int) -> int:
	var half := maxi(210, int(viewport_width / 2.0))
	if _width_cap <= 0:
		return half
	## An Ability list's cap already stops at the party panel (ruling 8); half the screen would wrap its longest names again (adhoc 36044).
	if _names_whole:
		return clampi(_width_cap, 210, viewport_width - 2 * MENU_SCREEN_MARGIN)
	return clampi(_width_cap, 210, half)


func _build_menu() -> void:
	"""Build the retro pixel-tile menu"""
	# Clear existing children
	for child in get_children():
		child.queue_free()

	if menu_items.size() == 0:
		return
	_row_lines = 1

	# Measured at the drawn size. The old 11px measure ellipsized "~N dmg [KILL]" on a target row.
	var content_padding = MENU_PADDING * 2 + TILE_SIZE * 2 + _label_gutter() + 10  # borders + cursor + gap
	var row_font := _row_label_font_size()
	var cost_font := _cost_label_font_size()
	var cost_column := COST_COLUMN_WIDTH
	for item in menu_items:
		if item.has("cost"):
			cost_column = maxi(cost_column, _text_px("%d MP" % int(item["cost"]), cost_font) + 8)
	_cost_column_width = cost_column
	var badge_column := 0
	for item in menu_items:
		if str(item.get("badge", "")) != "":
			badge_column = maxi(badge_column, _text_px(str(item["badge"]), cost_font) + 8)
	_badge_column_width = badge_column
	var max_label_width := 0
	var row_widths: Array[int] = []
	for item in menu_items:
		var label_text := str(item.get("label", "Item"))
		if item.has("submenu"):
			label_text += " >"
		var text_width := _text_px(label_text, row_font) + _icon_advance(item)
		if item.has("cost"):
			text_width += cost_column
		if str(item.get("badge", "")) != "":
			text_width += badge_column
		max_label_width = maxi(max_label_width, text_width)
		row_widths.append(text_width)
	var viewport_width = 1280
	if is_inside_tree():
		viewport_width = int(get_viewport_rect().size.x)
	var menu_width = clampi(max(210, max_label_width + content_padding), 210, _effective_width_cap(viewport_width))
	## The list is as wide as it may be and a name still does not fit: every row takes a second line (struktured's 200% frame: "Power ...").
	_row_line_counts.clear()
	var name_room: int = menu_width - MENU_PADDING * 2 - TILE_SIZE * 2 - _label_gutter() - 4
	for i in row_widths.size():
		var lines := 1
		if _names_whole and row_widths[i] + content_padding > menu_width:
			## As many lines as the name wraps to in its own column: a fixed 2 cut "Summon Surge Protector [AoE] ~64 total" (struktured 2026-12-13).
			var item: Dictionary = menu_items[i]
			var room: int = name_room - _icon_advance(item) - (cost_column if item.has("cost") else 0) - (badge_column if str(item.get("badge", "")) != "" else 0)
			var shown := str(item.get("label", "Item")) + (" >" if item.has("submenu") else "")
			lines = maxi(2, _wrapped_line_count(shown, room, row_font))
		_row_line_counts.append(lines)
		_row_lines = maxi(_row_lines, lines)
	_row_tops.clear()
	var one_line := _line_row_height()
	var extra_line := _drawn_line_height(_row_label_font_size())
	_row_tops.append(0)
	for i in menu_items.size():
		var lines_i: int = _row_line_counts[i] if i < _row_line_counts.size() else 1
		_row_tops.append(_row_tops[i] + one_line + (lines_i - 1) * extra_line)
	var ap_label_height = 14 if (is_root_menu and battle_mode) else 0  # Only show AP in battle
	var chrome_height = MENU_PADDING * 2 + TILE_SIZE * 2 + ap_label_height
	var viewport_height = 720
	if is_inside_tree():
		viewport_height = int(get_viewport_rect().size.y)
	var room_for_rows = viewport_height - MENU_SCREEN_MARGIN * 2 - chrome_height
	## A floored chain (battle: the hint bar) caps its rows to the band above the floor, so a long list scrolls there and never overruns it.
	_rows_over_description = false
	_description_room = _description_room_for(menu_width) if screen_floor_y > 0.0 else 0
	if screen_floor_y > 0.0:
		room_for_rows = int(screen_floor_y) - MENU_SCREEN_MARGIN * 2 - chrome_height - _description_room
		## The Ability list rests below the turn banner (_clear_of_turn_banner), so its rows are budgeted from there, or its description covers the last one.
		var banner_end := _turn_banner_end()
		if _names_whole and banner_end > 0.0:
			room_for_rows = mini(room_for_rows, int(screen_floor_y) - _description_room - int(ceil(banner_end + 4.0)) - chrome_height)
	if bottom_clearance > 0:
		var anchor_y := maxi(MENU_SCREEN_MARGIN, int(anchor_position.y))
		var bottom_limit: int = int(viewport_height) - bottom_clearance
		## The clamp keeps the description's room above the floor; budget it here too, or the clamp lifts the rows back over the actor (200% Spread, Mira).
		room_for_rows = bottom_limit - anchor_y - chrome_height - _description_room
		## Above a front-rank hero at 200% the description's room left the command menu ONE row, so Defer was never seen. Rows come first there.
		if is_root_menu and battle_mode and room_for_rows < MIN_COMMAND_ROWS * _line_row_height() and _description_room > 0:
			room_for_rows += _description_room
			_description_room = 0
			_rows_over_description = true
	var all_rows_px := _row_top(menu_items.size())
	_max_visible_rows = 0  # fits; no scrolling
	_window_px = all_rows_px
	if all_rows_px > room_for_rows:
		_max_visible_rows = _rows_fitting_from(0, room_for_rows)
		_window_px = 0
		for first in menu_items.size():
			var n := _rows_fitting_from(first, room_for_rows)
			_window_px = maxi(_window_px, _row_top(first + n) - _row_top(first))
	var menu_height = chrome_height + _window_px

	# Create the menu texture with pixel borders
	var menu_panel = _create_retro_panel(menu_width, menu_height)
	menu_panel.clip_contents = true  # rows past the cap are scrolled, not drawn outside the panel
	add_child(menu_panel)

	# AP label at top for root menu in battle mode (compact, right-aligned)
	if is_root_menu and battle_mode:
		_ap_label = Label.new()
		_ap_label.name = "APLabel"
		_ap_label.position = Vector2(MENU_PADDING + TILE_SIZE, MENU_PADDING)
		_ap_label.size = Vector2(menu_width - MENU_PADDING * 2 - TILE_SIZE * 2, 18)
		_ap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_ap_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		_update_ap_label()
		menu_panel.add_child(_ap_label)

	# Store content width for item rows
	var item_content_width = menu_width - MENU_PADDING * 2 - TILE_SIZE * 2

	# Clip to whole rows. The panel's own padding used to show the top of the next row under the frame.
	var item_clip := Control.new()
	item_clip.name = "ItemClip"
	item_clip.position = Vector2(MENU_PADDING + TILE_SIZE - ROW_OVERHANG, MENU_PADDING + TILE_SIZE + ap_label_height)
	item_clip.size = Vector2(item_content_width + ROW_OVERHANG * 2, _window_px if _max_visible_rows == 0 else _row_top(_max_visible_rows))
	item_clip.clip_contents = true
	item_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_panel.add_child(item_clip)

	var items_container = VBoxContainer.new()
	items_container.name = "Items"
	items_container.position = Vector2(ROW_OVERHANG, 0)
	_items_base_y = 0.0
	## A capped command menu opens on the row the cursor opens on: at 200% Auto and Trust took two of its four rows and Defer was under the edge.
	_scroll_offset = selected_index if is_root_menu and battle_mode and _max_visible_rows > 0 else 0
	items_container.add_theme_constant_override("separation", 0)
	item_clip.add_child(items_container)
	_add_more_marks(menu_panel, menu_width, menu_height)

	# Create menu items
	for i in range(menu_items.size()):
		var item = menu_items[i]
		var item_row = _create_menu_item(i, item, item_content_width)
		items_container.add_child(item_row)

	# Set size and position
	custom_minimum_size = Vector2(menu_width, menu_height)
	size = Vector2(menu_width, menu_height)
	position = anchor_position
	## Clamp NOW as well: callers read `position` as soon as setup() returns (the open tween records it as its rest point), so a clamp one frame later gets undone.
	_clamp_to_screen()

	# Ensure menu stays on screen
	await get_tree().process_frame
	# Removed with its battle during that frame: valid, but no viewport to clamp to and no tree for the submenu timer.
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_clamp_to_screen()

	# Highlight first item and auto-expand if it has submenu
	_update_selection()

	# Apply command memory to pre-select remembered item
	_apply_command_memory()

	_auto_expand_submenu()

	# Allow input after a short delay to prevent stray key presses
	# Use ignore_time_scale=true to keep consistent regardless of battle speed
	if not is_inside_tree():
		return
	await get_tree().create_timer(0.08, true, false, true).timeout  # Reduced from 0.15 for faster response
	# Out of the tree is as gone as freed: a battle torn down mid-build left this calling get_tree() on nothing.
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_can_accept_input = true
	await get_tree().create_timer(0.05, true, false, true).timeout  # Reduced from 0.1 for faster response
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_can_close_on_click = true


## The fill's share of the style's alpha: PANEL_ALPHA over the battlefield, OVERLAP_PANEL_ALPHA (opaque) over a parent list.
var _fill_alpha: float = PANEL_ALPHA


func _set_fill_alpha(alpha: float) -> void:
	_fill_alpha = alpha
	if _panel_fill and is_instance_valid(_panel_fill):
		_panel_fill.color.a = style.bg.a * alpha
	if _tooltip_label and is_instance_valid(_tooltip_label):
		_tooltip_label.add_theme_stylebox_override("normal", _tooltip_backing())


func _create_retro_panel(w: int, h: int) -> Control:
	"""Create a retro-style panel with pixel tile borders"""
	var panel = Control.new()
	panel.custom_minimum_size = Vector2(w, h)
	panel.size = Vector2(w, h)

	# Background
	var bg = ColorRect.new()
	bg.color = Color(style.bg.r, style.bg.g, style.bg.b, style.bg.a * PANEL_ALPHA)
	bg.position = Vector2(TILE_SIZE, TILE_SIZE)
	bg.size = Vector2(w - TILE_SIZE * 2, h - TILE_SIZE * 2)
	panel.add_child(bg)
	_panel_fill = bg

	# Draw pixel borders using ColorRects for crisp pixels
	# Top border
	var top = ColorRect.new()
	top.color = style.border
	top.position = Vector2(TILE_SIZE, 0)
	top.size = Vector2(w - TILE_SIZE * 2, TILE_SIZE)
	panel.add_child(top)

	# Bottom border
	var bottom = ColorRect.new()
	bottom.color = style.border_shadow
	bottom.position = Vector2(TILE_SIZE, h - TILE_SIZE)
	bottom.size = Vector2(w - TILE_SIZE * 2, TILE_SIZE)
	panel.add_child(bottom)

	# Left border
	var left = ColorRect.new()
	left.color = style.border
	left.position = Vector2(0, TILE_SIZE)
	left.size = Vector2(TILE_SIZE, h - TILE_SIZE * 2)
	panel.add_child(left)

	# Right border
	var right = ColorRect.new()
	right.color = style.border_shadow
	right.position = Vector2(w - TILE_SIZE, TILE_SIZE)
	right.size = Vector2(TILE_SIZE, h - TILE_SIZE * 2)
	panel.add_child(right)

	# Corner tiles (top-left bright, bottom-right dark)
	var tl = ColorRect.new()
	tl.color = style.border
	tl.position = Vector2(0, 0)
	tl.size = Vector2(TILE_SIZE, TILE_SIZE)
	panel.add_child(tl)

	var tr = ColorRect.new()
	tr.color = style.border
	tr.position = Vector2(w - TILE_SIZE, 0)
	tr.size = Vector2(TILE_SIZE, TILE_SIZE)
	panel.add_child(tr)

	var bl = ColorRect.new()
	bl.color = style.border_shadow
	bl.position = Vector2(0, h - TILE_SIZE)
	bl.size = Vector2(TILE_SIZE, TILE_SIZE)
	panel.add_child(bl)

	var br = ColorRect.new()
	br.color = style.border_shadow
	br.position = Vector2(w - TILE_SIZE, h - TILE_SIZE)
	br.size = Vector2(TILE_SIZE, TILE_SIZE)
	panel.add_child(br)

	return panel


func _create_menu_item(index: int, item: Dictionary, content_width: int = 120) -> Control:
	"""Create a single menu item row"""
	var row_h := _row_height_at(index)
	var row = Control.new()
	row.custom_minimum_size = Vector2(content_width, row_h)
	row.name = "Item%d" % index

	# Selection highlight border (top line)
	var highlight_top = ColorRect.new()
	highlight_top.name = "HighlightTop"
	highlight_top.color = style.cursor.lightened(0.3)
	highlight_top.position = Vector2(-ROW_OVERHANG, 0)
	highlight_top.size = Vector2(content_width + ROW_OVERHANG * 2, 1)
	highlight_top.visible = false
	row.add_child(highlight_top)

	# Selection highlight background (hidden by default)
	var highlight = ColorRect.new()
	highlight.name = "Highlight"
	highlight.color = style.highlight_bg.lightened(0.1)
	highlight.position = Vector2(-ROW_OVERHANG, 1)
	highlight.size = Vector2(content_width + ROW_OVERHANG * 2, row_h - 2)
	highlight.visible = false
	row.add_child(highlight)

	# Selection highlight border (bottom line)
	var highlight_bottom = ColorRect.new()
	highlight_bottom.name = "HighlightBottom"
	highlight_bottom.color = style.cursor.darkened(0.2)
	highlight_bottom.position = Vector2(-ROW_OVERHANG, row_h - 1)
	highlight_bottom.size = Vector2(content_width + ROW_OVERHANG * 2, 1)
	highlight_bottom.visible = false
	row.add_child(highlight_bottom)

	# Cursor arrow (animated)
	var cursor = Label.new()
	cursor.name = "Cursor"
	cursor.text = CURSOR_GLYPH
	cursor.position = Vector2(-ROW_OVERHANG, 0)
	cursor.size = Vector2(18, row_h)
	cursor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cursor.add_theme_color_override("font_color", style.cursor)
	cursor.add_theme_font_size_override("font_size", _cursor_font_size())
	cursor.visible = false
	row.add_child(cursor)

	# Item label
	var label = item.get("label", "Item")
	var has_submenu = item.has("submenu")

	var icon_advance := _icon_advance(item)
	var gutter := _label_gutter()
	var label_w := content_width - gutter - 4 - icon_advance
	if item.has("cost"):
		label_w -= _cost_column_width
	var badge_text := str(item.get("badge", ""))
	if badge_text != "":
		label_w -= _badge_column_width
	if icon_advance > 0:
		var icon_id := str(item.get("icon_id", ""))
		# icon_kind picks the resolver: an ability id through ItemIcons would draw the generic item scroll.
		var icon := AbilityIcons.make_rect(icon_id, _icon_side()) if str(item.get("icon_kind", "")) == "ability" else ItemIcons.make_rect(icon_id, _icon_side())
		icon.position = Vector2(gutter - 2, (row_h - _icon_side()) * 0.5)
		if _row_unavailable(item):
			icon.modulate = Color(0.45, 0.45, 0.45)
		row.add_child(icon)
	var text_label = Label.new()
	text_label.name = "Label"
	text_label.clip_text = true
	text_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text_label.add_theme_font_size_override("font_size", _row_label_font_size())
	text_label.size = Vector2(label_w, row_h)
	# The symbol fallbacks put the baseline AT the 24px clip's edge, cutting every descender; seat the base font's glyphs mid-row.
	text_label.position.y = FontFallbacks.row_label_y(_menu_font(), _row_label_font_size(), row_h)
	if has_submenu:
		text_label.text = label + " >"
	else:
		text_label.text = label
	var lines_here: int = _row_line_counts[index] if index < _row_line_counts.size() else 1
	if lines_here > 1:
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.max_lines_visible = lines_here
		## A wrapped name starts a line higher, so the pair is centred in its taller row.
		var block_h: float = float(row_h - (lines_here - 1) * _drawn_line_height(_row_label_font_size()))
		text_label.position.y = FontFallbacks.row_label_y(_menu_font(), _row_label_font_size(), block_h)
	# A Label will not shrink below font.get_height(), which includes leading the glyph does not use. The clip is the visible row.
	var label_clip := Control.new()
	label_clip.name = "LabelClip"
	label_clip.position = Vector2(gutter + icon_advance, 0)
	label_clip.size = Vector2(label_w, row_h)
	label_clip.clip_contents = true
	label_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label_clip.add_child(text_label)
	row.add_child(label_clip)

	# Cost as a separate right-aligned span so it can carry its own colour AND its own
	# affordability tint, independent of the row's disabled state.
	if item.has("cost"):
		var cost_label = Label.new()
		cost_label.name = "Cost"
		cost_label.text = "%d MP" % int(item["cost"]) if int(item["cost"]) > 0 else "Free"
		cost_label.add_theme_font_size_override("font_size", _cost_label_font_size())
		cost_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost_label.size = Vector2(_cost_column_width - 4, row_h)
		cost_label.position.y = FontFallbacks.row_label_y(_menu_font(), _cost_label_font_size(), row_h)
		var affordable: bool = bool(item.get("cost_affordable", true))
		cost_label.add_theme_color_override("font_color", COST_COLOR if affordable else COST_COLOR_UNAFFORDABLE)
		var cost_clip := Control.new()
		cost_clip.name = "CostClip"
		cost_clip.position = Vector2(gutter + icon_advance + label_w, 0)
		cost_clip.size = Vector2(_cost_column_width - 4, row_h)
		cost_clip.clip_contents = true
		cost_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_clip.add_child(cost_label)
		row.add_child(cost_clip)

	if badge_text != "":
		var badge_label := Label.new()
		badge_label.name = "Badge"
		badge_label.text = badge_text
		badge_label.add_theme_font_size_override("font_size", _cost_label_font_size())
		badge_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		badge_label.size = Vector2(_badge_column_width - 4, row_h)
		badge_label.position = Vector2(gutter + icon_advance + label_w, FontFallbacks.row_label_y(_menu_font(), _cost_label_font_size(), row_h))
		badge_label.add_theme_color_override("font_color", AccessibilityPalette.new_item())
		badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(badge_label)

	if _row_unavailable(item):
		text_label.add_theme_color_override("font_color", style.text.darkened(0.5))
	elif item.get("text_color", null) is Color:
		# Optional per-row tint (shop affordability/owned cues) — row stays selectable, unlike disabled.
		text_label.add_theme_color_override("font_color", item["text_color"])
	else:
		text_label.add_theme_color_override("font_color", style.text)

	# Make clickable
	var button = Button.new()
	button.flat = true
	button.position = Vector2(0, 0)
	button.size = Vector2(content_width, row_h)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_NONE  # a click must not take focus from the menu itself (MenuMouseHelper's rule)
	button.pressed.connect(_on_item_pressed.bind(index))
	button.mouse_entered.connect(_on_item_hover.bind(index))
	row.add_child(button)

	return row


func _update_selection() -> void:
	"""Update visual selection state"""
	var container = _get_items_container()
	if not container:
		return
	_restore_hint_after_reason()
	_scroll_selection_into_view(container)

	for i in range(container.get_child_count()):
		var row = container.get_child(i)
		var is_selected = (i == selected_index)

		# Update highlight background and borders
		var highlight = row.get_node_or_null("Highlight")
		var highlight_top = row.get_node_or_null("HighlightTop")
		var highlight_bottom = row.get_node_or_null("HighlightBottom")
		var cursor = row.get_node_or_null("Cursor")
		var label = row.find_child("Label", true, false)

		if highlight:
			highlight.visible = is_selected
		if highlight_top:
			highlight_top.visible = is_selected
		if highlight_bottom:
			highlight_bottom.visible = is_selected
		if cursor:
			cursor.visible = is_selected and _cursor_visible

		if label and is_selected:
			label.add_theme_color_override("font_color", style.highlight_text)
		elif label:
			var item = menu_items[i] if i < menu_items.size() else {}
			if _row_unavailable(item):
				label.add_theme_color_override("font_color", style.text.darkened(0.5))
			elif item.get("text_color", null) is Color:
				label.add_theme_color_override("font_color", item["text_color"])
			else:
				label.add_theme_color_override("font_color", style.text)

	# A row may ask to hear that the cursor rested on it (the battle Item menu marks a NEW item seen).
	if selected_index >= 0 and selected_index < menu_items.size():
		var on_highlight = menu_items[selected_index].get("on_highlight", null)
		if on_highlight is Callable and (on_highlight as Callable).is_valid():
			(on_highlight as Callable).call()

	# Update target highlight to show selected enemy/ally
	_update_target_highlight()

	# Update tooltip for ability items
	_update_tooltip()


## The target row whose fighter stands under `at` (viewport coordinates), or -1: a click or a finger may pick the fighter
## instead of the row. Never through a menu of this chain, and the nearest fighter where two stand close.
func _row_aimed_at(at: Vector2) -> int:
	var host := get_parent() as CanvasItem
	if host == null:
		return -1
	var menu: Node = self
	while menu is Win98Menu:
		if not (menu as Win98Menu)._stepped_aside and (menu as Win98Menu).get_global_rect().has_point(at):
			return -1
		menu = (menu as Win98Menu).parent_menu
	var spot: Vector2 = host.get_global_transform_with_canvas().affine_inverse() * at
	var best := -1
	var best_distance := INF
	for i in menu_items.size():
		var data = menu_items[i].get("data", null)
		var pos: Vector2 = data.get("target_pos", Vector2.ZERO) if data is Dictionary else Vector2.ZERO
		var box := Rect2(pos - TARGET_REACH / 2.0, TARGET_REACH)
		if pos != Vector2.ZERO and box.has_point(spot) and pos.distance_to(spot) < best_distance:
			best = i
			best_distance = pos.distance_to(spot)
	return best


func _on_item_pressed(index: int) -> void:
	"""Handle menu item selection (mouse click)"""
	# Guard against accidental clicks during setup
	if not _can_accept_input or _stepped_aside:
		return

	if index >= menu_items.size():
		return

	var item = menu_items[index]

	if index != selected_index:
		_reset_force()
	selected_index = index
	if _row_unavailable(item) and not _press_toward_force(item):
		_reject_selection(item)
		return

	if item.has("submenu"):
		# Already showing submenu from hover; a just-forced row opens it now.
		if not submenu:
			_do_open_submenu(index, item)
		return

	# Update selection and submit (handles queued actions)
	selected_index = index
	_submit_actions()


func _close_entire_tree() -> void:
	"""Close the entire menu tree by finding root and force closing"""
	var root = self
	while root.parent_menu:
		root = root.parent_menu
	root.force_close()


func _on_item_hover(index: int) -> void:
	"""Handle hovering over menu item"""
	if _stepped_aside:
		return
	if index != selected_index:
		_play_move_sound()
		selected_index = index
		_update_selection()

	# Use delayed expansion for submenus
	_auto_expand_submenu()


func _auto_expand_submenu() -> void:
	"""Auto-expand submenu for current selection if it has one (with delay)"""
	# Stop any pending submenu timer
	if _submenu_timer and is_instance_valid(_submenu_timer):
		_submenu_timer.stop()

	# Close existing submenu first
	if submenu:
		submenu.queue_free()
		submenu = null

	if selected_index < 0 or selected_index >= menu_items.size():
		return

	var item = menu_items[selected_index]
	if item.has("submenu") and not _row_blocked(item):
		# Start delay timer before expanding
		if _submenu_timer:
			_submenu_timer.wait_time = SUBMENU_DELAY
			_submenu_timer.start()


## Keep the selected row inside the capped window. No-op when the menu fits (_max_visible_rows 0).
## A capped list says so: an arrowhead in the frame, up or down, while rows are out of sight. Without one Defer could be under the edge unseen.
func _add_more_marks(panel: Control, menu_w: int, menu_h: int) -> void:
	if _max_visible_rows <= 0:
		return
	var tall := float(MENU_PADDING + TILE_SIZE)
	var mid := menu_w / 2.0
	for down in [false, true]:
		var base: float = menu_h - tall if down else tall
		var tip: float = float(menu_h) if down else 0.0
		var mark := Polygon2D.new()
		mark.name = "MoreBelow" if down else "MoreAbove"
		mark.polygon = PackedVector2Array([Vector2(mid - tall * 1.5, base), Vector2(mid + tall * 1.5, base), Vector2(mid, tip)])
		mark.color = style.get("cursor", Color(1.0, 1.0, 0.3))
		mark.visible = false
		panel.add_child(mark)


func _show_more_marks() -> void:
	for pair in [["MoreAbove", _scroll_offset > 0], ["MoreBelow", _scroll_offset + _max_visible_rows < menu_items.size()]]:
		var mark := find_child(pair[0], true, false) as Polygon2D
		if mark:
			mark.visible = pair[1]


func _scroll_selection_into_view(container: VBoxContainer) -> void:
	if _max_visible_rows <= 0:
		return
	## Whole rows only: the window holds as many rows from the offset as fit, and the clip ends at the last whole one.
	if selected_index < _scroll_offset:
		_scroll_offset = selected_index
	while _scroll_offset < selected_index and _row_top(selected_index + 1) - _row_top(_scroll_offset) > _window_px:
		_scroll_offset += 1
	var last_first := menu_items.size() - 1
	while last_first > 0 and _row_top(menu_items.size()) - _row_top(last_first - 1) <= _window_px:
		last_first -= 1
	_scroll_offset = clampi(_scroll_offset, 0, last_first)
	_max_visible_rows = _rows_fitting_from(_scroll_offset, _window_px)
	container.position.y = _items_base_y - float(_row_top(_scroll_offset))
	var clip := container.get_parent() as Control
	if clip:
		clip.size.y = float(_row_top(_scroll_offset + _max_visible_rows) - _row_top(_scroll_offset))
	_show_more_marks()


func _get_items_container() -> VBoxContainer:
	"""Get the items container node"""
	for child in get_children():
		if not (child is Control):
			continue
		var direct := child.get_node_or_null("Items")
		if direct is VBoxContainer:
			return direct
		var clip := child.get_node_or_null("ItemClip")
		if clip:
			var nested := clip.get_node_or_null("Items")
			if nested is VBoxContainer:
				return nested
	return null


func _do_open_submenu(parent_index: int, item: Dictionary) -> void:
	"""Actually open the submenu with animation"""
	_play_expand_sound()
	_open_submenu(parent_index, item)


func _submenu_width_cap(names_whole: bool = false) -> int:
	var viewport_width := 1280
	if is_inside_tree():
		viewport_width = int(get_viewport_rect().size.x)
	var half := maxi(210, int(viewport_width / 2.0))
	if not expand_left or not is_inside_tree():
		return half
	## struktured 2026-12-18 (ruling 8, over option (d)): the Ability list may cover the command menu's text so its names stay on one line;
	## it still stops at the party panel, and wraps only when even that cannot hold a name. Others stay left of the parent.
	if names_whole:
		return maxi(210, int(floor(_submenu_right_wall() - _submenu_left_bound(_ability_list_covers_enemies()))))
	var room := int(floor(global_position.x - 6.0 - _submenu_left_bound()))
	if room < 210:
		return half
	return mini(half, room)


## Where this menu's text begins on screen (its first shown row's label), or its own left edge before rows exist.
func _text_left() -> float:
	var row := find_child("Item%d" % _scroll_offset, true, false)
	## The label sits inside the row's LabelClip, so a direct-child lookup never found it and every caller got the menu's own edge.
	var lbl: Control = row.find_child("Label", true, false) as Control if row else null
	return lbl.get_global_rect().position.x if lbl else global_position.x


## The rightmost x a submenu may reach: clear of the party panel when one is showing, else the screen margin.
func _submenu_right_wall() -> float:
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	var right := vp.x - 10.0
	if not is_inside_tree():
		return right
	var panel := get_tree().root.find_child("PartyStatusPanel", true, false) as Control
	if panel and is_instance_valid(panel) and panel.is_visible_in_tree():
		right = minf(right, panel.get_global_rect().position.x - 8.0)
	return right


## The items of the list being opened, so the cover decision can measure them before the list is built.
var _opening_items: Array = []


## A list whose rows are who to hit or help.
static func _picks_targets(items) -> bool:
	return items is Array and items.any(func(r): return r is Dictionary and r.get("data") is Dictionary and (r["data"].has("target_idx") or r["data"].has("target_all")))


## The narrowest list in which every row's longest single word fits its name column (the same arithmetic as _build_menu).
func _whole_word_width(items: Array) -> int:
	var row_font := _row_label_font_size()
	var cost_font := _cost_label_font_size()
	var cost_column := COST_COLUMN_WIDTH
	var badge_column := 0
	for item in items:
		if item is Dictionary and item.has("cost"):
			cost_column = maxi(cost_column, _text_px("%d MP" % int(item["cost"]), cost_font) + 8)
		if item is Dictionary and str(item.get("badge", "")) != "":
			badge_column = maxi(badge_column, _text_px(str(item["badge"]), cost_font) + 8)
	var need := 0
	for item in items:
		if not (item is Dictionary):
			continue
		var shown := str(item.get("label", "Item")) + (" >" if item.has("submenu") else "")
		var word := 0
		for w in shown.split(" ", false):
			word = maxi(word, _text_px(w, row_font))
		var fixed: int = MENU_PADDING * 2 + TILE_SIZE * 2 + _label_gutter() + 4 + _icon_advance(item)
		fixed += (cost_column if item.has("cost") else 0) + (badge_column if str(item.get("badge", "")) != "" else 0)
		need = maxi(need, word + fixed)
	return need


## At 200% the Ability list may cover the enemy panel (struktured's option A): beside it, the pixel face left a 99 px name column.
## Otherwise it covers the panel only when the room beside it would break a name mid-word ("Glacie / s", his Rogue, 2026-12-16).
func _ability_list_covers_enemies(items: Array = []) -> bool:
	## The enemy panel lights up to say who is aimed at, so a target list never stands on it.
	if not RealPads.touch_only() and _picks_targets(_opening_items if items.is_empty() else items):
		return false
	if TextScale.scaled(100) >= 200:
		return true
	if items.is_empty():
		items = _opening_items
	var beside := minf(_text_left() - 6.0, _submenu_right_wall()) - _submenu_left_bound(false)
	return beside < float(maxi(210, _whole_word_width(items)))


## The leftmost x a submenu may rest at: clear of the enemy status panel when one is showing, else the screen margin.
func _submenu_left_bound(cover_enemies: bool = false) -> float:
	var left := float(MENU_SCREEN_MARGIN)
	if not is_inside_tree() or cover_enemies:
		return left
	var panel := get_tree().root.find_child("EnemyStatusPanel", true, false) as Control
	if panel and is_instance_valid(panel) and panel.is_visible_in_tree():
		left = maxf(left, panel.get_global_rect().end.x + 8.0)
	return left


func _submenu_rest_position(parent_index: int, submenu_size: Vector2, description_room: float = 0.0) -> Vector2:
	var row_h := _row_height_at(parent_index)
	var item_y := _row_top(parent_index) - _row_top(_scroll_offset) + TILE_SIZE + MENU_PADDING
	var pos := Vector2()
	if expand_left:
		pos.x = global_position.x - submenu_size.x - 6.0
	else:
		pos.x = global_position.x + size.x + 6.0
	if expand_up:
		pos.y = global_position.y + item_y - submenu_size.y + row_h
	else:
		pos.y = global_position.y + item_y
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	# A third-level list has no room left of its parent: it overlaps the (dimmed) parent rather than the enemy panel.
	var covers := submenu != null and is_instance_valid(submenu) and submenu._names_whole and _ability_list_covers_enemies(submenu.menu_items)
	var min_x := _submenu_left_bound(covers) if expand_left else 10.0
	var max_x := (_submenu_right_wall() if expand_left else vp.x - 10.0) - submenu_size.x
	pos.x = clampf(pos.x, min_x, maxf(min_x, max_x))
	## A floored chain keeps the list AND its description box above the floor.
	var bottom := (screen_floor_y - description_room) if screen_floor_y > 0.0 else vp.y - 10.0
	pos.y = clampf(pos.y, 10.0, maxf(10.0, bottom - submenu_size.y))
	return _clear_of_turn_banner(pos, submenu_size, vp, bottom)


## A list that would rest across the "Round N - SELECT" banner drops just below it, so neither covers the other.
## The visible "Round N - SELECT" banner's bottom edge, or 0 when none shows.
func _turn_banner_end() -> float:
	if not is_inside_tree():
		return 0.0
	var banner := get_tree().root.find_child("TurnInfoPanel", true, false) as Control
	if banner == null or not is_instance_valid(banner) or not banner.is_visible_in_tree():
		return 0.0
	return banner.get_global_rect().end.y


func _clear_of_turn_banner(pos: Vector2, submenu_size: Vector2, vp: Vector2, bottom: float = -1.0) -> Vector2:
	if not is_inside_tree():
		return pos
	var banner := get_tree().root.find_child("TurnInfoPanel", true, false) as Control
	if banner == null or not is_instance_valid(banner) or not banner.is_visible_in_tree():
		return pos
	var rect := banner.get_global_rect()
	if not Rect2(pos, submenu_size).intersects(rect):
		return pos
	var below := rect.end.y + 4.0
	if below + submenu_size.y > (bottom if bottom > 0.0 else vp.y - 10.0):
		return pos
	pos.y = below
	return pos


func _open_submenu(parent_index: int, item: Dictionary) -> void:
	"""Open a submenu with slide animation - expands UP and LEFT (tree style)"""
	var submenu_items = item.get("submenu", [])
	var start_offset := Vector2(20 if expand_left else -20, 10 if expand_up else -10)

	submenu = Win98Menu.new()
	submenu.parent_menu = self
	submenu.expand_left = expand_left
	submenu.expand_up = expand_up
	submenu.z_index = z_index + 1
	## Larger text cut "Slime (34 HP) ~15…" on a phone, and every "~6 dmg" at 150% on a TV (2026-12-26). At 100% a target list keeps its gap.
	submenu._names_whole = str(item.get("id", "")) == "ability_menu" or RealPads.touch_only() or (TextScale.scaled(100) > 100 and _picks_targets(submenu_items))
	_opening_items = submenu_items if submenu_items is Array else []
	submenu._width_cap = _submenu_width_cap(submenu._names_whole)
	submenu.screen_floor_y = screen_floor_y

	# Start with offset and transparent for animation
	submenu.modulate.a = 0.0
	get_parent().add_child(submenu)
	# setup() measures and sets size before its first await, so the rest position can use the real box.
	submenu.setup(
		item.get("label", "Submenu"),
		submenu_items,
		global_position + start_offset,
		_get_character_class_from_style()
	)
	var submenu_pos := _submenu_rest_position(parent_index, submenu.size, float(submenu._description_room))
	submenu.position = submenu_pos + start_offset
	# A list resting ON its parent would show the parent's rows through its own; only the open battlefield reads through a fill.
	if Rect2(submenu_pos, submenu.size).intersects(Rect2(global_position, size)):
		submenu._set_fill_alpha(OVERLAP_PANEL_ALPHA)

	# Pass submenu memory for nested command memory
	var item_id = item.get("id", "")
	var root = _get_root_menu()
	if root._submenu_memory.has(item_id):
		var remembered_item = root._submenu_memory[item_id]
		submenu.set_command_memory(remembered_item, root._submenu_memory)

	if submenu._everyone_index() >= 0:
		_update_hint_bar()

	# Animate slide and fade in - multiply by time_scale for consistent speed
	var tween = create_tween()
	submenu._opening = tween
	tween.set_parallel(true)
	tween.tween_property(submenu, "position", submenu_pos, 0.1 * Engine.time_scale).set_ease(Tween.EASE_OUT)
	tween.tween_property(submenu, "modulate:a", 1.0, 0.08 * Engine.time_scale)

	# Forward submenu selection to parent
	submenu.item_selected.connect(func(id, data): item_selected.emit(id, data))


func _get_character_class_from_style() -> String:
	"""Get character class name from current style"""
	for job_class in CHARACTER_STYLES:
		if CHARACTER_STYLES[job_class] == style:
			return job_class
	return "fighter"


## The lowest y this menu chain may reach; 0 = the screen's own bottom edge. A battle sets it to the hint bar's top (struktured's
## 200% frame: the command menu's last row was drawn on the hint bar). Submenus inherit it.
var screen_floor_y: float = 0.0


func _clamp_to_screen() -> void:
	"""Keep menu on screen"""
	var viewport_size = get_viewport_rect().size
	if position.x + size.x > viewport_size.x:
		position.x = viewport_size.x - size.x - 10
	if screen_floor_y > 0.0:
		if position.y + size.y > screen_floor_y - float(_description_room):
			position.y = screen_floor_y - float(_description_room) - size.y
	elif position.y + size.y > viewport_size.y:
		position.y = viewport_size.y - size.y - 10
	if position.x < 0:
		position.x = 10
	if position.y < 0:
		position.y = 10


func close_all() -> void:
	"""Close this menu and all parent menus"""
	# Clean up our own target highlight + tooltip
	_cleanup_target_highlight()
	_cleanup_tooltip()

	if submenu and is_instance_valid(submenu):
		# force_close cascades to grandchildren and cleans their scene-parented highlights/tooltips; bare queue_free orphaned them
		submenu.force_close()
		submenu = null

	if parent_menu and is_instance_valid(parent_menu):
		parent_menu.close_all()
	else:
		# Only close if not the root menu, or if forced
		if not is_root_menu:
			menu_closed.emit()
			queue_free()


func force_close() -> void:
	"""Force close this menu and all submenus immediately"""
	# Prevent double-close
	if _is_closing:
		return
	_is_closing = true

	# queue_changed backstop: a root closing with a live count still owes battle its 0. Deduped, because
	# every commit path already sent 0 before dispatching turn end.
	if parent_menu == null and _last_queue_emit != 0:
		_last_queue_emit = 0
		queue_changed.emit(0, _max_queue_size)

	# Reset L button state to prevent stale state
	_l_button_pressed = false

	# Hide immediately (queue_free happens at end of frame)
	hide()

	# Clean up target highlight AND tooltip — both are scene-parented siblings that outlive queue_free
	_cleanup_target_highlight()
	_cleanup_tooltip()

	# Recursively close submenus first
	if submenu and is_instance_valid(submenu):
		submenu.force_close()
		submenu = null

	# If we're root, emit signal
	if is_root_menu:
		menu_closed.emit()

	# Free this menu
	queue_free()


func _cleanup_target_highlight() -> void:
	"""Remove target highlight from scene"""
	_set_chain_dim(false)
	var root := _get_root_menu()
	if root._aimed_by == self:
		_announce_aim([])
	if parent_menu and _everyone_index() >= 0:
		root._update_hint_bar.call_deferred()
	if _target_pulse_tween and _target_pulse_tween.is_valid():
		_target_pulse_tween.kill()
	_target_pulse_tween = null
	if _target_highlight and is_instance_valid(_target_highlight):
		_target_highlight.queue_free()
		_target_highlight = null


func _cleanup_tooltip() -> void:
	"""Remove tooltip label from scene"""
	_zoomed = false  # every caller is a teardown; a latched zoom would rebuild the card on the next refresh
	_free_zoom_card()
	_parent_tooltip_gives_way(false)
	if _tooltip_label and is_instance_valid(_tooltip_label):
		_tooltip_label.queue_free()
		_tooltip_label = null


## Targeting dim: monsters must read THROUGH the menu chain while picking a target (struktured 2026-08-14 report); active list stays readable, ancestors go faint
func _set_chain_dim(dimmed: bool) -> void:
	if dimmed and not BattleJuice.flag("targeting_dim"):
		return
	var m = _get_root_menu()
	while m and is_instance_valid(m):
		if dimmed:
			## A quick player opens the next list while this one still fades in: finish that first, or it came back half faded.
			if m != self and m._opening != null and m._opening.is_valid():
				m._opening.custom_step(1.0e3)
				m._opening.kill()
			if not m.has_meta("pre_dim_alpha"):
				m.set_meta("pre_dim_alpha", m.modulate.a)
			m._stepped_aside = m != self and TextScale.scaled(100) >= ASIDE_FROM_PERCENT
			m.modulate.a = minf(m.modulate.a, 0.65 if m == self else (0.0 if m._stepped_aside else 0.35))
		elif m.has_meta("pre_dim_alpha"):
			m._stepped_aside = false
			m.modulate.a = m.get_meta("pre_dim_alpha")
			m.remove_meta("pre_dim_alpha")
		m = m.submenu
	_keep_chosen_row_solid(dimmed)


## From this text size the faded menus behind a target list are gone, not faint: their rows and icons stood on the enemy panel and the turn order.
const ASIDE_FROM_PERCENT := 150
var _stepped_aside: bool = false
var _opening: Tween = null


## The faded list still has one row to read: the one the cursor is on. Its own alpha undoes the list's.
func _keep_chosen_row_solid(dimmed: bool) -> void:
	var rows := _get_items_container()
	if rows == null:
		return
	var faded: bool = dimmed and modulate.a >= 0.5 and modulate.a < 1.0
	for i in rows.get_child_count():
		(rows.get_child(i) as CanvasItem).modulate.a = 1.0 / modulate.a if faded and i == selected_index else 1.0


## Advance Mode Functions

## Auto's action dict is {"action": "autobattle", "combatant": ...} (BattleCommandMenu). Advance
## and Confirm must treat it identically (struktured 2026-10-03: "any confirm style button is
## just run auto") — it is never a queueable action, since the rules decide the action count.
func _is_autobattle_row(item: Dictionary) -> bool:
	var data = item.get("data", null)
	return data is Dictionary and str((data as Dictionary).get("action", "")) == "autobattle"


## Rows that hand the turn to the script (Auto: this turn, Trust: every turn). Never a queue slot (struktured 2026-11-12).
const HANDS_TURN_ACTIONS := ["autobattle", "trust_toggle"]
## The `data.action` words a personal queue may hold. A NEW word is in neither list, so it cannot be queued until it is classified.
const QUEUEABLE_ACTIONS := ["attack"]
## Rows that ARE the turn. Queued they showed a "?" card and the commit dropped them, so an Advance ending in Defer took
## full damage (struktured 2026-12-24). Row id or `data.action` -> what the refusal says.
const WHOLE_TURN_ROWS := {"defer": "Defer can't be queued", "address": "Address can't be queued: it takes the whole turn"}
const HANDS_TURN_REASON := "Clear the queue first: the script picks the whole turn"


static func _whole_turn_reason(item: Dictionary) -> String:
	var data = item.get("data", null)
	var word := str((data as Dictionary).get("action", "")) if data is Dictionary else ""
	return str(WHOLE_TURN_ROWS.get(word, WHOLE_TURN_ROWS.get(str(item.get("id", "")), "")))


## Nothing is added and no turn is spent: a press meant for the row above must not throw the turn away.
func _refuse_whole_turn(reason: String) -> void:
	SoundManager.play_advance_state("advance_queue_full")
	_get_root_menu()._shake_queue_readout()
	var label := _find_hint_label()
	if label:
		label.text = reason
		_hint_showing_reason = true


## What a command row IS to the queue: submenu / turnless / commits_alone / hands_turn / whole_turn / action / unclassified.
static func row_kind(item: Dictionary) -> String:
	if item.has("submenu"):
		return "submenu"
	if bool(item.get("turnless", false)):
		return "turnless"
	if bool(item.get("commits_alone", false)):
		return "commits_alone"
	var data = item.get("data", null)
	var word := str((data as Dictionary).get("action", "")) if data is Dictionary else ""
	if word in HANDS_TURN_ACTIONS:
		return "hands_turn"
	if _whole_turn_reason(item) != "":
		return "whole_turn"
	return "action" if (word == "" or word in QUEUEABLE_ACTIONS) else "unclassified"


## Confirm PRESSED on Auto: do not act yet. _process (below) decides tap vs hold on RELEASE or
## on crossing the threshold, whichever comes first — acting here on press would make every hold
## a tap (struktured's required mutant: a press-fired arm must red the hold test).
func _begin_auto_hold(index: int) -> void:
	_auto_hold_active = true
	_auto_hold_start_ms = Time.get_ticks_msec()
	_auto_hold_row_idx = index
	_set_auto_hold_progress(index, 0.0)


func _cancel_auto_hold() -> void:
	if _auto_hold_row_idx >= 0:
		_clear_auto_hold_progress(_auto_hold_row_idx)
	_auto_hold_active = false
	_auto_hold_row_idx = -1


## TAP: released before the threshold. Replays the ordinary no-submenu confirm path.
func _run_auto_tap(index: int) -> void:
	if index < 0 or index >= menu_items.size():
		return
	var item: Dictionary = menu_items[index]
	if _row_unavailable(item):
		_reject_selection(item)
		return
	selected_index = index
	_play_select_sound()
	_submit_actions()


## HOLD: threshold reached while still held. Does NOT run auto — emits the combatant for the
## caller to open that character's rule editor instead.
func _trigger_auto_hold_editor(index: int) -> void:
	if index < 0 or index >= menu_items.size():
		return
	var item: Dictionary = menu_items[index]
	var data = item.get("data", null)
	var combatant = (data as Dictionary).get("combatant", null) if data is Dictionary else null
	SoundManager.play_ui("menu_select")
	auto_hold_editor_requested.emit(combatant)


## A filling bar drawn UNDER the row's text/highlight (inserted as child 0, so later siblings —
## the label, the highlight — draw on top of it). Visible proof the hold is charging, not just a
## felt delay.
func _set_auto_hold_progress(index: int, frac: float) -> void:
	var container := _get_items_container()
	if not container or index < 0 or index >= container.get_child_count():
		return
	var row: Control = container.get_child(index)
	var bar: ColorRect = row.get_node_or_null("HoldProgress") as ColorRect
	if not bar or not is_instance_valid(bar):
		bar = ColorRect.new()
		bar.name = "HoldProgress"
		bar.color = Color(1.0, 1.0, 1.0, 0.3)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.position = Vector2.ZERO
		row.add_child(bar)
		row.move_child(bar, 0)
	bar.size = Vector2(clampf(frac, 0.0, 1.0) * row.size.x, row.size.y)


func _clear_auto_hold_progress(index: int) -> void:
	var container := _get_items_container()
	if not container or index < 0 or index >= container.get_child_count():
		return
	var row: Control = container.get_child(index)
	var bar := row.get_node_or_null("HoldProgress")
	if bar and is_instance_valid(bar):
		bar.queue_free()


func _handle_advance_input() -> void:
	"""Handle R button / Shift+Enter - run Auto, queue current action, or confirm if at limit"""
	var root = _get_root_menu()
	# Debounce: one R squeeze emits BOTH a button and a trigger-axis event, and a drifting trigger jitters across the deadzone — ignore a duplicate advance within ADVANCE_DEBOUNCE_MS so one press queues one action. Static so it survives menu rebuilds.
	var now_ms := Time.get_ticks_msec()
	if now_ms - Win98Menu._last_advance_ms < ADVANCE_DEBOUNCE_MS:
		return
	Win98Menu._last_advance_ms = now_ms

	var current_item = menu_items[selected_index] if selected_index >= 0 and selected_index < menu_items.size() else {}

	# Formation cycle costs no turn. Advance used to enqueue it, and the commit then dropped it or deferred the turn.
	if bool(current_item.get("turnless", false)):
		_activate_turnless(current_item)
		return

	# A party move (formation special, all-out, and the rest) is not one slot of a personal queue.
	if bool(current_item.get("commits_alone", false)):
		_advance_solo_commit(current_item)
		return

	if row_kind(current_item) == "whole_turn":
		_refuse_whole_turn(_whole_turn_reason(current_item))
		return

	# Auto and Trust can't advance — pressing Advance on one does what Confirm does.
	if row_kind(current_item) == "hands_turn":
		if _row_unavailable(current_item):
			_reject_selection(current_item)
		else:
			_play_select_sound()
			_submit_actions()
		return

	## ⛔ ADVANCE ONLY QUEUES (work order 2026-09-14). It used to commit on the press that reached
	## max-1, so R on the last slot queued AND ended the turn. Now a full queue REFUSES, with a deny
	## cue and a shake on the queue readout, and never submits. Confirm is the commit.
	var commits_at_limit := _advance_commits_at_limit()
	if not commits_at_limit and _queue_is_full():
		_refuse_advance_full()
		return

	if current_item.has("submenu"):
		# Has submenu - expand it to select target
		_play_expand_sound()
		if not submenu:
			_do_open_submenu(selected_index, current_item)
		return

	if _row_unavailable(current_item):
		_reject_selection(current_item)
		return

	# Opt-in legacy (advance_commits_at_limit ON): the press that fills the queue also commits it.
	if commits_at_limit and root._queued_actions.size() >= root._max_queue_size - 1:
		_play_advance_sound(root._queued_actions.size() + 1)  # Consistent advance sound even when auto-submitting
		_submit_actions()
		return

	# Queue the current action (menu stays open for more)
	_queue_current_action(current_item)


func _handle_defer_input() -> void:
	"""Handle L button release - undo last queued action, or defer if no queue"""
	var root = _get_root_menu()
	# Same debounce as advance, static for the same reason: PC1's defer frees this menu and PC2's fresh one must still remember the squeeze.
	var now_ms := Time.get_ticks_msec()
	if now_ms - Win98Menu._last_defer_ms < DEFER_DEBOUNCE_MS:
		return
	Win98Menu._last_defer_ms = now_ms
	if root._queued_actions.size() > 0:
		# Undo last queued action (from any menu depth)
		_undo_last_action()
	else:
		# No actions queued - emit defer signal from root (where it's connected)
		_play_defer_sound()
		root.defer_requested.emit()
		root._close_entire_tree()


func _confirm_turn_with_queue() -> void:
	"""L held past L_HOLD_CONFIRM_TIME (0.15s) - confirm current queue and end turn"""
	var root = _get_root_menu()
	if root._queued_actions.size() > 0:
		# Submit queued actions as advance
		SoundManager.play_ui("menu_select")
		var queued: Array = root._queued_actions.duplicate()
		root._queued_actions.clear()
		root._emit_queue_changed()  # BEFORE actions_submitted — it dispatches turn end
		root.actions_submitted.emit(queued)
		root._close_entire_tree()
	else:
		# No queue - just defer
		_play_defer_sound()
		root.defer_requested.emit()
		root._close_entire_tree()


## The remote's Advance, as a row: on, OK queues what it is on; with anything queued, the row sends exactly that. (struktured 2026-12-25)
const ADVANCE_ROW := "advance_row"
const ADVANCE_ROW_OFF := "Advance: several actions"
var _queueing: bool = false


func _advance_row_label() -> String:
	var n := _queued_actions.size()
	if n > 0:
		return "Send %d action%s" % [n, "" if n == 1 else "s"]
	return "Advance: now pick one" if _queueing else ADVANCE_ROW_OFF


func _sync_advance_row() -> void:
	var root := _get_root_menu()
	root.rename_item(ADVANCE_ROW, root._advance_row_label())


func _press_advance_row() -> void:
	if _queued_actions.size() > 0:
		_commit_queue_exactly()
		return
	_play_select_sound()
	_queueing = not _queueing
	_sync_advance_row()
	_update_hint_bar()


## OK while queueing: add it, then stand on Send, so OK again ends the turn.
func _queue_and_stand_on_send(item: Dictionary) -> void:
	var root := _get_root_menu()
	var had: int = root._queued_actions.size()
	_queue_current_action(item)
	if root._queued_actions.size() == had:
		return
	for i in root.menu_items.size():
		if str(root.menu_items[i].get("id", "")) == ADVANCE_ROW:
			root.selected_index = i
	if self != root:
		_close_submenu_to_root()
	root._update_selection()


func _activate_turnless(item: Dictionary) -> void:
	if str(item.get("id", "")) == ADVANCE_ROW:
		_get_root_menu()._press_advance_row()
		return
	_play_select_sound()
	_get_root_menu().turnless_row_activated.emit(str(item.get("id", "")), item.get("data", null))


## Empty personal queue: launch the party move the way Confirm does. A queue already held stays put.
func _advance_solo_commit(item: Dictionary) -> void:
	var root = _get_root_menu()
	if _row_unavailable(item):
		_reject_selection(item)
		return
	if root._queued_actions.size() > 0:
		_reject_selection({"reject_reason": "That move uses the whole party — clear this queue first"})
		return
	_play_select_sound()
	root.item_selected.emit(str(item.get("id", "")), item.get("data", null))
	root.force_close()


func rename_item(item_id: String, label: String) -> void:
	for i in range(menu_items.size()):
		if str(menu_items[i].get("id", "")) != item_id:
			continue
		menu_items[i]["label"] = label
		var container := find_child("Items", true, false)
		if container and i < container.get_child_count():
			var text_label := container.get_child(i).get_node_or_null("LabelClip/Label")
			if text_label:
				text_label.text = label
		return


func _queue_current_action(item: Dictionary) -> void:
	"""Add action to queue (Advance mode) - menu stays FULLY open for more actions"""
	# Always queue to root menu
	var root = _get_root_menu()

	if root._queued_actions.size() >= root._max_queue_size:
		# Queue full - play error sound or ignore
		return

	# Fail closed: only an action is a queue slot. A row that hands the turn over, or one nobody classified, never is.
	if row_kind(item) != "action":
		_reject_selection(item)
		return

	## Advance used to queue a cast the turn could not pay for; it then failed at execution and the AP was lost.
	var data = item.get("data", null)
	var forced: bool = data is Dictionary and bool(data.get("forced", false))
	## A FORCED cast is exempt from the MP walk ONLY (_queue_shortfall); the queue cap above and item counts stay hard.
	var shortfall: String = root._queue_shortfall(data)
	if shortfall != "":
		_reject_selection({"reject_reason": shortfall})
		return

	var action = {
		"id": item.get("id", ""),
		"data": data,
		"label": str(item.get("label", "")) + (" !" if forced else "")
	}
	root._queued_actions.append(action)
	_play_advance_sound(root._queued_actions.size())

	# Update AP display to show pending cost
	root._update_ap_label()
	root._emit_queue_changed()
	root._sync_auto_row_disabled()

	# DON'T close menus or clear highlights - keep everything visible for more selections
	# The highlight stays on the current target until player moves to another


func _close_submenu_to_root() -> void:
	"""Close this submenu chain but keep root menu open"""
	# Clean up our target highlight + tooltip
	_cleanup_target_highlight()
	_cleanup_tooltip()

	if submenu and is_instance_valid(submenu):
		submenu.force_close()
		submenu = null

	if parent_menu:
		parent_menu.submenu = null
		# If parent is not root, recurse
		if parent_menu.parent_menu:
			parent_menu._close_submenu_to_root()

	queue_free()


func _get_root_menu() -> Win98Menu:
	"""Get the root menu of this menu tree"""
	var root = self
	while root.parent_menu:
		root = root.parent_menu
	return root




func _undo_last_action() -> void:
	"""Remove last action from queue (always from root)"""
	var root = _get_root_menu()
	if root._queued_actions.size() > 0:
		root._queued_actions.pop_back()
		_play_undo_sound()
		root._update_ap_label()
		root._emit_queue_changed()
		root._sync_auto_row_disabled()


func _cancel_all_queued() -> void:
	"""Clear entire action queue (always from root)"""
	var root = _get_root_menu()
	root._queued_actions.clear()
	_play_cancel_sound()
	root._update_ap_label()
	root._emit_queue_changed()
	root._sync_auto_row_disabled()


## Auto's action count is decided by the rules, not the player (struktured 2026-10-03), so it is
## disabled the instant anything is queued and re-enabled once the queue empties. Mutates the
## row's `disabled` flag live — `_row_unavailable`/`_step_selection`/`_opening_index` all read it
## straight off menu_items, so this is the one place that needs to touch it.
func _sync_auto_row_disabled() -> void:
	_sync_advance_row()
	var disabled: bool = _queued_actions.size() > 0
	var found := false
	var on_one := false
	for i in range(menu_items.size()):
		if row_kind(menu_items[i]) != "hands_turn":
			continue
		found = true
		menu_items[i]["disabled"] = disabled
		on_one = on_one or selected_index == i
	if not found:
		return
	if disabled and on_one:
		_step_selection(1)
	_update_selection()


## Send the root's queue count to battle. The single emit point, so the contract cannot drift per site.
## The queued entries ({id, data, label}) for display, read from the root. A copy: readers never write the queue.
func get_queued_actions() -> Array:
	return _get_root_menu()._queued_actions.duplicate(true)


func _emit_queue_changed() -> void:
	var root = _get_root_menu()
	root._last_queue_emit = root._queued_actions.size()
	root.queue_changed.emit(root._last_queue_emit, root._max_queue_size)


## OFF by default (work order 2026-09-14): Advance only queues. ON restores the press that fills the
## queue also committing it — the only behaviour there was before that date.
func _advance_commits_at_limit() -> bool:
	return GameState != null and "advance_commits_at_limit" in GameState \
			and bool(GameState.advance_commits_at_limit)


## Off unless the player opted in. A missing GameState is off, same as a missing settings key.
func _left_right_confirm_enabled() -> bool:
	return GameState != null and "left_right_confirm" in GameState and bool(GameState.left_right_confirm)


## A full queue always holds at least one action — the > 0 clause stops a zero max from reading as full
## and committing an empty advance, which BattleManager treats as the EXECUTE-freeze class.
func _queue_is_full() -> bool:
	var root = _get_root_menu()
	return root._queued_actions.size() > 0 and root._queued_actions.size() >= root._max_queue_size


## Advance at a full queue does nothing but say so. Before 2026-09-14 this press could not happen —
## the press that FILLED the queue committed it — so a full queue never needed a refusal.
func _refuse_advance_full() -> void:
	var root = _get_root_menu()
	# It landed in fd76239b1 (2026-09-14); the has_method shim it replaced could never be false.
	SoundManager.play_advance_state("advance_queue_full")
	root._shake_queue_readout()
	var label := _find_hint_label()
	if label:
		label.text = "Queue full — %s to commit" % InputProfileManager.hint_for_action("ui_accept")
		_hint_showing_reason = true


## A short horizontal shake on the queue readout, in REAL time: battle speed scales Engine.time_scale
## (0.25 is "1x"), and a refusal that plays at a quarter speed reads as lag, not as "no".
func _shake_queue_readout() -> void:
	if not _ap_label or not is_instance_valid(_ap_label):
		return
	if GameState != null and "screen_shake_enabled" in GameState and not GameState.screen_shake_enabled:
		return
	if _readout_shake and _readout_shake.is_valid():
		_readout_shake.kill()
		_ap_label.position.x = _readout_base_x
	_readout_base_x = _ap_label.position.x
	_readout_shake = create_tween().set_ignore_time_scale(true)
	for dx in [6.0, -5.0, 4.0, -2.0, 0.0]:
		_readout_shake.tween_property(_ap_label, "position:x", _readout_base_x + dx, 0.035)


## At a FULL queue, Confirm commits EXACTLY the queue. It used to go through _submit_actions, which
## appends the highlighted item — one past the limit — and BattleManager._apply_full_bank_rule then
## sliced the overflow off without a word, so the turn that resolved was not the one on screen.
func _commit_queue_exactly() -> void:
	var root = _get_root_menu()
	var all_actions: Array = root._queued_actions.duplicate()
	root._queued_actions.clear()
	root._emit_queue_changed()  # BEFORE the submit signals — they dispatch turn end
	_play_select_sound()
	if _target_highlight and is_instance_valid(_target_highlight):
		_target_highlight.visible = false
		_set_chain_dim(false)
	if all_actions.size() == 1:
		root.item_selected.emit(all_actions[0].id, all_actions[0].data)
	else:
		root.actions_submitted.emit(all_actions)
	root.force_close()


func _submit_actions() -> void:
	"""Submit all queued actions + current selection — or exactly the queue, when it is full"""
	if _queue_is_full():
		_commit_queue_exactly()
		return
	var current_item = menu_items[selected_index] if selected_index >= 0 and selected_index < menu_items.size() else {}

	if _row_unavailable(current_item):
		_reject_selection(current_item)
		return

	if bool(current_item.get("turnless", false)):
		_activate_turnless(current_item)
		return

	# Get root menu for queued actions
	var root = _get_root_menu()

	if row_kind(current_item) == "hands_turn" and root._queued_actions.size() > 0:
		_reject_selection({"reject_reason": HANDS_TURN_REASON})
		return

	# With a queue held it used to send the queue and drop the Defer: asked to defend, attacked at full (cowir-battle).
	if row_kind(current_item) == "whole_turn" and root._queued_actions.size() > 0:
		_refuse_whole_turn("Clear the queue first: %s takes the last one off" % ("Back" if remote_only() else InputProfileManager.hint_for_action("battle_defer")))
		return

	if bool(current_item.get("commits_alone", false)) and root._queued_actions.size() > 0:
		_reject_selection({"reject_reason": "That move uses the whole party — clear this queue first"})
		return

	if current_item.has("submenu"):
		# Can't submit a submenu item directly
		return

	if root._queueing and row_kind(current_item) == "action":
		_queue_and_stand_on_send(current_item)
		return

	# Build final action list from root's queue
	var all_actions = root._queued_actions.duplicate()
	all_actions.append({
		"id": current_item.get("id", ""),
		"data": current_item.get("data", null),
		"label": current_item.get("label", "")
	})

	root._queued_actions.clear()
	root._emit_queue_changed()  # BEFORE item_selected/actions_submitted — they dispatch turn end

	# Emit signals immediately, then close
	_play_select_sound()

	# Hide target highlight immediately
	if _target_highlight and is_instance_valid(_target_highlight):
		_target_highlight.visible = false
		_set_chain_dim(false)

	# Emit signal from root
	if all_actions.size() == 1:
		root.item_selected.emit(all_actions[0].id, all_actions[0].data)
	else:
		root.actions_submitted.emit(all_actions)

	# Close the entire menu tree immediately
	root.force_close()


func get_queue_count() -> int:
	"""Get number of queued actions"""
	return _queued_actions.size()


## Queued actions that actually cost AP; asks BattleManager rather than restating which types are free.
func get_queue_billable_count() -> int:
	return BattleManager.billable_actions(_queued_actions)


func set_max_queue_size(max_size: int) -> void:
	"""Set max queue size based on available AP"""
	_max_queue_size = max_size


## BattleCommandMenu supplies the actor's budget and a cost function, so the queue refuses what the turn cannot pay.
func set_queue_budget(budget: Dictionary, cost_fn: Callable) -> void:
	_queue_budget = budget
	_queue_cost_fn = cost_fn


## Whether a press on Advance would take one more action now: a battle menu is open and its queue has room.
static func advance_has_room(tree: SceneTree) -> bool:
	for m in tree.get_nodes_in_group("win98_menus"):
		if m is Win98Menu and m.battle_mode and m.is_root_menu and m.is_visible_in_tree() and not m.is_queued_for_deletion():
			return m._queued_actions.size() < m._max_queue_size
	return false


## "" if the queue plus this action fits the budget, else the reason to show. MP is walked IN ORDER,
## because a queued restore (Channel's "mp_gain") pays for what comes after it, never before;
## items are totals. "mp_max" in the budget caps a restore the way the executor does.
func _queue_shortfall(data) -> String:
	if _queue_budget.is_empty() or not _queue_cost_fn.is_valid():
		return ""
	var pending: Array = []
	for a in _queued_actions:
		pending.append(a.get("data", null))
	pending.append(data)
	var has_mp: bool = _queue_budget.has("mp")
	var mp: int = int(_queue_budget.get("mp", 0))
	var mp_max: int = int(_queue_budget.get("mp_max", 1 << 30))
	var spent: Dictionary = {}
	for d in pending:
		var cost = _queue_cost_fn.call(d)
		if not (cost is Dictionary):
			continue
		## The player FORCED this cast past MP (struktured: forcing overrides the MP check, never an Advance limit).
		var forced_past_mp: bool = d is Dictionary and bool(d.get("forced", false))
		if has_mp and cost.has("mp") and not forced_past_mp:
			mp -= int(cost["mp"])
			if mp < 0:
				return "Not enough MP for the queue (%d short)" % -mp
		if has_mp and cost.has("mp_gain"):
			mp = mini(mp_max, mp + int(cost["mp_gain"]))
		for k in cost:
			if k == "mp" or k == "mp_gain":
				continue
			spent[k] = int(spent.get(k, 0)) + int(cost[k])
	for k in spent:
		if _queue_budget.has(k) and spent[k] > int(_queue_budget[k]):
			## AP is never exempt, forced or not (struktured: "they can't advance more than they are allowed to").
			if k == "ap":
				return "Not enough AP for the queue (%d more than the floor allows)" % (spent[k] - int(_queue_budget[k]))
			return "Only %d of that item to queue" % int(_queue_budget[k])
	return ""


func set_current_ap(ap: int) -> void:
	"""Set current AP for display"""
	_current_ap = ap
	_update_ap_label()


func set_can_go_back(can_go: bool) -> void:
	"""Set whether B button can go back to previous player"""
	_can_go_back = can_go


func set_command_memory(menu_selection: String, submenu_memory: Dictionary = {}) -> void:
	"""Set command memory to pre-select items when menu opens"""
	_initial_selection_id = menu_selection
	_submenu_memory = submenu_memory
	# Apply the selection immediately if menu is already built
	if menu_items.size() > 0 and menu_selection != "":
		_apply_command_memory()


func _apply_command_memory() -> void:
	"""Apply command memory to pre-select remembered item"""
	if _initial_selection_id == "":
		return

	# Find the item with matching id
	for i in range(menu_items.size()):
		var item = menu_items[i]
		if item.get("id", "") == _initial_selection_id:
			selected_index = i
			_update_selection()
			break

	# Clear so it only applies once
	_initial_selection_id = ""


## "[+/-] Speed" was a dead instruction: nothing in src/ binds +/- to battle speed (2026-07-28).
## The real toggle is JOY_BUTTON_Y — north/top face, physically X on the Nintendo-layout pads this
## game targets — plus the ` key. BattleScene.gd carries the same string; keep them in step.
## Rules (struktured 2026-10-03): Auto Rules is a BUTTON, not a menu row — Start/Plus/Options in
## battle opens the rule editor (ui_menu), F5 on keyboard (a raw key, no action, like Speed).
const HINT_DEFAULT_TEXT := "[L] Defer  ·  [R] Advance  ·  [X] Speed  ·  [Y] Repeat  ·  [Select/Back/Share] Auto  ·  [Start/Plus/Options] Rules  ·  [L3/L-Stick] Log"
const HINT_KEYBOARD_TEXT := "[Q] Defer  ·  [W] Advance  ·  [`] Speed  ·  [Y] Repeat  ·  [Tab] Auto  ·  [F5] Rules  ·  [L] Log"


## The bar is on screen for the whole game and named Nintendo face letters unconditionally. Speed
## is raw JOY_BUTTON_Y (index 3) — Ⓧ on Nintendo, Ⓨ on Xbox, △ on PlayStation — so a PlayStation
## player reading "[X] Speed" presses ✕, which is Cancel. Derived per family; const is the fallback.
## REPEAT last turn's actions: raw JOY_BUTTON_X (the WEST face) and the Y key, no InputMap action —
## the same shape as speed_hint below, and the same reason it needs its own namer. Advertised in the
## bar since 2026-10-12 (struktured): it is the cheapest control in the battle and it appeared only
## on the How to Play screen, so a player who never opened that screen never learned it existed.
static func repeat_hint() -> String:
	if RealPads.none():
		return "Y"
	if not InputProfileManager:
		return "Y"
	var g: String = InputProfileManager.face_glyph_for_index(JOY_BUTTON_X)
	return "Y" if g == "?" or g == "" else g


## The Speed token alone, for callers that need it outside the bar. Speed is raw JOY_BUTTON_Y with
## no InputMap action, so hint_for_action cannot reach it — this is the one place that knows.
static func speed_hint() -> String:
	if RealPads.none():
		return "the %s key" % speed_key_label()
	if not InputProfileManager:
		return "X"
	var g: String = InputProfileManager.face_glyph_for_index(JOY_BUTTON_Y)
	return "X" if g == "?" else g


## The speed key is matched by POSITION (left of 1), so name it as THIS keyboard prints it: ` on US, ^ on QWERTZ,
## ² on AZERTY. Only the servers in KEY_LABEL_SERVERS can answer; every other one keeps the US glyph.
static func speed_key_label() -> String:
	if not display_server_names_keys(DisplayServer.get_name()):
		return "`"
	return speed_key_glyph(int(DisplayServer.keyboard_get_label_from_physical(KEY_QUOTELEFT)))


## Display servers that implement keyboard_get_label_from_physical in 4.4.1. Wayland logs an engine ERROR instead (his 12-05 log, on a pad disconnect).
const KEY_LABEL_SERVERS := ["Windows", "macOS", "X11"]


static func display_server_names_keys(server: String) -> bool:
	return server in KEY_LABEL_SERVERS


## A printable key's own character, else the US backtick.
static func speed_key_glyph(code: int) -> String:
	if code <= 32 or code >= int(KEY_SPECIAL):
		return "`"
	return String.chr(code)


## The keyboard bar, derived like the pad bar: it read a frozen "[L] … [R]" and went stale the day the
## shoulders moved to Q/W. Speed is the raw ` key (no action), so it stays written.
static func _keyboard_hint_text() -> String:
	if not InputProfileManager:
		return HINT_KEYBOARD_TEXT
	var defer: String = InputProfileManager.hint_for_action("battle_defer")
	var adv: String = InputProfileManager.hint_for_action("battle_advance")
	var auto: String = InputProfileManager.hint_for_action("battle_toggle_auto")
	var log_key: String = InputProfileManager.hint_for_action("battle_open_log")
	if defer == "" or adv == "" or auto == "" or log_key == "":
		return HINT_KEYBOARD_TEXT
	# F5, the backtick and the Y of Repeat are raw keycodes with no InputMap action (the handlers
	# check event.keycode directly) — literal, not derived, because there is nothing to derive.
	return "[%s] Defer  ·  [%s] Advance  ·  [%s] Speed  ·  [Y] Repeat  ·  [%s] Auto  ·  [F5] Rules  ·  [%s] Log" % [defer, adv, speed_key_label(), auto, log_key]


## Android TV with no pad: the remote has OK, Back and a d-pad, so Right queues the highlighted action (nothing else on it could).
static func remote_only() -> bool:
	return KeyLabel.remote_only()


## What a remote calls Advance in battle. Not a KeyLabel name: elsewhere battle_advance pages, and Right does not.
const REMOTE_ADVANCE := "Right"


## The bar while no menu is open. Back already takes the turn over from Auto, but the line named only the menu's buttons.
static func idle_hint_text() -> String:
	if remote_only() and BattleManager.player_party.any(func(m): return is_instance_valid(m) and AutobattleSystem.is_autobattle_enabled(m.combatant_name.to_lower().replace(" ", "_"))):
		return "[%s] Stop Auto and choose for yourself" % KeyLabel.first_key("ui_cancel", "Back")
	return hint_text()


static func hint_text() -> String:
	if remote_only():
		return "[%s] Choose  ·  [%s] Advance  ·  [%s] Undo" % [KeyLabel.first_key("ui_accept", "OK"), REMOTE_ADVANCE, KeyLabel.first_key("ui_cancel", "Back")]
	# NO PAD = KEYBOARD VOCABULARY. Measured 2026-09-11: with zero pads this returned
	# "Ⓨ Speed · [Select] Auto" — a pad glyph and a pad button, neither of which exists on a
	# keyboard. The real keys are ` and Tab. face_glyph_for_index falls back to the xbox family
	# rather than "?", so the HINT_DEFAULT_TEXT path never ran and the [X] literal was moot.
	if RealPads.touch_only():
		return ""  # the buttons on the screen say it themselves
	if RealPads.none():
		return _keyboard_hint_text()
	if not InputProfileManager:
		return HINT_DEFAULT_TEXT
	var speed: String = InputProfileManager.face_glyph_for_index(JOY_BUTTON_Y)
	if speed == "?":
		return HINT_DEFAULT_TEXT
	# The other FOUR are ACTIONS, so they follow the active profile: L/LB/L1, R/RB/R1,
	# Minus/Back/Share, Start/Plus/Options. "[Select]" is a button no Xbox, PlayStation or
	# Switch pad has. Rules reuses ui_menu — the same action Start/F5 already opens the editor
	# through in battle (struktured 2026-10-03: "Auto Rules is definitely a button").
	var defer: String = InputProfileManager.hint_for_action("battle_defer")
	var adv: String = InputProfileManager.hint_for_action("battle_advance")
	var auto: String = InputProfileManager.hint_for_action("battle_toggle_auto")
	var rules: String = InputProfileManager.hint_for_action("ui_menu")
	## The full battle log is an action (L3 on a pad, struktured 2026-10-04 "reuse L3"), derived like the others.
	var log_btn: String = InputProfileManager.hint_for_action("battle_open_log")
	if defer == "" or adv == "" or auto == "" or rules == "" or log_btn == "":
		return HINT_DEFAULT_TEXT
	return "%s Defer  ·  %s Advance  ·  %s Speed  ·  %s Repeat  ·  %s Auto  ·  %s Rules  ·  %s Log" % [
		defer, adv, speed, repeat_hint(), auto, rules, log_btn]

var _hint_label_cache: Label = null
var _hint_showing_reason: bool = false


## Selecting an unaffordable row used to fail SILENTLY — the row was already marked
## `disabled: not can_afford`, but nothing told the player why nothing happened.
## struktured 2026-08-22: "a wasted action because of insufficient resources - mp, ap, etc,
## should have a noise and/or text to indicate it". menu_error is the canonical key
## (cowir-sfx, 21 existing call sites, falls back to menu_cancel if the asset ever fails).
## disabled rows are skipped by the cursor. reject_reason rows stay landable: the player can move onto a full-HP ally and hear why confirm did nothing.
func _row_unavailable(item: Dictionary) -> bool:
	return _row_blocked(item) or str(item.get("reject_reason", "")) != ""


## A row the player cannot open or confirm yet: disabled, or MP-short and not yet forced (three presses).
func _row_blocked(item: Dictionary) -> bool:
	return bool(item.get("disabled", false)) or (bool(item.get("mp_short", false)) and not bool(item.get("force_armed", false)))


## FORCE an MP-short row (struktured 2026-11-07: "hit the button 3+ times to say 'screw you computer, I'm doing it
## anyhow'"). Confirm presses on the SAME row within FORCE_WINDOW_MS of each other count; moving the cursor resets.
## The third arms the row: its target rows carry `forced`, and it proceeds like any other row. Execution re-checks MP.
const FORCE_PRESSES := 3
const FORCE_WINDOW_MS := 1500
var _force_index := -1
var _force_count := 0
var _force_last_ms := 0


## Counts a press on an MP-short row; true when THIS press arms it.
func _press_toward_force(item: Dictionary) -> bool:
	if not bool(item.get("mp_short", false)) or bool(item.get("force_armed", false)):
		return false
	var now := Time.get_ticks_msec()
	if _force_index != selected_index or now - _force_last_ms > FORCE_WINDOW_MS:
		_force_count = 0
	_force_index = selected_index
	_force_last_ms = now
	_force_count += 1
	if _force_count < FORCE_PRESSES:
		return false
	_force_count = 0
	item["force_armed"] = true
	_mark_forced(item)
	SoundManager.play_ui("menu_force_queue")
	return true


func _mark_forced(item: Dictionary) -> void:
	if item.get("data", null) is Dictionary:
		item["data"]["forced"] = true
	for sub in item.get("submenu", []):
		if sub is Dictionary and sub.get("data", null) is Dictionary:
			sub["data"]["forced"] = true


func _reset_force() -> void:
	_force_index = -1
	_force_count = 0


func _reject_selection(item: Dictionary) -> void:
	SoundManager.play_ui("menu_error")
	var reason := _reject_text(item)
	var label := _find_hint_label()
	if label:
		label.text = reason
		_hint_showing_reason = true


## What a refused confirm says, so the hint and a test read the same words.
func _reject_text(item: Dictionary) -> String:
	var reason := "Can't use that right now"
	var custom := str(item.get("reject_reason", ""))
	if custom != "":
		reason = custom
	elif row_kind(item) == "hands_turn" and bool(item.get("disabled", false)):
		reason = HANDS_TURN_REASON
	elif bool(item.get("mp_short", false)):
		var left: int = FORCE_PRESSES - _force_count
		reason = "Not enough MP (%d needed): press %s more to force" % [int(item.get("cost", 0)), "once" if left == 1 else ("twice" if left == 2 else "%d times" % left)]
	elif item.has("cost") and not bool(item.get("cost_affordable", true)):
		reason = "Not enough MP (%d needed)" % int(item.get("cost", 0))
	elif item.has("ap_cost"):
		reason = "Not enough AP"
	return reason


## Restore the hint bar as soon as the player moves — no timer, so it cannot drift with
## Engine.time_scale the way a create_timer() restore would at 4x/8x battle speed.
func _restore_hint_after_reason() -> void:
	if not _hint_showing_reason:
		return
	_hint_showing_reason = false
	## Through _update_hint_bar, never hint_text() directly. hint_text() is the EMPTY-queue legend, so a
	## reason shown with actions queued restored to "Defer · Advance · Speed" and told the player they
	## had nothing queued. Rare while the only reason was "Not enough MP"; the normal path once a full
	## queue refuses Advance with "Queue full" (measured 2026-09-14: 5/5 queued, one move, empty legend).
	_update_hint_bar()


func _find_hint_label() -> Label:
	# Cached — the recursive find_child was a full-tree scan on every
	# queue mutation (reviewer note 2026-07-02).
	if _hint_label_cache != null and is_instance_valid(_hint_label_cache):
		return _hint_label_cache
	if not is_inside_tree():
		return null
	var bar = get_tree().root.find_child("InputHintBar", true, false)
	if bar == null:
		return null
	_hint_label_cache = bar.get_node_or_null("HintLabel")
	return _hint_label_cache


## Item 22 (user: "there should be a button to undo an advance with
## unwinding the menu") — the unwind EXISTED (B pops one queued action,
## L undoes-or-defers) but nothing surfaced it. While the queue is
## non-empty the battle hint bar swaps to queue context.
func _update_hint_bar() -> void:
	var label := _find_hint_label()
	if label == null:
		return
	var root = _get_root_menu()
	var n: int = root._queued_actions.size()
	var front: Win98Menu = root
	while front.submenu and is_instance_valid(front.submenu) and not front.submenu.is_queued_for_deletion():
		front = front.submenu
	if front._can_flip() and not RealPads.touch_only():
		label.text = "◀ ▶ One / All  ·  %s Choose  ·  %s Queue  ·  %s Back%s" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("battle_advance"),
			InputProfileManager.hint_for_action("ui_cancel"), "  ·  queued %d/%d" % [n, root._max_queue_size] if n > 0 else ""]
	elif n > 0:
		# struktured 2026-09-10: "if you OVER advanced and just want to commit your choices, there
		# should be one button to do that — otherwise you have to cancel and reselect, its awkward."
		# The button exists and is HOLD L. It was advertised nowhere, and the row that WAS advertised
		# — [A] Confirm — submits the queue PLUS the highlighted item, so reaching for it adds the
		# extra action he was trying not to take. Both are named now, and named for what they DO.
		# ⛔ WAS glyph_for_action + `if InputProfileManager:`. That guard tests whether the AUTOLOAD is
		# up, NOT whether a pad is connected — and the autoload is always up, so the "A"/"B" literals
		# never fired. With no pad, glyph_for_action falls back to the XBOX family, so a keyboard
		# player read "Ⓑ Add+Commit … tap L/Ⓐ Undo": two glyphs for a device they do not have, and
		# inverted besides, since ui_accept is the EAST face which xbox calls B.
		# hint_for_action names the pad's own button when there IS one and the KEY when there is not.
		var g_ok: String = InputProfileManager.hint_for_action("ui_accept")
		var g_no: String = InputProfileManager.hint_for_action("ui_cancel")
		# HOLD/tap use battle_defer — derived, since a bare letter names one input only; Xbox calls it
		# LB and PlayStation L1, so the bare letter was right on one family only.
		var g_l: String = InputProfileManager.hint_for_action("battle_defer")
		if remote_only() and root._queueing:
			label.text = "%s Add, or Send  ·  %s Undo  ·  queued %d/%d%s" % [g_ok, g_no, n, root._max_queue_size, " FULL" if n >= root._max_queue_size else ""]
		elif remote_only():
			label.text = "%s %s  ·  %s Undo  ·  queued %d/%d%s" % [g_ok, "Commit" if n >= root._max_queue_size else "Add+Commit", g_no, n, root._max_queue_size, " FULL" if n >= root._max_queue_size else ""]
		elif n >= root._max_queue_size:
			# FULL (work order 2026-09-14): Confirm now commits exactly the queue, so "Add" would be false.
			label.text = "%s Commit  ·  tap %s/%s Undo  ·  queued %d/%d FULL" % [g_ok, g_l, g_no, n, root._max_queue_size]
		else:
			label.text = "%s Add+Commit  ·  HOLD %s Commit  ·  tap %s/%s Undo  ·  queued %d/%d" % [g_ok, g_l, g_l, g_no, n, root._max_queue_size]
	elif root._queueing:
		label.text = "Pick an action: %s queues it  ·  %s Stop" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]
	else:
		label.text = hint_text()
	break_hint_between_entries(label)


## A hint bar too narrow for its line breaks between entries: at 200% it split "[F5]" from "Rules" across two lines.
## The line is cut where a " · " was, each line as full as fits; an entry wider than the bar is left to the label's own wrap.
static func break_hint_between_entries(label: Label) -> void:
	if label == null or label.autowrap_mode == TextServer.AUTOWRAP_OFF or label.custom_minimum_size.x <= 0.0:
		return
	unbreak_hint(label)
	var full: String = label.text
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	var room: float = label.custom_minimum_size.x
	var sep := RegEx.create_from_string("\\s+·\\s+")
	var found: Array = sep.search_all(full)
	if found.is_empty():
		return
	var lines: Array = []
	var line := ""
	var start := 0
	for i in found.size() + 1:
		var entry: String = full.substr(start, (found[i].get_start() if i < found.size() else full.length()) - start)
		var glue: String = "" if line == "" else found[i - 1].get_string()
		if line != "" and font.get_string_size(line + glue + entry, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			lines.append(line)
			line = entry
		else:
			line += glue + entry
		if i < found.size():
			start = found[i].get_end()
	lines.append(line)
	for l in lines:
		if font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			return
	label.text = "\n".join(PackedStringArray(lines))
	label.set_meta(&"hint_full", full)
	label.set_meta(&"hint_shown", label.text)


## Puts back the one-line text a break replaced, so a re-fit measures the whole line; a new text is left alone.
static func unbreak_hint(label: Label) -> void:
	if label != null and label.has_meta(&"hint_shown") and label.text == str(label.get_meta(&"hint_shown")):
		label.text = str(label.get_meta(&"hint_full", label.text))


func _update_ap_label() -> void:
	"""Update the AP display label showing current and pending cost"""
	_update_hint_bar()
	if not _ap_label or not is_instance_valid(_ap_label):
		return

	var root = _get_root_menu()
	var queued_count = root._queued_actions.size()

	## Full Bank (struktured 2026-09-10): at +4 the fifth queued action is FREE, so the preview has
	## to know that or it tells the player a lie — it read "+4→-1 [5]" for a turn that actually ends
	## at 0. A cost readout that overstates the cost suppresses the exact move the mechanic exists
	## to reward, and the player has no way to discover it is wrong.
	var full_bank: bool = _current_ap >= BattleManager.FULL_BANK_AP
	var billed: int = BattleManager.billed_ap(_current_ap, queued_count,
			BattleManager.billable_actions(root._queued_actions))

	if queued_count == 0:
		if full_bank:
			## Telegraph it BEFORE the first press — otherwise the fifth slot is a secret, and a
			## mechanic nobody knows about is worth as much as one that does not work.
			_ap_label.text = "%+d AP ★ FULL BANK" % _current_ap
			_ap_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
		else:
			# No actions queued, just show current AP
			_ap_label.text = "%+d AP" % _current_ap
			_ap_label.add_theme_color_override("font_color", Color.WHITE)
	else:
		# Show AP change preview: "+1→-2" (compact)
		var new_ap = _current_ap - billed
		var color = Color.YELLOW if new_ap >= 0 else Color.ORANGE_RED
		## Was `billed < queued_count`, a PROXY for the full bank, true only while the full bank was
		## the one reason to bill less. An unbilled defer is a second reason, so it showed a false star.
		if BattleManager.is_full_bank(_current_ap, queued_count):
			## The free action is the payoff — name it rather than just quietly costing less.
			color = Color(1.0, 0.85, 0.3)
			_ap_label.text = "%+d→%+d [%d] ★ 5th FREE" % [_current_ap, new_ap, queued_count]
		else:
			_ap_label.text = "%+d→%+d [%d]" % [_current_ap, new_ap, queued_count]
		_ap_label.add_theme_color_override("font_color", color)


func _step_selection(delta: int) -> void:
	"""Move selection by delta, skipping disabled rows (wraps around).

	Mirrors TitleScreen._move_selection skip-disabled behavior so the cursor
	never rests on an unselectable row (where A would do nothing, reading as a
	'stuck' cursor). If every item is disabled, selection is left unchanged.
	"""
	var n := menu_items.size()
	if n == 0:
		return
	var idx := selected_index
	for _i in range(n):
		idx = (idx + delta + n) % n
		if not menu_items[idx].get("disabled", false):
			selected_index = idx
			return
	# all items disabled: leave selected_index unchanged


## One navigation step plus its feedback. Extracted so a HELD direction repeats through
## the exact same path a keypress takes — a second implementation would drift.
func _nav_step(dir: int) -> void:
	_reset_force()
	_step_selection(dir)
	_play_move_sound()
	_update_selection()
	_auto_expand_submenu()


## Page jump for a menu that is already scrolling. Clamps: a page off the end lands on the last row, it does not wrap.
func _page_selection(dir: int) -> void:
	var n := menu_items.size()
	if n == 0 or dir == 0:
		return
	var idx := clampi(selected_index + dir * MenuPaging.PAGE_ROWS, 0, n - 1)
	if menu_items[idx].get("disabled", false):
		var walk := -1 if dir > 0 else 1
		var steps := 0
		while steps < n and menu_items[idx].get("disabled", false):
			var nxt := idx + walk
			if nxt < 0 or nxt >= n:
				return
			idx = nxt
			steps += 1
	if idx == selected_index:
		return
	selected_index = idx
	_play_move_sound()
	_update_selection()
	_auto_expand_submenu()


## Every reason this menu must not act on navigation, in ONE place. _input and the
## hold-to-repeat in _process both consult it: they were separate lists, and the repeat
## path silently bypassed four of the five guards the press path had.
func _nav_is_blocked(ignore_delay: bool = false) -> bool:
	# A closing/queued-free menu still receives _input until freed — bail so one press isn't handled twice (double Advance / menu overlap).
	if is_queued_for_deletion() or _is_closing:
		return true
	# A HIDDEN menu must not eat input either — boss dialogue hides the command menu and owns the A press (struktured 2026-08-15 spotlight-duel ambiguity).
	if not visible:
		return true
	# A tutorial hint is capturing input — don't double-fire. (`or is_input_handled()` was removed 2026-09-06: unreachable in production, it only suppressed synthetic-input tests.)
	if TutorialHint.is_any_active():
		return true
	# Wait for input delay to prevent accidental selection
	if not ignore_delay and not _can_accept_input:
		return true
	# If submenu is open, let it handle input instead
	if submenu and is_instance_valid(submenu):
		return true
	# Autobattle editor (inline or F5 CanvasLayer) — a sibling submenu that survived hide still has _input.
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("autobattle_grid_editor"):
			if is_instance_valid(n) and n.visible:
				return true
		# The full battle log is up: a press there must not move or confirm the menu behind it.
		if preload("res://src/battle/FullLogView.gd").is_open(get_tree()):
			return true
	return false


## A Defer pressed in the menu's 80ms open delay was LOST — measured, and this menu respawns for
## EVERY character's turn, so that is one deaf window per character per round. The delay exists to
## stop an accidental SELECTION (a confirm landing on a row that may not be drawn yet); Defer
## ignores the highlighted row entirely, so it is not that hazard. Only the delay is waived — every
## other reason _nav_is_blocked() gives still blocks, which is why it is re-asked with the delay
## ignored rather than its list restated here. Confirm and Advance stay blocked: both act ON the
## highlighted row, which is the thing that may not be drawn yet.
## 📌 The `_nav_is_blocked(true)` clause is a SECOND line of defence, measured unobservable today:
## drop it and a hidden, closing, submenu-owning or hint-blocked menu STILL refuses the defer,
## because each of those is enforced again downstream. Kept because it is free and it is the only
## guard that stays correct if a downstream check ever moves — not because a test can see it.
func _defer_survives_the_open_delay(event: InputEvent) -> bool:
	return battle_mode and not _can_accept_input and not event.is_echo() \
			and event.is_action_pressed("battle_defer") and not _nav_is_blocked(true)


func _input(event: InputEvent) -> void:
	"""Handle input for menu navigation"""
	if _nav_is_blocked() and not _defer_survives_the_open_delay(event):
		return

	# DON'T consume battle_toggle_auto - let it pass through to BattleScene
	if event.is_action_pressed("battle_toggle_auto"):
		return

	# The ability list's reading view: the zoom toggles, and while zoomed Confirm is inert and Back un-zooms (design 23190).
	if is_ability_list():
		if AbilityZoom.pressed(event):
			_toggle_zoom()
			get_viewport().set_input_as_handled()
			return
		if _zoomed and (event.is_action_pressed("ui_accept") or event.is_action_pressed("battle_advance")) and not event.is_echo():
			get_viewport().set_input_as_handled()
			return
		# On a TV remote Right may act on the row (Advance), so it is inert here too.
		if _zoomed and KeyLabel.remote_pressed(event, KEY_RIGHT):
			get_viewport().set_input_as_handled()
			return
		if _zoomed and event.is_action_pressed("ui_cancel") and not event.is_echo():
			_toggle_zoom()
			get_viewport().set_input_as_handled()
			return

	# Handle input actions (gamepad + keyboard unified) - only in battle mode
	if battle_mode:
		if event.is_action_pressed("battle_advance") and not event.is_echo():
			# R button / Shift+Enter: Queue action (Advance mode). Release-edge gated like defer.
			if Win98Menu._advance_axis_held:
				get_viewport().set_input_as_handled()
				return
			Win98Menu._advance_axis_held = true
			_handle_advance_input()
			get_viewport().set_input_as_handled()
			return

		if event.is_action_released("battle_advance"):
			Win98Menu._advance_axis_held = false

		# L button: Track press/release for hold-to-confirm
		if event.is_action_pressed("battle_defer") and not event.is_echo():
			# Release-edge gate: an L2 analog ramp emits a BURST of pressed events (no echo flag on axes) — only the first counts until a genuine release.
			if Win98Menu._defer_axis_held:
				get_viewport().set_input_as_handled()
				return
			Win98Menu._defer_axis_held = true
			var root = _get_root_menu()
			if root._queued_actions.size() == 0:
				# No queue — immediate defer, no timer needed
				_handle_defer_input()
				get_viewport().set_input_as_handled()
				return
			# Has queue — start hold timer for undo vs confirm
			root._l_button_pressed = true
			root._l_button_press_time = Time.get_ticks_msec() / 1000.0
			get_viewport().set_input_as_handled()
			return

		if event.is_action_released("battle_defer"):
			# L button released - check if it was a quick press
			Win98Menu._defer_axis_held = false
			var root = _get_root_menu()
			if root._l_button_pressed:
				root._l_button_pressed = false
				var hold_time = Time.get_ticks_msec() / 1000.0 - root._l_button_press_time
				if hold_time < L_HOLD_CONFIRM_TIME:
					# Quick press - do normal defer/undo behavior
					_handle_defer_input()
				# If hold_time >= L_HOLD_CONFIRM_TIME, it was already handled in _process
			get_viewport().set_input_as_handled()
			return

	# A scrolling shop list pages like every other long menu. Battle keeps L/R as Defer/Advance, and a menu that fits has nothing to page.
	if not battle_mode and _max_visible_rows > 0:
		var page := MenuPaging.page_delta(event)
		if page != 0:
			_page_selection(page)
			get_viewport().set_input_as_handled()
			return

	# Unified navigation via input actions (covers both keyboard and gamepad), through MenuNav:
	# ui_up/ui_down bind the left stick's Y axis and an axis carries no echo flag, so one push used
	# to step five rows — in the menu a player touches on every turn of every battle.
	var nav := MenuNav.step(event)
	## The wheel is an Up/Down step, behind the same gates a d-pad press passes; the battle lists took clicks but ignored it.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		nav = "ui_up" if event.button_index == MOUSE_BUTTON_WHEEL_UP else "ui_down"
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		var current_item = menu_items[selected_index] if selected_index >= 0 and selected_index < menu_items.size() else {}
		if _queue_is_full():
			_commit_queue_exactly()
		elif _row_unavailable(current_item) and (not current_item.has("submenu") or _row_blocked(current_item)) and not _press_toward_force(current_item):
			_reject_selection(current_item)
		elif current_item.has("submenu"):
			_play_expand_sound()
			if not submenu:
				_do_open_submenu(selected_index, current_item)
		elif _is_autobattle_row(current_item):
			# Don't act on press — _process decides tap (run auto) vs hold (open rules) on
			# release or threshold, whichever comes first.
			_begin_auto_hold(selected_index)
		else:
			_play_select_sound()
			_submit_actions()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		# Priority: close submenu first, then unadvance (undo one, battle mode only), then go back
		var root = _get_root_menu()
		if parent_menu:
			# We're in a submenu - close it and return to parent
			_play_move_sound()
			_cleanup_target_highlight()
			parent_menu.submenu = null
			queue_free()
		elif battle_mode and root._queued_actions.size() > 0:
			# At root with queue - undo ONE queued action (unadvance) - battle mode only
			_undo_last_action()
			# Also close any open submenu
			if submenu and is_instance_valid(submenu):
				submenu.queue_free()
				submenu = null
		elif is_root_menu and _queueing:
			_press_advance_row()
		elif is_root_menu and _can_go_back:
			# At root with no queue - go back to previous player
			_play_cancel_sound()
			go_back_requested.emit()
			force_close()
		elif is_root_menu and not battle_mode:
			# Non-battle root menu (shops, etc) - close on cancel
			_play_cancel_sound()
			force_close()
		elif is_root_menu:
			_refuse_go_back()
		get_viewport().set_input_as_handled()

	elif battle_mode and KeyLabel.remote_pressed(event, KEY_RIGHT):
		_handle_advance_input()
		get_viewport().set_input_as_handled()

	elif (nav == "ui_left" or nav == "ui_right") and _can_flip():
		_flip_one_and_all()
		get_viewport().set_input_as_handled()

	# Left confirms and Right goes back on a left-expanding menu, swapped if it expands right. Off unless opted in; the press is still consumed.
	elif nav == "ui_left" or nav == "ui_right":
		if _left_right_confirm_enabled() and nav == "ui_left":
			if expand_left:
				var current_item = menu_items[selected_index] if selected_index >= 0 and selected_index < menu_items.size() else {}
				if _queue_is_full():
					_commit_queue_exactly()
				elif _row_unavailable(current_item) and not current_item.has("submenu"):
					_reject_selection(current_item)
				elif current_item.has("submenu"):
					_play_expand_sound()
					if not submenu:
						_do_open_submenu(selected_index, current_item)
				elif _is_autobattle_row(current_item):
					_begin_auto_hold(selected_index)
				else:
					_play_select_sound()
					_submit_actions()
			elif parent_menu:
				_play_move_sound()
				_cleanup_target_highlight()
				parent_menu.submenu = null
				queue_free()
		elif _left_right_confirm_enabled() and nav == "ui_right":
			if expand_left:
				if parent_menu:
					_play_move_sound()
					_cleanup_target_highlight()
					parent_menu.submenu = null
					queue_free()
				elif is_root_menu:
					var root = _get_root_menu()
					if root._queued_actions.size() > 0:
						_undo_last_action()
						if submenu and is_instance_valid(submenu):
							submenu.queue_free()
							submenu = null
					elif _can_go_back:
						_play_cancel_sound()
						go_back_requested.emit()
						force_close()
					elif not battle_mode:
						_play_cancel_sound()
						force_close()
					else:
						_refuse_go_back()
			else:
				var current_item = menu_items[selected_index] if selected_index >= 0 and selected_index < menu_items.size() else {}
				if _queue_is_full():
					_commit_queue_exactly()
				elif _row_unavailable(current_item) and not current_item.has("submenu"):
					_reject_selection(current_item)
				elif current_item.has("submenu"):
					_play_expand_sound()
					if not submenu:
						_do_open_submenu(selected_index, current_item)
				else:
					_play_select_sound()
					_submit_actions()
		get_viewport().set_input_as_handled()

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and battle_mode:
		var aimed := _row_aimed_at(event.position)
		if aimed != -1:
			_on_item_pressed(aimed)
			get_viewport().set_input_as_handled()
			return

	# Root menus don't close on click outside
	if is_root_menu:
		return

	# Mouse click outside menu (only after delay to prevent stray clicks)
	if event is InputEventMouseButton and _can_close_on_click:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var local_pos = get_local_mouse_position()
			if not Rect2(Vector2.ZERO, size).has_point(local_pos):
				# Check submenus
				if submenu:
					var sub_local = submenu.get_local_mouse_position()
					if Rect2(Vector2.ZERO, submenu.size).has_point(sub_local):
						return
				# Click outside - close submenu only
				if parent_menu:
					queue_free()
