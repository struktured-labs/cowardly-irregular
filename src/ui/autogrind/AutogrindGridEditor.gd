extends Control
class_name AutogrindGridEditor

## 2D Grid Editor for Autogrind Rules (Party-Level)
## Mirrors the AutobattleGridEditor but operates at the party level:
##   - Conditions are party-level (HP avg, alive count, corruption, etc.)
##   - Actions are autobattle profile assignments per character
##
## Vertical axis = Rules (OR - first match wins, top-to-bottom)
## Horizontal axis = Conditions (AND chain) + Actions (profile assignments)
##
## Controller Mapping:
## - D-Pad: Navigate grid
## - A (Z): Edit selected cell (cycle type/character)
## - B (X): Delete current cell
## - L (Q): Add AND condition
## - R (W): Add action (profile assignment)
## - C: Cycle operator (conditions) or cycle character (actions)
## - -/=: Adjust value (conditions) or cycle profile (actions)
## - Tab: Toggle row enabled/disabled
## - Shift+Tab: Cycle autogrind profiles
## - Shift+D: Restore shipped profiles (confirms first)
## - Shift+R: Rename current profile
## - Start/Escape/Enter: Save and exit

signal closed()
signal rules_saved(rules: Array)

## Grid state
var rules: Array = []
var cursor_row: int = 0
## Vertical scroll so rules past the viewport follow the cursor. The AUTOBATTLE twin has had this
## since it grew past nine rules; this editor never got it, and it has no cap on rules at all.
var _scroll_offset: float = 0.0
var _hover_locked_until_move: bool = false

## Hold-to-repeat. Vertical only: left/right move between CELLS of one rule, and repeating those
## would thrash its fields. The AUTOBATTLE twin got this when it was "the last long list with no
## fast route"; this editor has no cap on rules AT ALL and never got it, nor any paging.
var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))

var cursor_col: int = 0
var is_editing: bool = false

## Party reference for profile lookups
var party: Array = []

## Visual elements
var _title_label: Label
var _status_label: Label
## The status label had one writer that never restored it, so a refusal message would have stuck
## until the editor was rebuilt. The token lets a second flash supersede the first without the
## earlier timer wiping the newer message.
var _status_flash_token: int = 0
var _grid_container: Control
var _cursor: Control
var _profile_label: Label
var _top_band_h: float = GRID_BASE_POS.y  # where the grid starts: below the status line, which steps below a grown pill
var _bottom_band_extra: float = 0.0  # how far the key legend grew UP past its 1.0 band; the grid ends that much higher
var _profile_pill: ColorRect = null  # the profile indicator's backing; sized to its label by _lay_out_top
var _details_panel: Control
var _keyboard: Control = null
var _reset_confirm: Control = null
const VirtualKeyboardClass = preload("res://src/ui/VirtualKeyboard.gd")
const CellMenu := preload("res://src/ui/autogrind/AutogrindCellMenu.gd")
var _cell_menu: CellMenu = null
var _cell_repeat := MenuRepeat.new()
var _rule_composer_overlay: Control = null # RuleComposerOverlay instance; blocks grid input while open
## Set when a pad connects/disconnects while the composer holds the screen; applied when it closes.
var _pad_change_pending: bool = false
var _splash_shown: bool = false # Latches the empty-grid composer splash to once per setup() call
const _RuleComposerOverlayScene := preload("res://src/ui/autobattle/RuleComposerOverlay.tscn")

## Grid layout constants
const CELL_WIDTH = 120
const CELL_INSET := 8.0  # both sides together. At 200% "Battles" needs 111 px of the 120 px cell.
const GRID_BASE_POS := Vector2(130, 50)
const CELL_HEIGHT = 44
const CELL_PADDING = 16
const ROW_SPACING = 24
const CONNECTOR_WIDTH = 40
const CURSOR_COLOR = Color(1.0, 1.0, 0.3)
const MAX_CONDITIONS = 3
## The rule cells' font, named once: _cell_h measures with it and both cell labels draw with it.
const CELL_FONT := 14
## CELL_FONT or the face's body step, so a cell never draws the 1x step (at nominal 10, 14 drew 1x).
static func cell_font() -> int:
	return maxi(CELL_FONT, UiFont.body_px())
const MAX_ACTIONS = 4
const STATUS_DEFAULT_TEXT := "PARTY RULES"
## The longest status this editor flashes; its font is capped on this, not on the short default.
const STATUS_LONGEST_TEXT := "Nothing can follow Stop Grinding -- it ends the session."
const STATUS_FLASH_SECONDS := 2.5

## Party-themed color scheme (dark green/amber - system-level feel)
const PARTY_STYLE = {
	"bg": Color(0.08, 0.1, 0.08),
	"border": Color(0.7, 0.9, 0.5),
	"border_shadow": Color(0.25, 0.35, 0.2),
	"text": Color(0.9, 1.0, 0.85),
	"highlight_bg": Color(0.2, 0.35, 0.15),
	"highlight_text": Color(1.0, 0.9, 0.3),
	"condition_bg": Color(0.15, 0.25, 0.2),
	"action_bg": Color(0.25, 0.2, 0.1)
}

var style: Dictionary = PARTY_STYLE.duplicate()

## Known character IDs for cycling
var known_characters: Array = ["hero", "mira", "zack", "vex"]
var _cell_h_cache: int = 0  # invalidated per rebuild; rules AND Text Size feed it



## "Any" vs a named member — the coarse/fine split must be visible on the cell, or two rules
## that read identically on screen behave differently.
func _member_label(condition: Dictionary) -> String:
	return AutogrindSystem.member_display_name(str(condition.get("member", "")))

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build_ui()
	## Legends here are derived at BUILD time, and this is the screen a player sits on longest.
	## A pad arriving mid-edit left the keyboard legend up; unplugging left pad names for a device
	## that is gone. Godot disconnects Input for us when this editor is freed.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	InputProfileManager.bindings_changed.connect(_on_bindings_changed)  # a rebind, a profile cycle, the Nintendo toggle: no pad event fires


## Same rebuild, same composer deferral; the autobattle editor's twin does the same.
func _on_bindings_changed() -> void:
	_on_joy_connection_changed(-1, false)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	if not is_inside_tree():
		return
	## ⛔ _build_ui frees EVERY child, and the composer, the rename keyboard and the restore prompt are
	## children: a rebuild under one destroyed it (and the name being typed). Defer; each close applies it.
	if _modal_open():
		_pad_change_pending = true
		return
	_build_ui()


## The overlays _input yields to, the same set the autobattle editor's _modal_open guards.
func _modal_open() -> bool:
	for m in [_rule_composer_overlay, _keyboard, _reset_confirm, _cell_menu]:
		if m and is_instance_valid(m):
			return true
	return false


## A pad change deferred under an overlay is applied once the last one closes.
func _apply_pending_pad_change() -> void:
	if _pad_change_pending and not _modal_open() and is_inside_tree():
		_pad_change_pending = false
		_build_ui()


func setup(party_members: Array = []) -> void:
	"""Setup editor with party context"""
	_splash_shown = false
	party = party_members

	# Build known_characters from party if available
	if party.size() > 0:
		known_characters.clear()
		for member in party:
			if member is Combatant:
				known_characters.append(member.combatant_name.to_lower().replace(" ", "_"))

	# Load rules from active autogrind profile
	var loaded_rules = AutogrindSystem.get_autogrind_rules()
	rules = loaded_rules.duplicate(true)

	# Fresh/empty profile: invite composing rules instead of silently seeding the default.
	# On web and Android TV the composer can never answer, so an empty grid starts from the default rule there.
	if rules.size() == 0 and not _splash_shown and LLMContext.compose_offered():
		_splash_shown = true
		if is_inside_tree():
			_show_empty_grid_splash()
		else:
			call_deferred("_show_empty_grid_splash")
		return

	if rules.size() == 0:
		rules.append(_create_default_rule())

	cursor_row = 0
	cursor_col = 0

	if is_inside_tree():
		_build_ui()
		_refresh_grid()
	else:
		call_deferred("_refresh_grid")


func _build_ui() -> void:
	"""Build the editor UI"""
	for child in get_children():
		child.queue_free()

	# Background
	var bg = ColorRect.new()
	bg.color = style.bg
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Mouse: right-click to save and close
	MenuMouseHelper.add_right_click_cancel(bg, func() -> void:
		_save_rules()
		closed.emit()
		SoundManager.play_ui("menu_select")
	)

	# Title
	_title_label = Label.new()
	var profile_name = AutogrindSystem.get_active_autogrind_profile_name()
	_title_label.text = "AUTOGRIND - %s" % profile_name
	_title_label.position = Vector2(16, 8)
	_title_label.add_theme_font_size_override("font_size", TextScale.scaled(14))  # never shrunk; _lay_out_top drops the name instead
	_title_label.add_theme_color_override("font_color", style.text)
	add_child(_title_label)

	# Profile indicator (upper right)
	_build_profile_panel()

	# Details panel (left side - shows strategy overview)
	_build_details_panel()

	# Status label
	_status_label = Label.new()
	## Right-aligned across the free band right of the details panel: at size.x - 140 the longest flash ran ~200 px off the screen at 100%.
	_status_label.position = Vector2(GRID_BASE_POS.x, 28)
	_status_label.size = Vector2(size.x - GRID_BASE_POS.x - 16, 22)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.add_theme_font_size_override("font_size", TextScale.scaled(14))  # never shrunk; the Label grows to its line and _lay_out_top moves the grid down
	_status_label.add_theme_color_override("font_color", style.highlight_text)
	_status_label.text = STATUS_DEFAULT_TEXT
	add_child(_status_label)
	_lay_out_top()

	# Grid container (shifted right for details panel)
	_grid_container = Control.new()
	_grid_container.position = Vector2(GRID_BASE_POS.x, _top_band_h)
	_grid_container.size = Vector2(size.x - 146, size.y - 100 - (_top_band_h - GRID_BASE_POS.y))
	# Without this the rows past the viewport were still DRAWN — over the footer and off the
	# bottom of the screen — because nothing clipped and nothing scrolled.
	_grid_container.clip_contents = true
	add_child(_grid_container)

	# Cursor
	_cursor = Control.new()
	_cursor.z_index = 10
	add_child(_cursor)

	# Button legend
	var legend_bg = ColorRect.new()
	legend_bg.color = Color(0.0, 0.0, 0.0, 0.5)
	## Placed after both lines are measured, below.
	add_child(legend_bg)

	var help1 = Label.new()
	## Face letters derived; Esc/Del stay literal (real keyboard keys). Navigation is "↑↓/D-pad",
	## @cowir-controller's ruling: it is NOT a per-family label — all four directional actions bind
	## arrow key AND d-pad button AND stick axis at once, so every route is always live and there is
	## nothing to branch on. The combined form already ships in DialogueChoiceMenu; 12 legend sites
	## use the ↑↓ glyph form against 5 saying "D-Pad", so this adopts the majority rather than
	## coining a word. "D-Pad" alone named nothing a keyboard player has AND under-reported the stick.
	## ⚠️ FOUR glyphs, not two: this grid is 2D — ui_left/ui_right move cursor_col (:1044/:1050), so
	## "↑↓" would under-report the axes exactly as "D-Pad" under-reported the devices.
	## @cowir-battle's per-surface split: ↑↓ for vertical pickers, ↑↓←→ for a 2D grid.
	## ⚠️ hint_for_action, NOT glyph_for_action: with no pad the latter falls back to the xbox
	## family and prints Ⓐ/Ⓑ at a player holding a keyboard. hint_for_action names the key.
	var g_del: String = "Del"
	var g_ok: String = "Z"
	var g_no: String = "X"
	if InputProfileManager:
		g_del = _delete_token()
		g_ok = InputProfileManager.hint_for_action("ui_accept")
		g_no = InputProfileManager.hint_for_action("ui_cancel")
	## L/R are Nintendo's names for the shoulders — Xbox LB/RB, PlayStation L1/R1. Both are real
	## InputMap actions here (battle_defer :1066, battle_advance :1079), so both derive.
	help1.text = "↑↓←→/D-pad:Navigate  %s:Edit  %s/Esc:Back  %s:Delete  %s:+AND  %s:+Action  RClick:Close" % [
		g_ok, g_no, g_del,
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"),
	]
	help1.text = REMOTE_LEGEND if KeyLabel.remote_only() else KeyLabel.on_tv(help1.text)
	help1.add_theme_font_size_override("font_size", TextScale.scaled(14))
	help1.add_theme_color_override("font_color", style.text.darkened(0.2))
	add_child(help1)

	var help2 = Label.new()
	## "Start" is the XBOX name for ui_menu's button; Nintendo calls it Plus, PlayStation Options.
	## @cowir-battle's resolution, matched so the two editors do not disagree: a pad-only affordance
	## GOES with no pad rather than borrowing someone else's key. help1 already names Esc for Back,
	## and ui_cancel's arm is what saves here (it calls _save_rules), so no way to save is lost.
	help2.text = "%s:Cycle  -/= or %sRStick:Adjust  %s:Toggle  Sh+Tab:Profile  Sh+D:Defaults  K:Compose%s" % [_key_and_pad("C", JOY_BUTTON_Y), _value_button_name(), _key_and_pad("Tab", JOY_BUTTON_Y), _pad_only_token("ui_menu", "Save")]
	if not LLMContext.compose_offered():
		help2.text = help2.text.replace("  K:Compose", "")
	if KeyLabel.remote_only():
		help2.text = ""  # every word of it is a key a remote has not got; OK opens them as a list
	help2.add_theme_font_size_override("font_size", TextScale.scaled(14))
	help2.add_theme_color_override("font_color", style.text.darkened(0.2))
	add_child(help2)

	## Each line keeps its Text Size and wraps at the band; rows stack up from the 1.0 margin and the band and grid make room.
	var row2: float = maxf(16.0, _wrap_in(help2, size.x - 32))
	var row1: float = maxf(16.0, _wrap_in(help1, size.x - 32))
	help2.position = Vector2(16, size.y - 12 - row2)
	help1.position = Vector2(16, help2.position.y - row1)
	legend_bg.position = Vector2(8, help1.position.y - 4)
	legend_bg.size = Vector2(size.x - 16, size.y - 4 - legend_bg.position.y)
	_bottom_band_extra = maxf(0.0, (size.y - 48.0) - legend_bg.position.y)
	if _grid_container and is_instance_valid(_grid_container):
		_grid_container.size.y = size.y - 100 - (_top_band_h - GRID_BASE_POS.y) - _bottom_band_extra


func _build_profile_panel() -> void:
	"""Build profile indicator in upper right"""
	var panel = ColorRect.new()
	panel.color = style.border_shadow
	panel.position = Vector2(size.x - 200, 4)
	panel.size = Vector2(190, 22)
	add_child(panel)
	_profile_pill = panel

	var profile_idx = AutogrindSystem.get_active_autogrind_profile_index()
	var profiles = AutogrindSystem.get_autogrind_profiles()
	var profile_name = "Default"
	if profile_idx < profiles.size():
		profile_name = profiles[profile_idx].get("name", "Default")

	_profile_label = Label.new()
	_profile_label.text = "◀ %d/%d: %s ▶" % [profile_idx + 1, profiles.size(), profile_name]
	_profile_label.position = Vector2(size.x - 195, 6)
	_profile_label.add_theme_font_size_override("font_size", TextScale.scaled(14))  # never shrunk; the pill grows (_lay_out_top)
	_profile_label.add_theme_color_override("font_color", Color.YELLOW)
	add_child(_profile_label)


func _build_details_panel() -> void:
	"""Build the left-side details panel showing strategy overview"""
	_details_panel = Control.new()
	_details_panel.position = Vector2(8, 50)
	_details_panel.size = Vector2(115, 180)
	add_child(_details_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = Color(0.06, 0.08, 0.06, 0.9)
	panel_bg.size = _details_panel.size
	_details_panel.add_child(panel_bg)

	# Party icon
	var icon_bg = ColorRect.new()
	icon_bg.color = style.highlight_bg
	icon_bg.position = Vector2(4, 4)
	icon_bg.size = Vector2(40, 40)
	_details_panel.add_child(icon_bg)

	var icon_label = Label.new()
	icon_label.text = "AG"
	icon_label.position = Vector2(8, 8)
	icon_label.add_theme_font_size_override("font_size", _fit_px(icon_label.text, 20, Vector2(36, 36)))
	icon_label.add_theme_color_override("font_color", style.highlight_text)
	_details_panel.add_child(icon_label)

	# Label
	var type_label = Label.new()
	type_label.text = "Autogrind"
	type_label.position = Vector2(48, 4)
	type_label.add_theme_font_size_override("font_size", _fit_px(type_label.text, 10, Vector2(115 - 48 - 4, 14)))
	type_label.add_theme_color_override("font_color", style.text.darkened(0.2))
	_details_panel.add_child(type_label)

	var scope_label = Label.new()
	scope_label.text = "Party Rules"
	scope_label.position = Vector2(48, 18)
	scope_label.add_theme_font_size_override("font_size", _fit_px(scope_label.text, 12, Vector2(115 - 48 - 4, 30)))
	scope_label.add_theme_color_override("font_color", style.text)
	_details_panel.add_child(scope_label)

	# Show party member list with current profiles
	var y_offset = 52
	for char_id in known_characters:
		var char_name = AutogrindSystem.member_display_name(str(char_id))
		var profile_name = AutobattleSystem.get_active_profile_name(char_id)

		var name_lbl = Label.new()
		name_lbl.text = "%s" % char_name
		name_lbl.position = Vector2(4, y_offset)
		name_lbl.add_theme_font_size_override("font_size", _fit_px(name_lbl.text, 10, Vector2(115 - 8, 13)))
		name_lbl.add_theme_color_override("font_color", Color.WHITE)
		_details_panel.add_child(name_lbl)

		var prof_lbl = Label.new()
		prof_lbl.text = "→ %s" % profile_name
		prof_lbl.position = Vector2(8, y_offset + 12)
		prof_lbl.add_theme_font_size_override("font_size", _fit_px(prof_lbl.text, 9, Vector2(115 - 12, 15)))
		prof_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 0.4))
		_details_panel.add_child(prof_lbl)

		y_offset += 28


func _update_profile_indicator() -> void:
	"""Update profile indicator text"""
	if not _profile_label or not is_instance_valid(_profile_label):
		return

	var profile_idx = AutogrindSystem.get_active_autogrind_profile_index()
	var profiles = AutogrindSystem.get_autogrind_profiles()
	var profile_name = "Default"
	if profile_idx < profiles.size():
		profile_name = profiles[profile_idx].get("name", "Default")

	_profile_label.text = "◀ %d/%d: %s ▶" % [profile_idx + 1, profiles.size(), profile_name]
	_lay_out_top()


## The top band: text grows, never shrinks (it used to be _fit_px'd down to fit fixed boxes). The profile pill keeps
## its old 190 x 22 while its name fits, else grows LEFT and DOWN to hold the label; the status line steps below it.
## The title reads "AUTOGRIND - <name>" when that fits left of the pill, else "AUTOGRIND" (the pill shows the name).
## Measured in the tree after the text is set.
## The 1.0 px of the title and status line, the sizes the top band was laid out for.
const TOP_TITLE_PX := 14
const TOP_STATUS_PX := 14


## How much taller a label's line is now than at `base_px` (0 at Text Size 1.0).
func _line_growth(l: Label, base_px: int) -> float:
	var f: Font = l.get_theme_font("font")
	if f == null:
		return 0.0
	return maxf(0.0, f.get_height(l.get_theme_font_size("font_size")) - f.get_height(base_px))


func _lay_out_top() -> void:
	if _profile_pill == null or _profile_label == null or not _profile_label.is_inside_tree():
		return
	_profile_label.update_minimum_size()
	_profile_label.reset_size()
	var m: Vector2 = _profile_label.get_minimum_size()
	var w: float = maxf(190.0, m.x + 10.0)
	# Leave room for the 'AUTOGRIND' title at the current face size; a long name at 200%+
	# used to grow the pill past x=0.
	var title_f: Font = _title_label.get_theme_font("font") if _title_label else null
	var title_px: int = _title_label.get_theme_font_size("font_size") if _title_label else 14
	var title_w: float = 80.0
	if title_f:
		title_w = title_f.get_string_size("AUTOGRIND", HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	var reserved: float = 16.0 + title_w + 8.0
	var max_w: float = size.x - 10.0 - reserved
	if max_w > 80.0:
		w = minf(w, max_w)
	_profile_pill.position = Vector2(size.x - 10.0 - w, 4.0)
	_profile_pill.size = Vector2(w, maxf(22.0, m.y + 4.0))
	_profile_label.clip_text = true
	_profile_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_label.position = Vector2(_profile_pill.position.x + 5.0, 6.0)
	_profile_label.size = Vector2(w - 10.0, _profile_pill.size.y - 2.0)
	if _title_label and is_instance_valid(_title_label):
		var full: String = "AUTOGRIND - %s" % AutogrindSystem.get_active_autogrind_profile_name()
		var fnt: Font = _title_label.get_theme_font("font")
		var px: int = _title_label.get_theme_font_size("font_size")
		var room: float = _profile_pill.position.x - 8.0 - _title_label.position.x
		_title_label.text = full if fnt == null or fnt.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room else "AUTOGRIND"
		_title_label.update_minimum_size()
		_title_label.reset_size()
	if _status_label and is_instance_valid(_status_label):
		## Each step moves by GROWTH over the 1.0 layout (a line's extra height at the Text Size), so 1.0 is unchanged.
		var below: float = maxf(28.0, _profile_pill.position.y + _profile_pill.size.y + 2.0)
		## autogrind 27592: at 2.0 the title (28 px at y 8) reaches past x 130 and down over the status line's start.
		if _title_label and is_instance_valid(_title_label) and _title_label.position.x + _title_label.get_minimum_size().x > _status_label.position.x:
			below = maxf(below, 28.0 + _line_growth(_title_label, TOP_TITLE_PX))
		_status_label.position.y = below
		## The grid starts below the status line, by the same gap as at 1.0 (status at 28, grid at 50), so a grown pill
		## never pushes the status line into row 0; _update_scroll_offset reads _top_band_h too.
		_top_band_h = maxf(GRID_BASE_POS.y, GRID_BASE_POS.y + (below - 28.0) + _line_growth(_status_label, TOP_STATUS_PX))
		_top_band_h = maxf(_top_band_h, _status_label.position.y + _status_label.size.y + 2.0)
		if _grid_container and is_instance_valid(_grid_container):
			_grid_container.position.y = _top_band_h - _scroll_offset
			_grid_container.size.y = size.y - 100 - (_top_band_h - GRID_BASE_POS.y) - _bottom_band_extra


## ═══════════════════════════════════════════════════════════════════════
## GRID RENDERING
## ═══════════════════════════════════════════════════════════════════════

func _refresh_grid() -> void:
	"""Rebuild the visual grid from rules data"""
	if _rewinding_value:
		return
	for child in _grid_container.get_children():
		child.queue_free()
	_cell_h_cache = 0  # rules and Text Size may both have moved since the last build

	var y_offset = 0
	for row_idx in range(rules.size()):
		var rule = rules[row_idx]
		_draw_rule_row(row_idx, rule, y_offset)
		y_offset += _row_stride()

		if row_idx < rules.size() - 1:
			_draw_or_connector(y_offset - ROW_SPACING / 2)

	_update_cursor()


func _draw_rule_row(row_idx: int, rule: Dictionary, y_offset: float) -> void:
	"""Draw a single rule row"""
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])
	var is_enabled = rule.get("enabled", true)

	var x_offset = 0

	# Row toggle
	var toggle = _create_row_toggle(row_idx, is_enabled)
	toggle.position = Vector2(x_offset, y_offset)
	_grid_container.add_child(toggle)
	x_offset += 24

	# Conditions (AND chain)
	for i in range(conditions.size()):
		var cell = _create_condition_cell(row_idx, i, conditions[i])
		cell.position = Vector2(x_offset, y_offset)
		if not is_enabled:
			cell.modulate.a = 0.4
		_grid_container.add_child(cell)
		_settle_cell_label(cell)
		x_offset += CELL_WIDTH

		if i < conditions.size() - 1:
			var connector = _create_and_connector()
			connector.position = Vector2(x_offset, y_offset)
			_grid_container.add_child(connector)
			x_offset += CONNECTOR_WIDTH
		else:
			x_offset += CELL_PADDING

	# Empty condition hint
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	if conditions.size() < MAX_CONDITIONS and not has_always:
		var hint = _create_empty_condition_hint(row_idx, conditions.size())
		hint.position = Vector2(x_offset, y_offset)
		_grid_container.add_child(hint)
		x_offset += CELL_WIDTH / 2 + CELL_PADDING

	# Arrow connector
	var arrow = _create_arrow_connector()
	arrow.position = Vector2(x_offset + 4, y_offset + _cell_h() / 2 - 6)
	_grid_container.add_child(arrow)
	x_offset += CONNECTOR_WIDTH + 8

	# Actions (profile assignments)
	for i in range(actions.size()):
		var cell = _create_action_cell(row_idx, i, actions[i])
		cell.position = Vector2(x_offset, y_offset)
		if not is_enabled:
			cell.modulate.a = 0.4
		_grid_container.add_child(cell)
		_settle_cell_label(cell)
		x_offset += CELL_WIDTH

		if i < actions.size() - 1:
			var chain = _create_chain_connector()
			chain.position = Vector2(x_offset + 4, y_offset + _cell_h() / 2 - 6)
			_grid_container.add_child(chain)
			x_offset += CELL_PADDING + 16
		else:
			x_offset += CELL_PADDING

	# Empty action hint
	var last_is_stop = actions.size() > 0 and actions[-1].get("type") == "stop_grinding"
	if actions.size() < MAX_ACTIONS and not last_is_stop:
		var hint = _create_empty_action_hint(row_idx, actions.size())
		hint.position = Vector2(x_offset, y_offset)
		_grid_container.add_child(hint)
		x_offset += CELL_WIDTH / 2 + CELL_PADDING

	# Row insert [++]
	var row_btn = _create_row_insert_hint(row_idx)
	row_btn.position = Vector2(x_offset, y_offset)
	_grid_container.add_child(row_btn)


func _create_condition_cell(row_idx: int, cond_idx: int, condition: Dictionary) -> Control:
	"""Create a party-level condition cell"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH, _cell_h())
	cell.set_meta("cell_type", "condition")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", cond_idx)

	var bg = ColorRect.new()
	bg.color = style.condition_bg
	bg.size = Vector2(CELL_WIDTH, _cell_h())
	cell.add_child(bg)

	_add_pixel_border(cell, CELL_WIDTH, _cell_h())

	var label = Label.new()
	## Wrap FIRST: a Label that is not yet wrapping has its whole line as a minimum width, so a grown font clamps the box wider than the cell.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = _format_condition(condition)
	label.position = Vector2(CELL_INSET * 0.5, 4)
	label.add_theme_font_size_override("font_size", _cell_px(label.text, CELL_WIDTH - CELL_INSET))
	label.add_theme_color_override("font_color", style.text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(CELL_WIDTH - CELL_INSET, _cell_h() - 8)
	cell.add_child(label)

	# Mouse: click to edit, hover to highlight
	MenuMouseHelper.make_clickable(cell, cond_idx, CELL_WIDTH, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_action_cell(row_idx: int, act_idx: int, action: Dictionary) -> Control:
	"""Create an action cell (profile assignment or stop grinding)"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH, _cell_h())
	cell.set_meta("cell_type", "action")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", act_idx)

	var bg = ColorRect.new()
	var action_type = action.get("type", "switch_profile")
	if action_type == "stop_grinding":
		bg.color = Color(0.4, 0.1, 0.1)  # Red tint for stop
	else:
		bg.color = style.action_bg
	bg.size = Vector2(CELL_WIDTH, _cell_h())
	cell.add_child(bg)

	_add_pixel_border(cell, CELL_WIDTH, _cell_h())

	var label = Label.new()
	## Wrap FIRST: a Label that is not yet wrapping has its whole line as a minimum width, so a grown font clamps the box wider than the cell.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = _format_action(action)
	var box := _action_text_box(action)
	var head := _icon_head(action)
	label.position = Vector2(box.x, 2.0 + head)
	label.add_theme_font_size_override("font_size", _cell_px(label.text, box.y))
	label.add_theme_color_override("font_color", style.text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(box.y, _cell_h() - 4.0 - head)
	cell.add_child(label)
	if action.get("type", "") == "member_ability" and str(action.get("ability", "")) != "":
		_seat_icon(AbilityIcons.attach_to_cell(cell, str(action.get("ability", ""))), action)

	# Mouse: click to edit, hover to highlight
	MenuMouseHelper.make_clickable(cell, act_idx, CELL_WIDTH, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_empty_condition_hint(row_idx: int, cond_idx: int) -> Control:
	"""Create empty AND condition slot hint"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH / 2, _cell_h())
	cell.set_meta("cell_type", "empty_condition")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", cond_idx)

	var bg = ColorRect.new()
	bg.color = style.condition_bg.darkened(0.5)
	bg.modulate.a = 0.4
	bg.size = Vector2(CELL_WIDTH / 2, _cell_h())
	cell.add_child(bg)

	var label = Label.new()
	label.text = "+AND"
	label.clip_text = true
	label.position = Vector2(2, 4)
	label.size = Vector2(CELL_WIDTH / 2 - 4, _cell_h() - 8)
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 9, label.size))
	label.add_theme_color_override("font_color", style.text.darkened(0.4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add condition, hover to highlight
	MenuMouseHelper.make_clickable(cell, cond_idx, CELL_WIDTH / 2, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_empty_action_hint(row_idx: int, act_idx: int) -> Control:
	"""Create empty action slot hint. Half a cell wide, like the +AND hint: _draw_rule_row advances
	CELL_WIDTH / 2 + CELL_PADDING past it, so a full-width hint ran under the [++] beside it (text, click and cursor)."""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH / 2, _cell_h())
	cell.set_meta("cell_type", "empty_action")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", act_idx)

	var bg = ColorRect.new()
	bg.color = style.action_bg.darkened(0.5)
	bg.modulate.a = 0.4
	bg.size = Vector2(CELL_WIDTH / 2, _cell_h())
	cell.add_child(bg)

	var label = Label.new()
	label.text = "[+R]"
	label.clip_text = true
	label.position = Vector2(2, 4)
	label.size = Vector2(CELL_WIDTH / 2 - 4, _cell_h() - 8)
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 11, label.size))
	label.add_theme_color_override("font_color", style.text.darkened(0.4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add action, hover to highlight
	MenuMouseHelper.make_clickable(cell, act_idx, CELL_WIDTH / 2, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_row_toggle(row_idx: int, is_enabled: bool) -> Control:
	"""Create row enable/disable toggle"""
	var toggle = Control.new()
	toggle.custom_minimum_size = Vector2(20, _cell_h())
	toggle.set_meta("cell_type", "toggle")
	toggle.set_meta("row", row_idx)
	toggle.set_meta("index", -1)

	var check_bg = ColorRect.new()
	check_bg.color = Color(0.1, 0.15, 0.1)
	check_bg.position = Vector2(2, _cell_h() / 2 - 8)
	check_bg.size = Vector2(16, 16)
	toggle.add_child(check_bg)

	if is_enabled:
		var checkmark = Label.new()
		checkmark.text = "✓"
		checkmark.position = Vector2(3, _cell_h() / 2 - 10)
		checkmark.add_theme_font_size_override("font_size", _fit_px(checkmark.text, 14, Vector2(16, 20)))
		checkmark.add_theme_color_override("font_color", Color.GREEN)
		toggle.add_child(checkmark)
	else:
		var xmark = Label.new()
		xmark.text = "✗"
		xmark.position = Vector2(4, _cell_h() / 2 - 10)
		xmark.add_theme_font_size_override("font_size", _fit_px(xmark.text, 14, Vector2(16, 20)))
		xmark.add_theme_color_override("font_color", Color.RED)
		toggle.add_child(xmark)

	# Mouse: click to toggle, hover to highlight
	MenuMouseHelper.make_clickable(toggle, row_idx, 20, _cell_h(),
		func() -> void: _on_grid_cell_clicked(toggle),
		func() -> void: _on_grid_cell_hover(toggle))

	return toggle


func _create_row_insert_hint(row_idx: int) -> Control:
	"""Create [++] row insert button"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(40, _cell_h())
	cell.set_meta("cell_type", "row_insert")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", -2)

	var bg = ColorRect.new()
	bg.color = Color(0.15, 0.2, 0.1).darkened(0.3)
	bg.modulate.a = 0.5
	bg.size = Vector2(40, _cell_h())
	cell.add_child(bg)

	var label = Label.new()
	label.text = "[++]"
	label.clip_text = true
	label.position = Vector2(2, 4)
	label.size = Vector2(36, _cell_h() - 8)
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 10, label.size))
	label.add_theme_color_override("font_color", Color(0.5, 0.7, 0.5))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to insert row, hover to highlight
	MenuMouseHelper.make_clickable(cell, row_idx, 40, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_and_connector() -> Control:
	"""Create AND connector between conditions"""
	var container = Control.new()
	container.custom_minimum_size = Vector2(CONNECTOR_WIDTH, _cell_h())

	var bg = ColorRect.new()
	bg.color = style.highlight_bg.darkened(0.2)
	bg.position = Vector2(4, 8)
	bg.size = Vector2(32, 20)
	container.add_child(bg)

	var label = Label.new()
	label.text = "AND"
	label.position = Vector2(6, 10)
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 10, Vector2(28, 20)))
	label.add_theme_color_override("font_color", style.text)
	container.add_child(label)
	return container


func _create_arrow_connector() -> Label:
	"""Create arrow between conditions and actions"""
	var label = Label.new()
	label.text = "→"
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 16, Vector2(CONNECTOR_WIDTH, _cell_h())))
	label.add_theme_color_override("font_color", style.highlight_text)
	return label


func _create_chain_connector() -> Label:
	"""Create chain connector between actions"""
	var label = Label.new()
	label.text = "→"
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 14, Vector2(CELL_PADDING + 12, _cell_h())))
	label.add_theme_color_override("font_color", style.highlight_text)
	return label


func _draw_or_connector(y_pos: float) -> void:
	"""Draw OR connector between rows"""
	var bg = ColorRect.new()
	bg.color = Color(0.5, 0.3, 0.1, 0.6)
	bg.position = Vector2(4, y_pos - 10)
	bg.size = Vector2(28, 20)
	_grid_container.add_child(bg)

	var label = Label.new()
	label.text = "OR"
	label.position = Vector2(8, y_pos - 8)
	label.add_theme_font_size_override("font_size", _fit_px(label.text, 11, Vector2(24, 20)))
	label.add_theme_color_override("font_color", Color.ORANGE)
	_grid_container.add_child(label)


func _add_pixel_border(cell: Control, w: float, h: float) -> void:
	"""Add Win98-style pixel border"""
	var border_size = 2

	var top = ColorRect.new()
	top.color = style.border
	top.position = Vector2(0, 0)
	top.size = Vector2(w, border_size)
	cell.add_child(top)

	var left = ColorRect.new()
	left.color = style.border
	left.position = Vector2(0, 0)
	left.size = Vector2(border_size, h)
	cell.add_child(left)

	var bottom = ColorRect.new()
	bottom.color = style.border_shadow
	bottom.position = Vector2(0, h - border_size)
	bottom.size = Vector2(w, border_size)
	cell.add_child(bottom)

	var right = ColorRect.new()
	right.color = style.border_shadow
	right.position = Vector2(w - border_size, 0)
	right.size = Vector2(border_size, h)
	cell.add_child(right)


## ═══════════════════════════════════════════════════════════════════════
## FORMATTING
## ═══════════════════════════════════════════════════════════════════════

func _format_condition(condition: Dictionary) -> String:
	"""Format a condition for display (AutogrindSystem owns the words)"""
	return AutogrindSystem.describe_condition(condition)


func _format_action(action: Dictionary) -> String:
	"""Format an autogrind action for display (AutogrindSystem owns the words)"""
	return AutogrindSystem.describe_action(action)


## ═══════════════════════════════════════════════════════════════════════
## CURSOR MANAGEMENT
## ═══════════════════════════════════════════════════════════════════════


## Keep the selected rule row on screen. Ported from AutobattleGridEditor, which solved this for
## the same hand-positioned (non-ScrollContainer) grid: shift _grid_container.position.y and the
## cursor follows for free, because _update_cursor derives cell_pos from that same position.
## Measured, not a general rule (tmp/wrapprobe, 2026-11-07): a 22-char word 113-214 px wide in a 108 px box stays WHOLE under ADAPTIVE at
## 9-17 px while the Label breaks it (a 46-char word at 4x the box does break). _cell_h takes the larger of the two counts, so that case is covered.
const CELL_TEXT_BREAK := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND \
	| TextServer.BREAK_ADAPTIVE
const CELL_TEXT_BREAK_LONG_WORD := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND \
	| TextServer.BREAK_GRAPHEME_BOUND


## The cell height: the tallest wrapped condition or action at the live Text Size, never under the authored 44.
## The width stays fixed on purpose, since a full row already spans most of the screen.
func _cell_h() -> int:
	if _cell_h_cache > 0:
		return _cell_h_cache
	var fnt: Font = get_theme_font("font", "Label")
	var inner: float = float(CELL_WIDTH - CELL_INSET)
	var tallest: float = 0.0
	if fnt:
		var texts: Array = []
		for rule in rules:
			var r: Dictionary = rule as Dictionary
			for cond in r.get("conditions", []):
				texts.append([_format_condition(cond), inner, 0.0])
			for act in r.get("actions", []):
				texts.append([_format_action(act), _action_text_box(act as Dictionary).y, _icon_head(act as Dictionary)])
		for t in texts:
			var px: int = _cell_px(str(t[0]), float(t[1]))
			for flags in [CELL_TEXT_BREAK, CELL_TEXT_BREAK_LONG_WORD]:
				tallest = maxf(tallest, fnt.get_multiline_string_size(str(t[0]), HORIZONTAL_ALIGNMENT_CENTER, float(t[1]), px, -1, flags).y + float(t[2]))
	_cell_h_cache = int(ceil(maxf(float(CELL_HEIGHT), tallest + 8.0)))
	return _cell_h_cache


## A cell's text size: Text Size, held where its longest word stays whole. _cell_h measures with it too.
func _cell_px(text: String, width: float) -> int:
	return TextScale.scaled_to_words(text, cell_font(), width, get_theme_font("font", "Label"))


## Where an action's text sits: a cast carries its ability icon at x 4..20, so its text starts right of it and wraps narrower.
const ICON_TEXT_X := 22.0
func _action_text_box(action: Dictionary) -> Vector2:
	if _icon_head(action) > 0.0:
		return Vector2(2.0, CELL_WIDTH - 4.0)
	if _has_icon(action):
		return Vector2(ICON_TEXT_X, CELL_WIDTH - ICON_TEXT_X - 6.0)
	return Vector2(CELL_INSET * 0.5, CELL_WIDTH - CELL_INSET)


## A label sized before it joins the tree keeps the taller box it needed then: at 80% it stood 9 px past the cell and its words sat low.
func _settle_cell_label(cell: Control) -> void:
	for ch in cell.get_children():
		if ch is Label and (ch as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
			(ch as Label).size = Vector2((ch as Label).size.x, _cell_h() - 4.0 - (ch as Label).position.y)


## A name with a word too wide to stand beside its icon ("Praesidium", 102 px in 82) but not too wide for the cell: the icon goes above it.
const ICON_HEAD := 20.0
func _icon_head(action: Dictionary) -> float:
	var fnt: Font = get_theme_font("font", "Label")
	if fnt == null or not _has_icon(action):
		return 0.0
	var widest := 0.0
	for word in _format_action(action).replace("\n", " ").split(" ", false):
		widest = maxf(widest, fnt.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, mini(cell_font(), TextScale.scaled(cell_font()))).x)
	return ICON_HEAD if widest > CELL_WIDTH - ICON_TEXT_X - 6.0 and widest <= CELL_WIDTH - 4.0 else 0.0


func _has_icon(action: Dictionary) -> bool:
	return str(action.get("type", "")) == "member_ability" and str(action.get("ability", "")) != ""


func _seat_icon(icon: TextureRect, action: Dictionary) -> void:
	if icon != null and _icon_head(action) > 0.0:
		icon.position = Vector2((CELL_WIDTH - icon.size.x) * 0.5, 4.0)


func _row_stride() -> int:
	return _cell_h() + ROW_SPACING


## The widest of a label's authored lines at its own px, measured from its font.
func _widest_line(l: Label) -> float:
	var f: Font = l.get_theme_font("font")
	var px: int = l.get_theme_font_size("font_size")
	var w := 0.0
	for line in l.text.split("\n"):
		w = maxf(w, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return w


## Wraps a label at `width` and returns its drawn height, measured from its font at that width (the Label's own line
## count is stale until it is shaped, so it cannot be read in the frame the text is set).
func _wrap_in(l: Label, width: float) -> float:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f: Font = l.get_theme_font("font")
	var px: int = l.get_theme_font_size("font_size")
	var line: float = f.get_height(px)
	var lines: int = maxi(1, roundi(f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, width, px, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y / line))
	var h: float = line * lines + float(l.get_theme_constant("line_spacing")) * (lines - 1)
	l.size = Vector2(width, h)
	l.update_minimum_size()
	return h


## A short label in a fixed box: the Text Size px, capped where it still fits; never below its authored px.
func _fit_px(text: String, base: int, box: Vector2) -> int:
	var px: int = TextScale.scaled(base)
	var fnt: Font = get_theme_font("font", "Label")
	if fnt == null:
		return px
	while px > base and (fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > box.x or fnt.get_height(px) > box.y):
		px -= 1
	return px


func _update_scroll_offset() -> void:
	if not _grid_container or not is_instance_valid(_grid_container):
		return
	var row_stride: float = float(_row_stride())
	var cursor_y: float = cursor_row * row_stride
	var view_h: float = _grid_container.size.y
	if cursor_y - _scroll_offset < 0.0:
		_scroll_offset = cursor_y
	elif cursor_y + _cell_h() - _scroll_offset > view_h:
		_scroll_offset = cursor_y + _cell_h() - view_h
	# Never past the top: a negative offset would push row 0 down off its anchor.
	_scroll_offset = maxf(0.0, _scroll_offset)
	_grid_container.position.y = _top_band_h - _scroll_offset


func _update_cursor() -> void:
	"""Update cursor visual position"""
	_update_scroll_offset()
	var target_cell = _get_cell_at_cursor()
	if not target_cell:
		_cursor.visible = false
		return

	_cursor.visible = true

	for child in _cursor.get_children():
		child.queue_free()

	var cell_pos = target_cell.global_position - _grid_container.global_position + _grid_container.position
	var cell_size = target_cell.custom_minimum_size if target_cell.custom_minimum_size.x > 0 else Vector2(CELL_WIDTH, _cell_h())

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
	"""Get the cell control at current cursor position"""
	var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	## A rebuild leaves the old cells in the tree until the frame ends; matching one framed the new cell at the old height.
	for child in _grid_container.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("row") and child.get_meta("row") == cursor_row:
			var cell_type = child.get_meta("cell_type")
			var index = child.get_meta("index")

			if cursor_col < conditions.size():
				if cell_type == "condition" and index == cursor_col:
					return child
			elif cursor_col == conditions.size() and conditions.size() < MAX_CONDITIONS and not has_always:
				if cell_type == "empty_condition" and index == cursor_col:
					return child
			else:
				var action_idx = cursor_col - condition_slots

				if cell_type == "action" and index == action_idx:
					return child
				elif cell_type == "empty_action" and action_idx == actions.size():
					return child
				elif cell_type == "row_insert":
					var last_is_stop = actions.size() > 0 and actions[-1].get("type") == "stop_grinding"
					var expected_action_slots = actions.size()
					if actions.size() < MAX_ACTIONS and not last_is_stop:
						expected_action_slots += 1
					if action_idx == expected_action_slots:
						return child

	return null


func _get_max_col_for_row(row_idx: int) -> int:
	"""Get maximum column index for a row"""
	if row_idx < 0 or row_idx >= rules.size():
		return 0

	var rule = rules[row_idx]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	var action_slots = actions.size()

	var last_is_stop = actions.size() > 0 and actions[-1].get("type") == "stop_grinding"
	if actions.size() < MAX_ACTIONS and not last_is_stop:
		action_slots += 1

	# +1 for [++] row insert
	return condition_slots + action_slots


func _is_on_condition_cell() -> bool:
	"""Check if cursor is on a condition cell"""
	if cursor_row >= rules.size():
		return false
	var conditions = rules[cursor_row].get("conditions", [])
	return cursor_col < conditions.size()


func _is_on_action_cell() -> bool:
	"""Check if cursor is on an action cell"""
	if cursor_row >= rules.size():
		return false
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	var action_idx = cursor_col - condition_slots
	return action_idx >= 0 and action_idx < actions.size()


func _get_current_action_index() -> int:
	"""Get the action index at cursor position, or -1"""
	if cursor_row >= rules.size():
		return -1
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])

	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	return cursor_col - condition_slots


## ═══════════════════════════════════════════════════════════════════════
## INPUT HANDLING
## ═══════════════════════════════════════════════════════════════════════

## One owner for a row step, so the press path and the hold path cannot drift apart.
## CLAMPED, not wrapped — matching what the arms did before, and what a long rule list wants.
func _nav_step_row(step: int) -> void:
	var cursor_row_was: int = cursor_row
	if step < 0:
		cursor_row = maxi(0, cursor_row - 1)
	else:
		cursor_row = clampi(cursor_row + 1, 0, maxi(0, rules.size() - 1))
	cursor_col = mini(cursor_col, _get_max_col_for_row(cursor_row))
	_update_cursor()
	if cursor_row != cursor_row_was:
		SoundManager.play_ui("menu_move")
	else:
		SoundManager.play_ui("menu_error")


## ⛔ MenuRepeat POLLS Input, so it inherits NONE of _input's early returns. Every refusal below is
## one _input makes for itself — derived from THIS file, not copied from the autobattle twin, whose
## gates genuinely differ (it has a share picker and a portrait focus; this one has a reset prompt).
func _row_nav_blocked() -> bool:
	if not visible or is_queued_for_deletion():
		return true
	if TutorialHint.is_any_active():
		return true
	if _keyboard and is_instance_valid(_keyboard) and _keyboard.visible:
		return true
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay) and _rule_composer_overlay.visible:
		return true
	if _reset_confirm and is_instance_valid(_reset_confirm):
		return true
	if is_editing or _cell_menu_up():
		return true
	return false


func _process(delta: float) -> void:
	if _cell_menu_up() and visible and not TutorialHint.is_any_active():
		var held := _cell_repeat.tick(delta)
		if held != "":
			_cell_menu.nav(held)
	else:
		_cell_repeat.reset()
	if _row_nav_blocked():
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action != "":
		_nav_step_row(-1 if action == "ui_up" else 1)


func _input(event: InputEvent) -> void:
	"""Handle input for grid navigation and editing"""
	if not visible:
		return
	if event is InputEventMouseMotion:
		_hover_locked_until_move = false

	## Same gate as AutogrindUI: a hint's dismiss press must not also drive this grid.
	if TutorialHint.is_any_active():
		return

	if _keyboard and is_instance_valid(_keyboard) and _keyboard.visible:
		return

	# Rule Composer overlay handles its own input (A/B/R) when open
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay) and _rule_composer_overlay.visible:
		return

	# MenuNav, not a raw read: the stick's Y axis carries no echo flag, so one push stepped this grid
	# five rows. Measured on a 12-rule grid: dpad 1, stick 5. Placed AFTER the keyboard and composer
	# delegations above — step() CONSUMES and its latch is static, so reading it earlier would take
	# the nav those overlays handle themselves.
	var nav: String = MenuNav.step(event)

	# Right stick X only — ui_up/ui_down bind axis 1, so a blanket motion return kills navigation
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_RIGHT_X:
		if _handle_value_stick(event):
			get_viewport().set_input_as_handled()
		return

	# Reset confirmation takes priority over everything below it; Confirm/Back by action, so keyboard X/Z and a pad answer it too
	if _reset_confirm and is_instance_valid(_reset_confirm):
		if event.is_action_pressed("ui_accept") and not event.is_echo():
			_do_reset_to_defaults()
		elif event.is_action_pressed("ui_cancel") and not event.is_echo():
			_dismiss_reset_confirm()
			SoundManager.play_ui("menu_cancel")
		if event.is_pressed():
			get_viewport().set_input_as_handled()
		return

	if _cell_menu_up():
		if nav != "":
			_cell_menu.nav(nav)
		else:
			_cell_menu.press(event)
		if event.is_pressed() or nav != "":
			get_viewport().set_input_as_handled()
		return

	if is_editing:
		return

	## The wheel steps one rule row through the same owner as Up/Down; a long rule list ignored it.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_nav_step_row(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		# A step past the view scrolls a new cell under a still pointer; ignore hover until it moves.
		_hover_locked_until_move = true
		get_viewport().set_input_as_handled()
		return

	# D-Pad navigation - check echo to prevent rapid-fire when holding keys
	if nav == "ui_up":
		_nav_step_row(-1)
		get_viewport().set_input_as_handled()

	elif nav == "ui_down":
		_nav_step_row(1)
		get_viewport().set_input_as_handled()

	elif nav == "ui_left":
		var cursor_col_was: int = cursor_col
		cursor_col = max(0, cursor_col - 1)
		_update_cursor()
		MenuPaging.play_step_cue(cursor_col_was, cursor_col)
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		var cursor_col_was: int = cursor_col
		cursor_col = min(_get_max_col_for_row(cursor_row), cursor_col + 1)
		_update_cursor()
		MenuPaging.play_step_cue(cursor_col_was, cursor_col)
		get_viewport().set_input_as_handled()

	# A button - Edit cell
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_edit_current_cell()
		get_viewport().set_input_as_handled()

	# B / Escape - BACK OUT. Escape binds ui_cancel AND ui_menu, and ui_cancel wins this chain,
	# so Escape deleted a rule and could never close — Leo's wedge, third editor (2026-09-09).
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_save_rules()
		closed.emit()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# Delete rehomed off ui_cancel: Delete/Backspace on a keyboard, X on a pad (both were free)
	elif event is InputEventKey and event.pressed and not event.is_echo() \
			and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		_delete_current_cell()
		get_viewport().set_input_as_handled()

	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X:
		_delete_current_cell()
		get_viewport().set_input_as_handled()

	# L trigger - Add AND condition
	elif event.is_action_pressed("battle_defer"):
		## A condition or the empty "+" slot beside them: the condition side, the same notion R refuses on.
		if cursor_col < _get_condition_slots_for_row(cursor_row):
			_add_and_condition()
		else:
			SoundManager.play_ui("menu_error")
			_flash_status("Put the cursor on a condition to add another.")
		get_viewport().set_input_as_handled()

	# Shift+R must precede battle_advance: that action binds R, and Godot matches an action even
	# when extra modifiers are held, so Shift+R fired Add Action and rename was unreachable.
	# Shift+R - Rename profile
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R and event.shift_pressed:
		_open_rename_profile()
		get_viewport().set_input_as_handled()

	# R trigger - Add action
	elif event.is_action_pressed("battle_advance"):
		_add_action()
		get_viewport().set_input_as_handled()

	# Tab - Toggle row / Shift+Tab - Cycle profiles
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB and event.shift_pressed:
		_cycle_profile()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		_toggle_row_enabled()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# Shift+D - restore the shipped autogrind profiles (destructive, confirms first)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_D and event.shift_pressed:
		_show_reset_confirmation()
		get_viewport().set_input_as_handled()

	# K - Open Rule Composer overlay (compose rules from a natural-language prompt)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_K and not event.shift_pressed and not event.is_echo():
		_open_rule_composer_overlay()
		get_viewport().set_input_as_handled()

	# C key - Cycle operator (conditions) or character (actions)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_C:
		if _is_on_condition_cell():
			_cycle_condition_operator()
		elif _is_on_action_cell():
			_cycle_action_character()
		get_viewport().set_input_as_handled()

	# Gamepad Y - Same as C key
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		if _is_on_condition_cell():
			_cycle_condition_operator()
		elif _is_on_action_cell():
			_cycle_action_character()
		else:
			_toggle_row_enabled()
			SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# -/= - Adjust values (W/S until Advance moved to W — the editor reads Advance as Add Action)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		if _is_on_condition_cell():
			_dial_condition(1)
		elif _is_on_action_cell():
			_cycle_action_profile(1)
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		if _is_on_condition_cell():
			_dial_condition(-1)
		elif _is_on_action_cell():
			_cycle_action_profile(-1)
		get_viewport().set_input_as_handled()

	# Select - the value, one step up and round again: a phone and a SNES-style pad have no right stick
	elif event is InputEventJoypadButton and event.is_action_pressed("battle_toggle_auto"):
		_value_up_and_round()
		get_viewport().set_input_as_handled()

	# Start/Escape/Enter - Save and exit
	elif event.is_action_pressed("ui_menu"):
		_save_rules()
		closed.emit()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# Removed 2026-07-25: raw `button_index in [6, 7, 9, 11]` — Start, L3, L1 and D-pad Up under
	# Godot 4. Shadowed by ui_menu/battle_defer/ui_up, so latent rather than live, but it would
	# save-and-close on navigation for any profile whose ui_menu omits 7. ui_menu handles Start.

	# DEAD as written and left deliberately unrestored: ui_cancel takes ESCAPE and ui_accept takes
	# ENTER, both above. Escape now backs out via ui_cancel; Enter edits a cell.


## ═══════════════════════════════════════════════════════════════════════
## CELL EDITING
## ═══════════════════════════════════════════════════════════════════════

func _edit_current_cell() -> void:
	"""Edit the current cell"""
	var cell = _get_cell_at_cursor()
	if not cell:
		var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
		var conditions = rule.get("conditions", [])
		if cursor_col == conditions.size() and conditions.size() < MAX_CONDITIONS:
			if _add_and_condition():
				SoundManager.play_ui("menu_select")
		return

	var cell_type = cell.get_meta("cell_type")

	if KeyLabel.remote_only() and str(cell_type) in ["condition", "action"]:
		_open_cell_menu(cell)
		return

	if cell_type == "condition":
		_cycle_condition_type()
	elif cell_type == "action":
		_cycle_action_type()
	elif cell_type == "empty_action":
		_add_action()
	elif cell_type == "empty_condition":
		if not _add_and_condition():
			return
	elif cell_type == "row_insert":
		_insert_row_after(cursor_row)

	SoundManager.play_ui("menu_select")


const REMOTE_LEGEND := "↑↓←→:Navigate  OK:Edit, add or delete  Back:Save and close"


func _cell_menu_up() -> bool:
	return _cell_menu != null and is_instance_valid(_cell_menu) and not _cell_menu.is_queued_for_deletion()


func _open_cell_menu(cell: Control) -> void:
	_cell_menu = CellMenu.new()
	add_child(_cell_menu)
	_cell_menu.size = size
	_cell_menu.beside = Rect2(cell.global_position - global_position, cell.size)
	_cell_menu.stepped.connect(_step_cell)
	_cell_menu.done.connect(func():
		_close_cell_menu()
		SoundManager.play_ui("menu_cancel"))
	_cell_menu.show_rows(_cell_title(), _cell_rows())
	SoundManager.play_ui("menu_expand")


func _close_cell_menu() -> void:
	if _cell_menu_up():
		_cell_menu.queue_free()
	_cell_menu = null
	_apply_pending_pad_change()


func _cell_title() -> String:
	var rule: Dictionary = rules[cursor_row]
	var said: String = _format_condition(rule["conditions"][cursor_col]) if _is_on_condition_cell() else _format_action(rule["actions"][_get_current_action_index()])
	return said.replace("\n", " ")


## A row per thing this cell can change. Each calls what the key calls, so a refusal says the same words.
func _cell_rows() -> Array:
	var rule: Dictionary = rules[cursor_row]
	var out: Array = []
	if _is_on_condition_cell():
		var type := str(rule["conditions"][cursor_col].get("type", "always"))
		out.append({"id": "type", "label": "What it checks", "dial": true})
		if not AutogrindSystem.NULLARY_CONDITIONS.has(type):
			if not AutogrindSystem.NAMED_VALUE_CONDITIONS.has(type):
				out.append({"id": "operator", "label": "Comparison", "dial": true})
			out.append({"id": "value", "label": "Value", "dial": true})
	else:
		var stops: bool = str(rule["actions"][_get_current_action_index()].get("type", "")) == "stop_grinding"
		if not stops:
			out.append({"id": "character", "label": "Who", "dial": true})
			out.append({"id": "profile", "label": "Profile", "dial": true})
		out.append({"id": "kind", "label": "Switch a profile instead" if stops else "Stop grinding instead", "dial": false})
	out.append({"id": "rule", "label": "This rule: %s" % ("ON" if bool(rule.get("enabled", true)) else "OFF"), "dial": true})
	out.append({"id": "delete", "label": "Delete this %s" % ("condition" if _is_on_condition_cell() else "action"), "dial": false})
	return out


func _step_cell(id: String, dir: int) -> void:
	match id:
		"type":
			_cycle_condition_type(dir)
			SoundManager.play_ui("menu_select")
		"operator":
			_cycle_condition_operator(dir)
		"value":
			_dial_condition(dir)
		"character":
			_cycle_action_character(dir)
		"profile":
			_cycle_action_profile(dir)
		"kind":
			var action: Dictionary = rules[cursor_row]["actions"][_get_current_action_index()]
			if str(action.get("type", "")) == "stop_grinding":
				_make_it_switch(action)
			else:
				_make_it_stop(action)
			SoundManager.play_ui("menu_select")
			_refresh_grid()
		"rule":
			_toggle_row_enabled()
			SoundManager.play_ui("menu_select")
		"delete":
			_close_cell_menu()
			_delete_current_cell()
			return
	if _cell_menu_up():
		_cell_menu.show_rows(_cell_title(), _cell_rows())


func _cycle_condition_type(dir: int = 1) -> void:
	"""Cycle through party condition types (A button)"""
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	if cursor_col >= conditions.size():
		return

	var cond = conditions[cursor_col]
	## ⛔ FROM AutogrindSystem, WHICH OWNS THE GRAMMAR. This function used to carry its own 12-entry
	## type list and its own value table, and wrote `op = "<"` for every numeric type. Six of the
	## nine that take an operator were wrong, five of them INVERTED: cycling to Battles produced
	## `battles_done < 50`, true from battle zero and false forever after 50 — the exact inverse of
	## "after 50 battles", which is the only reason anyone adds that condition. Same for Reached Lv,
	## Corrupt, Effic and Inv Items. The console had the right defaults all along, one file away.
	## ⚠️ AND IT WAS STICKY, WHICH IS WORSE THAN WRONG-ONCE: the op was written only `if not
	## cond.has("op")`, so a cell that started life as Party HP% kept `<` through every later type.
	## The operator belonged to whichever type the cell was FIRST, not the one it shows now.
	## The private list also omitted win_streak and time_elapsed, which the evaluator supports and
	## _format_condition already renders — conditions the editor could display and never offer.
	var types: Array = AutogrindSystem.party_level_condition_ids()
	var current_type = cond.get("type", "always")
	var idx = types.find(current_type)
	idx = wrapi(idx + dir, 0, types.size())
	var new_type: String = str(types[idx])
	cond["type"] = new_type

	## Reset BOTH on a type change rather than filling only what is absent: the type IS the question,
	## so an op and value carried over from the previous one are answers to a different one.
	var defaults: Dictionary = AutogrindSystem.condition_defaults_for(new_type)
	cond["op"] = defaults.get("op", "<")
	cond["value"] = defaults.get("value", 0)

	_refresh_grid()


## Says WHY an edit was refused. The editor already beeps for seven refusals and explains none of
## them, and the two caps it enforces -- MAX_ACTIONS and MAX_CONDITIONS -- appear in no player-facing
## string anywhere in the game, so the number the player is up against is unreadable.
func _flash_status(msg: String) -> void:
	if _status_label == null or not is_instance_valid(_status_label):
		return
	_status_label.text = msg
	_status_flash_token += 1
	var token: int = _status_flash_token
	await get_tree().create_timer(STATUS_FLASH_SECONDS).timeout
	if _status_label and is_instance_valid(_status_label) and token == _status_flash_token:
		_status_label.text = STATUS_DEFAULT_TEXT


func _cycle_condition_operator(dir: int = 1) -> void:
	"""Cycle through operators (C key)"""
	var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
	var conditions = rule.get("conditions", [])
	if cursor_col >= conditions.size():
		return

	var cond = conditions[cursor_col]
	## member_status compares a name, never an op, and every NULLARY type reads none: cycling one wrote an op nothing reads and clicked as a change.
	var t := str(cond.get("type", "always"))
	if AutogrindSystem.NULLARY_CONDITIONS.has(t) or AutogrindSystem.NAMED_VALUE_CONDITIONS.has(t):
		SoundManager.play_ui("menu_error")
		_flash_status(AutobattleGridEditor.OPERATOR_REFUSAL)
		return

	var operators = ["<", "<=", "==", ">=", ">", "!="]
	var current_op = cond.get("op", "<")
	var idx = operators.find(current_op)
	idx = wrapi(idx + dir, 0, operators.size())
	cond["op"] = operators[idx]

	SoundManager.play_ui("menu_select")
	_refresh_grid()


## The pad's value dial. Every face button and BOTH triggers are already bound in this editor
## (A type, Y operator, X delete, L/R +AND/+Action, Start save), and W/S had no pad route — so a
## controller could pick a condition's type and its operator but never its NUMBER, which is the
## part that makes a rule mean anything. Right stick is free here and in the autobattle editor.
const VALUE_STICK_DEADZONE := 0.6

var _value_stick_latched: bool = false


## One step per push, re-armed by returning to centre — an axis repeats every frame while held.
func _handle_value_stick(event: InputEventJoypadMotion) -> bool:
	if absf(event.axis_value) < VALUE_STICK_DEADZONE:
		_value_stick_latched = false
		return false
	if _value_stick_latched:
		return true
	_value_stick_latched = true
	var delta: int = 1 if event.axis_value > 0.0 else -1
	if _is_on_condition_cell():
		_dial_condition(delta)
	elif _is_on_action_cell():
		_cycle_action_profile(delta)
	return true


func _adjust_condition_value(delta: int) -> void:
	"""Adjust condition value (-/= keys)"""
	var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
	var conditions = rule.get("conditions", [])
	if cursor_col >= conditions.size():
		return

	var cond = conditions[cursor_col]
	var cond_type = cond.get("type", "always")
	## ⛔ ASK THE GRAMMAR, DO NOT RE-LIST IT. This hand-listed three of NULLARY_CONDITIONS' FIVE, so
	## dialling Member Dead or Member Injured moved a `value` nothing reads — member_injured returns
	## check_new_injuries() > 0, and member_dead goes through _member_predicate, which reads `member`.
	## The grammar already owns the set; a copy beside it drifted the moment the set grew.
	if AutogrindSystem.NULLARY_CONDITIONS.has(cond_type):
		return

	## A named-value condition walks the autobattle grid's status list, so both grids offer one list and a rule can watch for blind or silence, not only poison.
	if AutogrindSystem.NAMED_VALUE_CONDITIONS.has(cond_type):
		var ring: Array = AutobattleGridEditor.payload_vocabulary("status")
		var at: int = ring.find(Combatant.resolve_status_alias(str(cond.get("value", ""))))
		cond["value"] = ring[wrapi(at + delta, 0, ring.size())] if at >= 0 else ring[0]
		_refresh_grid()
		return

	var current_value = cond.get("value", 50)
	## A value that is not a number has no numeric dial; `+ delta * step` on a String aborts.
	if not (current_value is int or current_value is float):
		return
	var step = 5

	match cond_type:
		"alive_count":
			step = 1
		"corruption", "efficiency":
			step = 1
		"battles_done":
			step = 10
		"inventory_items":
			step = 5
		"reached_level":
			step = 1

	# Different clamp ranges per type
	var min_val = 0
	var max_val = 100
	match cond_type:
		"alive_count":
			max_val = 4
		"corruption":
			max_val = 10
		"efficiency":
			max_val = 10
		"battles_done":
			max_val = 999
		"inventory_items":
			max_val = 200
		"reached_level":
			min_val = 1
			max_val = 99

	current_value = clamp(current_value + delta * step, min_val, max_val)
	cond["value"] = current_value
	_refresh_grid()


## A dial press heard as menu_move only when the condition changed; otherwise menu_error and the reason.
func _dial_condition(delta: int) -> bool:
	var conditions: Array = rules[cursor_row].get("conditions", []) if cursor_row >= 0 and cursor_row < rules.size() else []
	if cursor_col < 0 or cursor_col >= conditions.size() or not (conditions[cursor_col] is Dictionary):
		return false
	var cond: Dictionary = conditions[cursor_col]
	var before: Dictionary = cond.duplicate(true)
	_adjust_condition_value(delta)
	if cond != before:
		SoundManager.play_ui("menu_move")
		return true
	var why := AutobattleGridEditor.dial_refusal(AutogrindSystem.NULLARY_CONDITIONS.has(str(cond.get("type", ""))))
	SoundManager.play_ui("menu_error")
	_flash_status(why)
	return false


func _cycle_action_type() -> void:
	"""Cycle action type: switch_profile <-> stop_grinding (A button)"""
	var rule = rules[cursor_row]
	var actions = rule.get("actions", [])
	var action_idx = _get_current_action_index()
	if action_idx < 0 or action_idx >= actions.size():
		return

	var action = actions[action_idx]
	var current_type = action.get("type", "switch_profile")

	if current_type == "switch_profile":
		# Cycle through profiles for current character first
		var char_id = action.get("character_id", "hero")
		var profile_idx = action.get("profile_index", 0)
		var char_profiles = AutobattleSystem.get_character_profiles(char_id)

		if profile_idx < char_profiles.size() - 1:
			# Next profile for same character
			action["profile_index"] = profile_idx + 1
		else:
			# Cycle to next character
			var char_idx = known_characters.find(char_id)
			if char_idx < known_characters.size() - 1:
				action["character_id"] = known_characters[char_idx + 1]
				action["profile_index"] = 0
			else:
				# After last character, switch to stop_grinding
				_make_it_stop(action)
	else:
		# Back to switch_profile with first character
		_make_it_switch(action)

	_refresh_grid()


func _make_it_stop(action: Dictionary) -> void:
	action["type"] = "stop_grinding"
	action.erase("character_id")
	action.erase("profile_index")


func _make_it_switch(action: Dictionary) -> void:
	action["type"] = "switch_profile"
	action["character_id"] = known_characters[0] if known_characters.size() > 0 else "hero"
	action["profile_index"] = 0


func _cycle_action_character(dir: int = 1) -> void:
	"""Cycle the target character on an action cell (C key)"""
	var rule = rules[cursor_row]
	var actions = rule.get("actions", [])
	var action_idx = _get_current_action_index()
	if action_idx < 0 or action_idx >= actions.size():
		return

	var action = actions[action_idx]
	if action.get("type") != "switch_profile":
		_refuse_action_cycle(character_refusal(action))
		return

	var char_id = action.get("character_id", "hero")
	var char_idx = known_characters.find(char_id)
	char_idx = wrapi(char_idx + dir, 0, known_characters.size())
	action["character_id"] = known_characters[char_idx]
	# Reset profile to 0 when switching character
	action["profile_index"] = 0

	SoundManager.play_ui("menu_select")
	_refresh_grid()


## The verb owns its sound: menu_move when the profile changed, menu_error and the reason when nothing could.
var _rewinding_value := false


## One button, so the top steps back round to the bottom; the stick and -/= still stop at both ends.
func _value_up_and_round() -> void:
	if _is_on_action_cell():
		_cycle_action_profile(1)
		return
	if not _is_on_condition_cell():
		SoundManager.play_ui("menu_error")
		_flash_status("Put the cursor on a condition to change its value.")
		return
	var cond: Dictionary = rules[cursor_row]["conditions"][cursor_col]
	var top: Dictionary = cond.duplicate(true)
	_rewinding_value = true
	_adjust_condition_value(1)
	if cond == top:
		for _i in 200:
			var before: Dictionary = cond.duplicate(true)
			_adjust_condition_value(-1)
			if cond == before:
				break
	_rewinding_value = false
	if cond == top:
		_dial_condition(1)
		return
	SoundManager.play_ui("menu_move")
	_refresh_grid()


func _cycle_action_profile(direction: int) -> bool:
	"""Cycle the profile index on an action cell (-/= keys)"""
	var rule = rules[cursor_row]
	var actions = rule.get("actions", [])
	var action_idx = _get_current_action_index()
	if action_idx < 0 or action_idx >= actions.size():
		return false

	var action = actions[action_idx]
	if action.get("type") != "switch_profile":
		return _refuse_action_cycle(profile_refusal(action))

	var char_id = action.get("character_id", "hero")
	var profile_idx = action.get("profile_index", 0)
	var char_profiles = AutobattleSystem.get_character_profiles(char_id)
	if char_profiles.size() <= 1:
		return _refuse_action_cycle(one_profile_refusal(str(char_id)))

	profile_idx = (profile_idx + direction) % max(char_profiles.size(), 1)
	if profile_idx < 0:
		profile_idx = char_profiles.size() - 1

	action["profile_index"] = profile_idx
	_refresh_grid()
	SoundManager.play_ui("menu_move")
	return true


## The action as the grid shows it, on one line: "Use Potions", "Stop Grinding".
static func action_words(action: Dictionary) -> String:
	var words := AutogrindSystem.describe_action(action).replace("\n", " ")
	return words.capitalize() if words == words.to_upper() else words


static func profile_refusal(action: Dictionary) -> String:
	return "%s has no profile to change." % action_words(action)


static func character_refusal(action: Dictionary) -> String:
	return "%s has no character to change." % action_words(action)


static func one_profile_refusal(char_id: String) -> String:
	var who := "The whole party" if char_id == AutogrindSystem.ALL_PARTY else AutogrindSystem.member_display_name(char_id)
	return "%s has only one profile." % who


## An action-cell press that cannot change anything: heard as menu_error and explained in the status line.
func _refuse_action_cycle(why: String) -> bool:
	SoundManager.play_ui("menu_error")
	_flash_status(why)
	return false

## ═══════════════════════════════════════════════════════════════════════
## STRUCTURAL EDITS
## ═══════════════════════════════════════════════════════════════════════

## True when a condition was added; a refusal (ALWAYS row, or full) was silent and is now heard and explained.
func _add_and_condition() -> bool:
	"""Add an AND condition to current row"""
	if cursor_row < 0 or cursor_row >= rules.size():
		return false
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var why := AutobattleGridEditor.and_condition_refusal(conditions, MAX_CONDITIONS)
	if why != "":
		SoundManager.play_ui("menu_error")
		_flash_status(why)
		return false
	conditions.append({"type": "party_hp_avg", "op": "<", "value": 50})
	rule["conditions"] = conditions
	cursor_col = conditions.size() - 1
	_refresh_grid()
	SoundManager.play_ui("menu_expand")
	return true


func _add_action() -> void:
	"""Add a new action to current rule"""
	if cursor_row < 0 or cursor_row >= rules.size():
		return
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	if cursor_col < condition_slots:
		SoundManager.play_ui("menu_error")
		_flash_status("Put the cursor on the action side to add an action.")
		return

	if actions.size() > 0 and actions[-1].get("type") == "stop_grinding":
		SoundManager.play_ui("menu_error")
		_flash_status("Nothing can follow Stop Grinding -- it ends the session.")
		return

	if actions.size() >= MAX_ACTIONS:
		## DERIVED from the cap, never typed: a message naming a different number than the check
		## enforces is worse than no message.
		_flash_status("This rule is full -- %d actions max." % MAX_ACTIONS)
		SoundManager.play_ui("menu_error")
		return

	# Add a profile switch for the next character not already assigned
	var assigned_chars = []
	for act in actions:
		if act.get("type") == "switch_profile":
			assigned_chars.append(act.get("character_id", ""))

	var new_char = "hero"
	for char_id in known_characters:
		if char_id not in assigned_chars:
			new_char = char_id
			break

	actions.append({"type": "switch_profile", "character_id": new_char, "profile_index": 0})
	rule["actions"] = actions

	cursor_col = condition_slots + actions.size() - 1

	_refresh_grid()
	SoundManager.play_ui("advance_queue")


func _insert_row_after(row_idx: int) -> void:
	"""Insert a new rule row after the specified row"""
	var new_rule = _create_default_rule()
	rules.insert(row_idx + 1, new_rule)
	cursor_row = row_idx + 1
	cursor_col = 0
	_refresh_grid()
	SoundManager.play_ui("menu_expand")


func _toggle_row_enabled() -> void:
	"""Toggle enabled state of current row"""
	if cursor_row >= rules.size():
		return
	var rule = rules[cursor_row]
	rule["enabled"] = not rule.get("enabled", true)
	_refresh_grid()


## The same words the autobattle editor says for the same refusals (cowir-sfx 29185).
const NOTHING_TO_DELETE := "Nothing to delete here."
const ONLY_RULE_KEEPS_ITS_CONDITION := "The only rule keeps its last condition. Change it instead."


func _delete_current_cell() -> void:
	"""Delete the current cell"""
	if cursor_row < 0 or cursor_row >= rules.size():
		return
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	if cursor_col < conditions.size():
		# Deleting a condition
		if conditions.size() > 1:
			conditions.remove_at(cursor_col)
			rule["conditions"] = conditions
			cursor_col = max(0, cursor_col - 1)
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
		elif rules.size() > 1:
			rules.remove_at(cursor_row)
			cursor_row = max(0, cursor_row - 1)
			cursor_col = 0
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
		else:
			SoundManager.play_ui("menu_error")
			_flash_status(ONLY_RULE_KEEPS_ITS_CONDITION)
	elif cursor_col < condition_slots:
		SoundManager.play_ui("menu_error")
		_flash_status(NOTHING_TO_DELETE)
	else:
		var action_idx = cursor_col - condition_slots
		if action_idx < actions.size():
			actions.remove_at(action_idx)
			rule["actions"] = actions

			if actions.size() == 0:
				actions.append({"type": "switch_profile", "character_id": "hero", "profile_index": 0})
				rule["actions"] = actions

			cursor_col = min(cursor_col, condition_slots + actions.size() - 1)
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
		else:
			SoundManager.play_ui("menu_error")
			_flash_status(NOTHING_TO_DELETE)


func _get_condition_slots_for_row(row_idx: int) -> int:
	"""Get the number of condition columns (including empty AND slot) for a row"""
	if row_idx < 0 or row_idx >= rules.size():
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
			# Toggle is not in cursor column mapping - just set row
			pass
		"row_insert":
			cursor_col = _get_max_col_for_row(row_idx)

	_update_cursor()

	match cell_type:
		"condition", "action", "empty_condition", "empty_action":
			_edit_current_cell()
		"toggle":
			_toggle_row_enabled()
			SoundManager.play_ui("menu_select")
		"row_insert":
			_insert_row_after(row_idx)


func _on_grid_cell_hover(cell: Control) -> void:
	"""Handle mouse hover on a grid cell - move cursor highlight"""
	if _hover_locked_until_move:
		return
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
			pass  # Toggle not in cursor column mapping
		"row_insert":
			cursor_col = _get_max_col_for_row(row_idx)

	_update_cursor()


func _create_default_rule() -> Dictionary:
	"""Create a default autogrind rule"""
	return {
		"conditions": [{"type": "always"}],
		"actions": [{"type": "switch_profile", "character_id": "hero", "profile_index": 0}],
		"enabled": true
	}


## ═══════════════════════════════════════════════════════════════════════
## RULE COMPOSER
## ═══════════════════════════════════════════════════════════════════════

## Closing the composer without installing: the cancel and the reset prompt share it, so the drawn grid and `rules` cannot disagree after either.
func _dismiss_composer() -> void:
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		_rule_composer_overlay.queue_free()
	_rule_composer_overlay = null
	## Cancelling performs no action, so nothing else would rebuild and the legend would stay
	## stale for the rest of the session. The install path reloads on its own.
	if rules.is_empty():
		# The empty-profile splash opened the composer before any grid existed; cancelling must leave one to edit.
		rules.append(_create_default_rule())
		cursor_row = 0
		cursor_col = 0
		_pad_change_pending = false
		_build_ui()
		_refresh_grid()
	else:
		_apply_pending_pad_change()


func _open_rule_composer_overlay() -> void:
	"""Open the Rule Composer overlay for the party-level autogrind rules"""
	if not LLMContext.compose_offered():
		SoundManager.play_ui("menu_error")
		return
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		return
	_rule_composer_overlay = _RuleComposerOverlayScene.instantiate()
	add_child(_rule_composer_overlay)
	_rule_composer_overlay.installed.connect(_on_composer_installed)
	_rule_composer_overlay.cancelled.connect(_dismiss_composer)
	_rule_composer_overlay.open("autogrind", "", rules.duplicate(true))
	SoundManager.play_ui("menu_select")


func _on_composer_installed(profile_index: int) -> void:
	"""RuleComposerOverlay confirmed a composition -- reload the grid from the resulting profile"""
	var full_title: String = _composed_title()
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		_rule_composer_overlay.queue_free()
	_rule_composer_overlay = null
	if profile_index >= 0:
		AutogrindSystem.set_active_autogrind_profile(profile_index)
	rules = AutogrindSystem.get_autogrind_rules().duplicate(true)
	if rules.size() == 0:
		rules.append(_create_default_rule())
	cursor_row = 0
	cursor_col = 0
	_build_ui()
	_refresh_grid()
	if _status_label and is_instance_valid(_status_label):
		_status_label.text = "Composed autogrind rules installed" + ((": \"%s\"" % full_title) if not full_title.is_empty() else "")


## The composition's full title, read before the overlay is freed. A profile name is capped (PROFILE_NAME_MAX), so the
## install line is where the player reads the whole title the composer gave it.
func _composed_title() -> String:
	if _rule_composer_overlay == null or not is_instance_valid(_rule_composer_overlay):
		return ""
	var comp = _rule_composer_overlay.get("_last_composition")
	return str((comp as Dictionary).get("name", "")) if comp is Dictionary else ""


func _show_empty_grid_splash() -> void:
	"""Fresh/empty autogrind profile -- open the composer directly"""
	_open_rule_composer_overlay()


## ═══════════════════════════════════════════════════════════════════════
## PROFILE MANAGEMENT
## ═══════════════════════════════════════════════════════════════════════

func _cycle_profile() -> void:
	"""Cycle to next autogrind profile (Shift+Tab)"""
	var profiles = AutogrindSystem.get_autogrind_profiles()
	if profiles.size() < 2:
		SoundManager.play_ui("menu_error")
		_flash_status("There is only one grind profile.")
		return

	_save_rules()

	var current_idx = AutogrindSystem.get_active_autogrind_profile_index()
	var next_idx = (current_idx + 1) % profiles.size()
	AutogrindSystem.set_active_autogrind_profile(next_idx)

	rules = AutogrindSystem.get_autogrind_rules().duplicate(true)
	if rules.size() == 0:
		rules.append(_create_default_rule())

	cursor_row = 0
	cursor_col = 0

	_build_ui()
	_refresh_grid()

	SoundManager.play_ui("menu_select")


## Shipped profiles are otherwise reachable only on first run, so a clobbered profiles.json is permanent without this.
func _show_reset_confirmation() -> void:
	if _reset_confirm and is_instance_valid(_reset_confirm):
		return
	## Only setup's empty-profile splash can be up here (Shift+D cannot reach past an open composer), and its gate would swallow this prompt's input.
	if _splash_shown and _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		_dismiss_composer()
	_reset_confirm = Control.new()
	_reset_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_reset_confirm)

	var dim = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reset_confirm.add_child(dim)

	var vp := get_viewport().get_visible_rect().size
	if vp.x == 0:
		vp = Vector2(640, 480)
	var box = ColorRect.new()
	box.color = Color(0.12, 0.10, 0.14, 1.0)
	_reset_confirm.add_child(box)

	## Both lines keep the Text Size (text grows, wraps or scrolls; it never shrinks). The panel widens to its widest line
	## (at 100% the first line is 400 px, which ran 60 px past the authored 360 px panel), capped at the screen; past
	## that the lines wrap. The hint steps below the message and the panel grows to hold both. Authored floors: 360 wide,
	## hint at +92, 130 tall. Heights come from the font at the wrap width, not the Label's line count, which is stale
	## until the label is shaped.
	var msg = Label.new()
	msg.text = "Restore the shipped autogrind profiles?\nThis discards all three rule sets."
	msg.add_theme_font_size_override("font_size", TextScale.scaled(16))
	_reset_confirm.add_child(msg)
	var hint = Label.new()
	hint.text = _reset_confirm_hint()
	hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_reset_confirm.add_child(hint)

	var box_w: float = clampf(maxf(_widest_line(msg), _widest_line(hint)) + 40.0, 360.0, maxf(360.0, vp.x - 32.0))
	var msg_h: float = _wrap_in(msg, box_w - 40.0)
	var hint_h: float = _wrap_in(hint, box_w - 40.0)
	var hint_y: float = maxf(92.0, 22.0 + msg_h + 8.0)
	var box_h: float = maxf(130.0, hint_y + hint_h + 12.0)
	box.size = Vector2(box_w, box_h)
	box.position = Vector2((vp.x - box_w) / 2, maxf(8.0, (vp.y - box_h) / 2))
	msg.position = Vector2(box.position.x + 20, box.position.y + 22)
	hint.position = Vector2(box.position.x + 20, box.position.y + hint_y)

	SoundManager.play_ui("menu_select")


## The restore prompt's hint, naming the keys or buttons that answer it on this device.
func _reset_confirm_hint() -> String:
	return "%s: restore   %s: cancel" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]


func _dismiss_reset_confirm() -> void:
	if _reset_confirm and is_instance_valid(_reset_confirm):
		_reset_confirm.queue_free()
	_reset_confirm = null
	_apply_pending_pad_change()


## Reports what it replaced -- a silent repair has the same shape as the defect it fixes.
func _do_reset_to_defaults() -> void:
	_dismiss_reset_confirm()
	var info: Dictionary = AutogrindSystem.reset_autogrind_profiles_to_defaults()
	rules = AutogrindSystem.get_autogrind_rules().duplicate(true)
	if rules.size() == 0:
		rules.append(_create_default_rule())
	cursor_row = 0
	cursor_col = 0
	_build_ui()
	_refresh_grid()
	SoundManager.play_ui("menu_select")
	print("[AUTOGRIND] Profiles restored to defaults: %d profiles, first has %d rules (was active %d)" % [
		int(info.get("profiles_after", 0)), int(info.get("rules_in_first", 0)), int(info.get("active_before", 0))])


func _open_rename_profile() -> void:
	"""Open virtual keyboard to rename current profile"""
	var current_name = AutogrindSystem.get_active_autogrind_profile_name()

	_keyboard = VirtualKeyboardClass.new()
	_keyboard.size = size
	add_child(_keyboard)
	_keyboard.setup("Rename Autogrind Profile", current_name, AutogrindSystem.PROFILE_NAME_MAX)

	_keyboard.text_submitted.connect(_on_profile_renamed)
	_keyboard.cancelled.connect(_on_rename_cancelled)

	SoundManager.play_ui("menu_select")


func _on_profile_renamed(new_name: String) -> void:
	"""Handle profile rename"""
	if _keyboard:
		_keyboard.queue_free()
		_keyboard = null
	_apply_pending_pad_change()

	var profile_idx = AutogrindSystem.get_active_autogrind_profile_index()
	if AutogrindSystem.rename_autogrind_profile(profile_idx, new_name):
		_update_profile_indicator()
		SoundManager.play_ui("menu_select")
	else:
		SoundManager.play_ui("menu_error")


func _on_rename_cancelled() -> void:
	"""Handle rename cancel"""
	if _keyboard:
		_keyboard.queue_free()
		_keyboard = null
	_apply_pending_pad_change()
	SoundManager.play_ui("menu_close")


## ═══════════════════════════════════════════════════════════════════════
## SAVE
## ═══════════════════════════════════════════════════════════════════════

## ui_menu saves+closes on a pad, but BOTH its keyboard keys are eaten earlier in the same elif
## chain -- ui_accept's arm takes Enter, ui_cancel's takes Escape -- so the token GOES with no pad.
## Same helper name and shape as the autobattle editor's, so the two legends cannot drift apart.
func _pad_only_token(action: String, label: String) -> String:
	if RealPads.none():
		return ""
	return "  %s:%s" % [InputProfileManager.hint_for_action(action), label]


## The pad's top face (JOY_BUTTON_Y) cycles a cell and toggles a row (_input), so a pad player is told that button beside the key.
func _key_and_pad(key: String, button: int, device_name: String = "") -> String:
	var pad: String = InputProfileManager.button_name_for_index(button, device_name)
	return key if pad == "" else "%s/%s" % [key, pad]


## The pad's one-button route to a value, named only while a pad is in hand.
func _value_button_name() -> String:
	return "" if RealPads.none() else "%s or " % InputProfileManager.hint_for_action("battle_toggle_auto")


## Whole token, not a slash-plus-slot: with no pad the pad name is empty and "Del/" would dangle.
func _delete_token() -> String:
	var pad: String = InputProfileManager.button_name_for_index(JOY_BUTTON_X)
	return "Del" if pad == "" else "Del/%s" % pad


func _save_rules() -> void:
	"""Save current rules to active autogrind profile"""
	## set_autogrind_rules REFUSES invalid input with no mutation. Emitting rules_saved
	## regardless announced a save that never happened — a phantom success, which is the exact
	## failure its docstring warns callers about.
	if not AutogrindSystem.set_autogrind_rules(rules):
		push_warning("[AUTOGRIND] editor save REJECTED — %d rule(s) failed validation, nothing written" % rules.size())
		return
	rules_saved.emit(rules)


func save_and_close() -> void:
	"""Public method to save and close"""
	_save_rules()
	closed.emit()
	queue_free()
