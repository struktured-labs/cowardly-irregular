extends Control

## AutogrindUI - Grid-based rule editor for autogrind sessions
## Mirrors AutobattleGridEditor: Rows = rules (OR), Columns = conditions (AND) + actions
## Win98-styled pixel borders, dark backgrounds, danger-themed color scheme

signal closed()
signal grind_requested(config: Dictionary)
signal grind_resume_requested()
signal grind_stop_requested()
signal tier_cycle_requested()

## Visual style (Win98 danger theme)
## Saved custom presets: every one is listed as [4]..[9] and loads by that key and by a ring row.
const MAX_CUSTOM_PRESETS := 6
const BG_COLOR = Color(0.03, 0.03, 0.08, 0.95)
const PANEL_COLOR = Color(0.08, 0.08, 0.12)
const BORDER_BRIGHT = Color(0.5, 0.4, 0.6)
const BORDER_SHADOW = Color(0.2, 0.15, 0.25)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const HEADER_COLOR = Color.YELLOW
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
const SELECTED_COLOR = Color(0.25, 0.2, 0.35)
const START_COLOR = Color(0.2, 0.5, 0.2)
const STOP_COLOR = Color(0.5, 0.2, 0.2)
const WARNING_COLOR = Color(1.0, 0.5, 0.0)
const DANGER_COLOR = Color(1.0, 0.2, 0.2)
const CONDITION_COLOR = Color(0.25, 0.2, 0.35)
const ACTION_COLOR = Color(0.2, 0.35, 0.25)
const CURSOR_COLOR = Color(1.0, 1.0, 0.3)

## Grid constants
const CELL_WIDTH = 120
const CELL_HEIGHT = 44
const CELL_PADDING = 12
const ROW_SPACING = 20
const CONNECTOR_WIDTH = 36
const MAX_CONDITIONS = 3
const MAX_ACTIONS = 2

## Condition types for autogrind rules
const CONDITION_TYPES = [
	## ⚠️ NO default_op / default_value HERE ANY MORE — AutogrindSystem.CONDITION_DEFAULTS owns them.
	## They were correct in this table and UNREACHABLE from AutogrindGridEditor, which therefore grew
	## its own and had six of nine wrong. A correct private copy is how the third consumer gets it
	## wrong; that is the second time today this lane has moved a fact for exactly that reason.
	{"id": "party_hp_avg", "label": "Party HP%", "has_value": true},
	{"id": "party_hp_min", "label": "Lowest HP%", "has_value": true},
	{"id": "party_mp_avg", "label": "Party MP%", "has_value": true},
	{"id": "alive_count", "label": "Alive", "has_value": true},
	{"id": "fallen_count", "label": "Fallen", "has_value": true},
	{"id": "member_dead", "label": "Any Dead", "has_value": false},
	{"id": "member_injured", "label": "New Injury", "has_value": false},
	{"id": "member_hp", "label": "Member HP%", "has_value": true},
	{"id": "member_mp", "label": "Member MP%", "has_value": true},
	{"id": "member_status", "label": "Member Status", "has_value": false},
	{"id": "battles_done", "label": "Battles", "has_value": true},
	{"id": "win_streak", "label": "Win Streak", "has_value": true},
	{"id": "corruption", "label": "Corruption", "has_value": true},
	{"id": "efficiency", "label": "Efficiency", "has_value": true},
	{"id": "time_elapsed", "label": "Minutes", "has_value": true},
	{"id": "inventory_items", "label": "Inv Items", "has_value": true},
	{"id": "ability_learned", "label": "New Ability", "has_value": false},
	{"id": "reached_level", "label": "Reached Lv", "has_value": true},
	{"id": "rare_item_found", "label": "Rare Drop", "has_value": false},
	{"id": "always", "label": "ALWAYS", "has_value": false},
]

## Action types for autogrind rules
const ACTION_TYPES = [
	{"id": "stop_grinding", "label": "Stop Grind"},
	{"id": "heal_party", "label": "Use Potions"},
	{"id": "member_ability", "label": "Member Casts"},
	{"id": "restore_mp", "label": "Use Ethers"},
	{"id": "flee_battle", "label": "Flee Next Battle"},
	{"id": "revive_fallen", "label": "Revive Fallen"},
	{"id": "switch_profile", "label": "Switch Profile", "has_target": true},
]

## Quick-start presets
const GRIND_PRESETS = {
	"casual": {
		"label": "Casual",
		"description": "Safe grind. Stops on death, injury, or 20 battles.",
		"rules": [
			{
				"conditions": [{"type": "party_hp_avg", "op": "<", "value": 40}],
				"actions": [{"type": "heal_party"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "member_dead", "op": "==", "value": 0}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "member_injured", "op": "==", "value": 0}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "battles_done", "op": ">=", "value": 20}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
		],
		"ludicrous": false,
		"permadeath": false,
		"auto_advance": false,
	},
	"standard": {
		"label": "Standard",
		"description": "Balanced grind. Heals HP+MP, stops on 2+ deaths or high corruption.",
		"rules": [
			{
				"conditions": [{"type": "party_hp_avg", "op": "<", "value": 30}],
				"actions": [{"type": "heal_party"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "party_mp_avg", "op": "<", "value": 20}],
				"actions": [{"type": "restore_mp"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "alive_count", "op": "<=", "value": 2}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "corruption", "op": ">=", "value": 3.0}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
		],
		"ludicrous": false,
		"permadeath": false,
		"auto_advance": true,
	},
	"hardcore": {
		"label": "Hardcore",
		"description": "Ludicrous speed. Only stops on party wipe or collapse.",
		"rules": [
			{
				"conditions": [{"type": "party_hp_avg", "op": "<", "value": 20}],
				"actions": [{"type": "heal_party"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "alive_count", "op": "<=", "value": 1}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
		],
		"ludicrous": true,
		"permadeath": false,
		"auto_advance": true,
	},
}

## State
var _is_grinding: bool = false

## Armed by the start branch before it suspends, disarmed by the stop branch. Three writers can
## lower _is_grinding inside that frame, and a THIRD toggle would re-raise it — so the flag alone
## cannot tell a live start from one the player already cancelled.
var _grind_start_pending: bool = false
var _party: Array = []
var _region_name: String = "Current Region"

## Rules (grid data)
var rules: Array = []  # Array of {conditions: [], actions: [], enabled: bool}
## Set by _load_rules: a console that never loaded its grid must not write that grid over a saved profile.
var _rules_loaded: bool = false

## Grid navigation
var cursor_row: int = 0
var cursor_col: int = 0
var is_editing: bool = false

## Stats (updated from AutogrindSystem signals)
var _battles_won: int = 0
var _total_exp: int = 0
var _efficiency: float = 1.0
var _corruption: float = 0.0

## ⛔ NO MIRROR FOR THE STAKE. This console is FREED on close and rebuilt on open (GameLoop:5477,
## :5543), so a console-side copy read false at every open while the system stayed armed.

## Ludicrous speed (headless resolver) toggle
var _ludicrous_speed_enabled: bool = false

## Auto-advance regions when cracked
var _auto_advance_enabled: bool = true

## Safety limits. AutogrindSystem has enforced these since it shipped and no src/ui/ file ever set
## one, so the five interrupt rules were configurable through start_autogrind's config dict and
## nowhere a player could reach. These four ride out in _get_grind_config; the system's existing
## merge applies them. corruption_limit is deliberately NOT here -- it gates system collapse, and
## letting a player raise it is a stakes ruling for struktured, not a config surface.
## Per-session like every other toggle in this console; none of the three above persist either.
const SAFETY_HP_LADDER: Array = [0.0, 10.0, 20.0, 30.0, 50.0]
## No "unlimited" rung: max_battles IS the safety net, so this dial moves it, never removes it.
## (0 would not mean off anyway -- the check is `battles_completed >= max_battles`, so 0 stops at once.)
const SAFETY_BATTLE_LADDER: Array = [25, 50, 100, 200, 500]
## ⛔ NO MIRROR VARS HERE. Four of them used to hold a second copy of interrupt_rules' shipped
## defaults and were never hydrated from the system, so after SaveSystem restored a saved limit the
## ring displayed it (the label reads live) while every WRITE still came off the stale copy.

## Custom presets persistence
const CUSTOM_PRESETS_PATH: String = "user://autogrind_presets.json"
var _custom_presets: Array = []  # Array of {name, rules, ludicrous, permadeath, auto_advance}

## UI nodes
var _grid_container: Control
var _cursor: Control
## The pad's delete is the autobattle editor's own index (one muscle memory); B never deletes here (cowir-main 21420/21426).
const DELETE_BUTTON := JOY_BUTTON_Y
## One level of undo: the whole rule list and cursor as they were before the last delete (cowir-main 21422).
var _undo_snapshot: Dictionary = {}
var _footer_label: Label = null
var _footer_bottom: float = 0.0
var _grid_scroll: float = 0.0
var _cell_width: float = 0.0
var _scrolling: bool = false
var _status_panel: Control
## The party rows the status panel holds, so a rebuild removes exactly these and nothing it happens to share a y band with.
var _party_rows: Array = []
var _battle_log: RichTextLabel
var _start_button: Control
var _monitor: AutogrindMonitor
var _permadeath_toggle_label: Label
var _ludicrous_toggle_label: Label
## Options ring — the pad's route to the 13 verbs that were keyboard-only
var _options_ring: Control = null
## Set when a pad connects/disconnects while the options ring is open; applied when the ring closes.
var _pad_change_pending: bool = false
## The permadeath confirmation. It was mouse-only: no input arm knew it existed, so a pad could not answer it.
var _permadeath_overlay: Control = null
var _permadeath_buttons: Array = []  # [YES, NO]
var _permadeath_focus: int = 1  # starts on NO: the stake is irreversible

## Region ID for CSI lookups (derived from _region_name)
var _region_id: String = ""


## "Any" vs a named member — the coarse/fine split must be visible on the cell, or two rules
## that read identically on screen behave differently.
func _member_label(condition: Dictionary) -> String:
	return AutogrindSystem.member_display_name(str(condition.get("member", "")))

func _ready() -> void:
	_load_custom_presets()
	call_deferred("_build_ui")
	## Every caption in this console is derived at BUILD time, so a pad arriving mid-session left a
	## keyboard-only strip on screen ("[+] START GRINDING" with a pad in hand) and unplugging left
	## pad names for a device that is gone. ControlsMenu already did this; no lane surface did.
	## Node-lifetime, not the autogrind-signal lifetime: the captions matter whenever this console
	## exists, not only while a grind is wired. Godot disconnects Input for us when we are freed.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	InputProfileManager.bindings_changed.connect(_on_bindings_changed)  # a rebind, a profile cycle, the Nintendo toggle: no pad event fires


## Both paths that make this console visible again end in _build_ui, so a pad that arrives while it
## is HIDDEN needs nothing — the next show re-derives.
## Same rebuild, same hidden-console skip and options-ring deferral as a pad change.
func _on_bindings_changed() -> void:
	_on_joy_connection_changed(-1, false)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	if not is_inside_tree() or not visible:
		return
	## ⛔ _build_ui frees EVERY child and the options ring IS one, so rebuilding under an open ring
	## would vanish it mid-selection. Defer instead; _close_options_ring applies it.
	if (_options_ring and is_instance_valid(_options_ring)) or _permadeath_open():
		_pad_change_pending = true
		return
	_build_ui()


func setup(party: Array, region_name: String = "") -> void:
	_party = party
	if region_name != "":
		_region_name = region_name
	# Derive region_id from display name (reverse of capitalize/replace in GameLoop)
	_region_id = _region_name.to_lower().replace(" ", "_")
	_load_rules()
	_connect_autogrind_signals()
	call_deferred("_build_ui")

	# Tutorial: first time opening autogrind menu
	TutorialHints.show(self, "autogrind_menu")
	# Tutorial: show resume hint only if the snapshot would actually load (cadence #11 — pre-fix a corrupted snapshot would show the hint AND the ghost RESUME button).
	if AutogrindSystem.is_snapshot_loadable():
		TutorialHints.show(self, "autogrind_resume")


func _load_rules() -> void:
	"""Load autogrind rules from AutogrindSystem (active profile)"""
	_rules_loaded = true
	var system_rules = AutogrindSystem.get_autogrind_rules()
	if system_rules.size() > 0:
		rules = system_rules.duplicate(true)
	elif rules.is_empty():
		# Fallback defaults if AutogrindSystem has no profiles yet
		rules = [
			{
				"conditions": [{"type": "party_hp_avg", "op": "<", "value": 30}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "member_dead"}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			},
			{
				"conditions": [{"type": "corruption", "op": ">=", "value": 4.5}],
				"actions": [{"type": "stop_grinding"}],
				"enabled": true
			}
		]


## ⛔ THE BASELINE IS NOT HERE. A per-instance counter started at 0 at every open, so each reopen
## re-announced every collapse of the session as newly missed. AutogrindSystem.collapses_announced
## outlives the console, which is the only thing that can.
var _pending_collapse_catchup: int = 0


func _connect_autogrind_signals() -> void:
	if AutogrindSystem.battle_completed.is_connected(_on_battle_completed):
		return
	AutogrindSystem.battle_completed.connect(_on_battle_completed)
	AutogrindSystem.efficiency_increased.connect(_on_efficiency_increased)
	AutogrindSystem.corruption_increased.connect(_on_corruption_increased)
	AutogrindSystem.interrupt_triggered.connect(_on_interrupt_triggered)
	AutogrindSystem.meta_boss_spawned.connect(_on_meta_boss_spawned)
	AutogrindSystem.system_collapse.connect(_on_system_collapse)
	## ⛔ THIS SAID "this UI is the ONLY listener for system_collapse" AND "announced itself to
	## nobody". BOTH WENT FALSE when test_the_collapse_announces_itself's fix added a GameLoop
	## listener — GameLoop._start_autogrind connects it and NEVER disconnects, and
	## _on_autogrind_system_collapse toasts "SYSTEM COLLAPSE #N" on its own CanvasLayer, ungated by
	## console visibility. A collapse with the console shut IS announced.
	##
	## The catch-up below is still right, for a different reason than the one written here: the two
	## are DIFFERENT SURFACES. GameLoop's is a transient toast on the screen the player watches; this
	## is the durable console record, and its message says "while this console was closed", which
	## stays true. Closing the console still disconnects this handler in _disconnect_autogrind_signals,
	## catch-up the console's own log would have a hole. Pinned by an arm in
	## test_autogrind_a_collapse_is_announced_once_regression so the pair cannot be tidied into one.
	var seen_now: int = AutogrindSystem.collapse_count
	if seen_now > AutogrindSystem.collapses_announced:
		_pending_collapse_catchup = seen_now - AutogrindSystem.collapses_announced
		AutogrindSystem.collapses_announced = seen_now


## Deferred on purpose: _connect_autogrind_signals runs BEFORE _build_ui, and _log_message
## silently no-ops while _battle_log does not exist — logging here would compute the catch-up and
## throw it away, which is the defect this whole message exists to fix.
func _flush_collapse_catchup() -> void:
	if _pending_collapse_catchup <= 0:
		return
	var n: int = _pending_collapse_catchup
	_pending_collapse_catchup = 0
	_log_message("[color=%s]=== %d SYSTEM COLLAPSE%s happened while this console was closed (total: %d) ===[/color]" % [
		AccessibilityPalette.penalty_bbcode(), n, "" if n == 1 else "S", AutogrindSystem.collapse_count])


func _disconnect_autogrind_signals() -> void:
	if AutogrindSystem.battle_completed.is_connected(_on_battle_completed):
		AutogrindSystem.battle_completed.disconnect(_on_battle_completed)
	if AutogrindSystem.efficiency_increased.is_connected(_on_efficiency_increased):
		AutogrindSystem.efficiency_increased.disconnect(_on_efficiency_increased)
	if AutogrindSystem.corruption_increased.is_connected(_on_corruption_increased):
		AutogrindSystem.corruption_increased.disconnect(_on_corruption_increased)
	if AutogrindSystem.interrupt_triggered.is_connected(_on_interrupt_triggered):
		AutogrindSystem.interrupt_triggered.disconnect(_on_interrupt_triggered)
	if AutogrindSystem.meta_boss_spawned.is_connected(_on_meta_boss_spawned):
		AutogrindSystem.meta_boss_spawned.disconnect(_on_meta_boss_spawned)
	if AutogrindSystem.system_collapse.is_connected(_on_system_collapse):
		AutogrindSystem.system_collapse.disconnect(_on_system_collapse)


func _build_ui() -> void:
	"""Build the full UI"""
	for child in get_children():
		child.name = "Freed%d" % child.get_instance_id()
		child.queue_free()

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0 or vp_size.y == 0:
		vp_size = Vector2(1280, 720)

	# Background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Mouse: right-click to close
	MenuMouseHelper.add_right_click_cancel(bg, _close_ui)

	# Header
	_build_header(vp_size)

	# Main content area split: Grid (left) + Status (right)
	# Content starts below the header, which is as tall as its own text.
	# Reserve the footer from its measured toggle + hint height, never a scaled 104 that
	# starves the grid at 2.0x (rows were 296px in a 256px viewport).
	var content_y: float = 16.0 + _header_h()
	var content_h: float = vp_size.y - content_y - _footer_reserve(vp_size)
	var grid_width = vp_size.x * 0.65
	var status_width = vp_size.x * 0.35 - 24

	# Grid panel (left)
	var grid_panel = _build_grid_panel(Vector2(grid_width, content_h))
	grid_panel.name = "RulesPanel"
	grid_panel.position = Vector2(8, content_y)
	add_child(grid_panel)

	# Status panel (right)
	_status_panel = _build_status_panel(Vector2(status_width, content_h))
	_status_panel.name = "StatusPanel"
	_status_panel.position = Vector2(grid_width + 16, content_y)
	add_child(_status_panel)

	# Footer
	_build_footer(vp_size)

	_update_cursor()
	_flush_collapse_catchup()



## Drawn height of a 14px console line, never shorter than the authored 20px row.
func _party_row_h() -> float:
	var px: int = TextScale.scaled(14)
	var f: Font = UiFont.display()
	var h: float = f.get_height(px) if f else _grew(20)
	return maxf(_grew(20), h)


func _header_stat_width(font: Font, px: int, text: String, reserve: String) -> float:
	if font == null:
		return maxf(float(text.length()), float(reserve.length())) * 8.0
	return maxf(
		font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
		font.get_string_size(reserve, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)


## The header band holds one line: its own text plus 8 px a side, never under the 40 px it was at 100% (a scaled 80 took row 2 off the grid at 200%).
func _header_h() -> float:
	return maxf(40.0, _header_line_h() + 16.0)


## The taller of the stats' face and the title's theme face, so neither line leaves the band.
func _header_line_h() -> float:
	var px: int = TextScale.scaled(14)
	var h := float(px)
	for f in [UiFont.display(), _label_face()]:
		if f is Font:
			h = maxf(h, (f as Font).get_height(px))
	return h


## Where the header's text starts: centred in the band, but no lower than it sat at 100%.
func _header_text_y() -> float:
	return minf(_grew(16), 8.0 + (_header_h() - _header_line_h()) / 2.0)


func _build_header(vp_size: Vector2) -> void:
	"""Build header with title and stats"""
	var header_bg = ColorRect.new()
	header_bg.color = PANEL_COLOR
	header_bg.name = "Header"
	header_bg.position = Vector2(8, 8)
	header_bg.size = Vector2(vp_size.x - 16, _header_h())
	add_child(header_bg)
	_add_pixel_border(header_bg, header_bg.size)

	var title = Label.new()
	title.text = "AUTOGRIND RULES - %s" % _region_name
	title.position = Vector2(16, _header_text_y())
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", HEADER_COLOR)
	add_child(title)

	# Stats — columns measured from the pixel face, not a fixed 80px step the
	# 14px Cowir Pixel line outgrows ("Eff: 1.0x" is 82px and ran into Corr).
	var stat_px: int = TextScale.scaled(14)
	var stat_font: Font = UiFont.display()
	var stat_gap: float = maxf(8.0, _grew(8))
	var eff_text := "Eff: %.1fx" % _efficiency
	var corr_text := "Corr: %.1f" % _corruption
	var battles_text := "Battles: %d" % _battles_won
	var eff_w: float = _header_stat_width(stat_font, stat_px, eff_text, "Eff: 99.9x")
	var corr_w: float = _header_stat_width(stat_font, stat_px, corr_text, "Corr: 9.9")
	var battles_w: float = _header_stat_width(stat_font, stat_px, battles_text, "Battles: 9999")
	var stats_x: float = vp_size.x - 24.0 - (eff_w + stat_gap + corr_w + stat_gap + battles_w)
	var stat_y: float = _header_text_y()
	var stat_h: float = float(stat_font.get_height(stat_px)) if stat_font else _grew(24)

	var eff_label = Label.new()
	if stat_font:
		eff_label.add_theme_font_override("font", stat_font)
	eff_label.add_theme_font_size_override("font_size", stat_px)
	eff_label.add_theme_color_override("font_color", Color.LIME)
	eff_label.text = eff_text
	eff_label.position = Vector2(stats_x, stat_y)
	eff_label.custom_minimum_size = Vector2(eff_w, stat_h)
	eff_label.size = Vector2(eff_w, stat_h)
	eff_label.clip_text = true
	add_child(eff_label)

	var corr_label = Label.new()
	if stat_font:
		corr_label.add_theme_font_override("font", stat_font)
	corr_label.add_theme_font_size_override("font_size", stat_px)
	corr_label.add_theme_color_override("font_color", _get_corruption_color(_corruption))
	corr_label.text = corr_text
	corr_label.position = Vector2(stats_x + eff_w + stat_gap, stat_y)
	corr_label.custom_minimum_size = Vector2(corr_w, stat_h)
	corr_label.size = Vector2(corr_w, stat_h)
	corr_label.clip_text = true
	add_child(corr_label)

	var battles_label = Label.new()
	if stat_font:
		battles_label.add_theme_font_override("font", stat_font)
	battles_label.add_theme_font_size_override("font_size", stat_px)
	battles_label.add_theme_color_override("font_color", TEXT_COLOR)
	battles_label.text = battles_text
	battles_label.position = Vector2(stats_x + eff_w + stat_gap + corr_w + stat_gap, stat_y)
	battles_label.custom_minimum_size = Vector2(battles_w, stat_h)
	battles_label.size = Vector2(battles_w, stat_h)
	battles_label.clip_text = true
	add_child(battles_label)

	# Remeasure after the labels are in the tree: a pre-tree override can still
	# leave content-minimum at the theme's 14px (82px for "Eff: 1.0x") while we
	# packed from a 0.8x 11px width, which lands the columns on top of each other.
	var live_font: Font = eff_label.get_theme_font("font")
	var live_px: int = eff_label.get_theme_font_size("font_size")
	if live_font:
		eff_w = _header_stat_width(live_font, live_px, eff_text, "Eff: 99.9x")
		corr_w = _header_stat_width(live_font, live_px, corr_text, "Corr: 9.9")
		battles_w = _header_stat_width(live_font, live_px, battles_text, "Battles: 9999")
		stat_h = float(live_font.get_height(live_px))
	stats_x = vp_size.x - 24.0 - (eff_w + stat_gap + corr_w + stat_gap + battles_w)
	eff_label.position = Vector2(stats_x, stat_y)
	eff_label.custom_minimum_size = Vector2(eff_w, stat_h)
	eff_label.size = Vector2(eff_w, stat_h)
	corr_label.position = Vector2(stats_x + eff_w + stat_gap, stat_y)
	corr_label.custom_minimum_size = Vector2(corr_w, stat_h)
	corr_label.size = Vector2(corr_w, stat_h)
	battles_label.position = Vector2(stats_x + eff_w + stat_gap + corr_w + stat_gap, stat_y)
	battles_label.custom_minimum_size = Vector2(battles_w, stat_h)
	battles_label.size = Vector2(battles_w, stat_h)


func _build_grid_panel(panel_size: Vector2) -> Control:
	"""Build the rules grid panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_pixel_border(panel, panel_size)

	var title = Label.new()
	title.name = "GridTitle"
	title.text = "INTERRUPT RULES (OR)"
	title.position = Vector2(8, _grew(4))
	title.clip_text = true
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", HEADER_COLOR)
	panel.add_child(title)
	var title_sz := Vector2(panel_size.x - 16, _title_line_h())
	title.custom_minimum_size = title_sz
	title.size = title_sz
	# A Label in the tree can inflate its height to the unclipped minimum after the first
	# frame; pin it again so the overlap audit does not see a 77px title over the cursor.
	title.reset_size()
	title.size = title_sz
	title.call_deferred("set_size", title_sz)

	# Grid container
	var start_h := _start_btn_h()
	_grid_container = Control.new()
	_grid_container.name = "Grid"
	_grid_container.position = Vector2(8, _grid_top())
	_grid_container.size = Vector2(panel_size.x - 16, maxf(40.0, panel_size.y - _grid_top() - start_h - _grew(12)))
	_grid_container.clip_contents = true
	panel.add_child(_grid_container)

	# Cursor
	_cursor = Control.new()
	_cursor.name = "Cursor"
	_cursor.z_index = 10
	panel.add_child(_cursor)

	# Resume button (only if snapshot exists, is loadable, and not grinding — cadence #11).
	if not _is_grinding and AutogrindSystem.is_snapshot_loadable():
		var resume_btn = _create_resume_button(panel_size)
		resume_btn.name = "ResumeButton"
		resume_btn.position = Vector2(8, panel_size.y - _grew(82))
		panel.add_child(resume_btn)

	# Start/Stop button at bottom
	_start_button = _create_start_stop_button(panel_size)
	_start_button.name = "StartButton"
	_start_button.position = Vector2(8, panel_size.y - start_h - 4.0)
	panel.add_child(_start_button)

	# Populate grid
	_refresh_grid()

	return panel


func _create_start_stop_button(panel_size: Vector2) -> Control:
	"""Create start/stop grind button"""
	var btn = Control.new()
	btn.size = Vector2(panel_size.x - 16, _start_btn_h())
	btn.set_meta("cell_type", "start_stop")
	btn.set_meta("row", -1)
	btn.set_meta("index", -1)

	var bg = ColorRect.new()
	bg.color = STOP_COLOR if _is_grinding else START_COLOR
	bg.size = btn.size
	btn.add_child(bg)

	_add_pixel_border(btn, btn.size)

	var label = Label.new()
	var toggle_token: String = _toggle_token()
	if _is_grinding:
		label.text = "%s STOP GRINDING" % toggle_token
	else:
		label.text = "%s START GRINDING" % toggle_token
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(2, _grew(8))
	label.size = Vector2(btn.size.x - 4, 0)
	btn.add_child(label)

	# Mouse: click to toggle grinding
	MenuMouseHelper.make_clickable(btn, 0, btn.size.x, btn.size.y,
		func() -> void: _toggle_grinding(),
		func() -> void: pass)

	return btn


func _create_resume_button(panel_size: Vector2) -> Control:
	"""Create resume button for saved grind sessions."""
	var btn = Control.new()
	btn.size = Vector2(panel_size.x - 16, _grew(32))

	var bg = ColorRect.new()
	bg.color = Color(0.15, 0.3, 0.5)
	bg.size = btn.size
	btn.add_child(bg)

	_add_pixel_border(btn, btn.size)

	var snapshot = AutogrindSystem.load_grind_snapshot()
	var sys_data = snapshot.get("system", {})
	var battles = sys_data.get("battles_completed", 0)
	var exp = sys_data.get("total_exp_gained", 0)

	var label = Label.new()
	label.text = "RESUME (%d battles, %d EXP)" % [battles, exp]
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(2, _grew(6))
	label.size = Vector2(btn.size.x - 4, 0)
	btn.add_child(label)

	MenuMouseHelper.make_clickable(btn, 0, btn.size.x, btn.size.y,
		func() -> void:
			_request_resume(),
		func() -> void: pass)

	return btn


func _build_status_panel(panel_size: Vector2) -> Control:
	"""Build status and log panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_pixel_border(panel, panel_size)

	var title = Label.new()
	title.text = "SESSION STATUS"
	title.position = Vector2(8, _grew(4))
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", HEADER_COLOR)
	panel.add_child(title)

	# Party status
	# Tick 269: strict-5 party — was capped at 4, silently truncating
	# the 5th member from the autogrind status panel. Same bug class
	# as tick 268's SaveScreen fix.
	var y = _grew(28)
	_party_rows.clear()
	for i in range(min(_party.size(), 5)):
		var member = _party[i]
		if member is Combatant:
			var row = _create_party_status_row(member, panel_size.x - 16)
			row.name = "PartyRow%d" % i
			row.position = Vector2(8, y)
			panel.add_child(row)
			_party_rows.append(row)
			y += _party_row_h()

	# Custom presets
	if _custom_presets.size() > 0:
		y += _grew(4)
		var presets_label = Label.new()
		presets_label.text = "SAVED PRESETS"
		presets_label.position = Vector2(8, y)
		presets_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		presets_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(presets_label)
		y += _grew(14)

		for i in range(_custom_presets.size()):
			var preset = _custom_presets[i]
			var p_label = Label.new()
			var rule_count = preset.get("rules", []).size()
			var flags = ""
			if preset.get("ludicrous", false):
				flags += " LDC"
			if preset.get("permadeath", false):
				flags += " PD"
			p_label.text = "[%d] %s (%dr%s)" % [i + 4, preset.get("name", "?"), rule_count, flags]
			p_label.position = Vector2(12, y)
			p_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			p_label.add_theme_color_override("font_color", Color(0.5, 0.8, 1.0))
			panel.add_child(p_label)
			y += _grew(12)

	# Session history (last 5 sessions)
	var history = AutogrindSystem.get_session_history()
	if history.size() > 0:
		y += _grew(4)
		var hist_label = Label.new()
		hist_label.text = "RECENT SESSIONS"
		hist_label.position = Vector2(8, y)
		hist_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		hist_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(hist_label)
		y += _grew(14)

		var show_count = min(history.size(), 5)
		for i in range(show_count):
			var entry = history[history.size() - show_count + i]
			var dur_min = int(entry.get("duration_sec", 0)) / 60
			var dur_sec = int(entry.get("duration_sec", 0)) % 60
			var line_text = "%s  %db  %dxp  %d:%02d  %s" % [
				_session_when(entry),
				entry.get("battles", 0),
				entry.get("total_exp", 0),
				dur_min, dur_sec,
				entry.get("reason", "?"),
			]
			var line = Label.new()
			line.text = _fit_session_row(line_text, _session_row_width(panel_size))
			line.position = Vector2(12, y)
			line.add_theme_font_size_override("font_size", TextScale.scaled(14))
			line.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
			panel.add_child(line)
			y += _grew(12)

	# Battle log
	y += _grew(8)
	var log_label = Label.new()
	log_label.text = "BATTLE LOG"
	log_label.position = Vector2(8, y)
	log_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	log_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(log_label)
	y += _grew(16)

	_battle_log = RichTextLabel.new()
	_battle_log.bbcode_enabled = true
	_battle_log.scroll_following = true
	_battle_log.position = Vector2(4, y)
	_battle_log.size = Vector2(panel_size.x - 8, max(_grew(40), panel_size.y - y - 8))
	_battle_log.add_theme_font_size_override("normal_font_size", TextScale.scaled(14))
	_battle_log.add_theme_color_override("default_color", TEXT_COLOR)
	panel.add_child(_battle_log)
	if not _battle_log_lines.is_empty():
		_battle_log.text = "\n".join(_battle_log_lines) + "\n"

	return panel


func _create_party_status_row(member: Combatant, width: float) -> Control:
	"""Create a party member status row"""
	var row = Control.new()
	row.clip_contents = true
	row.size = Vector2(width, _party_row_h())

	var px: int = TextScale.scaled(14)
	var face: Font = UiFont.display()
	var name_lbl = Label.new()
	name_lbl.text = member.combatant_name
	name_lbl.position = Vector2(0, 0)
	if face:
		name_lbl.add_theme_font_override("font", face)
	name_lbl.add_theme_font_size_override("font_size", px)
	name_lbl.add_theme_color_override("font_color", TEXT_COLOR if member.is_alive else DANGER_COLOR)
	row.add_child(name_lbl)

	var hp_pct = member.get_hp_percentage() / 100.0
	var name_w: float = face.get_string_size(member.combatant_name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if face else float(str(member.combatant_name).length()) * 8.0
	var hp_w: float = face.get_string_size("%d/%d" % [member.current_hp, member.max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if face else 48.0
	var gap: float = maxf(4.0, _grew(4))
	# Park the bar after the measured name. Shrink the bar, not the letters, when
	# the row is tight; a Label's size snaps back to its unwrapped minimum unless
	# it is assigned deferred (same trap as the rule cells).
	var bar_x: float = name_w + gap
	var bar_w: float = _grew(60)
	if bar_x + bar_w + gap + hp_w > width:
		bar_w = maxf(8.0, width - bar_x - gap - hp_w)
	if bar_x + bar_w + gap + hp_w > width:
		bar_x = maxf(8.0, width - bar_w - gap - hp_w)
	var name_sz := Vector2(maxf(8.0, bar_x - gap), row.size.y)
	name_lbl.clip_text = true
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_lbl.custom_minimum_size = Vector2(1, 1)
	name_lbl.size = name_sz
	name_lbl.set_deferred("custom_minimum_size", name_sz)
	name_lbl.set_deferred("size", name_sz)

	var hp_bg = ColorRect.new()
	hp_bg.color = Color(0.1, 0.1, 0.1)
	hp_bg.position = Vector2(bar_x, _grew(4))
	hp_bg.size = Vector2(bar_w, _grew(8))
	row.add_child(hp_bg)

	var hp_fill = ColorRect.new()
	hp_fill.color = Color.LIME if hp_pct > 0.5 else (Color.YELLOW if hp_pct > 0.25 else Color.RED)
	hp_fill.position = Vector2(bar_x, _grew(4))
	hp_fill.size = Vector2(bar_w * hp_pct, _grew(8))
	row.add_child(hp_fill)

	var hp_text = Label.new()
	hp_text.text = "%d/%d" % [member.current_hp, member.max_hp]
	hp_text.position = Vector2(bar_x + bar_w + gap, 0)
	if face:
		hp_text.add_theme_font_override("font", face)
	hp_text.add_theme_font_size_override("font_size", px)
	hp_text.add_theme_color_override("font_color", DISABLED_COLOR)
	hp_text.size = Vector2(hp_w, row.size.y)
	hp_text.clip_text = true
	row.add_child(hp_text)

	return row


## The strip's text changes with the cursor (Delete / Operator / Undo), so its line count can too; it is re-anchored by its own height every time.
func _anchor_footer() -> void:
	if _footer_label == null or not is_instance_valid(_footer_label):
		return
	var strip_h := float(_footer_label.get_line_count() * _footer_label.get_line_height())
	_footer_label.position = Vector2(8, _footer_bottom - max(_grew(24), strip_h + 4.0))


func _build_footer(vp_size: Vector2) -> void:
	"""Build footer with controls help, ludicrous speed toggle, and permadeath staking toggle"""
	var footer = Label.new()
	_footer_label = footer
	footer.text = _hint_strip_text()
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	var tog_px: int = _toggle_px()
	var plan := _footer_plan(vp_size)
	var tog_w: float = plan["tog_w"]
	var tog_pad := _grew(6)
	var tog_h: float = plan["tog_h"]
	# One line at 1.0x, three at 2.0x: anchor the strip by its own height or it leaves the screen.
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(footer)
	footer.size = Vector2(float(plan["strip_w"]), 0.0)
	_footer_bottom = float(plan["bottom"])
	_anchor_footer()

	# Ludicrous speed toggle button
	var ls_btn := Control.new()
	ls_btn.name = "LudicrousToggle"
	ls_btn.size = Vector2(tog_w, tog_h)
	ls_btn.position = Vector2(vp_size.x - (tog_w * 2.0 + 20.0), vp_size.y - tog_h - 4.0)

	var ls_bg := ColorRect.new()
	ls_bg.size = ls_btn.size
	ls_bg.color = Color(0.6, 0.2, 0.8) if _ludicrous_speed_enabled else Color(0.1, 0.08, 0.15)
	ls_btn.add_child(ls_bg)

	_add_pixel_border(ls_btn, ls_btn.size)

	_ludicrous_toggle_label = Label.new()
	_ludicrous_toggle_label.text = _ludicrous_caption(_ludicrous_speed_enabled)
	_ludicrous_toggle_label.position = Vector2(_grew(8), tog_pad)
	_ludicrous_toggle_label.add_theme_font_size_override("font_size", tog_px)
	_ludicrous_toggle_label.add_theme_color_override(
		"font_color",
		Color.WHITE if _ludicrous_speed_enabled else DISABLED_COLOR
	)
	ls_btn.add_child(_ludicrous_toggle_label)

	MenuMouseHelper.make_clickable(ls_btn, 0, ls_btn.size.x, ls_btn.size.y,
		func() -> void: _toggle_ludicrous_speed(),
		func() -> void: pass)
	add_child(ls_btn)

	# Permadeath staking toggle button
	var pd_btn := Control.new()
	pd_btn.name = "PermadeathToggle"
	pd_btn.size = Vector2(tog_w, tog_h)
	pd_btn.position = Vector2(vp_size.x - (tog_w + 8.0), vp_size.y - tog_h - 4.0)

	var pd_bg := ColorRect.new()
	pd_bg.size = pd_btn.size
	pd_bg.color = DANGER_COLOR if _staking_on() else Color(0.15, 0.1, 0.1)
	pd_btn.add_child(pd_bg)

	_add_pixel_border(pd_btn, pd_btn.size)

	_permadeath_toggle_label = Label.new()
	_permadeath_toggle_label.text = _permadeath_caption(_staking_on())
	_permadeath_toggle_label.position = Vector2(_grew(8), tog_pad)
	_permadeath_toggle_label.add_theme_font_size_override("font_size", tog_px)
	_permadeath_toggle_label.add_theme_color_override(
		"font_color",
		Color.WHITE if _staking_on() else DISABLED_COLOR
	)
	pd_btn.add_child(_permadeath_toggle_label)

	MenuMouseHelper.make_clickable(pd_btn, 0, pd_btn.size.x, pd_btn.size.y,
		func() -> void: _toggle_permadeath_staking(),
		func() -> void: pass)
	add_child(pd_btn)


func _refresh_grid() -> void:
	"""Rebuild the visual grid from rules data"""
	if _grid_container == null:
		return  # not built yet (_ready has not run); the rules are drawn when it does
	for child in _grid_container.get_children():
		child.name = "Freed%d" % child.get_instance_id()
		child.queue_free()

	_cell_width = 0.0
	_cell_width = _measure_cell_w()
	var row_h := _grid_row_height()
	var y_offset: float = -_grid_scroll
	for row_idx in range(rules.size()):
		var rule = rules[row_idx]
		_draw_rule_row(row_idx, rule, y_offset, row_h)
		y_offset += row_h + _row_spacing()

		# OR connector between rows
		if row_idx < rules.size() - 1:
			_draw_or_connector(y_offset - _row_spacing() / 2.0, row_idx)

	# Add new rule hint [++]
	var add_btn = _create_add_rule_button(rules.size(), row_h)
	add_btn.name = "AddRule"
	add_btn.position = Vector2(0, y_offset)
	_grid_container.add_child(add_btn)

	_update_cursor()


## A text size GROWS a box and must never shrink one below the authored layout: at 0.8x the glyphs do
## not shrink in proportion, so a scaled-down box clipped text the shipped layout fits (measured:
## "[+ Add Rule]" was 93px of label in an 80px box).
func _grew(base: int) -> float:
	return float(max(base, TextScale.scaled(base)))


## Gap between rule rows: the OR badge and the 3px cursor ring must both fit, plus a pixel of air.
func _row_spacing() -> float:
	return maxf(_grew(ROW_SPACING), 3.0 + _or_badge_h() + 1.0)


func _or_badge_h() -> float:
	var f: Font = _label_face()
	var line: float = 0.0 if f == null else f.get_height(TextScale.scaled(14))
	return maxf(_grew(20), line + 4.0)


func _or_badge_w() -> float:
	return maxf(_grew(28), _text_width_in_tree("OR", TextScale.scaled(14)) + 8.0)


func _hint_cell_w(text: String) -> float:
	return maxf(CELL_WIDTH / 2.0, _text_width_in_tree(text, TextScale.scaled(14)) + 8.0)


func _start_btn_h() -> float:
	var f: Font = _label_face()
	var line: float = 0.0 if f == null else f.get_height(TextScale.scaled(14))
	return maxf(_grew(36), line + 2.0 * _grew(8))


func _title_line_h() -> float:
	var f: Font = _label_face()
	var line: float = 0.0 if f == null else f.get_height(TextScale.scaled(14))
	return maxf(_grew(20), line)


func _grid_top() -> float:
	return maxf(_grew(28), _grew(4) + _title_line_h() + 4.0)


## Footer toggles plus the hint strip, measured from the face, not a scaled 104.
func _footer_reserve(vp_size: Vector2) -> float:
	return float(_footer_plan(vp_size)["reserve"])


func _toggle_px() -> int:
	return TextScale.scaled(14)


## Each toggle is as wide as its own widest caption ("OFF") in the face: 200 held 304 px of PERMADEATH at 1.25x.
func _toggle_w() -> float:
	return maxf(_grew(200), maxf(_text_width_in_tree(_ludicrous_caption(false), _toggle_px()),
		_text_width_in_tree(_permadeath_caption(false), _toggle_px())) + 2.0 * _grew(8))


func _toggle_h() -> float:
	var f: Font = UiFont.display()
	var tog_line: float = f.get_height(_toggle_px()) if f else float(_toggle_px())
	return maxf(_grew(28), tog_line + 2.0 * _grew(6))


## The strip's tallest wording (Delete / Operator / Undo / none) at width w, measured as _anchor_footer measures it.
func _strip_height_at(probe: Label, w: float) -> float:
	probe.size = Vector2(w, 0.0)
	var h := 0.0
	for word in ["Delete", "Operator", "Undo", ""]:
		probe.text = _hint_strip_text("", word)
		h = maxf(h, float(probe.get_line_count() * probe.get_line_height()))
	return h


## Beside the toggles while that is shorter, else a full-width row above them: at 200% the side column was 268 px and 9 lines tall, over the grid.
func _footer_plan(vp_size: Vector2) -> Dictionary:
	var tog_w := _toggle_w()
	var tog_h := _toggle_h()
	var f: Font = UiFont.display()
	var tog_line: float = f.get_height(_toggle_px()) if f else float(_toggle_px())
	var side_w := vp_size.x - 16.0 - (tog_w * 2.0 + 20.0)
	var full_w := vp_size.x - 16.0
	var floor_reserve := tog_h + 8.0 + maxf(_grew(24), tog_line + 4.0)
	var plan := {"stacked": false, "tog_w": tog_w, "tog_h": tog_h, "strip_w": side_w, "bottom": vp_size.y, "reserve": floor_reserve}
	if not is_inside_tree():
		return plan
	var probe := Label.new()
	probe.add_theme_font_size_override("font_size", _toggle_px())
	probe.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(probe)
	var side_h := _strip_height_at(probe, maxf(1.0, side_w))
	var full_h := _strip_height_at(probe, full_w)
	remove_child(probe)
	probe.free()
	var side_total := maxf(tog_h + 8.0, maxf(_grew(24), side_h + 4.0))
	var stacked_total := tog_h + 8.0 + maxf(_grew(24), full_h + 4.0)
	if stacked_total < side_total:
		plan["stacked"] = true
		plan["strip_w"] = full_w
		plan["bottom"] = vp_size.y - tog_h - 8.0
		plan["reserve"] = maxf(floor_reserve, stacked_total)
	else:
		plan["reserve"] = maxf(floor_reserve, side_total)
	return plan


## A row is as tall as its own wrapped text: a literal CELL_HEIGHT cut 5px off every condition cell
## at the DEFAULT size, before accessibility scaling was in the picture at all.
func _modal_btn_size(caption: String) -> Vector2:
	var px: int = TextScale.scaled(14)
	var f: Font = _label_face()
	if f == null:
		f = UiFont.display()
	var line: float = f.get_height(px) if f else float(px)
	var w: float = f.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if f else _text_width_in_tree(caption, px)
	return Vector2(maxf(_grew(180), w + 2.0 * _grew(12)), maxf(_grew(32), line + 2.0 * _grew(6)))


func _fit_modal_btn(btn: Control, lbl: Label, bg: Control) -> void:
	# Honour _rect uses the label's size, but a Label can grow to its ink after the first
	# frame; measure the face and grow the box to that, then clip.
	var px: int = lbl.get_theme_font_size("font_size")
	var f: Font = lbl.get_theme_font("font")
	if f == null:
		f = _label_face()
	if f == null:
		f = UiFont.display()
	var ink_w: float = f.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if f else lbl.get_minimum_size().x
	var ink_h: float = f.get_height(px) if f else btn.size.y
	var sz: Vector2 = Vector2(maxf(btn.size.x, ink_w + 8.0), maxf(btn.size.y, ink_h))
	btn.size = sz
	bg.size = sz
	# Inset the ink from the 2px pixel border so the overlap audit does not
	# see the label sitting on the frame strips.
	lbl.position = Vector2(4.0, 2.0)
	lbl.size = Vector2(sz.x - 8.0, sz.y - 4.0)
	lbl.clip_text = true
	btn.clip_contents = true
	if btn.name == "CancelButton" and btn.get_parent():
		var dlg: Control = btn.get_parent() as Control
		btn.position.x = dlg.size.x - btn.size.x - 16.0


func _seat_modal_buttons(dialog: Control, confirm_btn: Control, cancel_btn: Control) -> void:
	if dialog == null or confirm_btn == null or cancel_btn == null:
		return
	const GAP := 8.0
	const EDGE := 16.0
	var need: float = EDGE + confirm_btn.size.x + GAP + cancel_btn.size.x + EDGE
	if need > dialog.size.x:
		var extra: float = need - dialog.size.x
		dialog.size.x = need
		dialog.position.x -= extra / 2.0
		for c in dialog.get_children():
			if c is ColorRect and (c as ColorRect).size.x >= dialog.size.x - extra - 1.0:
				(c as ColorRect).size.x = dialog.size.x
	confirm_btn.position.x = EDGE
	cancel_btn.position.x = dialog.size.x - EDGE - cancel_btn.size.x
	if confirm_btn.position.x + confirm_btn.size.x + GAP > cancel_btn.position.x:
		cancel_btn.position.x = confirm_btn.position.x + confirm_btn.size.x + GAP
		dialog.size.x = maxf(dialog.size.x, cancel_btn.position.x + cancel_btn.size.x + EDGE)
	# The 2px frame was added at the authored width; remake it so a grown
	# dialog does not leave its old right edge sitting on the Cancel button.
	var bg: ColorRect = null
	var drop: Array = []
	for c in dialog.get_children():
		if not (c is ColorRect):
			continue
		var cr := c as ColorRect
		if minf(cr.size.x, cr.size.y) <= 2.5:
			drop.append(cr)
		elif bg == null:
			bg = cr
	if bg:
		bg.size = dialog.size
	for cr in drop:
		dialog.remove_child(cr)
		cr.queue_free()
	_add_pixel_border(dialog, dialog.size)


func _grid_row_height() -> float:
	var floor_h := _grew(CELL_HEIGHT)
	if not is_inside_tree():
		return floor_h
	var probe := Label.new()
	add_child(probe)
	var f: Font = probe.get_theme_font("font")
	remove_child(probe)
	probe.queue_free()
	if f == null:
		return floor_h
	var h := floor_h
	for rule in rules:
		for c in rule.get("conditions", []):
			h = max(h, _wrapped_cell_text_height(f, _format_condition(c), _cell_w() - 8.0))
		for a in rule.get("actions", []):
			# An action with an icon gets a narrower text box, so it wraps into MORE lines -- measure
			# each action at the width IT will be given, not at one nominal inner width.
			h = max(h, _wrapped_cell_text_height(f, _format_action(a), _action_text_width(a)))
	return h


## The width a Label here draws `text` at `px`: the face's metrics decide it, never a literal box.
func _text_width_in_tree(text: String, px: int) -> float:
	var f: Font = _label_face()
	return 0.0 if f == null else f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## The font a Label here draws in; the grid is built before the console enters the tree, so off-tree it is the installed face.
func _label_face() -> Font:
	if not is_inside_tree():
		return UiFont.display()
	var probe := Label.new()
	add_child(probe)
	var f: Font = probe.get_theme_font("font")
	remove_child(probe)
	probe.queue_free()
	return f


## A rule cell is as wide as its longest word needs, never under 120: at 200% "GRINDING" split mid-word in a fixed 120.
func _cell_w() -> float:
	return _cell_width if _cell_width > 0.0 else _measure_cell_w()


## Measured once per grid build (`_refresh_grid`), since every cell, label and click area asks for it.
func _measure_cell_w() -> float:
	var w := float(CELL_WIDTH)
	var f: Font = _label_face()
	if f == null:
		return w
	var px: int = TextScale.scaled(14)
	for rule in rules:
		for c in rule.get("conditions", []):
			w = maxf(w, _longest_word_w(f, px, _format_condition(c)) + 8.0)
		for a in rule.get("actions", []):
			w = maxf(w, _longest_word_w(f, px, _format_action(a)) + float(CELL_WIDTH) - _action_text_width_at(a, float(CELL_WIDTH)))
	return ceilf(w)


## One face for the whole pass: `_text_width_in_tree` parents a probe Label per call, which per word made a rebuild slow enough to miss a frame.
func _longest_word_w(f: Font, px: int, text: String) -> float:
	var w := 0.0
	for word in text.replace("\n", " ").split(" ", false):
		w = maxf(w, f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return w


## The inner width an action cell's label is given: insetting past the icon costs 20px of it.
func _action_text_width(action: Dictionary) -> float:
	return _action_text_width_at(action, _cell_w())


func _action_text_width_at(action: Dictionary, cell_w: float) -> float:
	var has_icon: bool = action.get("type", "") == "member_ability" and str(action.get("ability", "")) != ""
	return cell_w - (24.0 if has_icon else 4.0) - 4.0


## Measured off the FONT at the width the cell will give it, never off a node's rect: a Label's
## minimum is recomputed on a deferred pass, so a probe's own `size` clamps to the UNWRAPPED width in
## the frame you set it (measured: 160px for a 112px box). `get_multiline_string_size` with the
## label's own break flags answers synchronously and cannot be stale.
func _wrapped_cell_text_height(f: Font, text: String, w: float) -> float:
	return f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w, TextScale.scaled(14),
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y + 8.0


func _draw_rule_row(row_idx: int, rule: Dictionary, y_offset: float, row_h: float = -1.0) -> void:
	"""Draw a single rule row"""
	if row_h < 0.0:
		row_h = _grid_row_height()
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])
	var is_enabled = rule.get("enabled", true)

	var x_offset = 0

	# Conditions
	for i in range(conditions.size()):
		var cell = _create_condition_cell(row_idx, i, conditions[i], row_h)
		cell.name = "R%dCond%d" % [row_idx, i]
		cell.position = Vector2(x_offset, y_offset)
		if not is_enabled:
			cell.modulate.a = 0.4
		_grid_container.add_child(cell)
		x_offset += _cell_w()

		# AND connector
		if i < conditions.size() - 1:
			var conn = _create_and_connector(row_h)
			conn.name = "R%dAnd%d" % [row_idx, i]
			conn.position = Vector2(x_offset, y_offset)
			_grid_container.add_child(conn)
			x_offset += CONNECTOR_WIDTH
		else:
			x_offset += CELL_PADDING

	# Empty condition hint
	var has_always = false
	for c in conditions:
		if c.get("type") == "always":
			has_always = true
			break

	if conditions.size() < MAX_CONDITIONS and not has_always:
		var hint = _create_empty_condition_hint(row_idx, conditions.size(), row_h)
		hint.name = "R%dAddCond" % row_idx
		hint.position = Vector2(x_offset, y_offset)
		_grid_container.add_child(hint)
		x_offset += _hint_cell_w("+AND") + CELL_PADDING

	# Arrow
	var arrow = Label.new()
	arrow.name = "R%dArrow" % row_idx
	arrow.text = "=>"
	arrow.position = Vector2(x_offset + 4, y_offset + row_h / 2.0 - _grew(8))
	arrow.add_theme_font_size_override("font_size", TextScale.scaled(14))
	arrow.add_theme_color_override("font_color", HEADER_COLOR)
	_grid_container.add_child(arrow)
	## The gap holds the arrow it draws: at 2.0x "=>" ran 1 px into the first action cell.
	x_offset += maxf(CONNECTOR_WIDTH, 4.0 + _text_width_in_tree("=>", TextScale.scaled(14)) + 2.0)

	# Actions
	for i in range(actions.size()):
		var cell = _create_action_cell(row_idx, i, actions[i], row_h)
		cell.name = "R%dAct%d" % [row_idx, i]
		cell.position = Vector2(x_offset, y_offset)
		if not is_enabled:
			cell.modulate.a = 0.4
		_grid_container.add_child(cell)
		x_offset += _cell_w() + CELL_PADDING

	# Empty action hint
	if actions.size() < MAX_ACTIONS:
		var hint = _create_empty_action_hint(row_idx, actions.size(), row_h)
		hint.name = "R%dAddAct" % row_idx
		hint.position = Vector2(x_offset, y_offset)
		_grid_container.add_child(hint)
		x_offset += _hint_cell_w("[+A]") + CELL_PADDING

	# Toggle cell
	var toggle = _create_toggle_cell(row_idx, is_enabled, row_h)
	toggle.name = "R%dToggle" % row_idx
	toggle.position = Vector2(x_offset, y_offset)
	_grid_container.add_child(toggle)


func _create_condition_cell(row_idx: int, cond_idx: int, condition: Dictionary, h: float = -1.0) -> Control:
	"""Create a condition cell"""
	if h < 0.0:
		h = _grid_row_height()
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(_cell_w(), h)
	cell.set_meta("cell_type", "condition")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", cond_idx)

	var bg = ColorRect.new()
	bg.color = CONDITION_COLOR
	bg.size = Vector2(_cell_w(), h)
	cell.add_child(bg)

	_add_pixel_border(cell, Vector2(_cell_w(), h))

	var label = Label.new()
	label.text = _format_condition(condition)
	label.position = Vector2(4, 4)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# ⛔ THE READ IS LOAD-BEARING: a Label's minimum is recomputed LAZILY, so assigning `size` in the
	# same frame as clip_text/autowrap clamps against the STALE pre-wrap minimum -- measured, a 112px
	# box became 160px, the unwrapped line's width, at every preset. Reading it forces the recompute.
	# ⛔ DEFERRED, and measured: with clip_text and autowrap already set, the minimum STILL read
	# (160, 49) one line later -- the recompute happens on a later pass, so an immediate assignment
	# clamps against the unwrapped width and a 112px box became 160px inside a 120px cell. Reading
	# the minimum first does not force it either (same 160). Applied after the pass, the box holds.
	label.set_deferred("size", Vector2(_cell_w() - 8, h - 8.0))
	cell.add_child(label)

	# Mouse: click to edit, hover to highlight
	MenuMouseHelper.make_clickable(cell, cond_idx, _cell_w(), h,
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_action_cell(row_idx: int, act_idx: int, action: Dictionary, h: float = -1.0) -> Control:
	"""Create an action cell"""
	if h < 0.0:
		h = _grid_row_height()
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(_cell_w(), h)
	cell.set_meta("cell_type", "action")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", act_idx)

	var bg = ColorRect.new()
	bg.color = ACTION_COLOR
	bg.size = Vector2(_cell_w(), h)
	cell.add_child(bg)

	_add_pixel_border(cell, Vector2(_cell_w(), h))

	# An ability action carries an icon at x=4..20, so the text box starts clear of it -- a centred
	# line in a box that overlaps the icon draws over it (test_no_cell_text_starts_under_its_icon).
	var has_icon: bool = action.get("type", "") == "member_ability" and str(action.get("ability", "")) != ""
	var text_x: float = 24.0 if has_icon else 4.0
	var label = Label.new()
	label.text = _format_action(action)
	label.position = Vector2(text_x, 4)
	# ⛔ A LABEL'S MINIMUM IS COMPUTED AT THE FONT IN EFFECT WHEN YOU ASSIGN `size`, and this cell used
	# to assign it before the override: 160px (this text at the THEME's default) instead of the 100px
	# it measures at font 10, inside a 120px cell. Measured matrix, same text, asked (112,36):
	#   baseline        min (100,28)  -> (112,36)      clip only  min (1,28)   -> (112,36)
	#   wrap only       min (1,448)   -> (112,448)     clip+wrap  min (1,1)    -> (112,36)
	# So clip_text frees the WIDTH, wrap alone frees the width and EXPLODES the height, and the pair
	# frees both -- which is why both are set, and why the size is deferred below rather than raced
	# against the override. (An earlier version of this comment said wrapping cannot narrow a Label:
	# false, `wrap only` reports min.x 1. The 160 was the theme's font, not the longest line.)
	# ⛔ WORD_SMART, not ARBITRARY: a render at 2.0x showed "Cleric cas / ts" -- ARBITRARY splits a
	# word that would have fit the next line whole. SMART breaks on words and splits one only when
	# the word itself does not fit, which "Hallucination" (13 chars) still needs. The height
	# measurement carries WORD_SMART's own flags (MANDATORY|WORD_BOUND|ADAPTIVE) so it counts the
	# lines the cell draws -- with GRAPHEME_BOUND instead, it under-counted and a 140px cell was
	# derived as 120 (data_corruption, measured by the all-289 arm).
	label.clip_text = true
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# ⛔ SAME LAZY MINIMUM AS THE CONDITION CELL, and this is the cell it actually bit: "Cleric casts
	# / Hallucination Spores" clamped a 112px box to 160px inside a 120px cell, identically at every
	# preset. The condition cell escaped only because its text is short enough to fit either way.
	# ⛔ DEFERRED, and measured: with clip_text and autowrap already set, the minimum STILL read
	# (160, 49) one line later -- the recompute happens on a later pass, so an immediate assignment
	# clamps against the unwrapped width and a 112px box became 160px inside a 120px cell. Reading
	# the minimum first does not force it either (same 160). Applied after the pass, the box holds.
	label.set_deferred("size", Vector2(_action_text_width(action), h - 8.0))
	cell.add_child(label)
	if action.get("type", "") == "member_ability" and str(action.get("ability", "")) != "":
		AbilityIcons.attach_to_cell(cell, str(action.get("ability", "")))

	# Mouse: click to edit, hover to highlight
	MenuMouseHelper.make_clickable(cell, act_idx, _cell_w(), h,
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_empty_condition_hint(row_idx: int, cond_idx: int, h: float = -1.0) -> Control:
	"""Create empty condition slot hint"""
	if h < 0.0:
		h = _grid_row_height()
	var cell = Control.new()
	var hint_w: float = _hint_cell_w("+AND")
	cell.custom_minimum_size = Vector2(hint_w, h)
	cell.set_meta("cell_type", "empty_condition")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", cond_idx)

	var bg = ColorRect.new()
	bg.color = CONDITION_COLOR.darkened(0.5)
	bg.modulate.a = 0.4
	bg.size = Vector2(hint_w, h)
	cell.add_child(bg)

	var label = Label.new()
	label.text = "+AND"
	label.position = Vector2(4, _grew(8))
	label.size = Vector2(hint_w - 8, h - _grew(16))
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", DISABLED_COLOR)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add condition, hover to highlight
	MenuMouseHelper.make_clickable(cell, cond_idx, hint_w, h,
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_empty_action_hint(row_idx: int, act_idx: int, h: float = -1.0) -> Control:
	"""Create empty action slot hint"""
	if h < 0.0:
		h = _grid_row_height()
	var cell = Control.new()
	var hint_w: float = _hint_cell_w("[+A]")
	cell.custom_minimum_size = Vector2(hint_w, h)
	cell.set_meta("cell_type", "empty_action")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", act_idx)

	var bg = ColorRect.new()
	bg.color = ACTION_COLOR.darkened(0.5)
	bg.modulate.a = 0.4
	bg.size = Vector2(hint_w, h)
	cell.add_child(bg)

	var label = Label.new()
	label.text = "[+A]"
	label.position = Vector2(4, _grew(8))
	label.size = Vector2(hint_w - 8, h - _grew(16))
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", DISABLED_COLOR)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add action, hover to highlight
	MenuMouseHelper.make_clickable(cell, act_idx, hint_w, h,
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_toggle_cell(row_idx: int, is_enabled: bool, h: float = -1.0) -> Control:
	"""Create toggle cell [ON]/[OFF]"""
	if h < 0.0:
		h = _grid_row_height()
	var tog_w := _grew(50)
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(tog_w, h)
	cell.set_meta("cell_type", "toggle")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", -1)

	var bg = ColorRect.new()
	bg.color = Color(0.15, 0.35, 0.15) if is_enabled else Color(0.35, 0.15, 0.15)
	bg.size = Vector2(tog_w, h)
	cell.add_child(bg)

	var border_color = Color.GREEN if is_enabled else Color.RED
	var top = ColorRect.new()
	top.color = border_color
	top.size = Vector2(tog_w, 2)
	cell.add_child(top)

	var bottom = ColorRect.new()
	bottom.color = border_color.darkened(0.3)
	bottom.position = Vector2(0, h - 2.0)
	bottom.size = Vector2(tog_w, 2)
	cell.add_child(bottom)

	var label = Label.new()
	label.text = "[ON]" if is_enabled else "[OFF]"
	label.position = Vector2(4, _grew(8))
	label.size = Vector2(tog_w - 8.0, h - _grew(16))
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", Color.LIME if is_enabled else Color(1.0, 0.4, 0.4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to toggle, hover to highlight
	MenuMouseHelper.make_clickable(cell, row_idx, tog_w, h,
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_add_rule_button(row_idx: int, h: float = -1.0) -> Control:
	"""Create [+ Add Rule] button"""
	if h < 0.0:
		h = _grid_row_height()
	var add_w: float = max(_grew(100), _text_width_in_tree("[+ Add Rule]", TextScale.scaled(14)) + 8.0)
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(add_w, h)
	cell.set_meta("cell_type", "add_rule")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", 0)

	var bg = ColorRect.new()
	bg.color = Color(0.15, 0.2, 0.15)
	bg.modulate.a = 0.6
	bg.size = Vector2(add_w, h)
	cell.add_child(bg)

	var label = Label.new()
	## The override goes first: a size set before it is clamped to the minimum at the theme's default size.
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", Color(0.5, 0.7, 0.5))
	label.text = "[+ Add Rule]"
	label.position = Vector2(4, _grew(8))
	label.size = Vector2(add_w - 8.0, h - _grew(16))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add rule, hover to highlight
	var hit: Button = MenuMouseHelper.make_clickable(cell, row_idx, add_w, h,
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))
	## The label's own minimum is what it draws; it settles when the theme reaches it in the tree, so the box follows that signal.
	var fit := func() -> void:
		var w: float = maxf(add_w, label.get_minimum_size().x + 8.0)
		cell.custom_minimum_size.x = w
		cell.size.x = w
		bg.size.x = w
		hit.size.x = w
		label.size.x = w - 8.0
	label.minimum_size_changed.connect(fit)
	fit.call()

	return cell


func _create_and_connector(h: float = -1.0) -> Control:
	"""Create AND connector"""
	if h < 0.0:
		h = _grid_row_height()
	var container = Control.new()
	container.custom_minimum_size = Vector2(CONNECTOR_WIDTH, h)

	var bg = ColorRect.new()
	bg.color = SELECTED_COLOR
	bg.position = Vector2(4, h / 2.0 - _grew(12))
	bg.size = Vector2(_grew(28), _grew(24))
	container.add_child(bg)

	var label = Label.new()
	label.text = "AND"
	label.position = Vector2(6, h / 2.0 - _grew(10))
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(label)

	return container


func _draw_or_connector(y_pos: float, row_idx: int = 0) -> void:
	"""Draw OR connector between rows"""
	var px: int = TextScale.scaled(14)
	var f: Font = _label_face()
	var line_h: float = 0.0 if f == null else f.get_height(px)
	var bg = ColorRect.new()
	bg.name = "R%dOr" % row_idx
	bg.color = Color(0.5, 0.3, 0.1, 0.6)
	bg.size = Vector2(_or_badge_w(), _or_badge_h())
	# Centered in the row gap, never lifted into the previous row's cursor ring.
	bg.position = Vector2(4, y_pos - bg.size.y / 2.0)
	bg.clip_contents = true
	_grid_container.add_child(bg)

	var label = Label.new()
	label.name = "R%dOrText" % row_idx
	label.text = "OR"
	var text_w: float = _text_width_in_tree("OR", px)
	label.position = Vector2(maxf(2.0, (bg.size.x - text_w) / 2.0), maxf(0.0, (bg.size.y - line_h) / 2.0))
	label.size = Vector2(maxf(text_w, bg.size.x - 4.0), line_h)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", Color.ORANGE)
	bg.add_child(label)

func _format_condition(condition: Dictionary) -> String:
	"""Format condition for display (AutogrindSystem owns the words)"""
	return AutogrindSystem.describe_condition(condition)


func _format_action(action: Dictionary) -> String:
	"""Format action for display (AutogrindSystem owns the words)"""
	return AutogrindSystem.describe_action(action)


## The grid never had a viewport of its own, so rows past its bottom drew OVER the buttons below --
## at eight rules today, and at two once a 200% text size makes a row taller. Clipped now, and
## scrolled to the cursor so every row stays reachable at every text size.
## A row TALLER than the viewport cannot be both top- and bottom-aligned, and bottom-aligning it
## alone leaves its top off the screen (measured: want 240 for a row whose top sits at 160). So the
## tall case resolves to the row's TOP and holds. ⚠️ I first wrote this comment claiming two
## independent clamps OSCILLATE; they do not -- the second corrects the first inside the same pass
## and converges, which the mutation showed before the claim reached a commit. `_scrolling` is a
## backstop against a future form that does not converge, with no observed instance.
func _scroll_cursor_into_view() -> bool:
	if _grid_container == null or _grid_container.size.y <= 0.0 or _scrolling:
		return false
	var row_h := _grid_row_height()
	var step := row_h + _row_spacing()
	var top := float(cursor_row) * step
	var view := _grid_container.size.y
	var want := _grid_scroll
	if top < want:
		want = top
	elif top + row_h > want + view:
		want = min(top, top + row_h - view)
	want = max(0.0, want)
	if is_equal_approx(want, _grid_scroll):
		return false
	_grid_scroll = want
	_scrolling = true
	_refresh_grid()
	_scrolling = false
	return true


func _update_cursor() -> void:
	"""Update cursor visual"""
	if _footer_label != null and is_instance_valid(_footer_label):
		_footer_label.text = _hint_strip_text()
		_anchor_footer()
	if _cursor == null or _grid_container == null:
		return
	# A rebuild re-enters here with the scroll already satisfied, so this recurses once at most.
	if _scroll_cursor_into_view():
		return
	for child in _cursor.get_children():
		child.queue_free()

	var target_cell = _get_cell_at_cursor()
	if not target_cell:
		_cursor.visible = false
		return

	_cursor.visible = true

	var cell_pos: Vector2
	var cell_size: Vector2
	if target_cell == _start_button:
		# Start button is a sibling of _grid_container, not a child
		cell_pos = _start_button.position
		cell_size = _start_button.size
	else:
		cell_pos = target_cell.global_position - _grid_container.global_position + _grid_container.position
		cell_size = target_cell.custom_minimum_size if target_cell.custom_minimum_size.x > 0 else Vector2(_cell_w(), _grid_row_height())

	var border_width = 3
	var cursor_color = CURSOR_COLOR if not is_editing else Color.CYAN

	var top = ColorRect.new()
	top.color = cursor_color
	top.position = cell_pos - Vector2(border_width, border_width)
	top.size = Vector2(cell_size.x + border_width * 2, border_width)
	_cursor.add_child(top)

	var bottom = ColorRect.new()
	bottom.color = cursor_color
	bottom.position = cell_pos + Vector2(-border_width, cell_size.y)
	bottom.size = Vector2(cell_size.x + border_width * 2, border_width)
	_cursor.add_child(bottom)

	var left = ColorRect.new()
	left.color = cursor_color
	left.position = cell_pos - Vector2(border_width, 0)
	left.size = Vector2(border_width, cell_size.y)
	_cursor.add_child(left)

	var right = ColorRect.new()
	right.color = cursor_color
	right.position = cell_pos + Vector2(cell_size.x, 0)
	right.size = Vector2(border_width, cell_size.y)
	_cursor.add_child(right)


func _get_cell_at_cursor() -> Control:
	"""Get cell at current cursor position"""
	if _grid_container == null:
		return null
	## A rebuild leaves the old cells in the tree until the frame ends; matching one framed the new cell at the old height.
	for child in _grid_container.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("row") and child.get_meta("row") == cursor_row:
			var cell_type = child.get_meta("cell_type")
			var index = child.get_meta("index")

			var rule = rules[cursor_row] if cursor_row < rules.size() else {}
			var conditions = rule.get("conditions", [])
			var actions = rule.get("actions", [])

			var has_always = false
			for c in conditions:
				if c.get("type") == "always":
					has_always = true
					break

			var condition_slots = conditions.size()
			if conditions.size() < MAX_CONDITIONS and not has_always:
				condition_slots += 1

			if cursor_col < conditions.size():
				if cell_type == "condition" and index == cursor_col:
					return child
			elif cursor_col == conditions.size() and conditions.size() < MAX_CONDITIONS and not has_always:
				if cell_type == "empty_condition":
					return child
			else:
				var action_col = cursor_col - condition_slots
				if action_col < actions.size():
					if cell_type == "action" and index == action_col:
						return child
				elif action_col == actions.size() and actions.size() < MAX_ACTIONS:
					if cell_type == "empty_action":
						return child
				elif cell_type == "toggle":
					var expected_action_col = actions.size()
					if actions.size() < MAX_ACTIONS:
						expected_action_col += 1
					if action_col == expected_action_col:
						return child

	# Check for add_rule button
	if cursor_row == rules.size():
		for child in _grid_container.get_children():
			if child.has_meta("cell_type") and child.get_meta("cell_type") == "add_rule":
				return child

	# Check for start/stop button (last navigable row)
	if cursor_row == rules.size() + 1:
		return _start_button

	return null


func _get_max_col_for_row(row_idx: int) -> int:
	"""Get maximum column for a row"""
	if row_idx >= rules.size():
		return 0  # Add rule button

	var rule = rules[row_idx]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for c in conditions:
		if c.get("type") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	var action_slots = actions.size()
	if actions.size() < MAX_ACTIONS:
		action_slots += 1

	# +1 for toggle cell
	return condition_slots + action_slots


func _add_pixel_border(parent: Control, size: Vector2) -> void:
	"""Win98-style pixel border"""
	var top = ColorRect.new()
	top.color = BORDER_BRIGHT
	top.size = Vector2(size.x, 2)
	parent.add_child(top)

	var left = ColorRect.new()
	left.color = BORDER_BRIGHT
	left.size = Vector2(2, size.y)
	parent.add_child(left)

	var bottom = ColorRect.new()
	bottom.color = BORDER_SHADOW
	bottom.position = Vector2(0, size.y - 2)
	bottom.size = Vector2(size.x, 2)
	parent.add_child(bottom)

	var right = ColorRect.new()
	right.color = BORDER_SHADOW
	right.position = Vector2(size.x - 2, 0)
	right.size = Vector2(2, size.y)
	parent.add_child(right)


func _input(event: InputEvent) -> void:
	"""Handle input"""
	## The rules editor is our SIBLING, not our child, so hiding does not cover it and
	## set_input_as_handled does not either -- it gates _unhandled_input, and both of these are
	## _input. Above the escape hatch below: with the editor up the player is not wedged.
	if _rules_editor_open != null and is_instance_valid(_rules_editor_open) and _rules_editor_open.visible:
		return
	if not visible:
		## A grind hides the console, and every route back runs through GameLoop calling
		## set_grinding(false). Hidden with NO grind running is the wedge state struktured hit
		## (2026-09-06): input-dead with no way out. Cancel is the escape hatch and must not
		## depend on the visibility that broke. Everything else stays blocked while hidden.
		if not _is_grinding and event.is_action_pressed("ui_cancel") and not event.is_echo():
			_close_ui()
			get_viewport().set_input_as_handled()
		return

	## A live tutorial hint owns the press — every other _input consumer gates on this and these
	## two did not, leaving them protected only by tree order (a hint parented elsewhere is a sibling).
	if TutorialHint.is_any_active():
		return

	if _permadeath_open():
		_permadeath_input(event)
		return

	# _input beats the ring's _unhandled_input, so without this the console eats its d-pad
	if _options_ring and is_instance_valid(_options_ring):
		return

	# MenuNav, not a raw read: the stick's Y axis carries no echo flag, so one push stepped five
	# rows. Measured 2026-09-17 — rules=0: dpad 1 stick 1 (the clamp `min(rules.size() + 1, …)`
	# bounds BOTH routes at row 1 and hides it); rules=12: dpad 1 stick 5.
	# Read AFTER the options-ring return above, which owns its own d-pad.
	## Above every action arm: ui_cancel is plain Z and an action match tolerates extra modifiers, so Ctrl+Z read as Cancel and closed the screen (cowir-controller 21436).
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_Z and event.ctrl_pressed:
		_undo_delete()
		_update_cursor()
		get_viewport().set_input_as_handled()
		return

	var nav: String = MenuNav.step(event)

	# Navigation
	if nav == "ui_up":
		cursor_row = max(0, cursor_row - 1)
		cursor_col = min(cursor_col, _get_max_col_for_row(cursor_row))
		_update_cursor()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	elif nav == "ui_down":
		cursor_row = min(rules.size() + 1, cursor_row + 1)  # +1 for start button row
		cursor_col = min(cursor_col, _get_max_col_for_row(cursor_row))
		_update_cursor()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	# Left again is this game's way into a submenu; a TV remote has no shoulder or O key for the options.
	elif nav == "ui_left" and cursor_col == 0 and KeyLabel.remote_only():
		_open_options_ring()
		get_viewport().set_input_as_handled()

	elif nav == "ui_left":
		cursor_col = max(0, cursor_col - 1)
		_update_cursor()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		cursor_col = min(_get_max_col_for_row(cursor_row), cursor_col + 1)
		_update_cursor()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_edit_current_cell()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_handle_cancel()
		get_viewport().set_input_as_handled()

	# Shoulders were the only free buttons in this file (verified 0 prior uses)
	elif event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_open_options_ring()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_O and not event.is_echo():
		_open_options_ring()
		get_viewport().set_input_as_handled()

	## A held Tab's key repeats each toggled the row again, so a hold ended wherever it stopped; echoes are swallowed, not passed on to focus.
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		if not event.is_echo():
			_toggle_current_row()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_menu") and not event.is_echo():
		# Uses ui_menu action (Start + Select on 8BitDo, + on Pro 2)
		# Profile-aware — works regardless of raw button index
		_toggle_grinding()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and not event.is_echo() and event.keycode in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD]:
		# "+" key fallback for keyboard users
		_toggle_grinding()
		get_viewport().set_input_as_handled()

	## Literal, not DELETE_BUTTON: the remap guard finds raw handlers by their JOY_BUTTON_ name.
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		_press_delete_button()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_C and not event.ctrl_pressed and not event.shift_pressed:
		if _cell_type_at_cursor() == "condition":
			_cycle_condition_operator()
			_update_cursor()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and not event.is_echo() and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		if _on_rule_cell():
			_delete_current_cell()
			_update_cursor()
		get_viewport().set_input_as_handled()

	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X:
		_toggle_ludicrous_speed()
		get_viewport().set_input_as_handled()

	## Shift+R is the grid editors' RENAME chord; not excluding it would leave this depending on the
	## editor being a CHILD node, which is tree ordering, not an asserted property.
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R and not event.shift_pressed and not event.is_echo():
		if _request_resume():
			get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_H and not event.is_echo():
		_toggle_ludicrous_speed()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_W and not event.is_echo():
		_toggle_auto_advance()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_E and event.shift_pressed and not event.is_echo():
		_copy_rules_share_code()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_I and event.shift_pressed and not event.is_echo():
		_paste_rules_share_code()
		get_viewport().set_input_as_handled()

	## `not event.shift_pressed`, so Shift+E cannot reach this arm. It copies a share code via the arm
	## above — which won ONLY by being EARLIER in this chain, because this arm used to accept shift too.
	## Reflow the chain and Shift+E silently became _export_scripts(). Same reasoning as KEY_R: make it
	## a property of the condition, not of line order.
	elif event is InputEventKey and event.pressed and event.keycode == KEY_E and not event.shift_pressed and not event.is_echo():
		_export_scripts()
		get_viewport().set_input_as_handled()

	## `not event.shift_pressed`, so Shift+I cannot reach this arm — it pastes a share code via the arm
	## above, which won only by ordering. Reflow the chain and Shift+I silently became _import_scripts().
	elif event is InputEventKey and event.pressed and event.keycode == KEY_I and not event.shift_pressed and not event.is_echo():
		_import_scripts()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_1 and not event.is_echo():
		_apply_preset("casual")
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_2 and not event.is_echo():
		_apply_preset("standard")
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_3 and not event.is_echo():
		_apply_preset("hardcore")
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_S and not event.is_echo():
		_save_current_as_preset()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and not event.is_echo() and _custom_slot_for_key(event.keycode) >= 0:
		_apply_custom_preset(_custom_slot_for_key(event.keycode))
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_D and not event.is_echo():
		_delete_last_custom_preset()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_P and not event.is_echo():
		_toggle_permadeath_staking()
		get_viewport().set_input_as_handled()


## struktured 2026-09-06: "I dont know how to enable ludicrous or permadeath with controller".
## Ludicrous WAS bound (JOY_X) but named nowhere on screen; permadeath was KEY_P only.
func _open_options_ring() -> void:
	if _options_ring and is_instance_valid(_options_ring):
		return
	var ring: Control = load("res://src/ui/RadialPicker.gd").new()
	ring.setup(_options_ring_spec())
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.option_chosen.connect(func(chosen_id: String, _spec: Dictionary):
		_close_options_ring()
		_commit_autogrind_option(chosen_id))
	ring.cancelled.connect(_close_options_ring)
	_options_ring = ring
	add_child(ring)
	SoundManager.play_ui("menu_open")


func _close_options_ring() -> void:
	if _options_ring and is_instance_valid(_options_ring):
		_options_ring.queue_free()
	_options_ring = null
	if _pad_change_pending:
		## A pad changed while the ring held the screen. Rebuild now rather than on the next action,
		## because backing OUT of the ring performs no action and would leave the captions stale.
		_pad_change_pending = false
		_build_ui()
		return
	_update_cursor()


## Labels carry LIVE state, so the ring answers "is it on?" without a second trip.
## The ring opens from the first column, so these name what they act on instead of "this cell".
const REMOTE_OPTIONS := [
	{"id": "remote_delete_action", "label": "Delete Last Action"},
	{"id": "remote_operator", "label": "Change Comparison"},
	{"id": "remote_undo", "label": "Undo Last Delete"},
]


## A TV remote's ring: those rows first, and no key in brackets after the others.
func _for_remote(spec: Dictionary) -> Dictionary:
	if not KeyLabel.remote_only():
		return spec
	var key := RegEx.create_from_string("\\s+\\([^)]*\\)$")
	var options: Array = REMOTE_OPTIONS.duplicate(true)
	for opt in spec["options"]:
		var row: Dictionary = (opt as Dictionary).duplicate()
		row["label"] = key.sub(str(row["label"]), "")
		options.append(row)
	spec["options"] = options
	return spec


func _delete_last_action() -> void:
	var was := cursor_col
	var before: Array = rules.duplicate(true)
	for col in range(_get_max_col_for_row(cursor_row), -1, -1):
		cursor_col = col
		if _cell_type_at_cursor() == "action":
			_delete_current_cell()
			break
	if rules == before:
		SoundManager.play_ui("menu_error")  # not on a rule, or its only action
	cursor_col = mini(was, _get_max_col_for_row(cursor_row))
	_update_cursor()


func _options_ring_spec() -> Dictionary:
	return _for_remote(_options_ring_rows())


func _options_ring_rows() -> Dictionary:
	return {
		"title": "Autogrind Options",
		"kind": "autogrind_options",
		"selected": 0,
		"options": [
			{"id": "ludicrous", "label": "Ludicrous: %s        (H)" % ("ON" if _ludicrous_speed_enabled else "OFF")},
			{"id": "permadeath", "label": "Permadeath: %s       (P)" % ("ON" if _staking_on() else "OFF")},
			{"id": "auto_advance", "label": "Auto-Advance: %s     (W)" % ("ON" if _auto_advance_enabled else "OFF")},
			{"id": "safety_hp", "label": "Stop at HP: %s" % _safety_label("hp")},
			{"id": "safety_battles", "label": "Stop after: %s battles" % _safety_label("battles")},
			{"id": "safety_death", "label": "Stop on Death: %s" % _safety_label("death")},
			{"id": "safety_items", "label": "Stop when Out of Items: %s" % _safety_label("items")},
			{"id": "toggle_row", "label": "Toggle This Rule        (Tab)"},
			{"id": "explain_rules", "label": "Explain These Rules"},
			{"id": "cycle_member", "label": "Cycle Member: %s" % _cursor_member_label()},
			{"id": "cycle_ability", "label": "Cycle Ability: %s" % _cursor_ability_label()},
			{"id": "cycle_status", "label": "Cycle Status: %s" % _cursor_status_label()},
			{"id": "preset_casual", "label": "Preset: Casual          (1)"},
			{"id": "preset_standard", "label": "Preset: Standard        (2)"},
			{"id": "preset_hardcore", "label": "Preset: Hardcore        (3)"},
			{"id": "save_preset", "label": "Save as Preset          (S)"},
			{"id": "delete_preset", "label": "Delete Last Preset      (D)"},
			{"id": "resume", "label": "Resume Saved Grind      (R)"},
		] + _custom_slot_rows() + [
			{"id": "export", "label": "Export to File          (E)"},
			{"id": "import", "label": "Import from File        (I)"},
			{"id": "copy_code", "label": "Copy Share Code   (Shift+E)"},
			{"id": "paste_code", "label": "Paste Share Code  (Shift+I)"},
			{"id": "next_profile", "label": "Switch Profile: %s" % AutogrindSystem.get_active_autogrind_profile_name()},
			{"id": "restore_defaults", "label": "Restore Shipped Profiles"},
		],
	}


## A RECENT SESSIONS row's width: the status panel less its 12 px indent and a 4 px right margin.
func _session_row_width(panel_size: Vector2) -> float:
	return maxf(1.0, panel_size.x - 16.0)


## The panel does not clip and a Label grows to its text, so a long row's END (the stop reason) is cut to "…" until it fits.
func _fit_session_row(text: String, width: float) -> String:
	var f: Font = UiFont.display()
	var px: int = TextScale.scaled(14)
	if f == null or f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return text
	var cut: String = text
	while cut.length() > 1 and f.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		cut = cut.left(cut.length() - 1)
	return cut.strip_edges(false, true) + "…"


## When a session ran, as "MM-DD HH:MM" off its timestamp; "#N" was its slot in a history capped at 10, so the newest always read #10.
func _session_when(entry: Dictionary) -> String:
	var ts: String = str(entry.get("timestamp", ""))
	var m := RegEx.create_from_string("^\\d{4}-(\\d{2})-(\\d{2})[T ](\\d{2}):(\\d{2})")
	var r: RegExMatch = m.search(ts)
	if r == null:
		return "—"
	return "%s-%s %s:%s" % [r.get_string(1), r.get_string(2), r.get_string(3), r.get_string(4)]


## Slots 1-3 always (an empty one says so), plus a row for every further slot that holds a preset.
## The saved slot a number key loads ([4]..[9]), or -1; each key is spelled out so the binding guards can read it.
func _custom_slot_for_key(keycode: int) -> int:
	if keycode == KEY_4: return 0
	if keycode == KEY_5: return 1
	if keycode == KEY_6: return 2
	if keycode == KEY_7: return 3
	if keycode == KEY_8: return 4
	if keycode == KEY_9: return 5
	return -1


func _custom_slot_rows() -> Array:
	var out: Array = []
	for i in range(clampi(_custom_presets.size(), 3, MAX_CUSTOM_PRESETS)):
		out.append({"id": "custom_%d" % (i + 1), "label": "Custom Slot %d           (%d)" % [i + 1, i + 4]})
	return out


## Every arm calls the SAME handler its key binding calls — the pad gains a route, not a behaviour.
func _commit_autogrind_option(chosen_id: String) -> void:
	match chosen_id:
		"remote_delete_action": _delete_last_action()
		"remote_operator":
			_cycle_condition_operator()
			_update_cursor()
		"remote_undo":
			_undo_delete()
			_update_cursor()
		"custom_1": _apply_custom_preset(0)
		"custom_2": _apply_custom_preset(1)
		"custom_3": _apply_custom_preset(2)
		"custom_4": _apply_custom_preset(3)
		"custom_5": _apply_custom_preset(4)
		"custom_6": _apply_custom_preset(5)
		"safety_hp":
			_cycle_safety("hp")
		"safety_battles":
			_cycle_safety("battles")
		"safety_death":
			_cycle_safety("death")
		"safety_items":
			_cycle_safety("items")
		"ludicrous":
			_toggle_ludicrous_speed()
		"permadeath":
			_toggle_permadeath_staking()
		"auto_advance":
			_toggle_auto_advance()
		"toggle_row":
			_toggle_current_row()
		"explain_rules":
			_show_explain_rules()
		"cycle_member":
			_cycle_member_on_cursor_cell()
		"cycle_ability":
			_cycle_ability_on_cursor_cell()
		"cycle_status":
			_cycle_status_on_cursor_cell()
		"preset_casual":
			_apply_preset("casual")
		"preset_standard":
			_apply_preset("standard")
		"preset_hardcore":
			_apply_preset("hardcore")
		"save_preset":
			_save_current_as_preset()
		"delete_preset":
			_delete_last_custom_preset()
		"resume":
			_request_resume()
		"export":
			_export_scripts()
		"import":
			_import_scripts()
		"copy_code":
			_copy_rules_share_code()
		"paste_code":
			_paste_rules_share_code()
		"next_profile":
			_switch_to_next_profile()
		"restore_defaults":
			_restore_shipped_profiles()


## The strip a pad player actually reads. Glyphs come from the live profile, so Nintendo-mode
## swaps here too rather than hardcoding a face letter that is wrong on half the pads.
## `device_name` is a TEST SEAM: without it the pad branch is unreachable headless (no joypads), so
## a mutation deleting every derivation would render the keyboard strip and stay green.
func _hint_strip_text(device_name: String = "", del_word_override: Variant = null) -> String:
	if device_name == "" and KeyLabel.remote_only():
		return "OK Edit   Back Close   ◀ from the first column: OPTIONS: Permadeath - Presets - Resume - Files"
	var confirm: String = InputProfileManager.hint_for_action("ui_accept", device_name)
	var cancel: String = InputProfileManager.hint_for_action("ui_cancel", device_name)
	## Keyboard half is the KEY_PLUS arm, NOT ui_menu's own Enter/Escape -- ui_accept and ui_cancel
	## consume both earlier in the same elif chain, so naming them would name keys that edit a cell.
	var start: String = _pad_or_key(_pad_name_for_action("ui_menu", device_name), "+")
	var del_word: String = _delete_button_word() if del_word_override == null else str(del_word_override)
	var del_key: String = {"Delete": "Del", "Operator": "C"}.get(del_word, "Ctrl+Z")
	var del: String = "" if del_word == "" else "%s %s   " % [_pad_or_key(InputProfileManager.button_name_for_index(DELETE_BUTTON, device_name), del_key), del_word]
	var ludi: String = _pad_or_key(InputProfileManager.button_name_for_index(JOY_BUTTON_X, device_name), "H")
	var l_sh: String = InputProfileManager.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER, device_name)
	var r_sh: String = InputProfileManager.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER, device_name)
	var opts: String = "[O]" if l_sh == "" else "%s/%s or [O]" % [l_sh, r_sh]
	## With a pad, "[R]" reads as the R shoulder, which opens the options ring; a pad reaches Resume through that ring.
	var resume: String = "[R] Resume   " if l_sh == "" else ""
	return "%s Edit   %s Close   %s%s Start/Stop   %s%s Ludicrous   %s OPTIONS: Permadeath - Presets - Resume - Files" % [
		confirm, cancel, del, start, resume, ludi, opts,
	]


## An options-ring row's name without its "(E)" key suffix, read from the ring so a refusal names the row the player will see.
func _options_row_name(id: String) -> String:
	for opt in (_options_ring_spec().get("options", []) as Array):
		if str(opt.get("id", "")) == id:
			var label := str(opt.get("label", ""))
			var paren := label.rfind("(")
			return (label.substr(0, paren) if paren > 0 else label).strip_edges()
	return ""


## A refusal's way to a verb: the key and the ring row on a keyboard; with a pad, the shoulders that open the ring instead of a key it lacks.
func _options_route(key: String, row_id: String, device_name: String = "") -> String:
	var row: String = _options_row_name(row_id)
	var l_sh: String = InputProfileManager.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER, device_name)
	if device_name == "" and KeyLabel.remote_only():
		return "OPTIONS ▸ %s" % row
	if l_sh == "":
		return "[%s], or OPTIONS ▸ %s" % [key, row]
	var r_sh: String = InputProfileManager.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER, device_name)
	return "%s/%s OPTIONS ▸ %s" % [l_sh, r_sh, row]


## A pad has no P key: it reaches permadeath through the options ring its shoulders open, so name those.
func _permadeath_caption(on: bool, device_name: String = "") -> String:
	var state: String = "ON" if on else "OFF"
	var l_sh: String = InputProfileManager.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER, device_name)
	if device_name == "" and KeyLabel.remote_only():
		return "OPTIONS / PERMADEATH: %s" % state
	if l_sh == "":
		return "OPTIONS / [P] PERMADEATH: %s" % state
	var r_sh: String = InputProfileManager.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER, device_name)
	return "%s/%s OPTIONS / PERMADEATH: %s" % [l_sh, r_sh, state]


## Pad name AND keyboard key when a pad is present; the key alone when it is not.
## A TV remote reaches it through the options ring, as it does permadeath; it was told "[H]".
func _ludicrous_caption(on: bool) -> String:
	var way: String = "OPTIONS /" if KeyLabel.remote_only() else _pad_or_key(InputProfileManager.button_name_for_index(JOY_BUTTON_X), "H")
	return "%s LUDICROUS: %s" % [way, "ON" if on else "OFF"]


func _pad_or_key(pad_name: String, key_name: String) -> String:
	return "%s / [%s]" % [pad_name, key_name] if pad_name != "" else "[%s]" % key_name


## Names the button the action is CURRENTLY bound to, so a remap moves the caption with it.
func _pad_name_for_action(action: String, device_name: String = "") -> String:
	var indices: Array = InputProfileManager.get_current_button_indices(action)
	return "" if indices.is_empty() else InputProfileManager.button_name_for_index(int(indices[0]), device_name)


## The START/STOP caption's button token. Said "[Start/Select/+]": ui_menu binds 6 (START) and 7
## (L3), never 4 -- and "Select" is index 4's SNES name, which Xbox prints Back and PS prints Share.
## Keyboard half is "+", NOT ui_menu's own Enter/Escape -- ui_accept/ui_cancel eat both earlier in
## this console's elif chain. `device_name` is the same TEST SEAM _hint_strip_text carries.
func _toggle_token(device_name: String = "") -> String:
	if device_name == "" and KeyLabel.remote_only():
		return "OK"
	return _pad_or_key(_pad_name_for_action("ui_menu", device_name), "+")


func _edit_current_cell() -> void:
	"""Edit/activate current cell"""
	var cell = _get_cell_at_cursor()
	if not cell:
		return

	var cell_type = cell.get_meta("cell_type")

	match cell_type:
		"condition":
			_open_condition_picker()
			return
		"action":
			_cycle_action_type()
		"empty_condition":
			_add_condition()
		"empty_action":
			_add_action()
		"toggle":
			_toggle_current_row()
		"add_rule":
			_add_rule()
		"start_stop":
			_toggle_grinding()

	SoundManager.play_ui("menu_select")


func _handle_cancel() -> void:
	"""Cancel always backs out. It used to DELETE on a rule cell, which ate his rules while the strip said Close (2026-11-01)."""
	_close_ui()


## True when the cursor stands on a condition or action cell, the only place the delete button deletes.
func _on_rule_cell() -> bool:
	var cell = _get_cell_at_cursor()
	return cell != null and cell.has_meta("cell_type") and str(cell.get_meta("cell_type")) in ["condition", "action"]


## The north button's word for this cursor, the autobattle editor's verbs (cowir-main 21462); "" where it does nothing.
func _delete_button_word() -> String:
	match _cell_type_at_cursor():
		"condition":
			return "Operator" if _condition_has_operator() else ""
		"action":
			return "Delete"
	return "Undo" if _undo_is_live() else ""


func _press_delete_button() -> void:
	match _cell_type_at_cursor():
		"condition":
			_cycle_condition_operator()
		"action":
			_delete_current_cell()
		_:
			if _undo_is_live():
				_undo_delete()
	_update_cursor()


func _cell_type_at_cursor() -> String:
	var cell = _get_cell_at_cursor()
	return str(cell.get_meta("cell_type")) if cell != null and cell.has_meta("cell_type") else ""


func _condition_at_cursor() -> Dictionary:
	if cursor_row >= rules.size():
		return {}
	var conditions: Array = rules[cursor_row].get("conditions", [])
	return conditions[cursor_col] if cursor_col < conditions.size() else {}


func _condition_has_operator() -> bool:
	var t := str(_condition_at_cursor().get("type", ""))
	return AutogrindSystem.NUMERIC_CONDITIONS.has(t)


func _cycle_condition_operator() -> void:
	if not _condition_has_operator():
		SoundManager.play_ui("menu_error")
		return
	var cond := _condition_at_cursor()
	var ops: Array = AutogrindSystem.OPERATORS.keys()
	cond["op"] = ops[(ops.find(str(cond.get("op", "<"))) + 1) % ops.size()]
	_refresh_grid()
	SoundManager.play_ui("menu_select")


## An undo is only the last delete's while the rules still read as that delete left them; a preset load or edit since retires it.
func _undo_is_live() -> bool:
	return not _undo_snapshot.is_empty() and rules == _undo_snapshot.get("after", null)


func _undo_delete() -> void:
	if not _undo_is_live():
		_undo_snapshot = {}
		return
	rules = (_undo_snapshot["rules"] as Array).duplicate(true)
	cursor_row = int(_undo_snapshot["row"])
	cursor_col = int(_undo_snapshot["col"])
	var what: String = str(_undo_snapshot["what"])
	_undo_snapshot = {}
	_refresh_grid()
	_log_message("[color=%s]Restored the %s.[/color]" % [AccessibilityPalette.bonus_bbcode(), what])
	SoundManager.play_ui("menu_select")


func _cycle_condition_type() -> void:
	"""Cycle through condition types"""
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])

	var has_always = false
	for c in conditions:
		if c.get("type") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	if cursor_col < conditions.size():
		var cond = conditions[cursor_col]
		var current_type = cond.get("type", "always")

		# Find current index
		var idx = 0
		for i in range(CONDITION_TYPES.size()):
			if CONDITION_TYPES[i]["id"] == current_type:
				idx = i
				break

		# Cycle to next
		idx = (idx + 1) % CONDITION_TYPES.size()
		_set_condition_type(cond, CONDITION_TYPES[idx])
		_refresh_grid()


func _set_condition_type(cond: Dictionary, new_type: Dictionary) -> void:
	var type_id := str(new_type.get("id", ""))
	cond["type"] = type_id
	## Ask the grammar, not has_value: member_status is named, not nullary, and erasing `value`
	## here left a freshly-picked status rule with no name (has_status("") never fires).
	if AutogrindSystem.NULLARY_CONDITIONS.has(type_id):
		cond.erase("op")
		cond.erase("value")
		return
	var _d: Dictionary = AutogrindSystem.condition_defaults_for(type_id)
	cond["op"] = _d.get("op", "<")
	cond["value"] = _d.get("value", 0)


const DELETE_CONDITION_ID := "delete_condition"


## A on a condition (cowir-main 21465): the type list with "Delete condition" LAST, so opening it never lands on Delete.
func _condition_picker_spec() -> Dictionary:
	var cond := _condition_at_cursor()
	var options: Array = []
	var selected := 0
	for i in CONDITION_TYPES.size():
		options.append({"id": CONDITION_TYPES[i]["id"], "label": CONDITION_TYPES[i]["label"]})
		if CONDITION_TYPES[i]["id"] == cond.get("type", ""):
			selected = i
	var only_one: bool = cursor_row < rules.size() and (rules[cursor_row].get("conditions", []) as Array).size() == 1
	options.append({"id": DELETE_CONDITION_ID, "label": "Delete condition (and its rule)" if only_one else "Delete condition"})
	return {"title": "Condition Type", "kind": "autogrind_condition", "selected": selected, "options": options}


func _open_condition_picker() -> void:
	if (_options_ring and is_instance_valid(_options_ring)) or _condition_at_cursor().is_empty():
		return
	var ring: Control = load("res://src/ui/RadialPicker.gd").new()
	ring.setup(_condition_picker_spec())
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.option_chosen.connect(func(chosen_id: String, _spec: Dictionary):
		_close_options_ring()
		_commit_condition_choice(chosen_id))
	ring.cancelled.connect(_close_options_ring)
	_options_ring = ring
	add_child(ring)
	SoundManager.play_ui("menu_open")


func _commit_condition_choice(chosen_id: String) -> void:
	if chosen_id == DELETE_CONDITION_ID:
		_delete_current_cell()
		_update_cursor()
		return
	var cond := _condition_at_cursor()
	for t in CONDITION_TYPES:
		if t["id"] == chosen_id and not cond.is_empty():
			_set_condition_type(cond, t)
			_refresh_grid()
			_update_cursor()
			call_deferred("_open_condition_followup_ring", chosen_id)
			return


## validate_rule REFUSES an action missing its required fields, and _cycle_action_type only ever set
## `type`. So cycling onto member_ability produced {"type": "member_ability"} — structurally invalid,
## rejected on save, with a push_warning the player never sees. The picker offered a state the
## editor could not author. Seed the fields at creation so every cyclable action is saveable the
## moment it appears.
func _seed_required_action_fields(action: Dictionary) -> void:
	match str(action.get("type", "")):
		"member_ability":
			if str(action.get("member", "")) == "":
				action["member"] = _default_member_id()
			if str(action.get("ability", "")) == "":
				action["ability"] = _default_ability_for(str(action["member"]))
		"switch_profile":
			## PRE-EXISTING, not introduced with member_ability: switch_profile needs
			## character_id + profile_index and the cycle path only ever set `target`, so it has
			## been unsaveable from the picker for as long as both have existed.
			if str(action.get("character_id", "")) == "":
				action["character_id"] = _default_character_id()
			if not action.has("profile_index"):
				action["profile_index"] = 0
		_:
			pass


## The first living party member's job id — the console is always opened WITH a party, so this is
## available whenever the picker is reachable.
## Autobattle keys profiles on AutobattleSystem._get_character_id — combatant_name lowercased with
## spaces underscored (AutobattleSystem:627). ASK the system rather than restating the rule; a
## duplicated convention here would drift the moment theirs changed, and a WRONG id is worse than
## a missing one because it saves fine and silently switches a profile nobody has.
func _default_character_id() -> String:
	var abs_node = get_tree().root.get_node_or_null("AutobattleSystem") if is_inside_tree() else null
	for m in _party:
		if m == null or not ("combatant_name" in m):
			continue
		if abs_node != null and abs_node.has_method("_get_character_id"):
			return str(abs_node._get_character_id(m))
		return str(m.combatant_name).to_lower().replace(" ", "_")
	return ""


func _default_member_id() -> String:
	## First living member who can actually cast between battles, else the first living member.
	for m in _party:
		if m == null or not ("is_alive" in m) or not m.is_alive:
			continue
		if m.job == null or not ("id" in m.job):
			continue
		if not _applicable_abilities_for(str(m.job.id)).is_empty():
			return str(m.job.id)
	for m in _party:
		if m != null and "is_alive" in m and m.is_alive and m.job != null and "id" in m.job:
			return str(m.job.id)
	for m in _party:
		if m != null and m.job != null and "id" in m.job:
			return str(m.job.id)
	return "cleric"


## A healing ability that member actually knows, else anything they know. A seeded ability the
## member cannot cast still SAVES and the executor refuses it by name at runtime — which is a
## debuggable rule, unlike one that cannot be stored at all.
func _default_ability_for(member_id: String) -> String:
	var known: Array = _known_abilities_for(member_id)
	var js = get_tree().root.get_node_or_null("JobSystem") if is_inside_tree() else null
	if js != null and js.has_method("get_ability"):
		for aid in known:
			var a: Dictionary = js.get_ability(str(aid))
			if str(a.get("type", "")) == "healing":
				return str(aid)
	for aid in known:
		if _can_apply_between_battles(str(aid)):
			return str(aid)
	return "cure"



## ── MEMBER / ABILITY AUTHORING ──────────────────────────────────────────────────────────────
## The member-scoped grammar shipped in .239/.242 with NO way to set `member` from the editor:
## condition["member"] had zero writes in this file and action["member"] only the seeding one. So
## the FINE tier — the whole point, "if CLERIC is dead", "have CLERIC cast" — was reachable only
## through the LLM composer or hand-edited JSON. Found by running cowir-controller's legend sweep
## BACKWARDS: not "is what we say true" but "is what the grammar allows actually authorable".

## Every member-scoped condition type, derived from the system's own table rather than restated.
func _is_member_scoped(dict: Dictionary) -> bool:
	var t := str(dict.get("type", ""))
	return t.begins_with("member_") and t != "member_injured"


## Party job ids, plus "" meaning ANY — the coarse tier stays reachable by cycling past the end.
func _member_choices() -> Array:
	var out: Array = [""]
	for m in _party:
		if m != null and m.job != null and "id" in m.job:
			out.append(str(m.job.id))
	return out


func _cursor_cell_dict() -> Dictionary:
	if cursor_row >= rules.size():
		return {}
	var rule: Dictionary = rules[cursor_row]
	var conditions: Array = rule.get("conditions", [])
	var actions: Array = rule.get("actions", [])
	var has_always := false
	for c in conditions:
		if (c as Dictionary).get("type", "") == "always":
			has_always = true
			break
	var slots := conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		slots += 1
	if cursor_col < conditions.size():
		return conditions[cursor_col]
	var ai := cursor_col - slots
	if ai >= 0 and ai < actions.size():
		return actions[ai]
	return {}


func _cursor_member_label() -> String:
	var d := _cursor_cell_dict()
	if d.is_empty() or not (_is_member_scoped(d) or str(d.get("type", "")) == "member_ability"):
		return "n/a"
	return AutogrindSystem.member_display_name(str(d.get("member", "")))


## Values the ring offers after a type is picked, so a player can say "below 25%" or "2 fallen"
## without hunting on the dial. The type's default operator is kept; the ring only writes the value.
## No enemy-HP or AP stop: grind rules are read BETWEEN battles, when no enemy stands and AP is about to be zeroed.
const HP_PERCENT_RING := [25, 50, 75]
const FALLEN_COUNT_RING := [1, 2, 3]
const HP_PERCENT_TYPES := ["party_hp_avg", "party_hp_min", "member_hp", "party_mp_avg", "member_mp"]


func _condition_followup_spec(type_id: String) -> Dictionary:
	var cond := _condition_at_cursor()
	if cond.is_empty():
		return {}
	if type_id == "member_status":
		var statuses: Array = member_status_ring()
		var options: Array = []
		var selected := 0
		var current := Combatant.resolve_status_alias(str(cond.get("value", "")))
		for i in statuses.size():
			var sid := str(statuses[i])
			options.append({"id": sid, "label": StatusNames.display(sid)})
			if sid == current:
				selected = i
		return {"title": "Status", "kind": "autogrind_status", "selected": selected, "options": options}
	var values: Array = []
	var title := ""
	var kind := ""
	var suffix := ""
	if type_id in HP_PERCENT_TYPES:
		values = HP_PERCENT_RING
		title = "Threshold"
		kind = "autogrind_percent"
		suffix = "%"
	elif type_id == "fallen_count":
		values = FALLEN_COUNT_RING
		title = "Fallen"
		kind = "autogrind_fallen"
	else:
		return {}
	var options: Array = []
	var selected := 0
	var raw_v = cond.get("value", values[0])
	var current_v := int(raw_v) if (raw_v is int or raw_v is float) else int(values[0])
	for i in values.size():
		var v: int = int(values[i])
		options.append({"id": str(v), "label": "%s%s" % [v, suffix]})
		if v == current_v:
			selected = i
	return {"title": title, "kind": kind, "selected": selected, "options": options}


func _open_condition_followup_ring(type_id: String) -> void:
	if _options_ring and is_instance_valid(_options_ring):
		return
	var spec: Dictionary = _condition_followup_spec(type_id)
	if spec.is_empty() or (spec.get("options", []) as Array).is_empty():
		return
	var ring: Control = load("res://src/ui/RadialPicker.gd").new()
	ring.setup(spec)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.option_chosen.connect(func(chosen_id: String, _spec: Dictionary):
		_close_options_ring()
		_commit_condition_followup(chosen_id))
	ring.cancelled.connect(_close_options_ring)
	_options_ring = ring
	add_child(ring)
	SoundManager.play_ui("menu_open")


func _commit_condition_followup(chosen_id: String) -> void:
	var cond := _condition_at_cursor()
	if cond.is_empty() or chosen_id == "":
		return
	if str(cond.get("type", "")) == "member_status":
		cond["value"] = chosen_id
	elif chosen_id.is_valid_int():
		cond["value"] = int(chosen_id)
	_refresh_grid()
	_update_cursor()


## The statuses a member_status rule may name: the autobattle editor's derived list, so both grids, the OPTIONS cycler and the grind dial offer one list (cowir-main 24613).
static func member_status_ring() -> Array:
	return AutobattleGridEditor.payload_vocabulary("status")


func _cursor_status_label() -> String:
	var d := _cursor_cell_dict()
	if d.is_empty() or str(d.get("type", "")) != "member_status":
		return "n/a"
	return StatusNames.display(str(d.get("value", "?")))


## member_status carries the status NAME in `value` (the evaluator reads it there, and the LLM
## grammar says so). The console had no way to set it: the type table declared has_value false
## with default_value 0, so a console-authored rule asked has_status("0") and could never fire.
func _cycle_status_on_cursor_cell() -> void:
	var d := _cursor_cell_dict()
	if d.is_empty() or str(d.get("type", "")) != "member_status":
		return
	var ring: Array = member_status_ring()
	var idx := ring.find(Combatant.resolve_status_alias(str(d.get("value", ""))))
	d["value"] = ring[(idx + 1) % ring.size()] if idx >= 0 else ring[0]
	_refresh_grid()


func _cursor_ability_label() -> String:
	var d := _cursor_cell_dict()
	if d.is_empty() or str(d.get("type", "")) != "member_ability":
		return "n/a"
	return AbilityIcons.name_of(str(d.get("ability", "?")))


## What _member_ability_apply can ACTUALLY do between battles: apply an authored heal_amount /
## mp_amount. It refuses everything else by name at runtime, so the editor was happily seeding a
## Fighter's power_strike into a rule that could never fire (fixed 2026-09-09).
## ⛔ NO LIST HERE ON PURPOSE. This said "only the Cleric has any (cure / crystal_heal / cura) —
## fighter, mage, rogue and bard have ZERO between them", and it was wrong about the MAGE and short
## by two: `channel` is the Mage's free move and restores 6 MP, `pray` is the Cleric's and does the
## same, and three more are monster-only. The FILTER was always right because it asks the predicate;
## only this sentence was frozen. test_autogrind_one_owner_for_what_runs_between_fights DERIVES and
## prints the live set every run — read that, not a date.
## cowir-sfx's placement rule: refuse where the thing is AUTHORED, not in a test on what shipped.
## By the time it is a saved rule, "never fires" is indistinguishable from "never triggered".
func _can_apply_between_battles(ability_id: String) -> bool:
	if ability_id == "":
		return false
	var js = get_tree().root.get_node_or_null("JobSystem") if is_inside_tree() else null
	if js == null or not js.has_method("get_ability"):
		return true          # cannot check without the store; do not block authoring on that
	## ⛔ DELEGATES rather than re-reading the keys. This used to be a private second copy of
	## AutogrindSystem's refusal — correct, and unreachable from src/llm, so the grind prompt
	## re-derived it and taught the model whole kits the engine skips. The unavailable policy above
	## stays HERE and deliberately differs: the engine refuses when it cannot check, the console
	## must not block authoring over a missing autoload.
	var ags = get_tree().root.get_node_or_null("AutogrindSystem") if is_inside_tree() else null
	if ags == null or not ags.has_method("ability_works_between_battles"):
		return true
	return bool(ags.ability_works_between_battles(ability_id))


## Members with at least one ability this action can actually execute.
func _members_with_an_applicable_ability() -> Array:
	var out: Array = []
	for m in _party:
		if m == null or m.job == null or not ("id" in m.job):
			continue
		if not _applicable_abilities_for(str(m.job.id)).is_empty():
			out.append(str(m.job.id))
	return out


func _applicable_abilities_for(member_id: String) -> Array:
	var out: Array = []
	for a in _known_abilities_for(member_id):
		if _can_apply_between_battles(str(a)):
			out.append(str(a))
	return out


func _cycle_member_on_cursor_cell() -> void:
	var d := _cursor_cell_dict()
	if d.is_empty():
		return
	var is_action := str(d.get("type", "")) == "member_ability"
	if not is_action and not _is_member_scoped(d):
		return
	var choices := _member_choices()
	## member_ability REQUIRES a member — validate_rule refuses an empty one — so the action form
	## never offers "Any". The condition form does: absent member IS the coarse any-member rule.
	if is_action:
		choices = choices.filter(func(c): return str(c) != "")
		## Skip members with nothing this action can execute — cycling onto them authors a rule
		## that cannot fire. Fall back to the unfiltered list only if NOBODY qualifies, so the
		## verb stays usable and the runtime refusal names the reason.
		var usable := _members_with_an_applicable_ability()
		if not usable.is_empty():
			choices = choices.filter(func(c): return usable.has(str(c)))
	if choices.is_empty():
		return
	var idx := choices.find(str(d.get("member", "")))
	d["member"] = choices[(idx + 1) % choices.size()]
	if is_action:
		d["ability"] = _default_ability_for(str(d["member"]))
	_refresh_grid()


func _cycle_ability_on_cursor_cell() -> void:
	var d := _cursor_cell_dict()
	if d.is_empty() or str(d.get("type", "")) != "member_ability":
		return
	## Only offer what the executor can run. Offering the rest produced a saveable rule that
	## silently never fires — the failure this feature is most prone to.
	var known := _applicable_abilities_for(str(d.get("member", "")))
	if known.is_empty():
		return
	var idx := known.find(str(d.get("ability", "")))
	d["ability"] = known[(idx + 1) % known.size()]
	_refresh_grid()


## What that member can actually cast, so cycling can never land on an ability the executor will
## refuse by name at runtime.
func _known_abilities_for(member_id: String) -> Array:
	for m in _party:
		if m == null or m.job == null or not ("id" in m.job) or str(m.job.id) != member_id:
			continue
		var out: Array = []
		if m.has_method("get_known_abilities"):
			out.assign(m.get_known_abilities())
		elif "learned_abilities" in m:
			out.assign(m.learned_abilities)
		## Free move is known but omitted from get_known_abilities; this picker has no other row for it.
		if m.job is Dictionary:
			var fm_id := str((m.job as Dictionary).get("free_move", {}).get("ability_id", ""))
			if fm_id != "" and not out.has(fm_id):
				out.append(fm_id)
		return out
	return []


## ── EXPLAIN RULES ───────────────────────────────────────────────────────────────────────────
## struktured 2026-09-06: "it def needs a tutorial though". The autobattle editor has had a simulate
## readout for months (AutobattleGridEditor._simulate_report) — sampled states, which rule fires
## first, and an explicit "can't be decided" for anything needing a live fight. The autogrind
## console had NOTHING: zero references to simulate, preview or explain. A player authoring grind
## rules could not see what they would do.
##
## Mirrored rather than invented, including the two decisions that make theirs good: a SCRATCH party
## (their comment — "mutating the edited character's HP to answer a UI question is the two-writers
## class" — applies here identically), and first-match-wins REPORTED, so a rule shadowed by an
## earlier one is visible as shadowed.
##
## Their "depends on the battlefield" has an exact analogue: conditions reading SESSION state cannot
## be answered from a party snapshot, and every rule below one is unreachable until it settles.
## ⛔ CORRECTED: this listed inventory_items and reached_level as needing session progress. They do
## not — they read the PARTY (_get_party_unique_item_count, _get_party_max_job_level), so a probe
## can answer both. The stated reason was never true, which is cowir-sfx's third suppression
## category: not INERT (the detector cannot emit it) and not EXPIRED (true once, outlived its
## reason) but FALSE — and a false entry can never expire, because the condition it names never
## held. It also did real damage: a rule using either was reported unshowable AND blocked every
## rule below it under first-match-wins.
##
## reached_level is now MODELLED in the probe rather than excluded, per cowir-sfx's "fix by
## modelling the mechanism, not by deleting lines".
const SESSION_SCOPED_CONDITIONS := [
	"battles_done", "win_streak", "time_elapsed", "corruption", "efficiency",
	"ability_learned", "rare_item_found", "member_injured",
]

## Deliberately EMPTY: every grind condition is one the sampled parties can answer. The bucket stays so the classification guard keeps covering the grammar.
const PROBE_UNMODELLED_CONDITIONS := []

## Everything the sampled parties CAN answer. The three lists together must cover
## PARTY_CONDITION_TYPES exactly — a type in none of them is one this preview answers from a probe
## that cannot hold the state, which is how member_status reported "no rule matches" in all four
## states while the probe carried no statuses at all and never could.
const PROBE_DECIDABLE_CONDITIONS := [
	"party_hp_avg", "party_mp_avg", "party_hp_min", "alive_count",
	"fallen_count",
	"member_dead", "member_hp", "member_mp", "reached_level", "always",
	"inventory_items", "member_status",
]


## Sampled party situations, so a player sees their own thresholds fire rather than one snapshot.
## The afflicted state is DERIVED from the ruleset: a status rule asks about a future affliction, so
## answering it from a party that is not afflicted right now would report "no rule matches" and be
## technically true about the wrong question. Only statuses the rules NAME are sampled.
func _explain_states() -> Array:
	var states: Array = [
		{"label": "full party, healthy", "hp_pct": 1.0, "mp_pct": 1.0, "down": 0},
		{"label": "party at 50% HP", "hp_pct": 0.5, "mp_pct": 0.6, "down": 0},
		{"label": "party at 25% HP", "hp_pct": 0.25, "mp_pct": 0.3, "down": 0},
		{"label": "one member down", "hp_pct": 0.6, "mp_pct": 0.5, "down": 1},
	]
	var named: Array = _statuses_the_rules_name()
	if not named.is_empty():
		states.append({"label": "afflicted (%s)" % ", ".join(PackedStringArray(named)),
			"hp_pct": 0.6, "mp_pct": 0.5, "down": 0, "statuses": named})
	return states


## Statuses any member_status rule asks about, through the same alias table the evaluator uses —
## a rule saying `freeze` is stored as `stun`, and sampling the authored word would never fire.
func _statuses_the_rules_name() -> Array:
	var seen: Dictionary = {}
	for rule in rules:
		for c in (rule as Dictionary).get("conditions", []):
			if str((c as Dictionary).get("type", "")) != "member_status":
				continue
			var want := str((c as Dictionary).get("value", "")).strip_edges()
			if want != "":
				seen[Combatant.resolve_status_alias(want)] = true
	var out: Array = seen.keys()
	out.sort()
	return out


## A scratch party at the sampled state. NEVER the live one.
func _explain_probe_party(state: Dictionary) -> Array:
	var out: Array = []
	var n: int = maxi(1, _party.size())
	for i in range(n):
		var c := Combatant.new()
		var src = _party[i] if i < _party.size() else null
		c.initialize({
			"name": "Probe%d" % i, "max_hp": 1000, "max_mp": 100,
			"attack": 20, "defense": 20, "magic": 20, "speed": 20
		})
		if src != null and src.job != null:
			c.job = src.job
		## Combatant uses job_level, NOT level. Copied so reached_level is answerable from the
		## probe rather than excluded with a false reason.
		if src != null and "job_level" in src:
			c.job_level = src.job_level
		## The party's REAL bag. inventory_items is a present fact the player controls, not a
		## hypothetical, so the honest answer uses what they are actually carrying.
		if src != null and "inventory" in src:
			c.inventory = src.inventory.duplicate()
		for st in state.get("statuses", []):
			c.add_status(str(st), 3)
		c.current_hp = int(1000.0 * float(state.get("hp_pct", 1.0)))
		c.current_mp = int(100.0 * float(state.get("mp_pct", 1.0)))
		if i < int(state.get("down", 0)):
			c.current_hp = 0
			c.is_alive = false
		out.append(c)
	return out


## Why this rule cannot be previewed, or "" when it can. Session scope and unmodelled state are
## different facts and were rendered with one sentence: an inventory_items rule was told it "needs
## session progress (battles, corruption, time)", which is not why it was withheld.
func _explain_blocked_reason(rule: Dictionary) -> String:
	for c in rule.get("conditions", []):
		var t: String = str((c as Dictionary).get("type", ""))
		if SESSION_SCOPED_CONDITIONS.has(t):
			return "needs session progress (battles, corruption, time) — not shown here"
		if PROBE_UNMODELLED_CONDITIONS.has(t):
			return "depends on %s, which this preview does not model — not shown here" % t
		## A status rule naming no status asks has_status("") and can never fire. Reporting it as
		## "no rule matches" is true of the sampled states and hides that the rule is unfireable.
		if t == "member_status" and str((c as Dictionary).get("value", "")).strip_edges() == "":
			return "names no status — it can never fire"
	return ""


func _rule_needs_unmodelled_state(rule: Dictionary) -> bool:
	for c in rule.get("conditions", []):
		if PROBE_UNMODELLED_CONDITIONS.has(str((c as Dictionary).get("type", ""))):
			return true
	return false


func _rule_needs_session_state(rule: Dictionary) -> bool:
	for c in rule.get("conditions", []):
		if SESSION_SCOPED_CONDITIONS.has(str((c as Dictionary).get("type", ""))):
			return true
	return false


## Plain-language report of what the current ruleset would DO. Returns lines rather than printing,
## so it is testable without a panel.
func explain_rules_report() -> Array:
	var out: Array = []
	if rules.is_empty():
		## Not "runs until you stop it": with no rule matching, pre_battle_check's safety stops still decide every state below.
		out.append("No rules — only your safety stops below, or you, end the grind.")
	var winners: Dictionary = {}
	for state in _explain_states():
		var probe: Array = _explain_probe_party(state)
		var matched: int = -1
		var blocked: int = -1
		var blocked_reason: String = ""
		for i in range(rules.size()):
			var rule: Dictionary = rules[i]
			if not bool(rule.get("enabled", true)):
				continue
			var why: String = _explain_blocked_reason(rule)
			if why != "":
				blocked = i
				blocked_reason = why
				break
			if AutogrindSystem._evaluate_party_rule(probe, rule):
				matched = i
				break
		if blocked >= 0:
			out.append("%s  ->  rule %d %s" % [str(state["label"]), blocked + 1, blocked_reason])
		elif matched < 0:
			var safety: Dictionary = AutogrindSystem._party_interrupt(probe, probe)
			if safety.is_empty():
				out.append("%s  ->  no rule matches — the grind continues" % str(state["label"]))
			else:
				out.append("%s  ->  no rule matches — your safety stop ends the grind: %s" % [str(state["label"]), _explain_safety_reason(safety)])
		else:
			out.append("%s  ->  rule %d fires: %s" % [str(state["label"]), matched + 1, _explain_actions(rules[matched])])
		if matched >= 0:
			winners[matched] = true
		for c in probe:
			if c != null:
				c.free()
	## An inventory rule now answers from the real bag, so "no rule matches" can mean "your bag is
	## empty" rather than "your rule is wrong" — say which, or the player debugs the wrong half.
	for rule in rules:
		var reads_inventory: bool = false
		for c in (rule as Dictionary).get("conditions", []):
			if str((c as Dictionary).get("type", "")) == "inventory_items":
				reads_inventory = true
		if reads_inventory:
			out.append("(inventory rules answered from your party's current bag: %d distinct item%s)"
				% [_probe_unique_item_count(), "" if _probe_unique_item_count() == 1 else "s"])
			break
	## A rule can fire and still do nothing. Reported per rule, after the states, because the rule is
	## NOT blocked — it matches, it runs, and its action is refused by name where nobody can see it.
	for i in range(rules.size()):
		var r: Dictionary = rules[i] as Dictionary
		if not bool(r.get("enabled", true)):
			continue
		for a in r.get("actions", []):
			var refusal: String = _explain_action_refusal(a as Dictionary)
			if refusal != "":
				out.append("  rule %d fires but its action %s" % [i + 1, refusal])
	out.append_array(_observed_rules_report(winners))
	return out


## The stop's reason without the scratch party's "ProbeN" name, which means nothing to a player.
func _explain_safety_reason(stop: Dictionary) -> String:
	var reason := str(stop.get("reason", ""))
	var who := str(stop.get("member", ""))
	if who == "":
		return reason
	return reason.replace(" — %s" % who, "").replace(who, "a member")


## Distinct items across the live party, which is what inventory_items compares against.
func _probe_unique_item_count() -> int:
	var seen: Dictionary = {}
	for m in _party:
		if m is Combatant:
			for item_id in m.inventory:
				seen[item_id] = true
	return seen.size()


## What the rules ACTUALLY did, beside what the sampled states predict. A grind rule can look right
## in the preview and never fire in a real session — stop_grinding did exactly that.
func _observed_rules_report(preview_winners: Dictionary = {}) -> Array:
	var out: Array = []
	if rules.is_empty():
		return out
	var evals: int = AutogrindSystem.get_rule_eval_count()
	out.append("")
	## A zero needs its denominator. "never fired" across zero evaluations is not evidence of a dead
	## rule, and reporting it as one manufactures the false alarm this preview exists to avoid.
	if evals <= 0:
		out.append("OBSERVED — no grind rounds recorded yet. Run a grind, then reopen.")
		return out
	out.append("OBSERVED — %d rule check%s this session" % [evals, "" if evals == 1 else "s"])
	var fired: Dictionary = AutogrindSystem.get_rule_fire_counts()
	for i in range(rules.size()):
		var n: int = int(fired.get(i, 0))
		if not bool((rules[i] as Dictionary).get("enabled", true)):
			out.append("  rule %d  disabled" % [i + 1])
		elif n == 0:
			## Correlate the two halves. "Never fired" alone cannot tell the player whether the
			## situation simply never arose or the rule cannot win at all — and those need
			## different fixes. The preview already computed who wins in each sampled state, so
			## this costs nothing and invents no data.
			if preview_winners.has(i):
				out.append("  rule %d  never fired (but it DOES win in a sampled state — the situation has not come up yet)" % [i + 1])
			else:
				out.append("  rule %d  never fired, and wins in NO sampled state either" % [i + 1])
		else:
			out.append("  rule %d  fired %d time%s" % [i + 1, n, "" if n == 1 else "s"])
	return out


## One line: the monitor row is a single Label, and _format_condition embeds newlines for grid cells.
func _rule_one_line(rule: Dictionary) -> String:
	var parts: Array = []
	for c in rule.get("conditions", []):
		parts.append(_format_condition(c as Dictionary).replace("\n", " "))
	var lhs := " AND ".join(PackedStringArray(parts)) if not parts.is_empty() else "ALWAYS"
	return "%s -> %s" % [lhs, _explain_actions(rule)]


## The monitor's RULE TRIGGERS rows, keyed by description because that is what update_rule_triggers takes.
func _rule_trigger_rows() -> Dictionary:
	var out: Dictionary = {}
	## A zero needs its denominator -- before any check every rule reads dead and none is.
	if AutogrindSystem.get_rule_eval_count() <= 0:
		return out
	## The system's own array, not our copy: the counts are keyed by ITS indices.
	var live: Array = AutogrindSystem.get_autogrind_rules()
	var fired: Dictionary = AutogrindSystem.get_rule_fire_counts()
	for i in range(live.size()):
		var rule: Dictionary = live[i] as Dictionary
		if not bool(rule.get("enabled", true)):
			continue
		## Numbered so two identical rules stay two rows, and so the row matches the preview's "rule N".
		out["%d. %s" % [i + 1, _rule_one_line(rule)]] = int(fired.get(i, 0))
	return out


## An action that can NEVER execute is invisible today: the rule fires, `_member_ability_apply`
## refuses BY NAME, and the reason goes to a print() the player never sees — and the preview renders
## the action's label either way, so a dead rule reads exactly like a working one.
## ⛔ AUTHORING ERRORS ONLY. A downed caster, an empty MP bar and "no living ally" are TRANSIENT —
## a healthy grind hits them routinely, and reporting them here would make the preview cry wolf.
## Order mirrors _member_ability_apply's own refusals so the message names what would actually stop it.
func _explain_action_refusal(action: Dictionary) -> String:
	if str(action.get("type", "")) != "member_ability":
		return ""
	var who := str(action.get("member", ""))
	var caster = AutogrindSystem._resolve_member(_party, who) if who != "" else null
	if who != "" and caster == null:
		return "'%s' names no one in your party" % who
	var ability := str(action.get("ability", ""))
	if ability == "":
		return "names no ability — it can never execute"
	## Unknown id and known-but-inapplicable need different fixes, so they are asked separately.
	var js = get_tree().root.get_node_or_null("JobSystem") if is_inside_tree() else null
	if js != null and js.has_method("get_ability") and (js.get_ability(ability) as Dictionary).is_empty():
		return "no ability called '%s' exists — it can never execute" % ability
	if not _can_apply_between_battles(ability):
		return "'%s' does nothing between battles — it can never execute" % ability
	if caster != null and caster.has_method("knows_ability") and not caster.knows_ability(ability):
		return "%s does not know '%s' yet — learn or equip it first" % [who, ability]
	var target := str(action.get("target", ""))
	if target != "" and not target.to_lower() in AutogrindSystem.GENERIC_ALLY_TARGETS \
			and AutogrindSystem._resolve_member(_party, target) == null:
		return "targets '%s', who is not in your party" % target
	return ""


func _explain_actions(rule: Dictionary) -> String:
	var parts: Array = []
	for a in rule.get("actions", []):
		parts.append(_format_action(a as Dictionary).replace("\n", " "))
	return " + ".join(parts) if not parts.is_empty() else "(no actions)"


func _show_explain_rules() -> void:
	_log_message("[color=#ffcc66]— what these rules would do —[/color]")
	for line in explain_rules_report():
		_log_message("[color=#ffcc66]%s[/color]" % str(line))


func _cycle_action_type() -> void:
	"""Cycle through action types"""
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for c in conditions:
		if c.get("type") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	var action_idx = cursor_col - condition_slots
	if action_idx >= 0 and action_idx < actions.size():
		var action = actions[action_idx]
		var current_type = action.get("type", "stop_grinding")

		# Find current index
		var idx = 0
		for i in range(ACTION_TYPES.size()):
			if ACTION_TYPES[i]["id"] == current_type:
				idx = i
				break

		# Cycle to next
		idx = (idx + 1) % ACTION_TYPES.size()
		var new_type = ACTION_TYPES[idx]

		action["type"] = new_type["id"]
		if new_type.get("has_target", false):
			action["target"] = "all"
		else:
			action.erase("target")
		_seed_required_action_fields(action)

		_refresh_grid()


func _add_condition() -> void:
	"""Add a new condition to current row"""
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])

	if conditions.size() < MAX_CONDITIONS:
		conditions.append({"type": "party_hp_avg", "op": "<", "value": 30})
		rule["conditions"] = conditions
		_refresh_grid()


func _add_action() -> void:
	"""Add a new action to current row"""
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	var actions = rule.get("actions", [])

	if actions.size() < MAX_ACTIONS:
		actions.append({"type": "stop_grinding"})
		rule["actions"] = actions
		_refresh_grid()


func _add_rule() -> void:
	"""Add a new rule"""
	rules.append({
		"conditions": [{"type": "always"}],
		"actions": [{"type": "stop_grinding"}],
		"enabled": true
	})
	cursor_row = rules.size() - 1
	cursor_col = 0
	_refresh_grid()


## A paste or import writes AutogrindSystem, not this screen's copy; without adopting it the grid shows the old rules and the next close or start writes them back.
func _adopt_applied_rules(before: Array, what: String) -> void:
	rules = AutogrindSystem.get_autogrind_rules().duplicate(true)
	cursor_row = clampi(cursor_row, 0, maxi(0, rules.size() - 1))
	cursor_col = 0
	_arm_replace_undo(before, what)
	_refresh_grid()


## Anything that swaps the whole grid in one press (paste, import, preset) leaves the set it replaced one undo away; true when it armed.
func _arm_replace_undo(before: Array, what: String) -> bool:
	if rules == before:
		return false
	_undo_snapshot = {"rules": before.duplicate(true), "after": rules.duplicate(true), "row": cursor_row, "col": cursor_col, "what": what}
	return true


## The pad's undo is the delete button on an EMPTY slot (on a condition it cycles the operator), so the hint says where.
func _undo_hint(where: String = "") -> String:
	if KeyLabel.remote_only():
		return _options_route("", "remote_undo")
	var pad: String = InputProfileManager.button_name_for_index(DELETE_BUTTON)
	return _pad_or_key(pad + where if pad != "" else "", "Ctrl+Z")


func _delete_current_cell() -> void:
	"""Delete current condition or action"""
	var before: Array = rules.duplicate(true)
	var at_row := cursor_row
	var at_col := cursor_col
	_delete_cell_now()
	if rules != before:
		var what := "rule" if rules.size() < before.size() else "condition or action"
		_undo_snapshot = {"rules": before, "after": rules.duplicate(true), "row": at_row, "col": at_col, "what": what}
		_log_message("[color=yellow]Deleted the %s — %s to undo.[/color]" % [what, _undo_hint()])


func _delete_cell_now() -> void:
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for c in conditions:
		if c.get("type") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	if cursor_col < conditions.size():
		# Delete condition
		if conditions.size() > 1:
			conditions.remove_at(cursor_col)
			rule["conditions"] = conditions
			cursor_col = max(0, cursor_col - 1)
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
		elif rules.size() > 1:
			# Delete whole rule
			rules.remove_at(cursor_row)
			cursor_row = max(0, cursor_row - 1)
			cursor_col = 0
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
	else:
		# Delete action
		var action_idx = cursor_col - condition_slots
		if action_idx >= 0 and action_idx < actions.size() and actions.size() > 1:
			actions.remove_at(action_idx)
			rule["actions"] = actions
			cursor_col = max(0, cursor_col - 1)
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")


func _toggle_current_row() -> void:
	"""Toggle enabled state of current row"""
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	rule["enabled"] = not rule.get("enabled", true)
	_refresh_grid()
	SoundManager.play_ui("menu_select")


func _toggle_grinding() -> void:
	"""Toggle grind on/off"""
	if _is_grinding:
		_is_grinding = false
		## Disarms a start still suspended between the flag and the emit — the only way to stop
		## grind_requested landing on the controller after the player has already cancelled it.
		_grind_start_pending = false
		grind_stop_requested.emit()
		_log_message("[color=yellow]Autogrind stopped.[/color]")
		_hide_monitor()
		visible = true  # Show config UI again
	else:
		# Persist current rules to AutogrindSystem so the controller evaluates them
		## Unchecked, a rejection started the grind on the PREVIOUS ruleset while the player
		## watched their edited rules on screen — a silent divergence, not a visible refusal.
		if not AutogrindSystem.set_autogrind_rules(rules.duplicate(true)):
			_log_message("[color=red]Rules rejected — fix the highlighted rows before grinding.[/color]")
			return
		## Refused HERE, before anything is hidden, emitted or re-scored: a start that stopped inside its own call is what stranded struktured 2026-09-25.
		var would_stop: Dictionary = AutogrindSystem.stop_before_first_battle(_party)
		if not would_stop.is_empty():
			_log_message("[color=yellow]Not started — %s[/color]" % _first_battle_refusal_text(would_stop))
			SoundManager.play_ui("menu_error")
			return
		_is_grinding = true
		_grind_start_pending = true
		_log_message("[color=%s]Autogrind started![/color]" % AccessibilityPalette.bonus_bbcode())
		# Hide config UI FIRST, then start grinding on next frame
		visible = false
		var config = _get_grind_config()
		await get_tree().process_frame
		## Anything that turned grinding off during the frame wins: a second toggle, an interrupt,
		## or GameLoop's set_grinding. The latch also keeps a re-start from emitting twice.
		if not _is_grinding or not _grind_start_pending:
			return
		_grind_start_pending = false
		grind_requested.emit(config)

	_build_ui()
	SoundManager.play_ui("menu_select")


## Resume runs the same pre-check as Start: a resumed session that stops at once used to delete the saved one. Returns whether the press was used.
func _request_resume() -> bool:
	if _is_grinding or not AutogrindSystem.is_snapshot_loadable():
		return false
	var would_stop: Dictionary = AutogrindSystem.stop_before_first_battle(_party)
	if not would_stop.is_empty():
		_log_message("[color=yellow]Not resumed — %s Your saved session is kept.[/color]" % _first_battle_refusal_text(would_stop))
		SoundManager.play_ui("menu_error")
		return true
	_log_message("[color=cyan]Resuming saved grind session...[/color]")
	grind_resume_requested.emit()
	visible = false
	return true


## Names the rule and what clears it, so the refusal reads as advice rather than as the stop it prevented.
func _first_battle_refusal_text(stop: Dictionary) -> String:
	var who: String = str(stop.get("member", ""))
	match str(stop.get("rule", "")):
		"hp_threshold":
			return "%s is below your %s HP stop. Heal first, or lower \"Stop at HP\" in Options." % [
				who if who != "" else "a party member", _safety_label("hp")]
		"item_depleted":
			return "the party has no healing items and \"Stop when Out of Items\" is on. Restock, or turn it off in Options."
		"max_battles":
			return "\"Stop after\" is %s battles. Raise it in Options." % _safety_label("battles")
		"party_death":
			return "%s is down and \"Stop on Death\" is on." % (who if who != "" else "a party member")
	return str(stop.get("reason", "the grind would stop before its first battle")) + "."


func _get_grind_config() -> Dictionary:
	"""Build config from rules"""
	return {
		"region": _region_name,
		"rules": rules.duplicate(true),
		"permadeath_staking": _staking_on(),
		"ludicrous_speed": _ludicrous_speed_enabled,
		"auto_advance": _auto_advance_enabled,
		"interrupt_rules": _safety_rules(),
	}


## The stake, read from the enforcer every time. AutogrindDashboard already read it this way; this
## console did not, so the two disagreed on screen about whether lives were staked.
func _staking_on() -> bool:
	return bool(AutogrindSystem.permadeath_staking_enabled)


## start_autogrind merges this key-by-key, so naming only the four a player can set leaves
## corruption_limit at the system default rather than restating it here and freezing it.
func _safety_rules() -> Dictionary:
	## Read back from the enforcer, the same field _safety_label reads. The emitted config is then a
	## faithful copy, so the merge at grind start cannot revert a limit the player already has.
	var live: Dictionary = AutogrindSystem.interrupt_rules
	return {
		"hp_threshold": float(live.get("hp_threshold", 0.0)),
		"max_battles": int(live.get("max_battles", 1)),
		"party_death": bool(live.get("party_death", false)),
		"item_depleted": bool(live.get("item_depleted", false)),
	}


## Reads what the SYSTEM will actually use, not what this console last set -- the two agree only
## while nothing else writes interrupt_rules, and a readout that assumes that cannot show a drift.
func _safety_label(key: String) -> String:
	var live: Dictionary = AutogrindSystem.interrupt_rules
	match key:
		"hp":
			var v: float = float(live.get("hp_threshold", 0.0))
			return "OFF" if v <= 0.0 else "%d%%" % int(v)
		"battles":
			return str(int(live.get("max_battles", 0)))
		"death":
			return "ON" if bool(live.get("party_death", false)) else "OFF"
		"items":
			return "ON" if bool(live.get("item_depleted", false)) else "OFF"
	return "?"


## Cycles a value up its ladder and wraps. Wrapping matters on a ring with no text entry: every
## rung has to be reachable by repeating one input, or the bottom of the ladder is unreachable.
func _cycle_safety(key: String) -> void:
	if _is_grinding:
		_log_message("[color=yellow]Cannot change safety limits while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return
	## The rung the player can SEE is the one the step starts from -- the label already reads live.
	var live: Dictionary = AutogrindSystem.interrupt_rules
	var moved: Dictionary = {}
	match key:
		"hp":
			## maxi(i, 0), not i: find() returns -1 if something else moved the value off the
			## ladder, and -1 + 1 == 0 is the OFF rung -- a drift would DISABLE the net silently.
			var i: int = maxi(SAFETY_HP_LADDER.find(float(live.get("hp_threshold", 0.0))), 0)
			moved["hp_threshold"] = float(SAFETY_HP_LADDER[(i + 1) % SAFETY_HP_LADDER.size()])
		"battles":
			var j: int = maxi(SAFETY_BATTLE_LADDER.find(int(live.get("max_battles", 1))), 0)
			moved["max_battles"] = int(SAFETY_BATTLE_LADDER[(j + 1) % SAFETY_BATTLE_LADDER.size()])
		"death":
			moved["party_death"] = not bool(live.get("party_death", false))
		"items":
			moved["item_depleted"] = not bool(live.get("item_depleted", false))
	## ONE key, not all four: writing the whole block reverted the three rows the player did not touch.
	## Applied NOW, not at grind start: a player who sets a limit and closes the console still expects it.
	AutogrindSystem.set_interrupt_rules(moved)
	## Persist immediately. A safety limit the player set and then lost to a crash is the same defect
	## as not persisting at all, and there is no "apply" step in a ring to hang it off.
	## ⛔ GATED ON _test_disable_persistence. Without this check, every existing test that moves a dial
	## writes user://settings.json — and run_tests.sh HONOURS XDG_DATA_HOME but does not SET one, so a
	## bare caller overwrites HIS real settings. Adding the save without the gate reintroduced exactly
	## the defect class that put fixture data in struktured's live saves for nine deploys; caught by a
	## sandbox file reappearing after I had deleted it. The flag is the documented contract.
	if SaveSystem and SaveSystem.has_method("save_settings") and not AutogrindSystem._test_disable_persistence:
		SaveSystem.save_settings()
	_log_message("[color=%s]Safety limits: HP %s, max %s battles, stop-on-death %s, stop-on-empty %s.[/color]" % [
		AccessibilityPalette.bonus_bbcode(), _safety_label("hp"), _safety_label("battles"),
		_safety_label("death"), _safety_label("items"),
	])
	_build_ui()


func _toggle_ludicrous_speed() -> void:
	"""Toggle ludicrous speed (headless battle resolver)."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot change speed mode while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	_ludicrous_speed_enabled = not _ludicrous_speed_enabled
	if _ludicrous_speed_enabled:
		_log_message("[color=magenta]LUDICROUS SPEED enabled! Battles resolve instantly via math.[/color]")
	else:
		_log_message("[color=%s]Ludicrous speed disabled. Normal battle rendering.[/color]" % AccessibilityPalette.bonus_bbcode())
	_build_ui()
	SoundManager.play_ui("menu_select")


func _apply_preset(preset_id: String) -> void:
	"""Apply a quick-start preset configuration."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot change preset while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	if not GRIND_PRESETS.has(preset_id):
		return

	var preset = GRIND_PRESETS[preset_id]
	var before: Array = rules.duplicate(true)
	rules = preset["rules"].duplicate(true)
	_ludicrous_speed_enabled = preset.get("ludicrous", false)
	_auto_advance_enabled = preset.get("auto_advance", true)

	## Straight to the enforcer, which is also the readout's source -- the if/else set a copy first.
	AutogrindSystem.enable_permadeath_staking(bool(preset.get("permadeath", false)))

	var preset_undo := "" if not _arm_replace_undo(before, "rules you had before the preset") else " — %s to undo the rules" % _undo_hint(" on an empty slot")
	_log_message("[color=cyan]Preset: %s — %s%s[/color]" % [preset["label"], preset["description"], preset_undo])
	TutorialHints.show(self, "autogrind_presets")
	_build_ui()
	SoundManager.play_ui("menu_select")


func _toggle_auto_advance() -> void:
	"""Toggle auto-advance to next world when region is cracked."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot change auto-advance while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	_auto_advance_enabled = not _auto_advance_enabled
	if _auto_advance_enabled:
		_log_message("[color=cyan]Auto-advance ON: will advance to next world when region cracked.[/color]")
	else:
		_log_message("[color=yellow]Auto-advance OFF: staying in current region after crack.[/color]")
	_build_ui()
	SoundManager.play_ui("menu_select")


func _export_scripts() -> void:
	"""Export autobattle scripts + autogrind rules to JSON files."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot export while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	## ⛔ "NOTHING TO EXPORT." ASSERTED A CAUSE IT DID NOT KNOW. Both export calls return "" when
	## the file could not be opened, when the write came up short, and when the rename into place
	## failed — and "" also means "there was nothing to write". A player whose disk is full, or
	## whose export folder is not writable, was told they had nothing to share. The reason exists
	## at every one of those exits now, so read it immediately after each call: both of them clear
	## the channel on entry, so the second call erases the first's reason.
	var exported = 0
	var refused = 0

	# Export party autobattle scripts as a bundle
	if _party.size() > 0:
		var path = ScriptShareManager.export_all_scripts(_party)
		if path != "":
			exported += 1
			_log_message("[color=%s]Exported party autobattle scripts[/color]" % AccessibilityPalette.bonus_bbcode())
		else:
			refused += 1
			_log_message("[color=yellow]No party bundle%s[/color]" % _export_refusal_suffix())

	# Export autogrind rules
	var rules_path = ScriptShareManager.export_autogrind_rules()
	if rules_path != "":
		exported += 1
		_log_message("[color=%s]Exported autogrind rules[/color]" % AccessibilityPalette.bonus_bbcode())
	else:
		refused += 1
		_log_message("[color=yellow]No autogrind rules file%s[/color]" % _export_refusal_suffix())

	if exported == 0:
		_log_message("[color=yellow]Nothing was exported.[/color]")
	elif refused > 0:
		## PARTIAL, and the old line reported only the good half — the same defect as the bundle
		## IMPORT fixed in .655, one direction over.
		_log_message("[color=yellow]%d file(s) exported to script_exports/, %d not written.[/color]"
			% [exported, refused])
		TutorialHints.show(self, "autogrind_export")
	else:
		_log_message("[color=%s]%d file(s) exported to script_exports/[/color]" % [AccessibilityPalette.bonus_bbcode(), exported])
		TutorialHints.show(self, "autogrind_export")
	SoundManager.play_ui("menu_select")


## Shift+E: put an autogrind-rules share code on the clipboard — paste it anywhere.
func _copy_rules_share_code() -> void:
	var code := ScriptShareManager.encode_autogrind_share_code()
	if code == "":
		_log_message("[color=yellow]No autogrind rules to share.[/color]")
		SoundManager.play_ui("menu_error")
		return
	DisplayServer.clipboard_set(code)
	_log_message("[color=%s]Rules share code copied (%d chars) — paste it anywhere.[/color]" % [AccessibilityPalette.bonus_bbcode(), code.length()])
	SoundManager.play_ui("menu_select")


## Shift+I: apply an autogrind-rules share code from the clipboard.
func _paste_rules_share_code() -> void:
	if _is_grinding:
		_log_message("[color=yellow]Cannot import while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return
	_apply_rules_share_code(DisplayServer.clipboard_get())


## The paste minus the clipboard read, so a test can hand it a code; headless has no clipboard.
func _apply_rules_share_code(code: String) -> void:
	var data := ScriptShareManager.decode_share_code(code)
	if data.is_empty() or data.get("type") != "autogrind_rules":
		var decode_why := ScriptShareManager.last_import_reason()
		_log_message("[color=yellow]%s[/color]" % (("Share code rejected: %s" % decode_why) if decode_why != "" else "Clipboard has no valid autogrind share code."))
		SoundManager.play_ui("menu_error")
		return
	var before: Array = rules.duplicate(true)
	if ScriptShareManager.apply_autogrind_rules(data):
		_adopt_applied_rules(before, "rules you had before the paste")
		_log_message("[color=%s]Autogrind rules applied from share code (%d rules) — %s to undo.[/color]" % [AccessibilityPalette.bonus_bbcode(), rules.size(), _undo_hint(" on an empty slot")])
		SoundManager.play_ui("menu_select")
	else:
		## Say WHY. The reason was computed by the validator and thrown away; "valid but could not
		## apply" tells the player the code is fine and also that it is not.
		var why := ScriptShareManager.last_import_reason()
		_log_message("[color=yellow]Share code rejected: %s[/color]" % (why if why != "" else "no reason reported"))
		SoundManager.play_ui("menu_error")


## The refusal reason ScriptShareManager recorded, as a sentence tail, or "" when it recorded
## none — its non-rule-error exits (empty payload, choke-point reject) leave it unset.
func _export_refusal_suffix() -> String:
	## Mirrors _refusal_suffix() on the import side, including the visible "(no reason recorded)":
	## an empty reason has to LOOK empty, or a silent refusal reads as a designed one.
	var why := str(ScriptShareManager.last_export_reason())
	return " — " + why if why != "" else " (no reason recorded)"


func _refusal_suffix() -> String:
	var why := str(ScriptShareManager.last_import_reason())
	return " — " + why if why != "" else " (no reason recorded)"


func _import_scripts() -> void:
	"""Import autobattle scripts and autogrind rules from export files."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot import while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	var files = ScriptShareManager.list_exports()
	if files.is_empty():
		_log_message("[color=yellow]No export files found. Export first: %s.[/color]" % _options_route("E", "export"))
		return

	## ⛔ EVERY FILE HERE CAME FROM list_exports(), SO NO REFUSAL ON THIS PATH IS A DESIGNED
	## FALLBACK — each one is a file the player can see, asked to import, and was told nothing
	## about. Reporting a refusal that the design EXPECTS is how a diagnostic becomes noise
	## (cowir-sprites, 116 of 145 NPCs on the sprite-absence path); that is not this loop.
	var imported = 0
	var refused = 0
	for filename in files:
		var data = ScriptShareManager.import_file(filename)
		if data.is_empty():
			refused += 1
			## "not valid export JSON" was asserted, not known: `import_file` refuses for five
			## reasons and only one of them is bad JSON — a file that vanished since
			## `list_exports()` ran, and a well-formed .json with no 'type'/'version' header,
			## both read as a syntax error here. It records the reason now, so say that instead
			## of guessing, exactly as the four other refusals in this loop already do.
			_log_message("[color=yellow]%s could not be read%s[/color]" % [filename, _refusal_suffix()])
			continue
		match data.get("type", ""):
			"autobattle_bundle":
				## A bundle is the only import that can PARTLY succeed, and it used to report
				## only its successes — "Imported 3 autobattle scripts", in the success colour,
				## whether the bundle held three scripts or five. The skipped ones kept their
				## old scripts and nothing said so.
				var total: int = data.get("scripts", {}).size()
				var count = ScriptShareManager.apply_script_bundle(data)
				if count == 0:
					refused += 1
					_log_message("[color=yellow]%s: no script in the bundle could be applied%s[/color]"
						% [filename, _refusal_suffix()])
				elif count < total:
					## Both counters: some party members changed and some did not, and the
					## player needs to know which half they got.
					imported += count
					refused += 1
					_log_message("[color=yellow]Imported %d of %d autobattle scripts from %s — %d skipped%s[/color]"
						% [count, total, filename, total - count, _refusal_suffix()])
				else:
					imported += count
					_log_message("[color=%s]Imported %d autobattle scripts from %s[/color]" % [AccessibilityPalette.bonus_bbcode(), count, filename])
			"autobattle_script":
				var char_id = data.get("character_id", "")
				## char_id == "" SHORT-CIRCUITS, so apply is never called and last_import_reason()
				## would still hold the PREVIOUS file's reason. Name this one ourselves.
				if char_id == "":
					refused += 1
					_log_message("[color=yellow]%s names no character.[/color]" % filename)
				elif not ScriptShareManager.apply_character_script(char_id, data):
					refused += 1
					_log_message("[color=yellow]%s refused for %s%s[/color]"
						% [filename, char_id, _refusal_suffix()])
				else:
					imported += 1
					_log_message("[color=%s]Imported script for %s[/color]" % [AccessibilityPalette.bonus_bbcode(), char_id])
			"autogrind_rules":
				var before_import: Array = rules.duplicate(true)
				if not ScriptShareManager.apply_autogrind_rules(data):
					refused += 1
					_log_message("[color=yellow]%s: autogrind rules refused%s[/color]"
						% [filename, _refusal_suffix()])
				else:
					imported += 1
					_adopt_applied_rules(before_import, "rules you had before the import")
					_log_message("[color=%s]Imported autogrind rules from %s — %s to undo.[/color]" % [AccessibilityPalette.bonus_bbcode(), filename, _undo_hint(" on an empty slot")])

	## ⛔ WAS UNCONDITIONAL ON imported == 0, WHICH IS AFFIRMATIVELY WRONG AFTER A REFUSAL: the
	## file WAS compatible and was rejected for a reason this UI already knows how to print.
	## Only say it when nothing was refused — otherwise the per-file lines above are the answer.
	if imported == 0 and refused == 0:
		_log_message("[color=yellow]No compatible files to import.[/color]")
	elif imported > 0:
		_build_ui()

	SoundManager.play_ui("menu_select")


func _toggle_permadeath_staking() -> void:
	"""Toggle permadeath staking with a confirmation step when enabling."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot change permadeath stakes while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	if _staking_on():
		# Disable immediately — no confirmation needed to turn it off
		AutogrindSystem.enable_permadeath_staking(false)
		_log_message("[color=%s]Permadeath staking disabled.[/color]" % AccessibilityPalette.bonus_bbcode())
		_build_ui()
		SoundManager.play_ui("menu_select")
		return

	# Enabling — show confirmation dialog
	_show_permadeath_confirmation()


func _show_permadeath_confirmation() -> void:
	"""Show a Win98-style confirmation dialog warning about permanent death risk."""
	# Create overlay
	if _permadeath_open():
		return
	var overlay := ColorRect.new()
	overlay.color = Color(0.0, 0.0, 0.0, 0.7)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 100
	add_child(overlay)
	_permadeath_overlay = overlay

	var dialog := Control.new()
	dialog.name = "PermadeathDialog"
	dialog.size = Vector2(_grew(420), _grew(200))
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x == 0 or vp_size.y == 0:
		vp_size = Vector2(1280, 720)
	dialog.position = (vp_size - dialog.size) / 2.0
	dialog.z_index = 101
	overlay.add_child(dialog)

	var dlg_bg := ColorRect.new()
	dlg_bg.color = PANEL_COLOR
	dlg_bg.size = dialog.size
	dialog.add_child(dlg_bg)
	_add_pixel_border(dialog, dialog.size)

	var title_lbl := Label.new()
	title_lbl.text = "PERMADEATH STAKES"
	title_lbl.position = Vector2(_grew(12), _grew(10))
	title_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title_lbl.add_theme_color_override("font_color", DANGER_COLOR)
	dialog.add_child(title_lbl)

	var warn_lbl := RichTextLabel.new()
	warn_lbl.bbcode_enabled = true
	var _danger: String = AccessibilityPalette.penalty_bbcode()
	warn_lbl.text = "[color=white]Enabling [color=%s]PERMADEATH STAKES[/color] means:\n\n- If your party is wiped, the lowest-HP member [color=%s]DIES PERMANENTLY[/color]\n- Their death is saved to disk and cannot be undone\n- Rewards grow %d%%%% faster as compensation\n\n[color=yellow]Are you sure?[/color][/color]" % [_danger, _danger, AutogrindSystem.staking_growth_bonus_percent()]
	warn_lbl.position = Vector2(_grew(12), _grew(36))
	warn_lbl.size = Vector2(dialog.size.x - _grew(24), _grew(108))
	warn_lbl.add_theme_font_size_override("normal_font_size", TextScale.scaled(14))
	dialog.add_child(warn_lbl)

	# Confirm button
	var confirm_btn := Control.new()
	confirm_btn.name = "ConfirmButton"
	var confirm_sz: Vector2 = _modal_btn_size("YES, ENABLE STAKES")
	var cancel_sz: Vector2 = _modal_btn_size("NO, STAY SAFE")
	var btn_h: float = maxf(confirm_sz.y, cancel_sz.y)
	confirm_btn.size = Vector2(confirm_sz.x, btn_h)
	confirm_btn.position = Vector2(16, dialog.size.y - btn_h - _grew(8))

	var c_bg := ColorRect.new()
	c_bg.color = DANGER_COLOR
	c_bg.size = confirm_btn.size
	confirm_btn.add_child(c_bg)
	_add_pixel_border(confirm_btn, confirm_btn.size)

	var c_lbl := Label.new()
	c_lbl.text = "YES, ENABLE STAKES"
	c_lbl.position = Vector2(4, 0)
	c_lbl.size = Vector2(confirm_btn.size.x - 8, confirm_btn.size.y)
	c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	c_lbl.clip_text = true
	c_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	c_lbl.add_theme_color_override("font_color", Color.WHITE)
	confirm_btn.add_child(c_lbl)

	MenuMouseHelper.make_clickable(confirm_btn, 0, confirm_btn.size.x, confirm_btn.size.y,
		func() -> void: _confirm_permadeath(),
		func() -> void: pass)
	dialog.add_child(confirm_btn)
	_fit_modal_btn(confirm_btn, c_lbl, c_bg)
	_fit_modal_btn.bind(confirm_btn, c_lbl, c_bg).call_deferred()

	# Cancel button
	var cancel_btn := Control.new()
	cancel_btn.name = "CancelButton"
	cancel_btn.size = Vector2(cancel_sz.x, btn_h)
	cancel_btn.position = Vector2(dialog.size.x - cancel_btn.size.x - 16, dialog.size.y - btn_h - _grew(8))

	var ca_bg := ColorRect.new()
	ca_bg.color = Color(0.2, 0.2, 0.2)
	ca_bg.size = cancel_btn.size
	cancel_btn.add_child(ca_bg)
	_add_pixel_border(cancel_btn, cancel_btn.size)

	var ca_lbl := Label.new()
	ca_lbl.text = "NO, STAY SAFE"
	ca_lbl.position = Vector2(_grew(28), _grew(8))
	ca_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	ca_lbl.add_theme_color_override("font_color", Color.WHITE)
	cancel_btn.add_child(ca_lbl)

	MenuMouseHelper.make_clickable(cancel_btn, 0, cancel_btn.size.x, cancel_btn.size.y,
		func() -> void: _cancel_permadeath(),
		func() -> void: pass)
	dialog.add_child(cancel_btn)
	_fit_modal_btn(cancel_btn, ca_lbl, ca_bg)
	_fit_modal_btn.bind(cancel_btn, ca_lbl, ca_bg).call_deferred()
	_seat_modal_buttons(dialog, confirm_btn, cancel_btn)
	_seat_modal_buttons.bind(dialog, confirm_btn, cancel_btn).call_deferred()
	_permadeath_buttons = [confirm_btn, cancel_btn]
	_permadeath_focus = 1
	_paint_permadeath_focus()


func _permadeath_open() -> bool:
	return _permadeath_overlay != null and is_instance_valid(_permadeath_overlay) \
		and not _permadeath_overlay.is_queued_for_deletion()


## Left/Right pick YES or NO, Confirm presses the picked one, Cancel is always NO.
func _permadeath_input(event: InputEvent) -> void:
	var nav: String = MenuNav.step(event)
	if nav == "ui_left" or nav == "ui_right":
		_permadeath_focus = 1 - _permadeath_focus
		_paint_permadeath_focus()
		SoundManager.play_ui("menu_move")
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		if _permadeath_focus == 0:
			_confirm_permadeath()
		else:
			_cancel_permadeath()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_cancel_permadeath()
	get_viewport().set_input_as_handled()


func _paint_permadeath_focus() -> void:
	for i in _permadeath_buttons.size():
		var b = _permadeath_buttons[i]
		if b and is_instance_valid(b):
			b.modulate = Color.WHITE if i == _permadeath_focus else Color(1, 1, 1, 0.45)


func _close_permadeath() -> void:
	if _permadeath_overlay and is_instance_valid(_permadeath_overlay):
		_permadeath_overlay.queue_free()
	_permadeath_overlay = null
	_permadeath_buttons = []


func _confirm_permadeath() -> void:
	_close_permadeath()
	_pad_change_pending = false
	AutogrindSystem.enable_permadeath_staking(true)
	_log_message("[color=%s]PERMADEATH STAKES ENABLED! +%d%%%% efficiency growth.[/color]" % [AccessibilityPalette.penalty_bbcode(), AutogrindSystem.staking_growth_bonus_percent()])
	_build_ui()
	SoundManager.play_ui("menu_select")


func _cancel_permadeath() -> void:
	_close_permadeath()
	SoundManager.play_ui("menu_cancel")
	if _pad_change_pending:
		_pad_change_pending = false
		_build_ui()


func _get_condition_slots_for_row(row_idx: int) -> int:
	"""Get the number of condition columns (including empty AND slot) for a row"""
	if row_idx >= rules.size():
		return 0
	var rule = rules[row_idx]
	var conditions = rule.get("conditions", [])
	var has_always = false
	for c in conditions:
		if c.get("type", "") == "always":
			has_always = true
			break
	var slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		slots += 1
	return slots


func _on_grid_cell_clicked(cell: Control) -> void:
	"""Handle mouse click on a grid cell"""
	var cell_type = cell.get_meta("cell_type")
	var row_idx = cell.get_meta("row")

	cursor_row = row_idx

	match cell_type:
		"condition":
			cursor_col = cell.get_meta("index")
		"empty_condition":
			cursor_col = cell.get_meta("index")
		"action":
			var act_idx = cell.get_meta("index")
			cursor_col = _get_condition_slots_for_row(row_idx) + act_idx
		"empty_action":
			var act_idx = cell.get_meta("index")
			cursor_col = _get_condition_slots_for_row(row_idx) + act_idx
		"toggle":
			cursor_col = _get_max_col_for_row(row_idx)
		"add_rule":
			cursor_row = rules.size()
			cursor_col = 0

	_update_cursor()

	match cell_type:
		"condition", "action", "empty_condition", "empty_action", "add_rule":
			_edit_current_cell()
		"toggle":
			_toggle_current_row()


func _on_grid_cell_hover(cell: Control) -> void:
	"""Handle mouse hover on a grid cell - move cursor highlight"""
	var cell_type = cell.get_meta("cell_type")
	var row_idx = cell.get_meta("row")

	cursor_row = row_idx

	match cell_type:
		"condition":
			cursor_col = cell.get_meta("index")
		"empty_condition":
			cursor_col = cell.get_meta("index")
		"action":
			var act_idx = cell.get_meta("index")
			cursor_col = _get_condition_slots_for_row(row_idx) + act_idx
		"empty_action":
			var act_idx = cell.get_meta("index")
			cursor_col = _get_condition_slots_for_row(row_idx) + act_idx
		"toggle":
			cursor_col = _get_max_col_for_row(row_idx)
		"add_rule":
			cursor_row = rules.size()
			cursor_col = 0

	_update_cursor()


## Closing was the console's ONLY unpersisted exit — edits made and then closed without ever
## starting a grind were dropped. Rejection must NOT block the close: mid-edit rules are
## routinely incomplete, and a console you cannot leave is the worse failure (2026-09-06 wedge).
func _persist_rules_on_close() -> void:
	## Not `rules.is_empty()`: that also skipped a grid the player cleared on purpose, which then came back on the next open.
	if not _rules_loaded:
		return
	if not AutogrindSystem.set_autogrind_rules(rules.duplicate(true)):
		push_warning("[AUTOGRIND] rules NOT saved on close — %d rule(s) failed validation; the last valid set is kept" % rules.size())


## @cowir-controller's transition-seam teardown entry point. Kept as a thin wrapper rather than
## a second implementation: _close_ui already persists, so the seam and the player's own close
## go through ONE checked path and cannot drift apart.
func save_and_close() -> void:
	_close_ui()


func _close_ui() -> void:
	"""Close the UI"""
	_persist_rules_on_close()
	_disconnect_autogrind_signals()
	_hide_monitor()
	SoundManager.play_ui("menu_close")
	closed.emit()


## Memory bound, not a UX choice: the panel has never trimmed, so a long grind grew it without
## limit. RichTextLabel scroll_following shows the tail anyway, and this is far more than anyone
## reads between battles. Lowering it for readability is a separate, deliberate call.
const BATTLE_LOG_MAX_LINES: int = 400

## The log's own record. _build_ui recreates the label empty, and the grind's end, an interrupt and a stop all rebuild.
var _battle_log_lines: Array[String] = []


func _log_message(text: String) -> void:
	"""Log message to battle log"""
	_battle_log_lines.append(text)
	if _battle_log_lines.size() > BATTLE_LOG_MAX_LINES:
		_battle_log_lines = _battle_log_lines.slice(_battle_log_lines.size() - BATTLE_LOG_MAX_LINES)
	if _battle_log and is_instance_valid(_battle_log):
		_battle_log.append_text(text + "\n")
		_trim_battle_log()


func _trim_battle_log() -> void:
	if _battle_log == null or not is_instance_valid(_battle_log):
		return
	if _battle_log.get_line_count() <= BATTLE_LOG_MAX_LINES:
		return
	## From the kept record, markup and all: re-inserting get_parsed_text() stripped every line's colour past the cap.
	_battle_log.text = "\n".join(_battle_log_lines) + "\n"


## HeadlessBattleResolver returns its narration in result["log"] — every attack, heal, formation
## special, status effect and diagnostic — and NOTHING read it. Of the 18 keys _build_results
## returns, this was the only one with zero consumers, so the console showed session stats while
## the fight it is narrating went unseen.
##
## It matters more than a stray key: every named refusal the resolver produces writes HERE.
## "unknown ability", "unmodelled type — no effect", member_ability's does-not-know / lacks-MP,
## the MAX_ROUNDS stalemate reason. A day spent replacing silent failures with refusals that name
## themselves, and none of them reached the player.
##
## SUPPRESSED AT LUDICROUS SPEED, mirroring the established convention rather than inventing one:
## BattleScene:4279 suppresses the round banner at 4x+ "same convention as speech bubbles". At
## ludicrous the point is throughput, not watching, and 45 log sites per battle would bury the
## console's own status lines.
func append_resolver_log(lines: Array) -> void:
	if lines.is_empty():
		return
	if _ludicrous_speed_enabled:
		return
	for line in lines:
		var text := str(line)
		if text.strip_edges() == "":
			continue
		## Narration is plain text, but an id from a pasted share code reaches it unvalidated; [lb] keeps its brackets literal.
		_log_message("[color=#8899aa]%s[/color]" % text.replace("[", "[lb]"))


func _get_corruption_color(val: float) -> Color:
	"""Get color for corruption value"""
	if val < 1.5:
		return Color.LIME
	elif val < 3.0:
		return Color.YELLOW
	elif val < 4.0:
		return WARNING_COLOR
	else:
		return DANGER_COLOR


## ═══════════════════════════════════════════════════════════════════════
## MONITOR MANAGEMENT - Show/hide the real-time grinding dashboard
## ═══════════════════════════════════════════════════════════════════════

func _show_monitor() -> void:
	"""Create and show the autogrind monitor overlay during active grinding"""
	if _monitor and is_instance_valid(_monitor):
		_monitor.visible = true
		return

	_monitor = AutogrindMonitor.new()
	_monitor.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_monitor)

	# Connect monitor signals
	_monitor.pause_requested.connect(_on_monitor_pause)
	_monitor.adjust_rules_requested.connect(_on_monitor_adjust_rules)
	_monitor.exit_requested.connect(_on_monitor_exit)
	if _monitor.has_signal("tier_cycle_requested"):
		_monitor.tier_cycle_requested.connect(func(): tier_cycle_requested.emit())

	# Send initial highlight
	_monitor.add_highlight("Autogrind session started", "success")


func _hide_monitor() -> void:
	"""Hide and clean up the monitor"""
	if _monitor and is_instance_valid(_monitor):
		_monitor.queue_free()
		_monitor = null


func _on_monitor_pause() -> void:
	"""Handle pause request from monitor"""
	_toggle_grinding()


func _on_monitor_adjust_rules() -> void:
	open_rules_editor()


## Opens the mid-grind rules editor and RETURNS it, so a caller owning its own overlay can restore
## that overlay on `closed` — the Tier-1 dashboard lives on GameLoop's CanvasLayer, not on us.
## ⛔ Parented to our PARENT, not to us. `_toggle_grinding` sets `visible = false` for the whole
## grind and only restores it at stop, so `add_child(editor)` put the editor inside an invisible
## node: nothing could ever see it, on the one path that reached here.
## The open editor, so our _input can stand down for it. A grind that STOPS mid-edit calls
## set_grinding(false), which sets `visible = true` again -- then both screens read every press.
var _rules_editor_open: Control = null


func open_rules_editor() -> Control:
	if _monitor and is_instance_valid(_monitor):
		_monitor.visible = false

	# Open the full AutogrindGridEditor so the player can edit rules mid-grind
	var editor = AutogrindGridEditor.new()
	editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	var host: Node = get_parent()
	add_child(editor) if host == null else host.add_child(editor)
	editor.setup(_party)
	_rules_editor_open = editor

	# When the editor closes, sync its saved rules back into our local rules array
	# and restore the monitor
	editor.closed.connect(func() -> void:
		_rules_editor_open = null
		rules = AutogrindSystem.get_autogrind_rules().duplicate(true)
		editor.queue_free()
		if _is_grinding and _monitor and is_instance_valid(_monitor):
			_monitor.visible = true
		elif _is_grinding:
			_show_monitor()
	)

	# Forward saved rules signal so we stay in sync even if the editor emits it
	editor.rules_saved.connect(func(saved_rules: Array) -> void:
		rules = saved_rules.duplicate(true)
	)
	return editor


## The pad's route to the editor's Shift+Tab: this grid is saved to its own profile first, and a refusal keeps it on screen.
func _switch_to_next_profile() -> void:
	if _is_grinding:
		_log_message("[color=yellow]Cannot switch profile while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return
	var count: int = AutogrindSystem.get_autogrind_profiles().size()
	if count < 2:
		_log_message("[color=yellow]Only one profile, so there is nothing to switch to.[/color]")
		SoundManager.play_ui("menu_error")
		return
	if _rules_loaded and not AutogrindSystem.set_autogrind_rules(rules.duplicate(true)):
		_log_message("[color=red]Not switched: fix the highlighted rows first, or switching would lose them.[/color]")
		SoundManager.play_ui("menu_error")
		return
	AutogrindSystem.set_active_autogrind_profile((AutogrindSystem.get_active_autogrind_profile_index() + 1) % count)
	rules = AutogrindSystem.get_autogrind_rules().duplicate(true)
	_undo_snapshot = {}
	cursor_row = 0
	cursor_col = 0
	_log_message("[color=cyan]Profile: %s[/color]" % AutogrindSystem.get_active_autogrind_profile_name())
	_build_ui()
	SoundManager.play_ui("menu_select")


## The pad's route to the editor's Shift+D: opens the rules editor with its own restore prompt up, so both routes ask the same question.
func _restore_shipped_profiles() -> void:
	var editor: Control = _open_rules_editor_from_console()
	if editor:
		editor._show_reset_confirmation()


## The editor reads the SAVED profile and the console adopts it on close, so an unsaved grid is saved first or Back would erase it.
func _open_rules_editor_from_console() -> Control:
	if _rules_loaded and not AutogrindSystem.set_autogrind_rules(rules.duplicate(true)):
		_log_message("[color=red]Not opened: fix the highlighted rows first, or the editor would lose them.[/color]")
		SoundManager.play_ui("menu_error")
		return null
	return open_rules_editor()


func _on_monitor_exit() -> void:
	"""Handle exit request from monitor"""
	if _is_grinding:
		_toggle_grinding()
	_close_ui()


func on_tier_changed(new_tier: int) -> void:
	"""Called by GameLoop when autogrind tier changes.
	Tier 0 (ACCELERATED): Full-screen battles, no overlay.
	Tier 1 (DASHBOARD): Mini battle + dashboard (managed by GameLoop)."""
	_hide_monitor()  # Always hide the old full-screen monitor
	# AutogrindUI stays hidden during all tiers — battles or dashboard are the view


## ═══════════════════════════════════════════════════════════════════════
## UPDATE METHODS - Called by GameLoop during active grinding
## ═══════════════════════════════════════════════════════════════════════

func update_stats(stats: Dictionary) -> void:
	"""Update the monitor with latest grind stats from AutogrindController.
	Called by GameLoop after each battle completes."""
	# Update local state
	_battles_won = stats.get("battles_won", _battles_won)
	_efficiency = stats.get("efficiency", _efficiency)
	_corruption = stats.get("corruption", _corruption)
	_total_exp = stats.get("total_exp", _total_exp)

	# Forward to monitor for real-time dashboard display
	if _monitor and is_instance_valid(_monitor) and _monitor.visible:
		_monitor.refresh(stats, _region_id)

		## Rebuilt from the system's live counts every refresh -- the dict this replaced had zero writes.
		var triggers: Dictionary = _rule_trigger_rows()
		if not triggers.is_empty():
			_monitor.update_rule_triggers(triggers)

		# Auto-generate highlights for notable events
		_check_and_emit_highlights(stats)


func update_party_status() -> void:
	"""Update party member status display during grinding.
	Called by GameLoop after each battle completes."""
	# Rebuild the status panel if it exists
	if _status_panel and is_instance_valid(_status_panel):
		# Rebuild party rows in the status panel
		_rebuild_party_rows()


func _rebuild_party_rows() -> void:
	"""Rebuild party status rows in the status panel without full UI rebuild"""
	if not _status_panel or not is_instance_valid(_status_panel):
		return

	# Remove the rows this panel built, by identity: a y band missed the 5th row at 100% and took the preset/session lines with a small party.
	for row in _party_rows:
		if is_instance_valid(row):
			row.name = "Freed%d" % row.get_instance_id()
			row.queue_free()
	_party_rows.clear()

	# Re-add party rows
	# Tick 269: strict-5 party — was capped at 4.
	var y = _grew(28)
	for i in range(min(_party.size(), 5)):
		var member = _party[i]
		if member is Combatant:
			var row = _create_party_status_row(member, _status_panel.size.x - 16)
			row.name = "PartyRow%d" % i
			row.position = Vector2(8, y)
			_status_panel.add_child(row)
			_party_rows.append(row)
			y += _party_row_h()


func _check_and_emit_highlights(stats: Dictionary) -> void:
	"""Check stats for notable events and emit highlight entries to monitor."""
	if not _monitor or not is_instance_valid(_monitor):
		return

	var corruption = stats.get("corruption", 0.0)
	var efficiency = stats.get("efficiency", 1.0)
	var adaptation = stats.get("adaptation", 0.0)
	var battles = stats.get("battles_won", 0)
	var crack = stats.get("region_crack", 0)

	# Corruption milestones
	if corruption >= 4.0 and (_prev_corruption_milestone < 4.0 or _prev_corruption_milestone == 0.0):
		_monitor.add_highlight("Corruption CRITICAL: %.1f" % corruption, "danger")
		_prev_corruption_milestone = corruption
	elif corruption >= 3.0 and _prev_corruption_milestone < 3.0:
		_monitor.add_highlight("Corruption rising: %.1f" % corruption, "warning")
		_prev_corruption_milestone = corruption
	elif corruption >= 2.0 and _prev_corruption_milestone < 2.0:
		_monitor.add_highlight("Corruption detected: %.1f" % corruption, "warning")
		_prev_corruption_milestone = corruption

	# Efficiency milestones
	if efficiency >= 5.0 and _prev_efficiency_milestone < 5.0:
		_monitor.add_highlight("Efficiency 5x reached", "success")
		_prev_efficiency_milestone = efficiency
	elif efficiency >= 3.0 and _prev_efficiency_milestone < 3.0:
		_monitor.add_highlight("Efficiency 3x reached", "success")
		_prev_efficiency_milestone = efficiency

	# Battle count milestones
	if battles > 0 and battles % 25 == 0 and battles != _prev_battle_milestone:
		_monitor.add_highlight("%d battles completed" % battles, "info")
		_prev_battle_milestone = battles

	# Region crack
	if crack > _prev_crack_level:
		_monitor.add_highlight("Region cracked! Level %d" % crack, "danger")
		_prev_crack_level = crack

	# Adaptation warnings
	if adaptation >= 3.0 and _prev_adaptation_milestone < 3.0:
		_monitor.add_highlight("Monsters fully adapted!", "danger")
		_prev_adaptation_milestone = adaptation
	elif adaptation >= 1.0 and _prev_adaptation_milestone < 1.0:
		_monitor.add_highlight("Monsters adapting to strategies", "warning")
		_prev_adaptation_milestone = adaptation

	# Yield degradation check
	var yield_mult = AutogrindSystem.get_yield_multiplier(_region_id)
	if yield_mult < 0.5 and not _warned_low_yield:
		_monitor.add_highlight("Yield below 50% - consider moving regions", "warning")
		_warned_low_yield = true


## Highlight milestone tracking
var _prev_corruption_milestone: float = 0.0
var _prev_efficiency_milestone: float = 0.0
var _prev_battle_milestone: int = 0
var _prev_crack_level: int = 0
var _prev_adaptation_milestone: float = 0.0
var _warned_low_yield: bool = false


func _on_battle_completed(battle_num: int, results: Dictionary) -> void:
	_battles_won = battle_num
	var exp_gained = results.get("exp_gained", 0)
	_total_exp += exp_gained

	var victory = results.get("victory", true)
	var is_meta_boss = results.get("meta_boss_defeated", false)

	if is_meta_boss and victory:
		var boss_name = results.get("boss_name", "Meta-Boss")
		_log_message("[color=orange]META-BOSS DEFEATED: %s! +%d EXP. Corruption reduced.[/color]" % [boss_name, exp_gained])
		if _monitor and is_instance_valid(_monitor):
			_monitor.add_highlight("META-BOSS DEFEATED: %s! Corruption -" % boss_name, "success")
	elif victory:
		_log_message("[color=%s]Battle #%d: +%d EXP[/color]" % [AccessibilityPalette.bonus_bbcode(), battle_num, exp_gained])
		# Forward victory to monitor highlight
		if _monitor and is_instance_valid(_monitor):
			var yield_mult = results.get("yield_multiplier", 1.0)
			if yield_mult < 0.7:
				_monitor.add_highlight("Battle #%d: +%d EXP (yield: %.0f%%)" % [battle_num, exp_gained, yield_mult * 100.0], "warning")
			# Items
			var items = results.get("items_gained", {})
			for item_id in items:
				if item_id != "gold":
					_monitor.add_highlight("Drop: %s x%d" % [item_id, items[item_id]], "success")
	else:
		_log_message("[color=%s]Battle #%d: Defeat![/color]" % [AccessibilityPalette.penalty_bbcode(), battle_num])
		if _monitor and is_instance_valid(_monitor):
			_monitor.add_highlight("DEFEAT at battle #%d!" % battle_num, "danger")


func _on_efficiency_increased(new_multiplier: float) -> void:
	_efficiency = new_multiplier


func _on_corruption_increased(level: float) -> void:
	_corruption = level
	if level >= 4.0:
		_log_message("[color=%s]Corruption critical: %.1f[/color]" % [AccessibilityPalette.penalty_bbcode(), level])


func _on_interrupt_triggered(reason: String) -> void:
	_log_message("[color=yellow]INTERRUPT: %s[/color]" % reason)
	if _monitor and is_instance_valid(_monitor):
		_monitor.add_highlight("INTERRUPT: %s" % reason, "danger")
	_is_grinding = false
	_hide_monitor()
	_build_ui()


func _on_meta_boss_spawned(boss_name: String) -> void:
	_log_message("[color=orange]META-BOSS APPEARS: %s[/color]" % boss_name)
	if _monitor and is_instance_valid(_monitor):
		_monitor.add_highlight("META-BOSS: %s" % boss_name, "danger")


func _on_system_collapse() -> void:
	AutogrindSystem.collapses_announced = AutogrindSystem.collapse_count
	_log_message("[color=%s]=== SYSTEM COLLAPSE! Reality is fragmenting... ===[/color]" % AccessibilityPalette.penalty_bbcode())
	if _monitor and is_instance_valid(_monitor):
		_monitor.add_highlight("SYSTEM COLLAPSE (#%d)!" % AutogrindSystem.collapse_count, "danger")


func set_grinding(active: bool) -> void:
	"""Set grinding state externally"""
	_is_grinding = active
	if not active:
		_hide_monitor()
		visible = true  # Show config UI again when grinding stops
		## The console comes back on "+ Add Rule", where B closes it. It came back on rule 1's first cell, where B DELETES it: his "B doesn't close" (2026-11-01).
		cursor_row = rules.size()
		cursor_col = 0
	_build_ui()


## ═══════════════════════════════════════════════════════════════════════
## CUSTOM PRESET SAVE/LOAD
## ═══════════════════════════════════════════════════════════════════════

func _save_current_as_preset() -> void:
	"""Save current rules as a custom preset (auto-named by slot)."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot save preset while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	if rules.is_empty():
		_log_message("[color=yellow]No rules to save.[/color]")
		return

	var slot = _custom_presets.size()
	if slot >= MAX_CUSTOM_PRESETS:
		_log_message("[color=yellow]Max %d custom presets. Delete one first: %s.[/color]" % [MAX_CUSTOM_PRESETS, _options_route("D", "delete_preset")])
		return

	var preset = {
		"name": "Custom %d" % (slot + 1),
		"rules": rules.duplicate(true),
		"ludicrous": _ludicrous_speed_enabled,
		"permadeath": _staking_on(),
		"auto_advance": _auto_advance_enabled,
	}
	_custom_presets.append(preset)
	_persist_custom_presets()

	_log_message("[color=%s]Saved as '%s' (slot [%d])[/color]" % [AccessibilityPalette.bonus_bbcode(), preset["name"], slot + 4])
	_build_ui()
	SoundManager.play_ui("menu_select")


func _apply_custom_preset(index: int) -> void:
	"""Apply a saved custom preset by index."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot change preset while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	if index < 0 or index >= _custom_presets.size():
		_log_message("[color=yellow]No custom preset in slot %d.[/color]" % (index + 4))
		return

	var preset = _custom_presets[index]
	var before: Array = rules.duplicate(true)
	rules = preset["rules"].duplicate(true)
	_ludicrous_speed_enabled = preset.get("ludicrous", false)
	_auto_advance_enabled = preset.get("auto_advance", true)

	## Straight to the enforcer, which is also the readout's source -- the if/else set a copy first.
	AutogrindSystem.enable_permadeath_staking(bool(preset.get("permadeath", false)))

	var preset_undo := "" if not _arm_replace_undo(before, "rules you had before the preset") else " — %s to undo the rules" % _undo_hint(" on an empty slot")
	_log_message("[color=cyan]Loaded preset: %s%s[/color]" % [preset["name"], preset_undo])
	_build_ui()
	SoundManager.play_ui("menu_select")


func _delete_last_custom_preset() -> void:
	"""Delete the most recent custom preset."""
	if _is_grinding:
		_log_message("[color=yellow]Cannot delete preset while grinding.[/color]")
		SoundManager.play_ui("menu_error")
		return

	if _custom_presets.is_empty():
		_log_message("[color=yellow]No custom presets to delete.[/color]")
		return

	var removed = _custom_presets.pop_back()
	_persist_custom_presets()
	_log_message("[color=yellow]Deleted preset: %s[/color]" % removed["name"])
	_build_ui()
	SoundManager.play_ui("menu_cancel")


func _persist_custom_presets() -> void:
	"""Save custom presets to user://"""
	## The only write site in this lane without this gate; its two callers do not gate either.
	if AutogrindSystem._test_disable_persistence: return
	_write_presets_atomic(CUSTOM_PRESETS_PATH, _custom_presets, "_save_custom_presets")


## ⛔ open(…, WRITE) TRUNCATES, so serializing after it put the player's authored presets inside a
## window where a crash leaves 0 bytes and no previous copy. Stage, verify the bytes, then rename.
func _write_presets_atomic(path: String, payload: Variant, what: String) -> bool:
	var json_string: String = JSON.stringify(payload, "\t")
	var staged: String = path + ".new"
	var file := FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		push_warning("[AUTOGRIND] %s: could not open %s (error %d) — previous file left intact" % [what, staged, FileAccess.get_open_error()])
		return false
	file.store_string(json_string)
	## store_string returns NOTHING, so a short write is invisible; a rename would carry the
	## partial file into place just as happily. Checked BEFORE the rename, never after.
	var werr: int = file.get_error()
	file.close()
	var expected: int = json_string.to_utf8_buffer().size()
	var chk := FileAccess.open(staged, FileAccess.READ)
	var written: int = chk.get_length() if chk != null else -1
	if chk != null:
		chk.close()
	if werr != OK or written != expected:
		DirAccess.remove_absolute(staged)
		push_warning("[AUTOGRIND] %s: short write to %s (%d of %d bytes, error %d) — previous file left intact" % [what, staged, written, expected, werr])
		return false
	if DirAccess.rename_absolute(staged, path) != OK:
		DirAccess.remove_absolute(staged)
		push_warning("[AUTOGRIND] %s: could not rename %s into place — previous file left intact" % [what, staged])
		return false
	WebSaveStore.keep(path)
	return true



## Keep each entry the console can draw and load (a Dictionary with a rules Array), up to MAX_CUSTOM_PRESETS; warn per drop.
## One hand-edited bad entry used to reach preset.get() in _build_status_panel, aborting it and taking the whole panel with it.
func _presets_from_json(data: Array) -> Array:
	var kept: Array = []
	for i in data.size():
		var e: Variant = data[i]
		if typeof(e) != TYPE_DICTIONARY or typeof((e as Dictionary).get("rules")) != TYPE_ARRAY:
			push_warning("[AUTOGRIND] Custom preset #%d in %s is not a preset with a rules list (%s); skipped, the rest load" % [i + 1, CUSTOM_PRESETS_PATH, str(e).left(60)])
			continue
		if kept.size() >= MAX_CUSTOM_PRESETS:
			push_warning("[AUTOGRIND] %s holds more than %d presets; #%d and later have no number key and were not loaded" % [CUSTOM_PRESETS_PATH, MAX_CUSTOM_PRESETS, i + 1])
			break
		var p: Dictionary = (e as Dictionary).duplicate(true)
		p["name"] = str(p.get("name", "Custom %d" % (kept.size() + 1)))
		kept.append(p)
	return kept


## Every entry the file held, junk included, kept beside it before a load drops any, so the next save cannot lose them; "" if not kept.
func _keep_dropped_presets_copy(entries: Array, path: String) -> String:
	if AutogrindSystem._test_disable_persistence: return ""
	var copy_path: String = path + ".dropped"
	return copy_path if _write_presets_atomic(copy_path, entries, "_keep_dropped_presets_copy") else ""


func _load_custom_presets() -> void:
	"""Load custom presets from user://.

	Tick 323: every failure mode surfaces via push_warning instead of
	silently returning empty. User-authored data file — if the user
	edits it by hand and breaks the JSON, they should see WHY their
	presets vanished. Same 4-stage loud-fail pattern as tick 322
	(BattleEnemySpawner.load_monsters_data).

	The missing-file case stays silent — first-time players have no
	presets file, and warning every launch would be noise."""
	if not FileAccess.file_exists(CUSTOM_PRESETS_PATH):
		return
	var file = FileAccess.open(CUSTOM_PRESETS_PATH, FileAccess.READ)
	if not file:
		push_warning("[AUTOGRIND] Custom presets file at %s exists but FileAccess.open failed (error %d) — file likely locked or permission-denied; presets will not load this session" % [CUSTOM_PRESETS_PATH, FileAccess.get_open_error()])
		return
	var text = file.get_as_text()
	file.close()
	var json = JSON.new()
	if json.parse(text) != OK:
		push_warning("[AUTOGRIND] Custom presets JSON parse error: %s — user-edited file likely has a syntax error; presets will not load this session" % json.get_error_message())
		return
	if not (json.data is Array):
		push_warning("[AUTOGRIND] Custom presets parsed but root is not an Array (got %s) — file shape changed or hand-edited to wrong root; presets will not load this session" % typeof(json.data))
		return
	_custom_presets = _presets_from_json(json.data)
	if _custom_presets.size() < (json.data as Array).size():
		var kept_at: String = _keep_dropped_presets_copy(json.data, CUSTOM_PRESETS_PATH)
		push_warning("[AUTOGRIND] %d of %d entries in %s were not loaded; your next preset save rewrites the file without them. The original is kept at %s" % [(json.data as Array).size() - _custom_presets.size(), (json.data as Array).size(), CUSTOM_PRESETS_PATH, kept_at if kept_at != "" else "(copy FAILED)"])
	print("[AUTOGRIND] Loaded %d custom presets" % _custom_presets.size())
