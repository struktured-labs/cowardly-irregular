extends Control
class_name AutobattleGridEditor

## 2D Grid Editor for Autobattle Scripts
## Vertical axis = Rules (OR conditions stacked)
## Horizontal axis = Conditions (AND chain) + Actions (up to 4)
##
## Controller Mapping:
## - D-Pad: Navigate grid
## - A (Z): Edit selected cell (add action when on action area)
## - B (X): Delete current cell
## - L (Q): Split action group OR add AND condition
## - D-pad Left (at col 0): Enter portrait panel to switch characters
## - Start: Save and exit
## - Select: Toggle autobattle ON/OFF

signal closed()
signal script_saved(character_id: String, script: Dictionary)

## Character being edited
var character_id: String = ""
var character_name: String = ""
var char_script: Dictionary = {}
var combatant: Combatant = null  # Reference to the actual combatant for ability lookup

## Party for cycling between characters (portrait focus D-pad)
var party: Array = []
var current_party_index: int = 0

## Grid state
var rules: Array = []  # Array of rule rows
## One level of undo for a delete. Holds the LIVE `rules` array it was taken from: every load swaps that array, so a stale snapshot refuses.
var _undo_snapshot: Dictionary = {}
## The condition picker's Delete row: not a condition type, so it can never collide with one.
const DELETE_CONDITION_ID := "__delete_condition__"
## The condition picker's value row: the only route to an exact number for a phone, a TV remote or a pad with no right stick.
const VALUE_ROW_ID := "__condition_value__"
## What the value list last offered, each a whole condition; a row's id is its index here.
var _value_choices: Array = []
var _counting_values := false
var cursor_row: int = 0  # Current rule (row)
## Vertical only: left/right move between CELLS, and repeating those would thrash a rule's fields.
var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))
var cursor_col: int = 0  # Current cell in row (conditions then actions)
var is_editing: bool = false  # Currently editing a cell
var _portrait_focused: bool = false  # True when cursor is on character portrait panel
var _cell_h_cache: int = 0  # invalidated per rebuild; rules AND Text Size feed it
var _scroll_offset: float = 0.0  # Vertical scroll so >9 rules / off-screen rows follow the cursor

## Visual elements
var _title_label: Label
var _status_label: Label
var _grid_container: Control
var _cursor: Control
var _edit_modal: Control
var _keyboard: Control = null  # VirtualKeyboard type
const VirtualKeyboardClass = preload("res://src/ui/VirtualKeyboard.gd")
const CharacterPortraitClass = preload("res://src/ui/CharacterPortrait.gd")
var _profile_label: Label
var _profile_pill: ColorRect = null  # the profile indicator's backing; sized to its label by _place_profile_pill
var _stats_panel: Control
var _share_picker: Control = null  # Import file-picker overlay (acts as a submenu; blocks grid input while open)
var _option_picker: Control = null # Generic option-picker overlay (condition/action/item/target)
var _rule_composer_overlay: Control = null # RuleComposerOverlay instance; blocks grid input while open
var _pad_change_pending: bool = false # a pad changed under the composer; rebuild when it closes
var _simulate_panel: Control = null # Simulate readout; blocks grid input while open
var _splash_shown: bool = false    # Latches the empty-grid composer splash to once per setup() call
var _flash_label: Label = null     # Transient status flash for export/import feedback
## The legend strip's height as last laid out: LEGEND_H until its two lines wrap (Text Size 2.0+), then taller.
var _legend_h: float = LEGEND_H
var _legend_nodes: Array = []  # [strip, line 1, line 2] as last laid out, for the fit test
var _flash_timer: float = 0.0
const _RuleComposerOverlayScene := preload("res://src/ui/autobattle/RuleComposerOverlay.tscn")

## Grid layout constants
const CELL_WIDTH = 110
const CELL_INSET := 8.0  # both sides together. At 12, "Attack" was one pixel too wide at 200% and stood small beside a large "Ignis"
const CELL_HEIGHT = 44
const CELL_PADDING = 16  # More spacing between cells
const ROW_SPACING = 24   # More spacing between OR rows
const CONNECTOR_WIDTH = 40  # Space for AND/OR text
const CONDITION_COLOR = Color(0.2, 0.3, 0.5)
const ACTION_COLOR = Color(0.3, 0.4, 0.2)
const CONNECTOR_COLOR = Color(0.6, 0.6, 0.7)
const CURSOR_COLOR = Color(1.0, 1.0, 0.3)
const MAX_CONDITIONS = 3  # Max AND conditions per rule
const MAX_ACTIONS = 5  # Max actions per rule  # fifth slot fires only at a full bank (+4 AP); truncated to 4 below it
## A UI-ADD BUDGET, NOT A DATA INVARIANT — do not clamp the data path to it.
## Enforced at the two manual-add sites only (_add_or_row, _insert_row_after). Every other
## writer reaches AutobattleSystem.set_character_script uncapped: the LLM composer, COWIR1:
## imports, save load, autogrind restore. A 33-rule script installs and WORKS — rendering and
## navigation are bounded by rules.size(), never by this const, which is what "still scrollable"
## below has always meant.
## ⛔ CLAMPING AT set_character_script IS THE OBVIOUS FIX AND IT LOSES DATA BOTH WAYS: truncating
## drops rules the player composed, and rejecting discards the whole script — which is the exact
## failure cowir-ai fixed in .455, where one bad condition cost the player the entire set.
## Raising the number is the cheap move if a real bound is ever needed; a clamp is not.
const MAX_RULES = 32  # Cap OR rule rows so scripts stay bounded (still scrollable)
const GRID_BASE_POS = Vector2(120, 50)  # Anchor for _grid_container before scroll offset; x is the 100% value, _grid_x() is live
const PORTRAIT_BOX := Vector2(40, 40)
const STATS_PAD := 4.0
const STATS_COL_GAP := 8.0
const STATS_GRID_GAP := 7.0
const STATS_MIN_W := 105.0
const STATS_MIN_H := 180.0
const STATUS_RIGHT_MARGIN := 8.0  # "AUTO: ON/OFF" ends at least this far inside the right edge
const LEGEND_H := 48.0  # the legend strip at Text Size 1.0; _legend_h is what it is now (it grows up when its lines wrap)
const GRID_BOTTOM_GAP := 24.0  # F12 2026-09-20: 2px of air left the selected card truncated into the help strip

## Numeric conditions whose engine range is NARROWER than the editor's generic 0-100. A value
## outside it never fires; under `<` it is permanently TRUE, and rules are first-match-wins, so
## one such condition silently shadows every rule below it.
const NUMERIC_BOUNDS := {
	"ap": [-4, 4],                 # Combatant.gd clamps current_ap to this, debt included
	"volatility_band": [0, 3],     # Stable / Shifting / Unstable / Fractured
	"ally_count": [0, 5],          # _get_allies_for = alive party INCLUDING self, cap 5
	"ally_fallen": [0, 5],         # dead allies; 0..party size, same cap as ally_count
	"enemy_signature_in": [1, 9],  # BossCadence.turns_to_release: 1 = the boss's next turn; the top is every + charge_turns + 1
}

## These share the 0-100 percentage scale, so a number carried BETWEEN them still means what the
## player set. Carrying one onto any other scale does not.
const PERCENT_SCALE := ["hp_percent", "mp_percent", "enemy_hp_percent", "ally_hp_percent",
	"ally_mp_percent"]


## Conditions whose evaluator reads neither op nor value, DERIVED from the grammar owner. Three
## functions in this file each carried their own idea of this and all three named only `always`,
## so the value dial and the operator cycle edited ally_dead / is_night / setup_complete — writing
## numbers nothing reads. A fifth nullary type cannot leave this behind.
func _nullary_condition_types() -> Array:
	return AutobattleSystem.NULLARY_CONDITIONS

## Character class color schemes (matching Win98Menu exactly)
## Maps character_id -> job class style
const CHARACTER_STYLES = {
	"hero": {  # Fighter - blue
		"bg": Color(0.1, 0.1, 0.2),
		"border": Color(0.9, 0.9, 1.0),
		"border_shadow": Color(0.3, 0.3, 0.5),
		"text": Color(1.0, 1.0, 1.0),
		"highlight_bg": Color(0.3, 0.3, 0.6),
		"highlight_text": Color(1.0, 1.0, 0.5),
		"condition_bg": Color(0.2, 0.25, 0.45),
		"action_bg": Color(0.25, 0.35, 0.55)
	},
	"mira": {  # Cleric - purple/pink
		"bg": Color(0.15, 0.1, 0.2),
		"border": Color(1.0, 0.8, 0.9),
		"border_shadow": Color(0.4, 0.2, 0.3),
		"text": Color(1.0, 0.95, 1.0),
		"highlight_bg": Color(0.4, 0.2, 0.4),
		"highlight_text": Color(1.0, 0.8, 1.0),
		"condition_bg": Color(0.35, 0.2, 0.35),
		"action_bg": Color(0.45, 0.25, 0.45)
	},
	"zack": {  # Rogue - dark/muted purple-green
		"bg": Color(0.1, 0.1, 0.1),
		"border": Color(0.6, 0.5, 0.7),
		"border_shadow": Color(0.2, 0.15, 0.25),
		"text": Color(0.9, 0.85, 1.0),
		"highlight_bg": Color(0.25, 0.2, 0.3),
		"highlight_text": Color(0.8, 1.0, 0.6),
		"condition_bg": Color(0.2, 0.2, 0.25),
		"action_bg": Color(0.2, 0.28, 0.2)
	},
	"vex": {  # Mage - deep purple/red
		"bg": Color(0.05, 0.0, 0.1),
		"border": Color(0.5, 0.3, 0.7),
		"border_shadow": Color(0.15, 0.1, 0.2),
		"text": Color(0.8, 0.7, 1.0),
		"highlight_bg": Color(0.2, 0.1, 0.3),
		"highlight_text": Color(1.0, 0.5, 0.5),
		"condition_bg": Color(0.25, 0.1, 0.25),
		"action_bg": Color(0.35, 0.15, 0.2)
	}
}

## Win98 style colors (will be set per character)
var style: Dictionary = {
	"bg": Color(0.1, 0.1, 0.2),
	"border": Color(0.9, 0.9, 1.0),
	"border_shadow": Color(0.3, 0.3, 0.5),
	"text": Color(1.0, 1.0, 1.0),
	"highlight_bg": Color(0.3, 0.3, 0.6),
	"highlight_text": Color(1.0, 1.0, 0.5),
	"condition_bg": Color(0.2, 0.3, 0.5),
	"action_bg": Color(0.3, 0.4, 0.2)
}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_to_group("autobattle_grid_editor")
	_build_ui()
	# Don't refresh grid here - wait for setup() to be called with character data
	# _refresh_grid() will be called in setup() after rules are loaded
	## ⛔ EVERY LEGEND HERE IS DERIVED AT BUILD TIME, AND THIS IS A SCREEN THE PLAYER SITS ON.
	## A pad arriving mid-edit left the keyboard legend up; unplugging left pad names for a device
	## that is gone. The autogrind grid editor fixed exactly this and its own comment says the two
	## editors must not drift apart — this is the sibling it was not applied to. Godot drops the
	## Input connection when this editor is freed.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	InputProfileManager.bindings_changed.connect(_on_bindings_changed)  # a rebind, a profile cycle, the Nintendo toggle: no pad event fires


## Same rebuild, same modal deferral. Not PadCaptionRefresh: its input_device_changed also fires on a plug, which would rebuild twice.
func _on_bindings_changed() -> void:
	_on_joy_connection_changed(-1, false)


## ⚠️ REBUILD AND REFRESH, NOT REBUILD ALONE — AND THIS IS WHERE THE SIBLING'S FIX DOES NOT
## TRANSFER VERBATIM. `_build_ui()` frees every child and does NOT repopulate the grid here; only
## `setup()` and the composer-install path pair it with `_refresh_grid()`. Rebuilding alone would
## hand the player an empty grid where their rules were, which is worse than the stale legend.
##
## ⛔ AND THE COMPOSER OVERLAY IS A CHILD, so a rebuild under it destroys an in-progress
## composition. Defer to the CANCEL path: installing already rebuilds on its own.
func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	if not is_inside_tree():
		return
	if _modal_open():
		_pad_change_pending = true
		return
	_build_ui()
	_refresh_grid()


## ⛔ EVERY MODAL THIS EDITOR PARENTS TO ITSELF, NOT JUST THE COMPOSER. `_build_ui()` frees EVERY
## child, and four of these are `add_child`ed onto the editor — so a rebuild under any one of them
## destroys it. The first version of the pad-change handler guarded `_rule_composer_overlay` alone
## and would have eaten an open VirtualKeyboard mid-name-entry, plus both pickers:
##     _option_picker · _keyboard · _share_picker · _rule_composer_overlay
## ⛔ NO LINE NUMBERS HERE, DELIBERATELY. This block once cited four, and they were wrong the
## instant it landed — 241b43246 inserted `_modal_open` and `_rebuild_for_pad_change` above every
## site it pointed at, so the citations shifted as the comment appeared. A comment naming lines
## below itself invalidates them by existing. `grep -n` finds them; the member names do not rot.
## ⚠️ `_simulate_panel` WAS MISSING FROM THIS LIST AND MY FIRST DERIVED FLOOR COULD NOT SEE IT —
## the floor matched member NAMES ending in modal/keyboard/picker/overlay, which is a convention,
## not the property. `_simulate_panel` is declared "blocks grid input while open" and matches none
## of them. The floor now derives from `_input`'s OWN early-return set, which is this file's
## operative definition of a modal: anything input refuses to run under is something a rebuild must
## not destroy. That cannot be escaped by naming a member differently.
func _modal_open() -> bool:
	for m in [_rule_composer_overlay, _keyboard, _share_picker, _option_picker, _simulate_panel, _edit_modal]:
		if m and is_instance_valid(m):
			return true
	return false


## Deferred so the rebuild does not free children out from under the event being dispatched.
func _rebuild_for_pad_change() -> void:
	if not is_inside_tree() or _modal_open():
		return
	_build_ui()
	_refresh_grid()


func _exit_tree() -> void:
	# Cleanup modal and keyboard if they exist
	if _edit_modal and is_instance_valid(_edit_modal):
		_edit_modal.queue_free()
	_edit_modal = null
	if _keyboard and is_instance_valid(_keyboard):
		_keyboard.queue_free()
	_keyboard = null
	if _share_picker and is_instance_valid(_share_picker):
		_share_picker.queue_free()
	_share_picker = null
	if _option_picker and is_instance_valid(_option_picker):
		_option_picker.queue_free()
	_option_picker = null


func setup(char_id: String, char_name: String, char_combatant: Combatant = null, char_party: Array = []) -> void:
	"""Setup editor for a specific character"""
	_splash_shown = false
	character_id = char_id
	character_name = char_name
	combatant = char_combatant

	# Store party for R button cycling
	if char_party.size() > 0:
		party = char_party
		# Find current character's index in party
		for i in range(party.size()):
			if party[i] == combatant or party[i].combatant_name.to_lower().replace(" ", "_") == char_id:
				current_party_index = i
				break

	# Apply character-specific style
	if CHARACTER_STYLES.has(char_id):
		style = CHARACTER_STYLES[char_id].duplicate()
	else:
		# Default to hero style
		style = CHARACTER_STYLES["hero"].duplicate()

	# Load or create script
	char_script = AutobattleSystem.get_character_script(character_id)
	rules = char_script.get("rules", []).duplicate(true)

	# Fresh/empty script: invite the player to compose rules via prompt instead of silently seeding the generic default rule.
	# On web and Android TV the composer can never answer, so an empty grid starts from the default rule there.
	if rules.size() == 0 and not _splash_shown and LLMContext.compose_offered():
		_splash_shown = true
		if is_inside_tree():
			_show_empty_grid_splash()
		else:
			call_deferred("_show_empty_grid_splash")
		return

	# Ensure at least one rule exists
	if rules.size() == 0:
		rules.append(_create_default_rule())

	cursor_row = 0
	cursor_col = 0
	_scroll_offset = 0.0

	# Rebuild UI and grid - defer if not in tree yet
	if is_inside_tree():
		_build_ui()
		_refresh_grid()
	else:
		# Will be called from _ready() is not in tree yet, so defer
		call_deferred("_refresh_grid")


## Auto and Save are PAD-ONLY arms, so with no pad the token goes rather than render a key the
## chain gives to something else — the KEY_TAB arm toggles the ROW, the ui_accept arm edits a cell.
func _pad_only_token(action: String, label: String) -> String:
	if RealPads.none():
		return ""
	return "  %s:%s" % [InputProfileManager.hint_for_action(action), label]


## "<pad glyph>/" when a pad is connected, "" otherwise. face_glyph_for_index falls back to the
## XBOX family for an unknown device, so a keyboard player was shown Ⓨ — a button they do not have.
func _cycle_token() -> String:
	var pad := InputProfileManager.button_name_for_index(JOY_BUTTON_Y)
	return "%s/" % pad if pad != "" else ""


## "Del" plus the pad button when one is connected; "Del" alone otherwise. Keeps the keyboard
## reading honest instead of leaving a dangling separator.
func _delete_token() -> String:
	var pad := InputProfileManager.button_name_for_index(JOY_BUTTON_Y)
	return "Del/%s" % pad if pad != "" else "Del"


func _build_ui() -> void:
	"""Build the editor UI"""
	# Clear existing children first (for rebuilding)
	for child in get_children():
		child.queue_free()

	# Background panel
	var bg = ColorRect.new()
	bg.color = style.bg
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Mouse: right-click to save and close
	MenuMouseHelper.add_right_click_cancel(bg, func() -> void:
		_save_script()
		closed.emit()
		SoundManager.play_ui("menu_select")
	)

	# Title with profile name
	_title_label = Label.new()
	var profile_name = AutobattleSystem.get_active_profile_name(character_id)
	_title_label.text = "%s - %s" % [character_name, profile_name]
	_title_label.position = Vector2(16, 8)
	_title_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_title_label.add_theme_color_override("font_color", style.text)
	add_child(_title_label)

	# Profile indicator panel (upper right)
	_build_profile_panel()

	# Character stats panel (left side)
	_build_stats_panel()

	# Autobattle status
	_status_label = Label.new()
	_status_label.position = Vector2(size.x - 120, 28)
	_status_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	add_child(_status_label)
	_update_status_label()

	# Grid container (shifted right to make room for stats)
	_grid_container = Control.new()
	_grid_container.position = Vector2(_grid_x(), GRID_BASE_POS.y)
	_grid_container.size = Vector2(maxf(100.0, size.x - _grid_x() - 16.0), _grid_view_h())
	# Clip scrolled-out rows so they don't bleed over the stats panel / legend strip
	_grid_container.clip_contents = true
	add_child(_grid_container)

	# Cursor (animated highlight)
	_cursor = Control.new()
	_cursor.z_index = 10
	add_child(_cursor)

	# Button legend at bottom (two lines for clarity)
	var legend_bg = ColorRect.new()
	legend_bg.color = Color(0.0, 0.0, 0.0, 0.5)
	legend_bg.position = Vector2(8, size.y - LEGEND_H)
	legend_bg.size = Vector2(size.x - 16, LEGEND_H - 4.0)
	add_child(legend_bg)

	var help_label1 = Label.new()
	## Pad halves derived, keyboard halves kept — this row sits six lines above help_label2 and both
	## are on screen at once, so a half-derived pair reads as two contradicting legends in one glance.
	help_label1.text = "\u2191\u2193\u2190\u2192/D-pad:Navigate  %s:Edit  %s/Esc:Back  %s:Delete  -/=/RStick:Value  %s:Split/AND  %s:Switch Char  \u25c0\u25c0:More Actions  Click:Edit  RClick:Close" % [
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel"),
		## ⛔ WAS hint_for_action("ui_menu") — the WRONG ACTION, not a shadowed one. Delete is raw
		## JOY_BUTTON_Y off a condition cell (its own raw arm); the ui_menu arm SAVES AND CLOSES. On a
		## Nintendo pad that rendered "Del/Plus:Delete", pointing at the exit button. A derivation
		## pass turned a CORRECT frozen caption into a wrong derived one — shipped in 5c3dee46.
		## Whole token, not a slash-plus-slot: with no pad the helper is empty and "Del/" dangles.
		_delete_token(),
		InputProfileManager.hint_for_action("battle_defer"),
		"\u25c0" + ("/" + InputProfileManager.trigger_pair_hint() if InputProfileManager.trigger_pair_hint() != "" else ""),
	]
	help_label1.text = KeyLabel.on_tv(help_label1.text)
	help_label1.position = Vector2(16, size.y - 44)
	help_label1.add_theme_font_size_override("font_size", TextScale.scaled(14))
	help_label1.add_theme_color_override("font_color", style.text.darkened(0.2))
	add_child(help_label1)

	var help_label2 = Label.new()
	## CycleOp is raw JOY_BUTTON_Y (no action) with C on a keyboard; _cycle_token carries its own
	## separator so a keyboard player gets "C:CycleOp" rather than a dangling slash.
	help_label2.text = "%sC:CycleOp  T:Target  Tab:Toggle  Sh+Tab:Profile  Sh+R:Rename  E:Export  I:Import  Sh+E:CopyCode  Sh+I:PasteCode  K:Compose%s%s" % [
		_cycle_token(),
		_pad_only_token("battle_toggle_auto", "Auto"),
		_pad_only_token("ui_menu", "Save"),
	]
	if not LLMContext.compose_offered():
		help_label2.text = help_label2.text.replace("  K:Compose", "")
	help_label2.position = Vector2(16, size.y - 28)
	help_label2.add_theme_font_size_override("font_size", TextScale.scaled(14))
	help_label2.add_theme_color_override("font_color", style.text.darkened(0.2))
	add_child(help_label2)
	if KeyLabel.remote_only():
		help_label1.text = REMOTE_LEGEND
		help_label2.text = ""
	_lay_out_legend(legend_bg, help_label1, help_label2)
	_grid_container.size = Vector2(maxf(100.0, size.x - _grid_x() - 16.0), _grid_view_h())

	# Transient status flash (export/import feedback), centered above the legend strip
	_flash_label = Label.new()
	_flash_label.position = Vector2(16, size.y - 66)
	_flash_label.size = Vector2(size.x - 32, 18)
	_flash_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_flash_label.add_theme_color_override("font_color", Color.LIME)
	_flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	## Wraps, never shrinks: an import names the player's FILE, and at Text Size 2.0 the face's 3x step
	## put "Imported <28+ chars>. Undo: …" past both screen edges on one line. _place_flash grows it UP from the legend.
	_flash_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_flash_label.visible = false
	add_child(_flash_label)


func _build_profile_panel() -> void:
	"""Build the profile indicator in upper right"""
	var panel = ColorRect.new()
	panel.color = style.border_shadow
	panel.position = Vector2(size.x - 180, 4)
	panel.size = Vector2(170, 22)
	add_child(panel)
	_profile_pill = panel

	var profile_idx = AutobattleSystem.get_active_profile_index(character_id)
	var profiles = AutobattleSystem.get_character_profiles(character_id)
	var profile_name = "Default"
	if profile_idx < profiles.size():
		profile_name = profiles[profile_idx].get("name", "Default")

	_profile_label = Label.new()
	_profile_label.text = "◀ %d/%d: %s ▶" % [profile_idx + 1, profiles.size(), profile_name]
	_profile_label.position = Vector2(size.x - 175, 6)
	_profile_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_profile_label.add_theme_color_override("font_color", Color.YELLOW)
	add_child(_profile_label)
	_place_profile_pill()


func _update_profile_indicator() -> void:
	"""Update just the profile indicator label text"""
	if not _profile_label or not is_instance_valid(_profile_label):
		return

	var profile_idx = AutobattleSystem.get_active_profile_index(character_id)
	var profiles = AutobattleSystem.get_character_profiles(character_id)
	var profile_name = "Default"
	if profile_idx < profiles.size():
		profile_name = profiles[profile_idx].get("name", "Default")

	_profile_label.text = "◀ %d/%d: %s ▶" % [profile_idx + 1, profiles.size(), profile_name]
	_place_profile_pill()


## The profile pill keeps its old 170 x 22 at the right edge while its name fits; a long name (the rename keyboard
## takes 16 characters) or a larger Text Size grows it LEFT and DOWN to hold the whole label, and "AUTO: ON/OFF"
## steps down below it. Measured in the tree after the text is set.
func _place_profile_pill() -> void:
	if _profile_pill == null or _profile_label == null or not _profile_label.is_inside_tree():
		return
	_profile_label.update_minimum_size()
	_profile_label.reset_size()
	var m: Vector2 = _profile_label.get_minimum_size()
	var w: float = maxf(170.0, m.x + 10.0)
	_profile_pill.position = Vector2(size.x - 10.0 - w, 4.0)
	_profile_pill.size = Vector2(w, maxf(22.0, m.y + 4.0))
	_profile_label.position = Vector2(_profile_pill.position.x + 5.0, 6.0)
	if _status_label and is_instance_valid(_status_label):
		_status_label.position.y = maxf(28.0, _profile_pill.position.y + _profile_pill.size.y + 2.0)


func _build_stats_panel() -> void:
	"""Build character stats panel on left side, sized to its own text so a grown Text Size cannot spill it"""
	_stats_panel = Control.new()
	_stats_panel.position = Vector2(8, 50)
	add_child(_stats_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = Color(0.1, 0.1, 0.15, 0.9)
	_stats_panel.add_child(panel_bg)

	# Character portrait - use CharacterPortrait widget if customization available
	var custom = combatant.customization if combatant else null
	if custom:
		var portrait = CharacterPortraitClass.new(custom, _get_job_id(), CharacterPortraitClass.PortraitSize.SMALL)
		portrait.position = Vector2(4, 4)
		_stats_panel.add_child(portrait)
	else:
		# Fallback to placeholder letter
		var portrait_bg = ColorRect.new()
		portrait_bg.color = style.highlight_bg
		portrait_bg.position = Vector2(4, 4)
		portrait_bg.size = PORTRAIT_BOX
		_stats_panel.add_child(portrait_bg)

		# A picture stand-in, not a line of text: it stays inside the 40 px box the focus cursor frames.
		var portrait_label = Label.new()
		portrait_label.text = character_name.substr(0, 1)
		portrait_label.position = Vector2(4, 4)
		portrait_label.size = PORTRAIT_BOX
		portrait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		portrait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		portrait_label.add_theme_font_size_override("font_size", 24)
		portrait_label.add_theme_color_override("font_color", style.text)
		_stats_panel.add_child(portrait_label)

	# Every row below the portrait: one label, or a left/right pair sharing a measured column split.
	var rows: Array = [
		[_stats_label(_get_job_name(), style.text.darkened(0.2))],
		[_stats_label(character_name, style.text)],
	]
	if combatant:
		rows.append([_stats_label("HP: %d/%d" % [combatant.current_hp, combatant.max_hp], Color.LIME if combatant.current_hp > combatant.max_hp * 0.3 else Color.RED)])
		rows.append([_stats_label("MP: %d/%d" % [combatant.current_mp, combatant.max_mp], Color.CYAN)])
		rows.append([_stats_label("ATK: %d" % combatant.attack, Color.ORANGE), _stats_label("DEF: %d" % combatant.defense, Color.GRAY)])
		rows.append([_stats_label("MAG: %d" % combatant.magic, Color.MAGENTA), _stats_label("SPD: %d" % combatant.speed, Color.YELLOW)])
		rows.append([_stats_label("MDF: %d" % combatant.magic_defense, Color(0.65, 0.8, 1.0))])
	_stats_panel.size = _lay_out_stats_rows(rows)
	panel_bg.size = _stats_panel.size


## A stats-card label at the card's text size, parented to the card.
func _stats_label(text: String, color: Color) -> Label:
	var card_line := Label.new()
	card_line.text = text
	card_line.add_theme_font_size_override("font_size", TextScale.scaled(14))
	card_line.add_theme_color_override("font_color", color)
	_stats_panel.add_child(card_line)
	return card_line


## Places each row under the portrait at its measured height, pairs on one split; returns the card size that holds them.
func _lay_out_stats_rows(rows: Array) -> Vector2:
	var left_w := 0.0
	for row in rows:
		if (row as Array).size() == 2:
			left_w = maxf(left_w, (row[0] as Label).get_minimum_size().x)
	var right_x := STATS_PAD + left_w + STATS_COL_GAP
	var y := STATS_PAD + PORTRAIT_BOX.y + STATS_PAD
	var right_edge := STATS_PAD + PORTRAIT_BOX.x
	for row in rows:
		var h := 0.0
		for i in (row as Array).size():
			var l: Label = row[i]
			var m := l.get_minimum_size()
			l.position = Vector2(STATS_PAD if i == 0 else right_x, y)
			l.size = m
			right_edge = maxf(right_edge, l.position.x + m.x)
			h = maxf(h, m.y)
		y += h
	return Vector2(maxf(STATS_MIN_W, right_edge + STATS_PAD), maxf(STATS_MIN_H, y + STATS_PAD))


## Where the grid starts: right of the stats card, which grows with Text Size.
func _grid_x() -> float:
	if _stats_panel and is_instance_valid(_stats_panel):
		return _stats_panel.position.x + _stats_panel.size.x + STATS_GRID_GAP
	return GRID_BASE_POS.x


## The job as THIS world names it (School Nurse in W2; the base name in W1). Keyed on the id, so the portrait key is untouched.
func _get_job_name() -> String:
	return Combatant.job_display_name_for_id(_get_job_id())


func _get_job_id() -> String:
	"""Get job ID string for CharacterPortrait"""
	if combatant and combatant.job:
		return combatant.job.get("id", "fighter")
	match character_id:
		"hero": return "fighter"
		"mira": return "cleric"
		"zack": return "rogue"
		"vex": return "mage"
		_: return "fighter"


func _update_status_label() -> void:
	"""Update the autobattle ON/OFF status"""
	var enabled = AutobattleSystem.is_autobattle_enabled(character_id)
	_status_label.text = "AUTO: %s" % ("ON" if enabled else "OFF")
	_status_label.add_theme_color_override("font_color", Color.LIME if enabled else Color.GRAY)
	_place_status_label()


## "AUTO: ON/OFF" keeps its old spot (size.x - 120) while it fits there; at Text Size 2.0+ the face's 3x step made
## "AUTO: OFF" wider than those 120 px and it ran off the right edge ("AUTO: OF"), so it moves left just enough to end
## STATUS_RIGHT_MARGIN px inside the screen. Measured in the tree after the text is set (the minimum is stale otherwise).
func _place_status_label() -> void:
	if _status_label == null or not _status_label.is_inside_tree():
		return
	_status_label.update_minimum_size()
	_status_label.reset_size()
	var w: float = _status_label.get_minimum_size().x
	_status_label.position.x = minf(size.x - 120.0, size.x - STATUS_RIGHT_MARGIN - w)
	if _profile_pill and is_instance_valid(_profile_pill):  # below the profile pill, which grows down at 2.0+
		_status_label.position.y = maxf(28.0, _profile_pill.position.y + _profile_pill.size.y + 2.0)


func _refresh_grid() -> void:
	"""Rebuild the visual grid from rules data"""
	if _counting_values:
		return
	_cell_h_cache = 0  # rules and Text Size may both have moved since the last build
	# Clear existing cells
	for child in _grid_container.get_children():
		child.queue_free()

	# Draw each rule row
	var y_offset = 0
	for row_idx in range(rules.size()):
		var rule = rules[row_idx]
		_draw_rule_row(row_idx, rule, y_offset)
		y_offset += _row_stride()

		# Draw OR connector between rows
		if row_idx < rules.size() - 1:
			_draw_or_connector(y_offset - _row_gap() / 2.0)

	# Update cursor position
	_update_cursor()


func _draw_rule_row(row_idx: int, rule: Dictionary, y_offset: float) -> void:
	"""Draw a single rule row with conditions and actions"""
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])
	var is_enabled = rule.get("enabled", true)

	var x_offset = 0

	# Draw conditions (AND chain) with proper spacing for connectors
	for i in range(conditions.size()):
		var cell = _create_condition_cell(row_idx, i, conditions[i])
		cell.position = Vector2(x_offset, y_offset)
		if not is_enabled:
			cell.modulate.a = 0.4  # Gray out disabled rows
		_grid_container.add_child(cell)
		_settle_cell_label(cell)
		x_offset += CELL_WIDTH

		# AND connector between conditions (with dedicated space)
		if i < conditions.size() - 1:
			var connector = _create_and_connector()
			# Position the AND connector control
			connector.position = Vector2(x_offset, y_offset)
			_grid_container.add_child(connector)
			x_offset += CONNECTOR_WIDTH
		else:
			x_offset += CELL_PADDING

	# Empty condition slot hint if room for more AND conditions
	# But NOT if any condition is "always" (always doesn't need AND)
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	if conditions.size() < MAX_CONDITIONS and not has_always:
		var hint = _create_empty_condition_hint(row_idx, conditions.size())
		hint.position = Vector2(x_offset, y_offset)
		_grid_container.add_child(hint)
		_settle_tail_label(hint)
		x_offset += hint.custom_minimum_size.x + CELL_PADDING

	# Arrow connector between conditions and actions (with dedicated space)
	var arrow = _create_arrow_connector()
	arrow.position = Vector2(x_offset + 4, y_offset + _cell_h() / 2 - 6)
	_grid_container.add_child(arrow)
	x_offset += CONNECTOR_WIDTH + 8

	# Group consecutive identical actions for cycle display (e.g., Attack ×3)
	var action_groups = _group_actions(actions)

	# Draw action groups (with cycle indicators)
	var action_idx = 0
	for group in action_groups:
		var action = group["action"]
		var count = group["count"]
		var start_idx = group["start_idx"]

		var cell = _create_action_cell(row_idx, start_idx, action, count)
		cell.position = Vector2(x_offset, y_offset)
		if not is_enabled:
			cell.modulate.a = 0.4  # Gray out disabled rows
		_grid_container.add_child(cell)
		_settle_cell_label(cell)
		x_offset += CELL_WIDTH

		# If this is defer, gray out remaining slots
		if action.get("type") == "defer":
			x_offset += CELL_PADDING
			break

		action_idx += count

		# Chain connector if more groups follow
		if action_groups.find(group) < action_groups.size() - 1:
			var chain = _create_chain_connector()
			chain.position = Vector2(x_offset + 4, y_offset + _cell_h() / 2 - 6)
			_grid_container.add_child(chain)
			x_offset += CELL_PADDING + 16
		else:
			x_offset += CELL_PADDING

	# Empty action slot hint if room for more (and not after defer)
	var last_is_defer = actions.size() > 0 and actions[-1].get("type") == "defer"
	if actions.size() < MAX_ACTIONS and not last_is_defer:
		var hint = _create_empty_action_hint(row_idx, actions.size())
		hint.position = Vector2(x_offset, y_offset)
		_grid_container.add_child(hint)
		_settle_tail_label(hint)
		x_offset += hint.custom_minimum_size.x + CELL_PADDING

	# Row insert button [++] at end of row
	var row_btn = _create_row_insert_hint(row_idx)
	row_btn.position = Vector2(x_offset, y_offset)
	_grid_container.add_child(row_btn)
	_settle_tail_label(row_btn)
	x_offset += row_btn.custom_minimum_size.x + 8  # Row insert button width + padding

	# Row toggle cell [ON]/[OFF] at the very end
	var toggle_cell = _create_row_toggle_cell(row_idx, is_enabled)
	toggle_cell.position = Vector2(x_offset, y_offset)
	_grid_container.add_child(toggle_cell)
	_settle_tail_label(toggle_cell)


func _group_actions(actions: Array) -> Array:
	"""Group consecutive identical actions for cycle display"""
	var groups = []
	var i = 0

	while i < actions.size():
		var action = actions[i]
		var count = 1

		# Count consecutive identical actions
		while i + count < actions.size():
			var next = actions[i + count]
			if _actions_equal(action, next):
				count += 1
			else:
				break

		groups.append({
			"action": action,
			"count": count,
			"start_idx": i
		})
		i += count

	return groups


func _actions_equal(a: Dictionary, b: Dictionary) -> bool:
	"""Check if two actions are identical"""
	if a.get("type") != b.get("type"):
		return false
	if a.get("id", "") != b.get("id", ""):
		return false
	if a.get("target", "") != b.get("target", ""):
		return false
	return true


func _create_condition_cell(row_idx: int, cond_idx: int, condition: Dictionary) -> Control:
	"""Create a condition cell"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH, _cell_h())
	cell.set_meta("cell_type", "condition")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", cond_idx)

	# Background - use character-specific condition color
	var bg = ColorRect.new()
	bg.color = style.get("condition_bg", CONDITION_COLOR)
	bg.size = Vector2(CELL_WIDTH, _cell_h())
	cell.add_child(bg)

	# Border - use character-specific border color
	_add_pixel_border(cell, CELL_WIDTH, _cell_h())

	# Text
	var label = Label.new()
	# Wrap FIRST: given text and a size while unwrapped, a Label caches the whole line as its minimum width and a later
	# size cannot shrink it (the grind twin measured a 201 px label in its 108 px cell; overworld scan 22866).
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


func _create_action_cell(row_idx: int, act_idx: int, action: Dictionary, count: int = 1) -> Control:
	"""Create an action cell with optional cycle count"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH, _cell_h())
	cell.set_meta("cell_type", "action")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", act_idx)
	cell.set_meta("count", count)

	# Background - use character-specific action color, brighter for cycles
	var base_action_color = style.get("action_bg", ACTION_COLOR)
	var bg = ColorRect.new()
	if count > 1:
		bg.color = base_action_color.lightened(0.2)  # Brighter for cycles
	else:
		bg.color = base_action_color
	bg.size = Vector2(CELL_WIDTH, _cell_h())
	cell.add_child(bg)

	# Border
	_add_pixel_border(cell, CELL_WIDTH, _cell_h())

	# Text with cycle indicator
	var label = Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # first, as the condition cell above
	var action_text = _format_action(action)
	if count > 1:
		# Add cycle indicator
		label.text = "%s\n×%d" % [action_text.split("\n")[0], count]
	else:
		label.text = action_text
	var box := _action_text_box(action)
	var head := _icon_head(action)
	label.position = Vector2(box.x, 2.0 + head)
	label.add_theme_font_size_override("font_size", _cell_px(label.text, box.y))
	label.add_theme_color_override("font_color", style.text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(box.y, _cell_h() - 4.0 - head)
	cell.add_child(label)
	if action.get("type", "") == "ability" and str(action.get("id", "")) != "":
		_seat_icon(AbilityIcons.attach_to_cell(cell, str(action.get("id", ""))), action)

	# Cycle badge if count > 1
	if count > 1:
		var badge = Label.new()
		badge.text = "↻"
		badge.position = Vector2(CELL_WIDTH - 16, 2)
		badge.add_theme_font_size_override("font_size", TextScale.scaled(14))
		badge.add_theme_color_override("font_color", style.get("highlight_text", Color.YELLOW))
		cell.add_child(badge)

	# Mouse: click to edit, hover to highlight
	MenuMouseHelper.make_clickable(cell, act_idx, CELL_WIDTH, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_collapsed_action_cell(row_idx: int, first_action: Dictionary, total_count: int) -> Control:
	"""Create a collapsed action cell showing first action + total count (e.g., 'Attack ×3')"""
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(CELL_WIDTH, _cell_h())
	cell.set_meta("cell_type", "collapsed_action")
	cell.set_meta("row", row_idx)
	cell.set_meta("count", total_count)

	# Background - slightly different shade to indicate collapsed
	var base_action_color = style.get("action_bg", ACTION_COLOR)
	var bg = ColorRect.new()
	bg.color = base_action_color.darkened(0.1)
	bg.size = Vector2(CELL_WIDTH, _cell_h())
	cell.add_child(bg)

	# Border
	_add_pixel_border(cell, CELL_WIDTH, _cell_h())

	# Text showing first action type + total count
	var label = Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # first, as the cells above: a long name + "… ×N" must wrap, not spill
	var first_type = first_action.get("type", "attack")
	var type_text = first_type.capitalize()
	if first_type == "ability":
		type_text = AbilityIcons.name_of(str(first_action.get("id", "Ability")))
	label.text = "%s... ×%d" % [type_text, total_count]
	var box := _action_text_box(first_action)
	var head := _icon_head(first_action)
	label.position = Vector2(box.x, 4.0 + head)
	label.add_theme_font_size_override("font_size", _cell_px(label.text, box.y))
	label.add_theme_color_override("font_color", style.text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(box.y, _cell_h() - 8.0 - head)
	cell.add_child(label)
	if first_type == "ability" and str(first_action.get("id", "")) != "":
		_seat_icon(AbilityIcons.attach_to_cell(cell, str(first_action.get("id", ""))), first_action)

	# Stack indicator badge
	var badge = Label.new()
	badge.text = "⊞"  # Stack symbol
	badge.position = Vector2(CELL_WIDTH - 16, 2)
	badge.add_theme_font_size_override("font_size", TextScale.scaled(14))
	badge.add_theme_color_override("font_color", style.get("highlight_text", Color.YELLOW))
	cell.add_child(badge)

	return cell


## A row-tail cell (the +AND / +ACTION hints, the [ON]/[OFF] toggle) is as wide as its label needs at the current Text
## Size, and never narrower than its old fixed width. These are single words, so they cannot wrap, and text here never
## shrinks: at 2.0 "+ACTION" alone is wider than the half cell it used to get. _draw_rule_row advances by the built width.
func _tail_w(text: String, px: int, floor_w: float) -> float:
	var fnt: Font = get_theme_font("font", "Label")
	if fnt == null:
		return floor_w
	return maxf(floor_w, ceilf(fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 12.0)  # the widest label inset (8) + 2 px a side


## Re-size a tail cell's label once it is IN the tree. Out of the tree a Label measures with another font ("+ACTION" at
## 11 px read 84 px, the pixel face's 2x width), grows its size to that, and keeps it after entering the tree (where it
## measures 42), so at Text Size 1.0 the label overhung its 55 px cell into [++]. In the tree its minimum is the real one.
func _settle_tail_label(cell: Control) -> void:
	if not cell.is_inside_tree():
		return
	for ch in cell.get_children():
		if ch is Label:
			var l := ch as Label
			l.size = Vector2(cell.custom_minimum_size.x - 2.0 * l.position.x, cell.custom_minimum_size.y - 2.0 * l.position.y)


func _create_empty_action_hint(row_idx: int, act_idx: int) -> Control:
	"""Create an empty action slot hint"""
	var w: float = _tail_w("+ACTION", TextScale.scaled(14), CELL_WIDTH / 2)
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(w, _cell_h())
	cell.set_meta("cell_type", "empty_action")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", act_idx)

	# Dashed border effect
	var bg = ColorRect.new()
	bg.color = style.get("action_bg", Color(0.2, 0.2, 0.2)).darkened(0.5)
	bg.modulate.a = 0.4
	bg.size = Vector2(w, _cell_h())
	cell.add_child(bg)

	# Hint text
	var label = Label.new()
	## Was "[+A]", which reads two ways and is wrong under one of them. Its sibling — the empty
	## CONDITION cell — renders "+AND", naming what it adds with no button and no brackets. If the A
	## meant "Action" this is clearer; if it meant the A BUTTON it was a frozen Nintendo face letter
	## on a cell you reach by pressing Confirm, which is Ⓑ on Xbox and ○ on PlayStation. Naming the
	## thing added is correct under both readings, so the ambiguity does not need resolving.
	label.text = "+ACTION"
	label.position = Vector2(4, 4)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.size = Vector2(w - 8, _cell_h() - 8)  # after the font size: a size set first is grown to the default font's minimum and never shrinks back
	label.add_theme_color_override("font_color", style.get("text", Color.WHITE).darkened(0.4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add action, hover to highlight
	MenuMouseHelper.make_clickable(cell, act_idx, w, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_row_insert_hint(row_idx: int) -> Control:
	"""Create a row insert button [++] at end of row"""
	var w: float = _tail_w("[++]", TextScale.scaled(14), 40.0)
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(w, _cell_h())
	cell.set_meta("cell_type", "row_insert")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", -2)  # Special index for row insert

	# Background
	var bg = ColorRect.new()
	bg.color = Color(0.2, 0.25, 0.2).darkened(0.3)
	bg.modulate.a = 0.5
	bg.size = Vector2(w, _cell_h())
	cell.add_child(bg)

	# Hint text
	var label = Label.new()
	label.text = "[++]"
	label.position = Vector2(2, 4)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.size = Vector2(w - 4, _cell_h() - 8)  # after the font size: a size set first is grown to the default font's minimum and never shrinks back
	label.add_theme_color_override("font_color", Color(0.5, 0.7, 0.5))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to insert row, hover to highlight
	MenuMouseHelper.make_clickable(cell, row_idx, w, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_row_toggle_cell(row_idx: int, is_enabled: bool) -> Control:
	"""Create a selectable toggle cell [ON]/[OFF] for enabling/disabling the row"""
	## Sized for "[OFF]", the longer state, so a row does not change width when toggled.
	var w: float = _tail_w("[OFF]", TextScale.scaled(14), 50.0)
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(w, _cell_h())
	cell.set_meta("cell_type", "row_toggle")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", -3)  # Special index for toggle cell (after row_insert which is -2)

	# Background with color based on state
	var bg = ColorRect.new()
	if is_enabled:
		bg.color = Color(0.15, 0.35, 0.15)  # Dark green
	else:
		bg.color = Color(0.35, 0.15, 0.15)  # Dark red
	bg.size = Vector2(w, _cell_h())
	cell.add_child(bg)

	# Border
	var border_color = Color.GREEN if is_enabled else Color.RED
	var border_top = ColorRect.new()
	border_top.color = border_color
	border_top.size = Vector2(w, 2)
	border_top.position = Vector2(0, 0)
	cell.add_child(border_top)

	var border_bottom = ColorRect.new()
	border_bottom.color = border_color.darkened(0.3)
	border_bottom.size = Vector2(w, 2)
	border_bottom.position = Vector2(0, _cell_h() - 2)
	cell.add_child(border_bottom)

	var border_left = ColorRect.new()
	border_left.color = border_color
	border_left.size = Vector2(2, _cell_h())
	border_left.position = Vector2(0, 0)
	cell.add_child(border_left)

	var border_right = ColorRect.new()
	border_right.color = border_color.darkened(0.3)
	border_right.size = Vector2(2, _cell_h())
	border_right.position = Vector2(w - 2, 0)
	cell.add_child(border_right)

	# Label text
	var label = Label.new()
	label.text = "[ON]" if is_enabled else "[OFF]"
	label.position = Vector2(4, 8)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.size = Vector2(w - 8, _cell_h() - 16)  # after the font size: a size set first is grown to the default font's minimum and never shrinks back
	label.add_theme_color_override("font_color", Color.LIME if is_enabled else Color(1.0, 0.4, 0.4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to toggle, hover to highlight
	MenuMouseHelper.make_clickable(cell, row_idx, w, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _create_empty_condition_hint(row_idx: int, cond_idx: int) -> Control:
	"""Create an empty AND condition slot hint"""
	var w: float = _tail_w("+AND", TextScale.scaled(14), CELL_WIDTH / 2)
	var cell = Control.new()
	cell.custom_minimum_size = Vector2(w, _cell_h())
	cell.set_meta("cell_type", "empty_condition")
	cell.set_meta("row", row_idx)
	cell.set_meta("index", cond_idx)

	# Dashed border effect
	var bg = ColorRect.new()
	bg.color = style.get("condition_bg", Color(0.2, 0.2, 0.3)).darkened(0.5)
	bg.modulate.a = 0.4
	bg.size = Vector2(w, _cell_h())
	cell.add_child(bg)

	# Hint text
	var label = Label.new()
	label.text = "+AND"
	label.position = Vector2(2, 4)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.size = Vector2(w - 4, _cell_h() - 8)  # after the font size: a size set first is grown to the default font's minimum and never shrinks back
	label.add_theme_color_override("font_color", style.get("text", Color.WHITE).darkened(0.4))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(label)

	# Mouse: click to add condition, hover to highlight
	MenuMouseHelper.make_clickable(cell, cond_idx, w, _cell_h(),
		func() -> void: _on_grid_cell_clicked(cell),
		func() -> void: _on_grid_cell_hover(cell))

	return cell


func _add_pixel_border(cell: Control, w: float, h: float) -> void:
	"""Add Win98-style pixel border to a cell"""
	var border_size = 2

	# Top
	var top = ColorRect.new()
	top.color = style.border
	top.position = Vector2(0, 0)
	top.size = Vector2(w, border_size)
	cell.add_child(top)

	# Left
	var left = ColorRect.new()
	left.color = style.border
	left.position = Vector2(0, 0)
	left.size = Vector2(border_size, h)
	cell.add_child(left)

	# Bottom
	var bottom = ColorRect.new()
	bottom.color = style.border_shadow
	bottom.position = Vector2(0, h - border_size)
	bottom.size = Vector2(w, border_size)
	cell.add_child(bottom)

	# Right
	var right = ColorRect.new()
	right.color = style.border_shadow
	right.position = Vector2(w - border_size, 0)
	right.size = Vector2(border_size, h)
	cell.add_child(right)


func _create_and_connector() -> Control:
	"""Create AND connector between conditions"""
	var container = Control.new()
	container.custom_minimum_size = Vector2(CONNECTOR_WIDTH, _cell_h())

	# Background pill
	var bg = ColorRect.new()
	bg.color = style.get("highlight_bg", Color(0.3, 0.3, 0.4)).darkened(0.2)
	bg.position = Vector2(4, 8)
	bg.size = Vector2(32, 20)
	container.add_child(bg)

	var label = Label.new()
	label.text = "AND"
	## The gap between two conditions is fixed, so the word takes the largest size it holds and stands in its middle: at 200% the next cell cut it to "AN".
	var px: int = _cell_px(label.text, CONNECTOR_WIDTH - 4.0)
	var tag := get_theme_font("font", "Label").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	label.add_theme_font_size_override("font_size", px)
	bg.size = Vector2(maxf(32.0, tag.x + 2.0), maxf(20.0, tag.y))
	bg.position.x = (CONNECTOR_WIDTH - bg.size.x) * 0.5
	label.position = Vector2((CONNECTOR_WIDTH - tag.x) * 0.5, bg.position.y + (bg.size.y - tag.y) * 0.5)
	label.add_theme_color_override("font_color", style.get("text", CONNECTOR_COLOR))
	container.add_child(label)
	return container


func _create_arrow_connector() -> Label:
	"""Create arrow between conditions and actions"""
	var label = Label.new()
	label.text = "→"
	label.add_theme_font_size_override("font_size", TextScale.scaled(16))
	label.add_theme_color_override("font_color", style.get("highlight_text", CONNECTOR_COLOR))
	return label


func _create_chain_connector() -> Label:
	"""Create chain connector between actions"""
	var label = Label.new()
	label.text = "→"
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", style.get("highlight_text", CONNECTOR_COLOR))
	return label


func _draw_or_connector(y_pos: float) -> void:
	"""Draw OR connector between rule rows"""
	# Background pill for OR
	var bg = ColorRect.new()
	bg.color = Color(0.5, 0.3, 0.1, 0.6)
	bg.position = Vector2(4, y_pos - 10)
	bg.size = Vector2(28, 20)
	if TextScale.scaled(14) > 14:
		var tag := _or_size()
		bg.size = Vector2(maxf(28.0, tag.x + 8.0), maxf(20.0, tag.y))
		bg.position.y = y_pos - bg.size.y * 0.5
	_grid_container.add_child(bg)

	var label = Label.new()
	label.text = "OR"
	label.position = Vector2(8, y_pos - 8) if TextScale.scaled(14) <= 14 else bg.position + Vector2(4, 0)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", Color.ORANGE)
	_grid_container.add_child(label)


## An item as the player's menu names it ("Resurgo Plume", not the id's "Phoenix Down"); the picker already did.
func _item_label(item_id: String) -> String:
	if item_id == "":
		return "Item"
	return ItemNameResolver.resolve(item_id)


func _format_condition(condition: Dictionary) -> String:
	"""Format a condition for display"""
	var cond_type = condition.get("type", "always")
	var op = condition.get("op", "==")
	var value = condition.get("value", 0)

	match cond_type:
		"hp_percent":
			return "HP %s %d%%" % [op, value]
		"mp_percent":
			return "MP %s %d%%" % [op, value]
		"ap":
			return "AP %s %d" % [op, value]
		"volatility_band":
			## Show the name beside the number: the bands are Stable/Shifting/Unstable/Fractured and
			## "Band >= 2" tells a player nothing about which of those they are waiting for.
			var band_names: Array = ["Stable", "Shifting", "Unstable", "Fractured"]
			var named: String = str(band_names[value]) if value >= 0 and value < band_names.size() else str(value)
			return "Band %s %d (%s)" % [op, value, named]
		"has_status":
			var status = condition.get("status", "")
			# Tick 215: shared StatusNames util.
			return "Has %s" % StatusNames.display(status)
		"not_has_status":
			return "No %s" % StatusNames.display(condition.get("status", ""))
		"ally_has_status":
			return "Ally has %s" % StatusNames.display(condition.get("status", ""))
		"has_buff":
			return "Buffed: %s" % str(condition.get("stat", "?")).capitalize()
		"not_has_buff":
			return "Not buffed: %s" % str(condition.get("stat", "?")).capitalize()
		"enemy_has_status":
			return "Enemy has %s" % StatusNames.display(condition.get("status", ""))
		"not_enemy_has_status":
			return "No enemy has %s" % StatusNames.display(condition.get("status", ""))
		"enemy_weak_to":
			return "Enemy weak to %s" % str(condition.get("element", "?")).capitalize()
		"enemy_resists":
			return "Enemy resists %s" % str(condition.get("element", "?")).capitalize()
		"enemy_charging":
			return "Enemy charging"
		"enemy_signature_in":
			return "Enemy signature in %s %d" % [op, value]
		"enemy_hp_percent":
			return "Enemy HP %s %d%%" % [op, value]
		"ally_hp_percent":
			return "Ally HP %s %d%%" % [op, value]
		"turn":
			return "Turn %s %d" % [op, value]
		"enemy_count":
			return "Enemies %s %d" % [op, value]
		"ally_count":
			return "Allies %s %d" % [op, value]
		"ally_mp_percent":
			return "Ally MP %s %d%%" % [op, value]
		"item_count":
			return "%s %s %d" % [_item_label(str(condition.get("item_id", ""))), op, value]
		"setup_complete":
			return "Setup Done"
		"ally_dead":
			return "ALLY DOWN"
		"ally_fallen":
			return "Fallen %s %d" % [op, value]
		"is_night":
			return "IS NIGHT"
		"weather":
			return "Weather:\n%s" % str(condition.get("weather", "?")).capitalize()
		"always":
			return "ALWAYS"
		_:
			return cond_type


func _format_action(action: Dictionary) -> String:
	"""Format an action for display"""
	var action_type = action.get("type", "attack")
	var target = action.get("target", "lowest_hp_enemy")

	match action_type:
		"attack":
			return "Attack\n%s" % _short_target(target)
		"ability":
			var ability_id = action.get("id", "")
			return "%s\n%s" % [AbilityIcons.name_of(ability_id), _short_target(target)]
		"item":
			var item_id = action.get("id", "")
			return "Use %s" % _item_label(str(item_id))
		"defer":
			return "DEFER"
		_:
			return action_type


func _short_target(target: String) -> String:
	"""Shorten target name for display"""
	match target:
		"lowest_hp_enemy":
			return "Low HP Foe"
		"highest_hp_enemy":
			return "High HP Foe"
		"random_enemy":
			return "Rnd Foe"
		"highest_speed_enemy":
			return "Fast Foe"
		"highest_atk_enemy":
			return "Strong Foe"
		"lowest_magic_defense_enemy":
			return "Low DEF Foe"
		"weakest_to_ability":
			return "Weak Foe"
		"all_enemies":
			return "All Foes"
		"lowest_hp_ally":
			return "Low HP Ally"
		"all_allies":
			return "All Allies"
		"single_ally":
			return "One Ally"
		"dead_ally":
			return "Fallen Ally"
		"self":
			return "Self"
		_:
			return target


## ⛔ THE CELL HEIGHT IS DERIVED, THE WIDTH IS NOT, and the asymmetry is forced rather than chosen:
## this grid scrolls VERTICALLY ONLY (_update_scroll_offset), so a wider grid would leave cells
## off-screen with no way to reach them, while a taller one is already absorbed by that scroll.
##
## ⛔ AND IT IS MEASURED, NOT SCALED. Scaling the authored 44 by the font factor UNDER-RESERVES by
## 5px at 2.0x: the text wraps at a FIXED width, so a bigger font spends its growth on LINE COUNT,
## which outruns the factor. This asks the font for the real wrapped height at this width and this
## size, THROUGH THE SAME BREAK RULE the labels draw with -- a budget computed under one wrap rule
## and drawn under another is the two-expressions-for-one-quantity bug in its quietest form.
## Floored at the authored 44, and only ever upward: 0.8x must not shrink the shipped grid.
## ⛔ AUTOWRAP_WORD_SMART's OWN FLAGS. These were GRAPHEME_BOUND -- AUTOWRAP_ARBITRARY's rule --
## which breaks more aggressively, so `get_multiline_string_size` counted FEWER lines than the Label
## draws and the derived cell came out SHORT. Measured exhaustively over every ability:
##     with GRAPHEME_BOUND   125%: 5 cells short   200%: 15 short   (up to 23px)
##     with ADAPTIVE         0 short at every preset
## It shipped in `.690`, so this is a live fix and not a tidy-up. An earlier 3-string check agreed
## across both flag sets and read as clean; the sets only diverge where a token exceeds the cell,
## 74 abilities do at 200%, and three of them were checked (@cowir-autogrind named both the hazard
## and the exhaustive cure).
const CELL_TEXT_BREAK := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND \
	| TextServer.BREAK_ADAPTIVE


## The x and width an action's text box takes in its cell. An ability action draws its icon at the cell's left edge
## (AbilityIcons.attach_to_cell, 4..20 px), so its text starts right of it: centred in the full width, a long name
## began UNDER the icon once the label stopped clamping wider than its cell (test_every_ability_surface_draws_its_icon).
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
		widest = maxf(widest, fnt.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, mini(14, TextScale.scaled(14))).x)
	return ICON_HEAD if widest > CELL_WIDTH - ICON_TEXT_X - 6.0 and widest <= CELL_WIDTH - 4.0 else 0.0


func _has_icon(action: Dictionary) -> bool:
	return str(action.get("type", "")) == "ability" and str(action.get("id", "")) != ""


func _seat_icon(icon: TextureRect, action: Dictionary) -> void:
	if icon != null and _icon_head(action) > 0.0:
		icon.position = Vector2((CELL_WIDTH - icon.size.x) * 0.5, 4.0)


func _cell_h() -> int:
	if _cell_h_cache > 0:
		return _cell_h_cache
	var fnt: Font = get_theme_font("font", "Label")
	var inner: float = float(CELL_WIDTH - CELL_INSET)
	var tallest: float = 0.0
	if fnt:
		for rule in rules:
			var r: Dictionary = rule as Dictionary
			for cond in r.get("conditions", []):
				tallest = maxf(tallest, fnt.get_multiline_string_size(_format_condition(cond),
					HORIZONTAL_ALIGNMENT_CENTER, inner, _cell_px(_format_condition(cond), inner), -1, CELL_TEXT_BREAK).y)
			for act in r.get("actions", []):
				var box_w: float = _action_text_box(act as Dictionary).y   # an ability's text is narrower: it sits right of its icon
				tallest = maxf(tallest, fnt.get_multiline_string_size(_format_action(act),
					HORIZONTAL_ALIGNMENT_CENTER, box_w, _cell_px(_format_action(act), box_w), -1, CELL_TEXT_BREAK).y + _icon_head(act as Dictionary))
	_cell_h_cache = int(ceil(maxf(float(CELL_HEIGHT), tallest + 8.0)))
	return _cell_h_cache


## A cell's text size: Text Size, held where its longest word stays whole. _cell_h measures with it too.
func _cell_px(text: String, width: float) -> int:
	return TextScale.scaled_to_words(text, 14, width, get_theme_font("font", "Label"))


## Spelled ONCE. _refresh_grid and _update_scroll_offset each carried this sum, and a derived
## height makes two copies of one quantity a collision waiting to happen rather than a tidiness
## point -- the cursor reads row * stride while the rows are laid out by it.
func _row_stride() -> int:
	return _cell_h() + _row_gap()


## The gap between two rules holds the "OR" tag: at 200% the tag outgrew it and the next rule's cell cut it in half.
func _row_gap() -> int:
	if TextScale.scaled(14) <= 14:
		return ROW_SPACING
	return maxi(ROW_SPACING, int(ceil(_or_size().y)) + 4)


func _or_size() -> Vector2:
	return get_theme_font("font", "Label").get_string_size("OR", HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(14))


## The key legend's two lines wrap at the strip's width (wraps, never shrinks: at Text Size 2.0 the first line ran off
## the right edge at "RClic"). At 1.0 they sit exactly where they always did (y - 44 and y - 28 in a 48 px strip);
## when wrapped lines need more room, the whole strip grows UP, and the grid view and the flash line follow _legend_h.
func _lay_out_legend(bg: ColorRect, l1: Label, l2: Label) -> void:
	var w: float = maxf(100.0, size.x - 16.0)
	var hs: Array[float] = []
	for l in [l1, l2]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.update_minimum_size()  # the label joined the tree unwrapped; without this its stale one-line minimum (1338 px at 2.0) clamps the width below
		var f: Font = l.get_theme_font("font")
		var px: int = l.get_theme_font_size("font_size")
		var h: float = 12.0
		if f:
			h = ceilf(f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w, px, -1,
				TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y)
		l.size = Vector2(w, h)
		hs.append(h)
	var top: float = size.y - LEGEND_H
	var y1: float = top + 4.0
	var y2: float = y1 + maxf(16.0, hs[0])
	var over: float = maxf(0.0, (y2 + hs[1] + 4.0) - (size.y - 4.0))
	top -= over
	l1.position = Vector2(16.0, y1 - over)
	l2.position = Vector2(16.0, y2 - over)
	bg.position = Vector2(8.0, top)
	bg.size = Vector2(size.x - 16.0, size.y - top - 4.0)
	_legend_h = size.y - top
	_legend_nodes = [bg, l1, l2]


func _grid_view_h() -> float:
	return maxf(float(_cell_h() + 8), size.y - GRID_BASE_POS.y - _legend_h - GRID_BOTTOM_GAP)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _grid_container and is_instance_valid(_grid_container):
		_grid_container.size = Vector2(maxf(100.0, size.x - _grid_x() - 16.0), _grid_view_h())
		if not _portrait_focused:
			_update_scroll_offset()


func _update_scroll_offset() -> void:
	"""Scroll the grid container vertically so the selected rule row stays on-screen.

	The grid is hand-positioned into a plain (non-ScrollContainer) Control, so we
	follow the JobMenu pattern: shift _grid_container.position.y by -_scroll_offset.
	The animated cursor reads _grid_container.position (see _update_cursor), so both
	rows and cursor shift together. clip_contents on the container hides the overflow.
	"""
	if not _grid_container or not is_instance_valid(_grid_container):
		return

	var row_stride = _row_stride()
	var cursor_y = cursor_row * row_stride
	var view_h = _grid_view_h()
	const CURSOR_BORDER := 4.0

	# Clamp the selected row into the visible viewport, with air so the card is not flush-clipped.
	if cursor_y - _scroll_offset < CURSOR_BORDER:
		_scroll_offset = cursor_y - CURSOR_BORDER
	elif cursor_y + _cell_h() + CURSOR_BORDER - _scroll_offset > view_h:
		_scroll_offset = cursor_y + _cell_h() + CURSOR_BORDER - view_h

	# Never scroll past the top (negative offset would push row 0 down off the anchor).
	_scroll_offset = max(0.0, _scroll_offset)

	_grid_container.position.y = GRID_BASE_POS.y - _scroll_offset


func _update_cursor() -> void:
	"""Update cursor visual position"""
	# Clear and redraw cursor
	for child in _cursor.get_children():
		child.queue_free()

	# Keep the selected row in view (no-op in portrait focus mode below).
	if not _portrait_focused:
		_update_scroll_offset()

	# Portrait focus mode - draw cursor around portrait area
	if _portrait_focused:
		_cursor.visible = true
		var portrait_pos = _stats_panel.position + Vector2(4, 4)
		var portrait_size = PORTRAIT_BOX
		var border_width = 3
		var cursor_color = Color.CYAN

		var top = ColorRect.new()
		top.color = cursor_color
		top.position = portrait_pos - Vector2(border_width, border_width)
		top.size = Vector2(portrait_size.x + border_width * 2, border_width)
		_cursor.add_child(top)

		var bottom = ColorRect.new()
		bottom.color = cursor_color
		bottom.position = portrait_pos + Vector2(-border_width, portrait_size.y)
		bottom.size = Vector2(portrait_size.x + border_width * 2, border_width)
		_cursor.add_child(bottom)

		var left = ColorRect.new()
		left.color = cursor_color
		left.position = portrait_pos - Vector2(border_width, 0)
		left.size = Vector2(border_width, portrait_size.y)
		_cursor.add_child(left)

		var right = ColorRect.new()
		right.color = cursor_color
		right.position = portrait_pos + Vector2(portrait_size.x, 0)
		right.size = Vector2(border_width, portrait_size.y)
		_cursor.add_child(right)
		return

	# Find the cell at current cursor position
	var target_cell = _get_cell_at_cursor()
	if not target_cell:
		print("[CURSOR] No cell found at row=%d col=%d, hiding cursor" % [cursor_row, cursor_col])
		_cursor.visible = false
		return

	_cursor.visible = true

	var cell_pos = target_cell.global_position - _grid_container.global_position + _grid_container.position
	# Get actual cell size from the cell (handles smaller empty_condition cells)
	var cell_size = target_cell.custom_minimum_size if target_cell.custom_minimum_size.x > 0 else Vector2(CELL_WIDTH, _cell_h())

	# Animated highlight border
	var border_width = 3
	var cursor_color = CURSOR_COLOR if not is_editing else Color.CYAN

	# Top
	var top = ColorRect.new()
	top.color = cursor_color
	top.position = cell_pos - Vector2(border_width, border_width)
	top.size = Vector2(cell_size.x + border_width * 2, border_width)
	_cursor.add_child(top)

	# Bottom
	var bottom = ColorRect.new()
	bottom.color = cursor_color
	bottom.position = cell_pos + Vector2(-border_width, cell_size.y)
	bottom.size = Vector2(cell_size.x + border_width * 2, border_width)
	_cursor.add_child(bottom)

	# Left
	var left = ColorRect.new()
	left.color = cursor_color
	left.position = cell_pos - Vector2(border_width, 0)
	left.size = Vector2(border_width, cell_size.y)
	_cursor.add_child(left)

	# Right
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

	# Check if any condition is ALWAYS (no empty AND slot in that case)
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	# Extra slot for empty_condition if room for more AND conditions (but not for ALWAYS)
	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1  # Include empty AND slot

	# Get action groups for mapping cursor to actual cells
	var action_groups = _group_actions(actions)

	## A rebuild leaves the old cells in the tree until the frame ends; matching one framed the new cell at the old height.
	var cells_in_row = 0
	for child in _grid_container.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("row") and child.get_meta("row") == cursor_row:
			cells_in_row += 1

	if cells_in_row == 0:
		print("[GET_CELL] No cells found in row %d, grid has %d children" % [cursor_row, _grid_container.get_child_count()])

	for child in _grid_container.get_children():
		if not child.is_queued_for_deletion() and child.has_meta("row") and child.get_meta("row") == cursor_row:
			var cell_type = child.get_meta("cell_type")
			var index = child.get_meta("index")

			# Cursor column: 0..conditions-1 = conditions, conditions = empty_condition, rest = action groups
			if cursor_col < conditions.size():
				if cell_type == "condition" and index == cursor_col:
					return child
			elif cursor_col == conditions.size() and conditions.size() < MAX_CONDITIONS and not has_always:
				# Empty condition slot
				if cell_type == "empty_condition" and index == cursor_col:
					return child
			else:
				# Actions - cursor_col counts groups, not individual actions
				var group_idx = cursor_col - condition_slots

				if cell_type == "action":
					# Find which group this cell belongs to
					for i in range(action_groups.size()):
						if action_groups[i]["start_idx"] == index and i == group_idx:
							return child
				elif cell_type == "empty_action" and group_idx == action_groups.size():
					# Empty action slot (after all groups)
					return child
				elif cell_type == "row_insert":
					# [++] button is before the toggle
					var last_is_defer = actions.size() > 0 and actions[-1].get("type") == "defer"
					var expected_groups = action_groups.size()
					if actions.size() < MAX_ACTIONS and not last_is_defer:
						expected_groups += 1  # Account for empty slot
					if group_idx == expected_groups:
						return child
				elif cell_type == "row_toggle":
					# [ON]/[OFF] toggle is at the very end
					var last_is_defer = actions.size() > 0 and actions[-1].get("type") == "defer"
					var expected_groups = action_groups.size()
					if actions.size() < MAX_ACTIONS and not last_is_defer:
						expected_groups += 1  # Account for empty slot
					# Toggle is one past the row_insert button
					if group_idx == expected_groups + 1:
						return child

	return null


func _get_max_col_for_row(row_idx: int) -> int:
	"""Get maximum column index for a row"""
	if row_idx < 0 or row_idx >= rules.size():
		return 0

	var rule = rules[row_idx]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	# Check if any condition is ALWAYS (no AND slot in that case)
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	# Include empty condition slot if room for more AND conditions (but not for ALWAYS)
	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	# Count action GROUPS, not individual actions (since grouped actions show as one cell)
	var action_groups = _group_actions(actions)
	var action_slots = action_groups.size()

	# Can move to empty action slot if room and not after defer
	var last_is_defer = actions.size() > 0 and actions[-1].get("type") == "defer"
	if actions.size() < MAX_ACTIONS and not last_is_defer:
		action_slots += 1  # Include empty slot

	# +1 for the [++] row insert button, +1 for the [ON]/[OFF] toggle cell
	return condition_slots + action_slots + 1


func _is_on_condition_cell() -> bool:
	"""Check if cursor is on a condition cell (not empty slot)"""
	if cursor_row >= rules.size():
		return false

	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])

	# Cursor is on a condition if it's within the conditions array bounds
	return cursor_col < conditions.size()


func _is_on_action_group() -> bool:
	"""Check if cursor is on an action group with count > 1"""
	if cursor_row >= rules.size():
		return false

	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	# Calculate condition slots
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	# Check if cursor is in action area
	if cursor_col < condition_slots:
		return false

	var group_idx = cursor_col - condition_slots
	var action_groups = _group_actions(actions)

	if group_idx < action_groups.size():
		return action_groups[group_idx]["count"] > 1

	return false


func _split_action_group() -> void:
	"""Split an action group: remove one action and change it to a different type"""
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	# Calculate condition slots
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1

	var group_idx = cursor_col - condition_slots
	var action_groups = _group_actions(actions)

	if group_idx >= action_groups.size():
		return

	var group = action_groups[group_idx]
	if group["count"] <= 1:
		# Single action - just cycle to next type instead of splitting
		_open_action_editor()
		return

	# Remove the last action from the group
	var last_idx = group["start_idx"] + group["count"] - 1
	var removed_action = actions[last_idx].duplicate()

	# Change the removed action to a different type
	var char_abilities = _get_character_abilities()
	if removed_action["type"] == "attack":
		if char_abilities.size() > 0:
			removed_action["type"] = "ability"
			removed_action["id"] = char_abilities[0]["id"]
		else:
			removed_action["type"] = "defer"
			removed_action.erase("target")
	elif removed_action["type"] == "ability":
		removed_action["type"] = "attack"
		removed_action.erase("id")
	else:
		removed_action["type"] = "attack"
		removed_action.erase("id")
		if not removed_action.has("target"):
			removed_action["target"] = "lowest_hp_enemy"

	# Replace the action at the end of the group
	actions[last_idx] = removed_action
	rule["actions"] = actions

	# Move cursor to the new split action
	var new_groups = _group_actions(actions)
	cursor_col = condition_slots + new_groups.size() - 1

	_refresh_grid()
	SoundManager.play_ui("menu_select")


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

	# Determine cursor_col from cell metadata
	match cell_type:
		"condition":
			cursor_col = cell.get_meta("index")
		"empty_condition":
			cursor_col = cell.get_meta("index")
		"action":
			var act_idx = cell.get_meta("index")
			cursor_col = _get_condition_slots_for_row(row_idx) + _get_action_group_index(row_idx, act_idx)
		"empty_action":
			var act_idx = cell.get_meta("index")
			cursor_col = _get_condition_slots_for_row(row_idx) + _group_actions(rules[row_idx].get("actions", [])).size()
		"row_toggle":
			cursor_col = _get_max_col_for_row(row_idx)
		"row_insert":
			# row_insert is one before toggle
			cursor_col = _get_max_col_for_row(row_idx) - 1

	_update_cursor()

	# Activate the cell
	match cell_type:
		"condition", "action", "empty_condition", "empty_action":
			_edit_current_cell()
		"row_toggle":
			_toggle_row_enabled()
			SoundManager.play_ui("menu_select")
		"row_insert":
			_insert_row_after(row_idx)


func _get_action_group_index(row_idx: int, act_start_idx: int) -> int:
	"""Get the group index for an action at a given start index"""
	if row_idx < 0 or row_idx >= rules.size():
		return 0
	var action_groups = _group_actions(rules[row_idx].get("actions", []))
	for i in range(action_groups.size()):
		if action_groups[i]["start_idx"] == act_start_idx:
			return i
	return 0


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
			cursor_col = _get_condition_slots_for_row(row_idx) + _get_action_group_index(row_idx, act_idx)
		"empty_action":
			cursor_col = _get_condition_slots_for_row(row_idx) + _group_actions(rules[row_idx].get("actions", [])).size()
		"row_toggle":
			cursor_col = _get_max_col_for_row(row_idx)
		"row_insert":
			cursor_col = _get_max_col_for_row(row_idx) - 1

	_update_cursor()


func _create_default_rule() -> Dictionary:
	"""Create a default rule"""
	return {
		"conditions": [{"type": "always"}],
		"actions": [{"type": "attack", "target": "lowest_hp_enemy"}]
	}


func _save_script() -> void:
	"""Save the current script"""
	char_script["rules"] = rules
	AutobattleSystem.set_character_script(character_id, char_script)
	script_saved.emit(character_id, char_script)


func save_and_close() -> void:
	"""Public method to save and close the editor (called by F5 toggle)"""
	_save_script()
	closed.emit()
	queue_free()


func _cycle_character(direction: int = 1) -> void:
	"""Cycle to the next/previous party member (D-pad up/down in portrait focus)"""
	if party.size() < 2:
		SoundManager.play_ui("menu_error")
		_flash_status("There is no one else in the party to switch to.", Color.YELLOW)
		return

	# Cycle to next/previous character. Skip spotlight-locked PCs so the
	# user can't edit a script they don't yet control. Debug flag override:
	# GameState.debug_all_pcs_unlocked treats every PC as unlocked. The
	# guard tolerates an all-locked party (shouldn't happen given the lead
	# is always unlocked) by breaking after one full lap.
	var debug_override = GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked
	var was_index := current_party_index
	for _i in range(party.size()):
		current_party_index = (current_party_index + direction + party.size()) % party.size()
		var candidate = party[current_party_index]
		if debug_override or not ("autobattle_locked" in candidate and candidate.autobattle_locked):
			break
	## Every other member locked: the lap came home, so nothing switched and the press must not click as if it had.
	if current_party_index == was_index:
		SoundManager.play_ui("menu_error")
		_flash_status("No one else in the party can be edited yet.", Color.YELLOW)
		return

	# Save current character's script before switching
	_save_script()
	var next_member = party[current_party_index]

	# Setup for new character
	var new_id = next_member.combatant_name.to_lower().replace(" ", "_")
	var new_name = next_member.combatant_name

	character_id = new_id
	character_name = new_name
	combatant = next_member

	# Apply character-specific style
	if CHARACTER_STYLES.has(new_id):
		style = CHARACTER_STYLES[new_id].duplicate()
	else:
		style = CHARACTER_STYLES["hero"].duplicate()

	# Load new character's script
	char_script = AutobattleSystem.get_character_script(character_id)
	rules = char_script.get("rules", []).duplicate(true)

	if rules.size() == 0:
		rules.append(_create_default_rule())

	cursor_row = 0
	cursor_col = 0

	# Rebuild UI with new style
	_build_ui()
	_refresh_grid()

	SoundManager.play_ui("menu_select")
	print("Switched to %s autobattle editor" % new_name)


func _cycle_profile() -> void:
	"""Cycle to the next profile for current character (L button)"""
	var profiles = AutobattleSystem.get_character_profiles(character_id)
	if profiles.size() < 2:
		SoundManager.play_ui("menu_error")
		_flash_status("%s has only one profile." % character_name, Color.YELLOW)
		return

	# Save current script before switching
	_save_script()

	# Cycle to next profile
	var current_idx = AutobattleSystem.get_active_profile_index(character_id)
	var next_idx = (current_idx + 1) % profiles.size()
	AutobattleSystem.set_active_profile(character_id, next_idx)

	# Reload script for new profile
	char_script = AutobattleSystem.get_character_script(character_id)
	rules = char_script.get("rules", []).duplicate(true)

	if rules.size() == 0:
		rules.append(_create_default_rule())

	cursor_row = 0
	cursor_col = 0

	# Rebuild UI to show new profile
	_build_ui()
	_refresh_grid()

	var new_profile_name = profiles[next_idx].get("name", "Default")
	SoundManager.play_ui("menu_select")
	print("Switched to profile: %s" % new_profile_name)


func _input(event: InputEvent) -> void:
	"""Handle input for grid navigation and editing"""
	if not visible:
		return

	## A pad change deferred while a modal was open lands at the player's next input. Only the
	## COMPOSER's cancel path applied it before, so a pad swapped under the keyboard or either
	## picker left the legend stale for the rest of the session — the defect the defer exists to
	## avoid, arriving through the defer itself.
	if _pad_change_pending and not _modal_open():
		_pad_change_pending = false
		call_deferred("_rebuild_for_pad_change")

	# F5 must toggle CLOSED too — the modal grid swallowed it, so the documented open key couldn't close
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		save_and_close()
		get_viewport().set_input_as_handled()
		return

	# Keyboard handles its own input when open
	if _keyboard and is_instance_valid(_keyboard) and _keyboard.visible:
		return

	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis and an axis carries no echo
	# flag, so one push stepped this grid five rows. Measured on a 12-rule grid: dpad 1, stick 5.
	# ⛔ READ ONCE, HERE. step() CONSUMES, and the latch is static — so it must sit AFTER the virtual
	# keyboard's delegation above (which would otherwise lose its own nav) and BEFORE the pickers,
	# which receive the result rather than reading the event again.
	var nav: String = MenuNav.step(event)

	# Import file-picker submenu handles its own input when open (don't steal grid input)
	if _share_picker and is_instance_valid(_share_picker) and _share_picker.visible:
		_handle_share_picker_input(event, nav)
		return

	# Generic option picker (condition/action/item/target) handles its own input
	if _option_picker and is_instance_valid(_option_picker) and _option_picker.visible:
		_handle_option_picker_input(event, nav)
		return

	# Simulate readout handles its own input (any key closes)
	if _simulate_panel and is_instance_valid(_simulate_panel) and _simulate_panel.visible:
		_handle_simulate_input(event, nav)
		return

	# Rule Composer overlay handles its own input (A/B/R) when open
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay) and _rule_composer_overlay.visible:
		return

	if is_editing:
		# Edit modal handles input
		return

	## struktured 2026-11-30: the L2/R2 triggers switch the member on every member screen; the L1/R1 buttons keep add-AND and Simulate.
	## Before every arm that reads battle_defer/battle_advance, which carry the trigger axes too. One step per pull (MenuPaging's latch).
	if event is InputEventJoypadMotion and (event.axis == JOY_AXIS_TRIGGER_LEFT or event.axis == JOY_AXIS_TRIGGER_RIGHT):
		var pull: int = MenuPaging.page_delta(event)
		if pull != 0:
			_cycle_character(pull)
		get_viewport().set_input_as_handled()
		return

	## With the portrait focused no cell is shown, so a press that edits a cell would edit the hidden one under the grid cursor: refuse it.
	if _portrait_focused and _edits_a_cell(event):
		if not event is InputEventJoypadMotion:
			SoundManager.play_ui("menu_error")
		get_viewport().set_input_as_handled()
		return

	# Right stick X only — ui_up/ui_down bind axis 1, so a blanket motion return kills navigation
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_RIGHT_X:
		if _handle_value_stick(event):
			get_viewport().set_input_as_handled()
		return

	# Ctrl+Z precedes every ui_cancel arm: ui_cancel binds plain Z and matches with Ctrl held, so it would close instead.
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_Z and event.ctrl_pressed:
		if not _undo_delete():
			SoundManager.play_ui("menu_error")
			_flash_status("Nothing to undo.", Color.YELLOW)
		get_viewport().set_input_as_handled()
		return

	## A held Tab or C repeats as echoes, and each one toggled the rule or cycled the operator again, ending wherever the hold stopped. Swallow them.
	if event is InputEventKey and event.pressed and event.is_echo() and event.keycode in [KEY_TAB, KEY_C]:
		get_viewport().set_input_as_handled()
		return

	# Portrait panel focus mode (character selection via D-pad)
	if _portrait_focused:
		if nav == "ui_up":
			_cycle_character(-1)
			get_viewport().set_input_as_handled()
			return
		elif nav == "ui_down":
			_cycle_character(1)
			get_viewport().set_input_as_handled()
			return
		elif nav == "ui_right" or (event.is_action_pressed("ui_accept") and not event.is_echo()):
			_portrait_focused = false
			_update_cursor()
			SoundManager.play_ui("menu_move")
			get_viewport().set_input_as_handled()
			return
		elif nav == "ui_left":
			# Left again = enter submenu, this game's documented menu convention. Nine verbs
			# below were raw KEY_* only, so a pad could not export, import, share, compose,
			# toggle a row or switch profile at all. This is the pad's route to them.
			_open_more_actions()
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("ui_cancel") and not event.is_echo():
			_portrait_focused = false
			_update_cursor()
			SoundManager.play_ui("menu_move")
			get_viewport().set_input_as_handled()
			return
		# Fall through for other inputs (save, toggle, etc.)

	# D-Pad navigation - check echo to prevent rapid-fire when holding keys
	if nav == "ui_up":
		_nav_step_row(-1)
		get_viewport().set_input_as_handled()

	elif nav == "ui_down":
		_nav_step_row(1)
		get_viewport().set_input_as_handled()

	elif nav == "ui_left":
		if cursor_col == 0:
			# Enter portrait panel focus mode for character switching
			_portrait_focused = true
			_update_cursor()
		else:
			cursor_col = max(0, cursor_col - 1)
			_update_cursor()
		SoundManager.play_ui("menu_move")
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

	# B / X / Escape - BACK OUT. struktured's artist, 2026-08-30: "Everytime i hit Esc, the
	# thing gets stuck in the pause menu." Escape opened this grid and then deleted cells
	# instead of leaving, so the only exit was F5. Escape is back everywhere else in the game.
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		save_and_close()
		get_viewport().set_input_as_handled()

	# Delete moved off ui_cancel: Delete/Backspace on keyboard, Y off a condition cell on a pad.
	elif event is InputEventKey and event.pressed and not event.is_echo() \
			and event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		_delete_current_cell()
		get_viewport().set_input_as_handled()

	# Shift+R must precede battle_advance: that action binds R and matches with modifiers held, so
	# the legend's "Sh+R:Rename" only fired on a key REPEAT, which is not a control.
	# Shift+R - Rename current profile
	elif event is InputEventKey and event.pressed and event.keycode == KEY_R and event.shift_pressed:
		_open_rename_profile()
		get_viewport().set_input_as_handled()

	# R trigger / R key - Simulate: what does this grid actually DO?
	elif event.is_action_pressed("battle_advance") and not event.is_echo():
		_open_simulate()
		get_viewport().set_input_as_handled()

	# L trigger - Split grouped action OR add AND condition
	elif event.is_action_pressed("battle_defer"):  # L button
		if _is_on_action_group():
			_split_action_group()
		elif cursor_col < _get_condition_slots_for_row(cursor_row):
			_add_and_condition()
		else:
			SoundManager.play_ui("menu_error")
			_flash_status("Put the cursor on a condition or a repeated action.", Color.YELLOW)
		get_viewport().set_input_as_handled()

	# Tab key - Cycle profiles
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB and event.shift_pressed:
		_cycle_profile()
		get_viewport().set_input_as_handled()

	# E - Export current character's script (+ party bundle) to user://script_exports/
	elif event is InputEventKey and event.pressed and event.keycode == KEY_E and not event.shift_pressed and not event.is_echo():
		_export_script()
		get_viewport().set_input_as_handled()

	# I - Import: open a controller-navigable picker of exported files
	elif event is InputEventKey and event.pressed and event.keycode == KEY_I and not event.shift_pressed and not event.is_echo():
		_open_share_picker()
		get_viewport().set_input_as_handled()

	# Shift+E - Copy a clipboard share code (paste it anywhere: Discord, forums)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_E and event.shift_pressed and not event.is_echo():
		_copy_share_code()
		get_viewport().set_input_as_handled()

	# Shift+I - Paste a share code from the clipboard onto this character
	elif event is InputEventKey and event.pressed and event.keycode == KEY_I and event.shift_pressed and not event.is_echo():
		_paste_share_code()
		get_viewport().set_input_as_handled()

	# K - Open Rule Composer overlay (compose rules from a natural-language prompt)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_K and not event.shift_pressed and not event.is_echo():
		_open_rule_composer_overlay()
		get_viewport().set_input_as_handled()

	# T opens the target picker for whatever action is under the cursor. _is_on_action_group is the split check (a repeat only), so using it here left every one-action cell — the legend's T:Target — on the error sound.
	elif event is InputEventKey and event.pressed and event.keycode == KEY_T and not event.shift_pressed and not event.is_echo():
		_open_target_picker()
		get_viewport().set_input_as_handled()

	# Tab / Y - Toggle current row enabled/disabled
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		_toggle_row_enabled()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# X button (top-right on SNES) - Cycle operator on condition cells
	# C key on keyboard for same function
	elif event is InputEventKey and event.pressed and event.keycode == KEY_C:
		if _is_on_condition_cell():
			_cycle_condition_operator()
		get_viewport().set_input_as_handled()

	# Gamepad Y button - Cycle operator on condition cells ONLY
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		if _is_on_condition_cell():
			_cycle_condition_operator()
		elif _on_empty_slot() and _undo_delete():
			pass  # Y where nothing can be deleted restores the last delete
		else:
			# Was a dead end. Delete lives here now that ui_cancel means back out.
			_delete_current_cell()
		get_viewport().set_input_as_handled()

	# -/= keys - Adjust condition value (W/S until Advance moved to W — the editor reads Advance as Add Action)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		if _is_on_condition_cell():
			_dial_condition(1)
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		if _is_on_condition_cell():
			_dial_condition(-1)
		get_viewport().set_input_as_handled()

	# Select button - Toggle autobattle ON/OFF
	# Action, not raw BACK: a Controls rebind moves battle_toggle_auto and this must follow it.
	elif event is InputEventJoypadButton and event.is_action_pressed("battle_toggle_auto"):
		AutobattleSystem.toggle_autobattle(character_id)
		_update_status_label()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# Start/Menu button - Save and exit
	# Uses multiple detection methods for maximum controller compatibility
	elif event.is_action_pressed("ui_menu"):
		print("[AUTOBATTLE] Start pressed via ui_menu action - saving and closing")
		_save_script()
		closed.emit()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	# Removed 2026-07-25: a raw `button_index in [6, 7, 9, 11]` "in case action mapping fails" guess.
	# Under Godot 4 those are Start, L3, L1 and D-pad Up — so with a correctly mapped pad it could
	# save-and-close on navigation. It only ever looked harmless because ui_menu/battle_defer/ui_up
	# shadow all four first. The real cure for "action mapping fails" is ControllerMappings supplying
	# the SDL mapping; ui_menu above already handles Start.

	# Escape or Enter key - Save and exit
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER):
		print("[AUTOBATTLE] %s key pressed - saving and closing" % ("Escape" if event.keycode == KEY_ESCAPE else "Enter"))
		_save_script()
		closed.emit()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()


## The presses that change the cell under the grid cursor (character- and profile-level verbs are not here).
func _edits_a_cell(event: InputEvent) -> bool:
	if event.is_action_pressed("battle_defer"):
		return true
	if event is InputEventJoypadMotion:
		return (event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_X
	if event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y:
		return true
	if event is InputEventKey and event.pressed and not (event as InputEventKey).ctrl_pressed:
		var k: int = (event as InputEventKey).keycode
		if k in [KEY_DELETE, KEY_BACKSPACE, KEY_C, KEY_T, KEY_EQUAL, KEY_PLUS, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT]:
			return true
		if k == KEY_TAB and not (event as InputEventKey).shift_pressed:
			return true
	return false


func _edit_current_cell() -> void:
	"""Open edit modal for current cell, or add AND condition if at the end"""
	var cell = _get_cell_at_cursor()

	# If no cell found, try to add AND condition (cursor is past end of conditions)
	if not cell:
		var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
		var conditions = rule.get("conditions", [])
		if cursor_col == conditions.size() and conditions.size() < MAX_CONDITIONS:
			if _add_and_condition():
				SoundManager.play_ui("menu_select")
		return

	var cell_type = cell.get_meta("cell_type")

	if cell_type == "condition":
		_open_condition_editor()
	elif cell_type == "action":
		_open_action_editor()
	elif cell_type == "empty_action":
		_add_action()
	elif cell_type == "empty_condition":
		if not _add_and_condition():
			return
	elif cell_type == "row_insert":
		_insert_row_after(cursor_row)
	elif cell_type == "row_toggle":
		_toggle_row_enabled()

	SoundManager.play_ui("menu_select")


func _open_condition_editor() -> void:
	"""Open condition picker — submenu listing every condition type the grammar defines.
	Deliberately un-numbered: it said 14 and there are 23, because the list is CONDITION_TYPES
	and a count written here drifts every time one is added (four were, on 2026-09-12 alone).
	Idx==-1 (current type not in the canonical list) leaves the type unchanged
	and plays menu_error, so editing a cell with an unrecognized type can never
	silently overwrite it (prior bug: hitting A on 'ally_has_status' wiped it
	to 'hp_percent' via the 6-type cycle)."""
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	if cursor_col >= conditions.size():
		return
	var cond = conditions[cursor_col]
	var current_type = cond.get("type", "always")
	var type_keys: Array = AutobattleSystem.CONDITION_TYPES.keys()
	var idx = type_keys.find(current_type)
	if idx == -1:
		SoundManager.play_ui("menu_error")
		return
	## Delete rides LAST so `idx` still selects the current type; it is the pad's only route to remove a condition (cowir-main 21465).
	var options: Array = _build_condition_type_options(type_keys)
	if _every_dial_value(cond).size() > 1:
		options.append({"id": VALUE_ROW_ID, "label": "Change the value"})
	options.append({"id": DELETE_CONDITION_ID, "label": "Delete condition"})
	_open_option_picker({
		"title": "Condition Type",
		"kind": "condition_type",
		"options": options,
		"selected": idx,
	})


## Every stop the value dial has for this condition, found by turning the dial both ways, so there is no second list to drift.
func _every_dial_value(cond: Dictionary) -> Array:
	var was: Dictionary = cond.duplicate(true)
	var out: Array = [was]
	_counting_values = true
	for way in [-1, 1]:
		for _i in 200:
			var before: Dictionary = cond.duplicate(true)
			_adjust_condition_value(way)
			if cond == before or cond in out:
				break
			if way < 0:
				out.push_front(cond.duplicate(true))
			else:
				out.push_back(cond.duplicate(true))
		cond.clear()
		cond.merge(was)
	_counting_values = false
	return out


func _open_condition_value_list() -> void:
	var cond: Dictionary = rules[cursor_row]["conditions"][cursor_col]
	_value_choices = _every_dial_value(cond)
	var options: Array = []
	for i in _value_choices.size():
		options.append({"id": str(i), "label": _format_condition(_value_choices[i])})
	_open_option_picker({"title": "Value", "kind": "condition_value", "options": options, "selected": _value_choices.find(cond)})


func _apply_condition_value(row: int) -> void:
	if row < 0 or row >= _value_choices.size():
		return
	var cond: Dictionary = rules[cursor_row]["conditions"][cursor_col]
	cond.clear()
	cond.merge(_value_choices[row])
	_refresh_grid()


func _build_condition_type_options(type_keys: Array) -> Array:
	"""Display rows for the condition picker — label + machine key for each type."""
	var rows: Array = []
	for k in type_keys:
		rows.append({"id": k, "label": AutobattleSystem.CONDITION_TYPES.get(k, k)})
	return rows


func _apply_condition_type(new_type: String) -> void:
	"""Commit a chosen condition type to the current cell, seeding sane defaults
	(op, value, status name, item id, stat) so the new condition is immediately
	evaluable without a follow-up edit."""
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	if cursor_col >= conditions.size():
		return
	var cond = conditions[cursor_col]
	## A number inherited from the PREVIOUS type is on the previous type's scale. Every seed below
	## is guarded by `if not cond.has(...)`, and a condition always arrives carrying hp_percent's
	## {"op": "<", "value": 50} from _add_and_condition — so the seeds were dead on the path a
	## player actually takes, and `AP < 50` (AP caps at 4) matched every turn.
	var was_type: String = str(cond.get("type", ""))
	cond["type"] = new_type
	if was_type != new_type and not (was_type in PERCENT_SCALE and new_type in PERCENT_SCALE):
		cond.erase("op")
		cond.erase("value")
	## The OLD type's NAMED payload is meaningless on the new one: switching has_status ->
	## hp_percent left `status: poison` sitting on an hp_percent condition, in the saved script
	## and in every share code. Kept when the new type uses the SAME field, so moving within a
	## family — has_status -> ally_has_status, has_buff -> not_has_buff — preserves the choice
	## the player already made. Both sides read the owner's map, so there is no list here.
	var was_field: String = str(AutobattleSystem.CONDITION_REQUIRED_FIELD.get(was_type, ""))
	var now_field: String = str(AutobattleSystem.CONDITION_REQUIRED_FIELD.get(new_type, ""))
	if was_field != "" and was_field != now_field:
		cond.erase(was_field)
	if new_type == "always":
		cond.erase("op")
		cond.erase("value")
	elif new_type in ["has_status", "not_has_status", "ally_has_status", "enemy_has_status", "not_enemy_has_status"]:
		if not cond.has("status"):
			cond["status"] = "poison"
		cond.erase("op")
		cond.erase("value")
	elif new_type == "item_count":
		if not cond.has("item_id"):
			cond["item_id"] = "potion"
		if not cond.has("op"):
			cond["op"] = ">"
		if not cond.has("value"):
			cond["value"] = 0
	elif new_type in ["has_buff", "not_has_buff"]:
		if not cond.has("stat"):
			cond["stat"] = "defense"
		cond.erase("op")
		cond.erase("value")
	elif new_type == "weather":
		if not cond.has("weather"):
			cond["weather"] = "rain"
		cond.erase("op")
		cond.erase("value")
	elif new_type == "enemy_weak_to" or new_type == "enemy_resists":
		## fire is the most common weakness in the bestiary (38 of 106), so it is the seed that
		## fires for the most players on the first press.
		if not cond.has("element"):
			cond["element"] = "fire"
		cond.erase("op")
		cond.erase("value")
	elif new_type == "setup_complete":
		cond.erase("op")
		cond.erase("value")
	elif new_type == "ally_fallen":
		if not cond.has("op"):
			cond["op"] = ">="
		if not cond.has("value"):
			cond["value"] = 1
	elif new_type == "ap":
		## AP runs -4..+4, not 0-100. The generic `< 50` below is permanently true here.
		if not cond.has("op"):
			cond["op"] = ">="
		if not cond.has("value"):
			cond["value"] = 2
	elif new_type == "volatility_band":
		## The band is 0..3, not a percentage. The generic numeric default below is `< 50`, which
		## here is permanently TRUE — and an always-true condition shadows every rule under it.
		## Seed the signature play instead: press when the band is Unstable or better.
		if not cond.has("op"):
			cond["op"] = ">="
		if not cond.has("value"):
			cond["value"] = 2
	elif new_type == "enemy_signature_in":
		## Turns to a boss's release run 1..every+charge_turns+1. The generic `< 50` is true on every turn of every cadence
		## fight. Seed the play the condition exists for: guard (Defer, Shell) on the turn before it lands.
		if not cond.has("op"):
			cond["op"] = "<="
		if not cond.has("value"):
			cond["value"] = 1
	elif _nullary_condition_types().has(new_type):
		## Nullary by the owner's own list — the evaluator reads neither field.
		cond.erase("op")
		cond.erase("value")
	else:
		if not cond.has("op"):
			cond["op"] = "<"
		if not cond.has("value"):
			cond["value"] = 50
	## A seed of 50 on a 0..5 scale is the same permanently-true rule as an inherited one.
	if NUMERIC_BOUNDS.has(new_type) and cond.has("value"):
		var bounds: Array = NUMERIC_BOUNDS[new_type]
		cond["value"] = clampi(int(cond["value"]), int(bounds[0]), int(bounds[1]))
	_refresh_grid()


const OPERATOR_REFUSAL := "This condition has no operator to change."


## False for a condition no evaluator compares: no payload at all, or a named one (status, element, weather) with no number. Shared with the autogrind editor.
static func operator_matters(cond: Dictionary, nullary: Array) -> bool:
	var t := str(cond.get("type", "always"))
	if nullary.has(t):
		return false
	return not (AutobattleSystem.CONDITION_REQUIRED_FIELD.has(t) and not cond.has("value"))


func _cycle_condition_operator() -> void:
	"""Cycle through operators (<, <=, ==, >=, >, !=) - the north face (JOY_BUTTON_Y) or C. No per-press print: every print lands in his log."""
	var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
	var conditions = rule.get("conditions", [])

	if cursor_col < conditions.size():
		var cond = conditions[cursor_col]
		var cond_type = cond.get("type", "always")

		if not operator_matters(cond, _nullary_condition_types()):
			SoundManager.play_ui("menu_error")
			_flash_status(OPERATOR_REFUSAL, Color.YELLOW)
			return

		var operators = ["<", "<=", "==", ">=", ">", "!="]
		var current_op = cond.get("op", "<")
		var idx = operators.find(current_op)
		idx = (idx + 1) % operators.size()
		cond["op"] = operators[idx]

		SoundManager.play_ui("menu_select")
		_refresh_grid()


## Same dial as the autogrind editor, deliberately identical so the two grids agree. A pad could
## pick a condition's type and its operator and never its NUMBER — W/S was keyboard-only here too,
## in the screen this project calls a design pillar. Right stick is the only free input: every face
## button and both triggers are bound (battle_defer/battle_advance carry axes 4 and 5), and Select
## is battle_toggle_auto here.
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
	if _is_on_condition_cell():
		_dial_condition(1 if event.axis_value > 0.0 else -1)
	return true


## The stats a buff or debuff sits on (`Combatant.add_buff`'s `stat`), the seed first.
const BUFF_STATS := ["defense", "attack", "magic", "magic_defense", "speed"]
static var _payload_vocab: Dictionary = {}


## What a condition's NAMED payload may be, per field, the seed first, derived from the game's own data so the dial offers what the evaluator can meet.
static func payload_vocabulary(field: String) -> Array:
	if _payload_vocab.has(field):
		return _payload_vocab[field]
	var out: Array = []
	match field:
		"element":
			out.append("fire")
			var counts: Dictionary = {}
			var monsters = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
			if monsters is Dictionary:
				for m in (monsters.get("monsters", monsters) as Dictionary).values():
					if m is Dictionary:
						for w in m.get("weaknesses", []):
							counts[str(w)] = int(counts.get(str(w), 0)) + 1
			var by_count: Array = counts.keys()
			by_count.sort_custom(func(a, b): return counts[a] > counts[b] if counts[a] != counts[b] else str(a) < str(b))
			var abilities = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))
			var from_abilities: Array = []
			if abilities is Dictionary:
				for a in (abilities.get("abilities", abilities) as Dictionary).values():
					if a is Dictionary and str(a.get("element", "")) != "":
						from_abilities.append(str(a["element"]))
			from_abilities.sort()
			for e in by_count + from_abilities:
				if e != "" and not out.has(e):
					out.append(e)
		"status":
			## What a fight can PRODUCE: every status an ability, item or equipment row applies (aliases resolved), kept when the battle can badge it as a status. Not the badge table itself: a third of that is stat labels no has_status can be true of (cowir-battle 24542).
			out.append("poison")
			var scene: GDScript = load("res://src/battle/BattleScene.gd")
			var icons: Dictionary = scene.get_script_constant_map().get("STATUS_ICON_CONFIG", {}) if scene != null else {}
			var applied: Array = []
			for path in ["res://data/abilities.json", "res://data/items.json", "res://data/equipment.json"]:
				_collect_applied(JSON.parse_string(FileAccess.get_file_as_string(path)), applied)
			applied.sort()
			for raw in applied:
				var st: String = Combatant.resolve_status_alias(str(raw))
				if icons.has(st) and not st.ends_with("_up") and not st.ends_with("_down") and not out.has(st):
					out.append(st)
			## A taunt is stored as taunted_<taunter>; a rule names it "taunted" (Combatant.has_status_named).
			for eff in Combatant.RULE_STATUS_FOR_EFFECT:
				var named: String = Combatant.RULE_STATUS_FOR_EFFECT[eff]
				if applied.has(eff) and icons.has(named) and not out.has(named):
					out.append(named)
		"stat":
			out = BUFF_STATS.duplicate()
	_payload_vocab[field] = out
	return out


## Every string a data row names under an applying key, at any depth.
static func _collect_applied(node, out: Array) -> void:
	if node is Dictionary:
		for k in node:
			if str(k) in ["effect", "status", "status_effect"] and node[k] is String and not out.has(node[k]):
				out.append(node[k])
			_collect_applied(node[k], out)
	elif node is Array:
		for v in node:
			_collect_applied(v, out)


func _adjust_condition_value(delta: int) -> void:
	"""Adjust condition value up/down - used with shoulder buttons"""
	var rule = rules[cursor_row] if cursor_row >= 0 and cursor_row < rules.size() else {}
	var conditions = rule.get("conditions", [])

	if cursor_col < conditions.size():
		var cond = conditions[cursor_col]
		var cond_type = cond.get("type", "always")

		# Nullary conditions have no number to dial
		if _nullary_condition_types().has(cond_type):
			return

		# Weather cycles through the vocabulary (shoulder buttons), not a number
		if cond_type == "weather":
			var vocab: Array[String] = GameState.all_weather_conditions()
			if vocab.is_empty():
				return
			var idx: int = vocab.find(str(cond.get("weather", "")))
			cond["weather"] = vocab[wrapi(idx + delta, 0, vocab.size())]
			_refresh_grid()
			return

		## A condition the grammar gives a NAMED payload — status / element / stat — carries no
		## number: _apply_condition_type erases op and value for it deliberately. The `.get(…, 50)`
		## below INVENTED one and the line after wrote it back, so dialling a has_status condition
		## left `value: 55` on it that no evaluator reads, in the saved script and in share codes.
		## item_count is in the same map and DOES keep op/value, so it must keep dialling; the
		## discriminator is the condition's own shape, not a second list to maintain.
		## ...and the NAME itself could not be chosen at all: the seed (fire / poison / defense) was the only value a grid-written rule could ever hold. The same dial now walks the payload's vocabulary.
		if AutobattleSystem.CONDITION_REQUIRED_FIELD.has(cond_type) and not cond.has("value"):
			var field: String = str(AutobattleSystem.CONDITION_REQUIRED_FIELD[cond_type])
			var names: Array = payload_vocabulary(field)
			if names.size() > 1:
				cond[field] = names[wrapi(names.find(str(cond.get(field, ""))) + delta, 0, names.size())]
				_refresh_grid()
			return

		var current_value = cond.get("value", 50)
		var step = 5  # Adjust by 5 for percentages, 1 for counts

		# Use smaller steps for AP and counts; any small bounded scale steps by 1, or a step of 5 skips its middle
		if cond_type in ["ap", "enemy_count", "ally_count", "turn"] or NUMERIC_BOUNDS.has(cond_type):
			step = 1

		var lo: int = 0
		var hi: int = 100
		if NUMERIC_BOUNDS.has(cond_type):
			lo = int(NUMERIC_BOUNDS[cond_type][0])
			hi = int(NUMERIC_BOUNDS[cond_type][1])
		current_value = clamp(current_value + delta * step, lo, hi)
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
	var why := AutobattleGridEditor.dial_refusal(_nullary_condition_types().has(str(cond.get("type", ""))))
	SoundManager.play_ui("menu_error")
	_flash_status(why, Color.YELLOW)
	return false


## Why a dial press changed nothing. Shared with the autogrind editor.
static func dial_refusal(nullary: bool) -> String:
	return "This condition has no value to change." if nullary else "That value cannot go any further this way."


func _open_action_editor() -> void:
	"""Open action picker — submenu over the supported action types
	(attack, ability, item, defer). Selecting 'ability' / 'item' opens a
	sub-picker scoped to the character's known abilities or inventory items.
	'all_out_attack' was removed as a dead branch (no consumer reads its
	force_advance flag)."""
	var action_ctx = _resolve_current_action_context()
	if action_ctx.is_empty():
		return
	var action: Dictionary = action_ctx["action"]
	var current_type: String = action.get("type", "attack")
	var rows: Array = []
	rows.append({"id": "attack", "label": "Attack"})
	rows.append({"id": "ability", "label": "Ability..."})
	rows.append({"id": "item", "label": "Item..."})
	rows.append({"id": "defer", "label": "Defer"})
	var selected = 0
	for i in range(rows.size()):
		if rows[i]["id"] == current_type:
			selected = i
			break
	_open_option_picker({
		"title": "Action",
		"kind": "action_type",
		"options": rows,
		"selected": selected,
		"action_ctx": action_ctx,
	})


func _resolve_current_action_context() -> Dictionary:
	"""Resolve the action group under the cursor — returns the underlying actions
	array slice + the first action to drive the picker. Returns {} when the
	cursor isn't on an action group."""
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
	var group_idx = cursor_col - condition_slots
	var action_groups = _group_actions(actions)
	if group_idx < 0 or group_idx >= action_groups.size():
		return {}
	var group = action_groups[group_idx]
	var action_idx = group.get("start_idx", 0)
	var group_count = group.get("count", 1)
	if action_idx < 0 or action_idx >= actions.size():
		return {}
	return {
		"actions": actions,
		"action": actions[action_idx],
		"action_idx": action_idx,
		"group_count": group_count,
	}


func _apply_action_type(new_type: String, ctx: Dictionary) -> void:
	"""Commit a chosen action type for the action group at ctx.
	For 'ability' / 'item' the value is staged and a sub-picker over the
	character's abilities/inventory opens; the sub-picker writes the id."""
	if new_type == "ability":
		_open_ability_subpicker(ctx)
		return
	if new_type == "item":
		_open_item_subpicker(ctx)
		return
	var action: Dictionary = ctx["action"]
	var actions: Array = ctx["actions"]
	var start: int = ctx["action_idx"]
	var count: int = ctx["group_count"]
	var new_target = ""
	if new_type == "attack":
		new_target = "lowest_hp_enemy"
	for i in range(count):
		var idx = start + i
		actions[idx]["type"] = new_type
		actions[idx].erase("id")
		if new_target != "":
			actions[idx]["target"] = new_target
		else:
			actions[idx].erase("target")
	## A defer ENDS the turn: the grid stops drawing after it, the editor refuses to add past it,
	## and _execute_advance breaks there. Setting a MIDDLE slot to defer was the one path that
	## left actions behind it — invisible, unreachable, never run, and still billed AP.
	if new_type == "defer" and actions.size() > start + count:
		actions.resize(start + count)
	_refresh_grid()


func _open_ability_subpicker(ctx: Dictionary) -> void:
	"""Sub-picker over the current character's ability list."""
	var char_abilities = _get_character_abilities()
	if char_abilities.is_empty():
		SoundManager.play_ui("menu_error")
		_flash_status("No abilities available for %s" % character_name, Color.YELLOW)
		return
	var rows: Array = []
	for ab in char_abilities:
		rows.append({"id": ab["id"], "label": ab.get("name", ab["id"])})
	var current_id: String = ctx["action"].get("id", "")
	var selected = 0
	for i in range(rows.size()):
		if rows[i]["id"] == current_id:
			selected = i
			break
	_open_option_picker({
		"title": "Ability",
		"kind": "ability_id",
		"options": rows,
		"selected": selected,
		"action_ctx": ctx,
	})


func _apply_ability_id(ability_id: String, ctx: Dictionary) -> void:
	"""Commit an ability id; pick a sensible target from the ability target_type."""
	var actions: Array = ctx["actions"]
	var start: int = ctx["action_idx"]
	var count: int = ctx["group_count"]
	var target = _get_target_for_ability(ability_id)
	for i in range(count):
		var idx = start + i
		actions[idx]["type"] = "ability"
		actions[idx]["id"] = ability_id
		actions[idx]["target"] = target
	_refresh_grid()


func _open_item_subpicker(ctx: Dictionary) -> void:
	"""Sub-picker over consumable items the character can currently use."""
	var items := _get_character_consumables()
	if items.is_empty():
		SoundManager.play_ui("menu_error")
		_flash_status("No consumable items available", Color.YELLOW)
		return
	var rows: Array = []
	for it in items:
		rows.append({"id": it["id"], "label": it.get("name", it["id"])})
	var current_id: String = ctx["action"].get("id", "")
	var selected = 0
	for i in range(rows.size()):
		if rows[i]["id"] == current_id:
			selected = i
			break
	_open_option_picker({
		"title": "Item",
		"kind": "item_id",
		"options": rows,
		"selected": selected,
		"action_ctx": ctx,
	})


func _apply_item_id(item_id: String, ctx: Dictionary) -> void:
	"""Commit a chosen item id to the action group; default to self target
	(matches the default-script convention for potions/antidotes)."""
	var actions: Array = ctx["actions"]
	var start: int = ctx["action_idx"]
	var count: int = ctx["group_count"]
	for i in range(count):
		var idx = start + i
		actions[idx]["type"] = "item"
		actions[idx]["id"] = item_id
		actions[idx]["target"] = "self"
	_refresh_grid()


func _get_character_consumables() -> Array:
	"""Return consumable items available to the character — filters ItemSystem
	for category CONSUMABLE/CURATIVE/BUFF/OFFENSIVE and intersects with the
	combatant's known inventory when possible."""
	var rows: Array = []
	var item_sys = get_node_or_null("/root/ItemSystem")
	if not item_sys or not ("items" in item_sys):
		return rows
	var all_items: Dictionary = item_sys.items
	var allowed_categories: Array = [0, 1, 2, 3]
	if "ItemCategory" in item_sys:
		var cat = item_sys.ItemCategory
		allowed_categories = [cat.CONSUMABLE, cat.CURATIVE, cat.BUFF, cat.OFFENSIVE]
	for item_id in all_items.keys():
		var entry: Dictionary = all_items[item_id]
		## int(): JSON hands every category back as a FLOAT, and `0.0 in [0, 1, 2, 3]` is false, so this picker
		## offered NOTHING in the real game ("No consumable items available") until 2026-11-05. Measured: 172 items, 0 offered.
		var cat_val := int(entry.get("category", 0))
		if cat_val in allowed_categories:
			rows.append({"id": item_id, "name": entry.get("name", item_id)})
	rows.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	return rows


# --- Target picker --------------------------------------------------------
# Right-pane target picker on action focus: lets the player override the
# heuristic target for an action. Triggered via the T key on action cells.

func _open_target_picker() -> void:
	"""Open a picker over AutobattleSystem.TARGET_TYPES for the focused action."""
	var ctx = _resolve_current_action_context()
	if ctx.is_empty():
		SoundManager.play_ui("menu_error")
		return
	var action: Dictionary = ctx["action"]
	if action.get("type", "") == "defer":
		SoundManager.play_ui("menu_error")
		_flash_status("Defer has no target.", Color.YELLOW)
		return
	var target_keys: Array = AutobattleSystem.TARGET_TYPES.keys()
	var rows: Array = []
	for k in target_keys:
		rows.append({"id": k, "label": AutobattleSystem.TARGET_TYPES.get(k, k)})
	var current: String = action.get("target", "lowest_hp_enemy")
	var selected = target_keys.find(current)
	if selected == -1:
		selected = 0
	_open_option_picker({
		"title": "Target",
		"kind": "target_type",
		"options": rows,
		"selected": selected,
		"action_ctx": ctx,
	})


func _apply_target_type(target: String, ctx: Dictionary) -> void:
	"""Commit a chosen target type to every action in the group."""
	var actions: Array = ctx["actions"]
	var start: int = ctx["action_idx"]
	var count: int = ctx["group_count"]
	for i in range(count):
		actions[start + i]["target"] = target
	_refresh_grid()


# --- Generic option picker overlay ----------------------------------------
# Mirrors _open_share_picker's pattern: a dim backdrop + bordered panel +
# scrollable row list. Drives all four kinds of picker (condition_type,
# action_type, ability_id, item_id, target_type) through _handle_option_picker_input.

## Kinds that get the RING (struktured 2026-07-28: "a ring like selector for the different
## abilities"). Content pickers — abilities and items — are long, browsed, and benefit from
## direction-as-selection on a d-pad. Structural kinds (condition_type / action_type /
## target_type) are short semantic lists where reading top-to-bottom is genuinely better than
## aiming, so they keep the list. The ring is not strictly superior; it is superior for browsing.
const RADIAL_KINDS := ["ability_id", "item_id"]


## What a key or a pad face does to a cell, as rows for a TV remote, which has neither: [picker kind, row id, label].
const REMOTE_ROWS := [
	["action_type", "__remote_delete__", "Delete this action"],
	["condition_type", "__remote_operator__", "Change the comparison"],
	["more_actions", "__remote_undo__", "Undo the last delete"],
	["more_actions", "__remote_simulate__", "What would these rules do?"],
]
const REMOTE_LEGEND := "↑↓←→:Navigate  OK:Edit, add or delete  Back:Back  ◀◀:More Actions"


## Appended last, so `selected` still points at the current choice.
func _with_remote_rows(spec: Dictionary) -> Dictionary:
	if KeyLabel.remote_only():
		var options: Array = (spec.get("options", []) as Array).duplicate()
		for row in REMOTE_ROWS:
			if row[0] == str(spec.get("kind", "")):
				options.append({"id": row[1], "label": row[2]})
		spec["options"] = options
	return spec


## True when `chosen_id` was one of them. Each calls what the key calls.
func _commit_remote_row(chosen_id: String) -> bool:
	match chosen_id:
		"__remote_delete__":
			_delete_current_cell()
		"__remote_operator__":
			_cycle_condition_operator()
		"__remote_undo__":
			if not _undo_delete():
				SoundManager.play_ui("menu_error")
				_flash_status("Nothing to undo.", Color.YELLOW)
		"__remote_simulate__":
			_open_simulate()
		_:
			return false
	return true


func _open_option_picker(spec: Dictionary) -> void:
	"""Open the generic picker overlay. spec keys:
	  title (String), kind (String), options (Array of {id,label}),
	  selected (int), action_ctx (Dictionary, optional)."""
	if _option_picker and is_instance_valid(_option_picker):
		_option_picker.queue_free()
		_option_picker = null
	spec = _with_remote_rows(spec)

	if str(spec.get("kind", "")) in RADIAL_KINDS:
		_open_radial_picker(spec)
		return
	_option_picker = Control.new()
	_option_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_option_picker.set_meta("spec", spec)
	add_child(_option_picker)
	_build_option_picker()
	SoundManager.play_ui("menu_select")


## A/B are Nintendo names; on a DualSense Confirm is ✕ and Cancel is ○, and on Xbox they swap.
func _option_picker_footer() -> String:
	return "\u2191\u2193/D-pad:Select   %s:Confirm   %s:Cancel" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]


## As wide as its widest line, every row counted so it does not change while scrolling; never narrower than `least` or wider than the screen.
func _option_picker_width(footer: String, options: Array, least: float) -> float:
	var face: Font = get_theme_font("font", "Label")
	var px: int = TextScale.scaled(14)
	var widest: float = face.get_string_size(footer, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	for opt in options:
		var line := "▶ %s" % str(opt.get("label", opt.get("id", "")))
		widest = maxf(widest, face.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return minf(maxf(least, ceilf(widest) + 24.0), size.x - 40.0)


func _build_option_picker() -> void:
	"""(Re)build the option picker visuals from the stored spec dictionary."""
	for child in _option_picker.get_children():
		child.queue_free()
	var spec: Dictionary = _option_picker.get_meta("spec")
	var options: Array = spec.get("options", [])
	var selected: int = spec.get("selected", 0)
	var title_text: String = spec.get("title", "Select")
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.7)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_option_picker.add_child(backdrop)
	## Every measure scales with Text Size. Rows are 28 px at 100% so the 2x body face (24 px) fits.
	var k: float = float(TextScale.scaled(100)) / 100.0
	var step: float = 28.0 * k
	var footer: String = _option_picker_footer()
	var panel_w := _option_picker_width(footer, options, 360.0 * k)
	var panel_h := minf(80.0 * k + options.size() * step, size.y - 80.0)
	var panel := ColorRect.new()
	panel.color = style.bg
	panel.position = Vector2((size.x - panel_w) / 2.0, (size.y - panel_h) / 2.0)
	panel.size = Vector2(panel_w, panel_h)
	panel.set_meta("option_panel", true)
	_option_picker.add_child(panel)
	_add_pixel_border(panel, panel_w, panel_h)
	var title := Label.new()
	title.text = title_text
	title.position = panel.position + Vector2(12, 8)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", style.get("highlight_text", Color.YELLOW))
	_option_picker.add_child(title)
	var list_y := panel.position.y + 34.0 * k
	var max_visible := maxi(1, int((panel_h - 50.0 * k) / step))
	var scroll_start := 0
	if options.size() > max_visible:
		scroll_start = clampi(selected - max_visible / 2, 0, options.size() - max_visible)
	var end := mini(options.size(), scroll_start + max_visible)
	for i in range(scroll_start, end):
		var opt: Dictionary = options[i]
		var is_sel := i == selected
		var row_bg := ColorRect.new()
		row_bg.position = Vector2(panel.position.x + 8, list_y - 2)
		row_bg.size = Vector2(panel_w - 16, step)
		row_bg.color = style.get("highlight_bg", Color(0.3, 0.3, 0.5)) if is_sel else Color(0, 0, 0, 0)
		_option_picker.add_child(row_bg)
		var row := Label.new()
		row.text = "%s %s" % ["▶" if is_sel else "  ", opt.get("label", opt.get("id", ""))]
		row.position = Vector2(panel.position.x + 12, list_y)
		row.size = Vector2(panel_w - 24, step - 2.0)
		row.set_meta("option_row", i)
		row.add_theme_font_size_override("font_size", TextScale.scaled(14))
		row.add_theme_color_override("font_color", style.get("highlight_text", Color.YELLOW) if is_sel else style.text)
		row.clip_text = true
		_option_picker.add_child(row)
		list_y += step
	var help := Label.new()
	help.text = footer
	help.position = Vector2(panel.position.x + 12, panel.position.y + panel_h - 22.0 * k)
	help.add_theme_font_size_override("font_size", TextScale.scaled(14))
	help.add_theme_color_override("font_color", style.text.darkened(0.2))
	_option_picker.add_child(help)


func _handle_option_picker_input(event: InputEvent, nav: String = "") -> void:
	"""Self-contained input for the generic picker (mirrors _handle_share_picker_input)."""
	if not _option_picker or not is_instance_valid(_option_picker):
		return
	# The ring owns _unhandled_input; get_meta("spec") is the list picker's storage and aborts on the ring.
	if _option_picker is RadialPicker:
		return
	if not _option_picker.has_meta("spec"):
		return
	var spec: Dictionary = _option_picker.get_meta("spec")
	var options: Array = spec.get("options", [])
	var selected: int = spec.get("selected", 0)
	if options.is_empty():
		_close_option_picker()
		return
	if nav == "ui_up":
		spec["selected"] = (selected - 1 + options.size()) % options.size()
		_option_picker.set_meta("spec", spec)
		_build_option_picker()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
	elif nav == "ui_down":
		spec["selected"] = (selected + 1) % options.size()
		_option_picker.set_meta("spec", spec)
		_build_option_picker()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_apply_option_picker_selection()
		get_viewport().set_input_as_handled()
	elif (event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_menu")) and not event.is_echo():
		_close_option_picker()
		SoundManager.play_ui("menu_close")
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_option_picker()
		SoundManager.play_ui("menu_close")
		get_viewport().set_input_as_handled()


func _apply_option_picker_selection() -> void:
	"""Dispatch the picker's selection to the kind-specific apply handler."""
	if not _option_picker or not is_instance_valid(_option_picker):
		return
	var spec: Dictionary = _option_picker.get_meta("spec")
	var options: Array = spec.get("options", [])
	var selected: int = spec.get("selected", 0)
	if selected < 0 or selected >= options.size():
		_close_option_picker()
		return
	var chosen: Dictionary = options[selected]
	var kind: String = spec.get("kind", "")
	var ctx: Dictionary = spec.get("action_ctx", {})
	_close_option_picker()
	_commit_option_choice(kind, str(chosen["id"]), ctx)
	SoundManager.play_ui("menu_select")


## Pad parity for the verbs the legend advertises but only a keyboard could reach.
## Each id dispatches to the SAME handler the key binding calls — no duplicated behaviour.
func _open_more_actions() -> void:
	var spec := {
		"title": "More Actions",
		"kind": "more_actions",
		"selected": 0,
		"options": [
			{"id": "set_target", "label": "Choose this action's target   (T)"},
			{"id": "toggle_row", "label": "Enable / disable this rule    (Tab)"},
			{"id": "fallback", "label": "If a heal or revive loses its target..."},
			{"id": "copy_code", "label": "Copy share code               (Shift+E)"},
			{"id": "paste_code", "label": "Paste share code              (Shift+I)"},
			{"id": "export", "label": "Export script to file         (E)"},
			{"id": "import", "label": "Import script from file       (I)"},
			{"id": "compose", "label": "Compose rules with AI         (K)"},
			{"id": "cycle_profile", "label": "Next preset profile           (Shift+Tab)"},
			{"id": "rename_profile", "label": "Rename profile                (Shift+R)"},
		],
	}
	if not LLMContext.compose_offered():
		spec["options"] = (spec["options"] as Array).filter(func(o): return str(o["id"]) != "compose")
	_open_option_picker(spec)


## Each row shows the current choice. Confirm toggles it and keeps that row selected.
func _open_fallback_rules(selected: int = 0) -> void:
	var heal := AutobattleSystem.fallback_enabled(char_script, "heal")
	var revive := AutobattleSystem.fallback_enabled(char_script, "revive")
	var skip := bool(char_script.get("skip_redirected_heals", false))
	_open_option_picker({
		"title": "When a target changes",
		"kind": "fallback_rules",
		"selected": selected,
		"options": [
			{"id": "heal", "label": "Heal fails → " + ("Lowest HP%" if heal else "Hold")},
			{"id": "revive", "label": "Revive fails → " + ("First fallen ally" if revive else "Hold")},
			{"id": "skip", "label": "Redirect heals to me → " + ("No" if skip else "Yes")},
		],
	})


func _toggle_fallback_rule(chosen_id: String) -> void:
	char_script = char_script.duplicate(true)
	if chosen_id == "skip":
		char_script["skip_redirected_heals"] = not char_script.get("skip_redirected_heals", false)
	else:
		AutobattleSystem.toggle_fallback(char_script, chosen_id)
	_open_fallback_rules(["heal", "revive", "skip"].find(chosen_id))


func _commit_more_action(chosen_id: String) -> void:
	match chosen_id:
		"set_target":
			_open_target_picker()
		"toggle_row":
			_toggle_row_enabled()
			SoundManager.play_ui("menu_select")
		"fallback":
			_open_fallback_rules()
		"copy_code":
			_copy_share_code()
		"paste_code":
			_paste_share_code()
		"export":
			_export_script()
		"import":
			_open_share_picker()
		"compose":
			_open_rule_composer_overlay()
		"cycle_profile":
			_cycle_profile()
		"rename_profile":
			_open_rename_profile()


## The single commit seam for BOTH pickers. The list overlay and the radial picker are two
## presentations of the same choice, so the dispatch lives here rather than being duplicated —
## a second copy is how one picker silently stops handling a kind the other gained.
func _commit_option_choice(kind: String, chosen_id: String, ctx: Dictionary) -> void:
	if _commit_remote_row(chosen_id):
		return
	match kind:
		"more_actions":
			_commit_more_action(chosen_id)
		"fallback_rules":
			_toggle_fallback_rule(chosen_id)
		"condition_type":
			if chosen_id == DELETE_CONDITION_ID:
				_delete_current_cell()
			elif chosen_id == VALUE_ROW_ID:
				_open_condition_value_list()
			else:
				_apply_condition_type(chosen_id)
				if chosen_id == "item_count":
					_open_condition_item_picker()
				else:
					_open_condition_followup_ring(chosen_id)
		"condition_value":
			_apply_condition_value(int(chosen_id))
		"condition_status":
			_apply_condition_status(chosen_id)
		"condition_percent":
			_apply_condition_numeric(chosen_id)
		"condition_fallen":
			_apply_condition_numeric(chosen_id)
		"condition_ap":
			_apply_condition_numeric(chosen_id)
		"condition_item_id":
			_apply_condition_item(chosen_id)
		"action_type":
			_apply_action_type(chosen_id, ctx)
		"ability_id":
			_apply_ability_id(chosen_id, ctx)
		"item_id":
			_apply_item_id(chosen_id, ctx)
		"target_type":
			_apply_target_type(chosen_id, ctx)


## Values the ring offers after a type is picked, so "HP below 25%" or "poison" is one more aim, not a dial hunt.
const HP_PERCENT_RING := [25, 50, 75]
const FALLEN_COUNT_RING := [1, 2, 3]
const AP_VALUE_RING := [1, 2, 3, 4]
const HP_PERCENT_FOLLOWUP := ["hp_percent", "mp_percent", "enemy_hp_percent", "ally_hp_percent", "ally_mp_percent"]
const STATUS_FOLLOWUP := ["has_status", "not_has_status", "ally_has_status", "enemy_has_status", "not_enemy_has_status"]


func _open_condition_followup_ring(type_id: String) -> void:
	var spec: Dictionary = _condition_followup_spec(type_id)
	if spec.is_empty() or (spec.get("options", []) as Array).is_empty():
		return
	_open_radial_picker(spec)


func _condition_followup_spec(type_id: String) -> Dictionary:
	var conditions: Array = rules[cursor_row].get("conditions", []) if cursor_row >= 0 and cursor_row < rules.size() else []
	if cursor_col < 0 or cursor_col >= conditions.size() or not (conditions[cursor_col] is Dictionary):
		return {}
	var cond: Dictionary = conditions[cursor_col]
	if type_id in STATUS_FOLLOWUP:
		var statuses: Array = payload_vocabulary("status")
		var options: Array = []
		var selected := 0
		var current := Combatant.resolve_status_alias(str(cond.get("status", "")))
		for i in statuses.size():
			var sid := str(statuses[i])
			options.append({"id": sid, "label": StatusNames.display(sid)})
			if sid == current:
				selected = i
		return {"title": "Status", "kind": "condition_status", "selected": selected, "options": options}
	var values: Array = []
	var title := ""
	var kind := ""
	var suffix := ""
	if type_id in HP_PERCENT_FOLLOWUP:
		values = HP_PERCENT_RING
		title = "Threshold"
		kind = "condition_percent"
		suffix = "%"
	elif type_id == "ally_fallen":
		values = FALLEN_COUNT_RING
		title = "Fallen"
		kind = "condition_fallen"
	elif type_id == "ap":
		values = AP_VALUE_RING
		title = "AP"
		kind = "condition_ap"
	else:
		return {}
	var options: Array = []
	var selected := 0
	var current_v := int(cond.get("value", values[0])) if (cond.get("value", 0) is int or cond.get("value", 0) is float) else int(values[0])
	for i in values.size():
		var v: int = int(values[i])
		options.append({"id": str(v), "label": "%s%s" % [v, suffix]})
		if v == current_v:
			selected = i
	return {"title": title, "kind": kind, "selected": selected, "options": options}


func _apply_condition_status(status_id: String) -> void:
	var conditions: Array = rules[cursor_row].get("conditions", []) if cursor_row >= 0 and cursor_row < rules.size() else []
	if cursor_col < 0 or cursor_col >= conditions.size() or not (conditions[cursor_col] is Dictionary):
		return
	conditions[cursor_col]["status"] = status_id
	_refresh_grid()


func _apply_condition_numeric(chosen_id: String) -> void:
	if not chosen_id.is_valid_int():
		return
	var conditions: Array = rules[cursor_row].get("conditions", []) if cursor_row >= 0 and cursor_row < rules.size() else []
	if cursor_col < 0 or cursor_col >= conditions.size() or not (conditions[cursor_col] is Dictionary):
		return
	conditions[cursor_col]["value"] = int(chosen_id)
	_refresh_grid()


## "Has Item" asks WHICH item as soon as it is chosen: its dial is the count, so the item had no control and stayed the seed (potion).
func _open_condition_item_picker() -> void:
	var conditions: Array = rules[cursor_row].get("conditions", []) if cursor_row >= 0 and cursor_row < rules.size() else []
	var items := _get_character_consumables()
	if cursor_col >= conditions.size() or items.size() < 2:
		return
	var rows: Array = []
	var selected := 0
	for it in items:
		if str(it["id"]) == str(conditions[cursor_col].get("item_id", "")):
			selected = rows.size()
		rows.append({"id": it["id"], "label": it.get("name", it["id"])})
	_open_option_picker({"title": "Which item", "kind": "condition_item_id", "options": rows, "selected": selected})


func _apply_condition_item(item_id: String) -> void:
	var conditions: Array = rules[cursor_row].get("conditions", []) if cursor_row >= 0 and cursor_row < rules.size() else []
	if cursor_col < conditions.size() and str(conditions[cursor_col].get("type", "")) == "item_count":
		conditions[cursor_col]["item_id"] = item_id
		_refresh_grid()


## Ring presentation of the same spec. Routes through _commit_option_choice so it can never
## drift from the list picker's behaviour.
func _open_radial_picker(spec: Dictionary) -> void:
	var ring: Control = load("res://src/ui/RadialPicker.gd").new()
	ring.setup(spec)
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.option_chosen.connect(func(chosen_id: String, s: Dictionary):
		_option_picker = null
		_commit_option_choice(str(s.get("kind", "")), chosen_id, s.get("action_ctx", {}))
		_update_cursor())
	ring.cancelled.connect(func():
		_option_picker = null
		_update_cursor())
	_option_picker = ring
	add_child(ring)
	if SoundManager:
		SoundManager.play_ui("menu_open")


func _close_option_picker() -> void:
	"""Tear down the generic picker overlay and return focus to the grid."""
	if _option_picker and is_instance_valid(_option_picker):
		_option_picker.queue_free()
	_option_picker = null
	_update_cursor()


func _get_character_abilities() -> Array:
	"""Get the abilities available to the current character — the same list battle shows (incl. the secondary job's kit)."""
	if combatant and combatant.has_method("get_known_abilities"):
		var abilities = []
		var seen := {}
		for ability_id in combatant.get_known_abilities():
			var ability = JobSystem.get_ability(ability_id)
			if not ability.is_empty():
				abilities.append({"id": ability_id, "name": ability.get("name", ability_id)})
				seen[ability_id] = true
		## get_known_abilities omits free_move where knows_ability includes it, and a rule has no
		## free-move row — so the ability action is the only way to script Pray/Channel, and the
		## shipped preset catalog already ships five rules that do. The battle command menu builds
		## its own Free Move row separately, so this list is the only place the omission bites.
		var fm: Dictionary = combatant.job.get("free_move", {}) if combatant.job else {}
		var fm_id: String = str(fm.get("ability_id", ""))
		if fm_id != "" and not seen.has(fm_id):
			var fm_ability = JobSystem.get_ability(fm_id)
			if not fm_ability.is_empty():
				abilities.append({"id": fm_id, "name": fm_ability.get("name", fm_id)})
		return abilities
	return []


func _get_target_for_ability(ability_id: String) -> String:
	"""Get appropriate autobattle target based on ability's target_type"""
	var ability = JobSystem.get_ability(ability_id)
	if ability.is_empty():
		return "lowest_hp_enemy"

	var target_type = ability.get("target_type", "single_enemy")
	var ability_type = ability.get("type", "")

	# Map ability target_type to autobattle target
	match target_type:
		"single_ally", "all_allies":
			return "lowest_hp_ally"
		"self":
			return "self"
		"dead_ally":
			return "lowest_hp_ally"  # Autobattle will handle dead ally targeting
		"single_enemy", "all_enemies":
			return "lowest_hp_enemy"
		_:
			# Fallback: check ability type for healing
			if ability_type in ["healing", "revival", "support"]:
				return "lowest_hp_ally"
			return "lowest_hp_enemy"


func _add_condition() -> void:
	"""Add a new OR rule row (L button)"""
	# L button always adds a new OR row
	_add_or_row()


## True when a condition was added; a refusal (ALWAYS row, or full) was silent and is now heard and explained.
func _add_and_condition() -> bool:
	"""Add an AND condition to the current row (L+Right or when navigating past last condition)"""
	if cursor_row < 0 or cursor_row >= rules.size():
		return false
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var why := and_condition_refusal(conditions, MAX_CONDITIONS)
	if why != "":
		SoundManager.play_ui("menu_error")
		_flash_status(why, Color.YELLOW)
		return false
	conditions.append({"type": "hp_percent", "op": "<", "value": 50})
	rule["conditions"] = conditions
	cursor_col = conditions.size() - 1
	_refresh_grid()
	SoundManager.play_ui("menu_expand")
	return true


## Why a rule cannot take another AND condition, or "" when it can. Shared with the autogrind editor.
static func and_condition_refusal(conditions: Array, max_conditions: int) -> String:
	for cond in conditions:
		if cond is Dictionary and str(cond.get("type", "")) == "always":
			return "Always fires every time; change it to add a condition."
	if conditions.size() >= max_conditions:
		return "A rule holds %d conditions at most." % max_conditions
	return ""


func _add_or_row() -> void:
	"""Add a new OR rule row"""
	if rules.size() >= MAX_RULES:
		SoundManager.play_ui("menu_error")
		_flash_status("Rule limit reached — %d rows max." % MAX_RULES, Color.YELLOW)
		return
	var new_rule = _create_default_rule()
	rules.insert(cursor_row + 1, new_rule)
	cursor_row += 1
	cursor_col = 0
	_refresh_grid()
	SoundManager.play_ui("menu_expand")


func _insert_row_after(row_idx: int) -> void:
	"""Insert a new rule row after the specified row index"""
	if rules.size() >= MAX_RULES:
		SoundManager.play_ui("menu_error")
		_flash_status("Rule limit reached — %d rows max." % MAX_RULES, Color.YELLOW)
		return
	var new_rule = {
		"conditions": [{"type": "always"}],
		"actions": [{"type": "attack", "target": "lowest_hp_enemy"}],
		"enabled": true
	}

	# Insert after current row
	rules.insert(row_idx + 1, new_rule)

	# Move cursor to the new row
	cursor_row = row_idx + 1
	cursor_col = 0
	_refresh_grid()
	SoundManager.play_ui("menu_expand")


func _toggle_row_enabled() -> void:
	"""Toggle the enabled state of the current row"""
	if cursor_row >= rules.size():
		return

	var rule = rules[cursor_row]
	var currently_enabled = rule.get("enabled", true)
	rule["enabled"] = not currently_enabled
	_refresh_grid()


func _add_action() -> void:
	"""Add a new action to current rule"""
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	# Check if any condition is ALWAYS (affects condition slot count)
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1  # Empty condition slot exists

	# R only works when cursor is in action area (past all condition slots)
	if cursor_col < condition_slots:
		SoundManager.play_ui("menu_error")
		return

	# Check if last action is defer - can't add after defer
	if actions.size() > 0 and actions[-1].get("type") == "defer":
		SoundManager.play_ui("menu_error")
		_flash_status("Nothing can follow Defer — it ends the turn.", Color.YELLOW)
		return

	if actions.size() >= MAX_ACTIONS:
		SoundManager.play_ui("menu_error")
		_flash_status("This rule is full — %d actions max." % MAX_ACTIONS, Color.YELLOW)
		return

	# Duplicate the last action (or default to attack if no actions exist)
	var new_action: Dictionary
	if actions.size() > 0:
		new_action = actions[-1].duplicate()
	else:
		new_action = {"type": "attack", "target": "lowest_hp_enemy"}
	actions.append(new_action)
	rule["actions"] = actions

	# After adding, position cursor on the empty [+R] slot if available
	# This allows user to keep pressing R to add more actions
	var action_groups = _group_actions(actions)
	if actions.size() < MAX_ACTIONS:
		# Position on empty slot (after all groups)
		cursor_col = condition_slots + action_groups.size()
	else:
		# At max actions, position on last group
		cursor_col = condition_slots + action_groups.size() - 1

	_refresh_grid()
	SoundManager.play_ui("advance_queue")


func _show_rule_menu() -> void:
	"""Show menu for current rule (delete, move up/down)"""
	# Delete whole rule if more than one exists
	if rules.size() > 1:
		rules.remove_at(cursor_row)
		cursor_row = max(0, cursor_row - 1)
		cursor_col = 0
		_refresh_grid()
		SoundManager.play_ui("menu_cancel")


## Every delete route lands here, so every delete is undoable and says how.
func _delete_current_cell() -> void:
	var before: Array = rules.duplicate(true)
	var at_row := cursor_row
	var at_col := cursor_col
	_delete_cell_now()
	if rules != before:
		_undo_snapshot = {"of": rules, "rules": before, "row": at_row, "col": at_col}
		_flash_status("Deleted. Undo: %s" % _undo_route(), Color.YELLOW)


## "Ctrl+Z", plus the pad route when a pad is connected.
func _undo_route() -> String:
	if KeyLabel.remote_only():
		return "More Actions"
	var pad := InputProfileManager.button_name_for_index(JOY_BUTTON_Y)
	return "Ctrl+Z, or %s on an empty slot" % pad if pad != "" else "Ctrl+Z"


## Restores the grid as it was before the last delete, import or paste. Refuses a snapshot from another grid (character, profile or import).
func _undo_delete() -> bool:
	if _undo_snapshot.is_empty() or not is_same(_undo_snapshot["of"], rules):
		_undo_snapshot = {}
		return false
	rules.assign((_undo_snapshot["rules"] as Array).duplicate(true))
	cursor_row = int(_undo_snapshot["row"])
	cursor_col = int(_undo_snapshot["col"])
	_undo_snapshot = {}
	_refresh_grid()
	_flash_status("Restored.", Color.LIME)
	SoundManager.play_ui("menu_select")
	return true


## True when the cursor stands on a slot holding nothing: an empty condition slot or past the last action group.
func _on_empty_slot() -> bool:
	if cursor_row >= rules.size():
		return true
	var conditions: Array = rules[cursor_row].get("conditions", [])
	if cursor_col < conditions.size():
		return false
	var slots := conditions.size()
	var has_always := false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
	if conditions.size() < MAX_CONDITIONS and not has_always:
		slots += 1
	if cursor_col < slots:
		return true
	return cursor_col - slots >= _group_actions(rules[cursor_row].get("actions", [])).size()


const NOTHING_TO_DELETE := "Nothing to delete here."


func _delete_cell_now() -> void:
	"""Delete the current cell (condition or action)"""
	var rule = rules[cursor_row]
	var conditions = rule.get("conditions", [])
	var actions = rule.get("actions", [])

	# Check if any condition is ALWAYS (affects slot count)
	var has_always = false
	for cond in conditions:
		if cond.get("type", "") == "always":
			has_always = true
			break

	# Calculate condition slots (including empty AND slot if applicable)
	var condition_slots = conditions.size()
	if conditions.size() < MAX_CONDITIONS and not has_always:
		condition_slots += 1  # Account for empty condition slot

	if cursor_col < conditions.size():
		# Deleting a condition
		if conditions.size() > 1:
			conditions.remove_at(cursor_col)
			rule["conditions"] = conditions
			cursor_col = max(0, cursor_col - 1)
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
		elif rules.size() > 1:
			# Last condition in rule - delete whole rule
			_show_rule_menu()
		else:
			SoundManager.play_ui("menu_error")
			_flash_status("The only rule keeps its last condition. Change it instead.", Color.YELLOW)
	elif cursor_col < condition_slots:
		# On empty condition slot - nothing to delete
		SoundManager.play_ui("menu_error")
		_flash_status(NOTHING_TO_DELETE, Color.YELLOW)
	else:
		# Deleting an action - cursor_col counts groups, not individual actions
		var group_idx = cursor_col - condition_slots
		var action_groups = _group_actions(actions)

		if group_idx < action_groups.size():
			var group = action_groups[group_idx]
			var start_idx = group["start_idx"]
			var count = group["count"]

			# Delete all actions in this group (from end to start to preserve indices)
			for i in range(count):
				actions.remove_at(start_idx)

			rule["actions"] = actions
			if actions.size() == 0:
				# Must have at least one action - add default
				actions.append({"type": "attack", "target": "lowest_hp_enemy"})
				rule["actions"] = actions

			# Recalculate cursor position based on new groups
			var new_groups = _group_actions(actions)
			cursor_col = min(cursor_col, condition_slots + new_groups.size() - 1)
			_refresh_grid()
			SoundManager.play_ui("menu_cancel")
		else:
			SoundManager.play_ui("menu_error")
			_flash_status(NOTHING_TO_DELETE, Color.YELLOW)


## Simulate: answer "what does this grid actually DO?" without walking into a fight.
## Evaluates the live rules against sampled combatant states and names the FIRST rule that
## matches each — the same first-match-wins order the real executor uses.
##
## Deliberately does NOT run a battle. HeadlessBattleResolver clears and repopulates the
## LIVE BattleManager parties (:81-88, restoring at three exit points), which is correct for
## autogrind and unsafe next to a live session. _evaluate_grid_rule and _evaluate_condition
## read zero live state (measured), so pure evaluation gives the same answer with nothing to
## restore and nothing to race.
func _open_simulate() -> void:
	## `rules` is the grid on screen. A local of that name used to shadow it and read the last save.
	var lines: Array[String] = _simulate_report(rules)
	lines.append_array(_observed_for_open_grid())
	_simulate_panel = _build_simulate_panel(lines)
	add_child(_simulate_panel)
	call_deferred("_note_simulate_scroll")


## Fight counts are keyed by rule index on the script that was actually fought, which is the save.
## Lining them up under an edited grid attributes those fires to different rules.
func _observed_for_open_grid() -> Array[String]:
	if AutobattleSystem.get_rule_eval_count(character_id) > 0:
		var saved: Array = AutobattleSystem.get_character_script(character_id).get("rules", [])
		if not _rule_lists_match(rules, saved):
			var held: Array[String] = []
			held.append("")
			held.append("OBSERVED — unsaved edits, so fight counts are not lined up with this grid.")
			return held
	return _observed_report(rules)


func _rule_lists_match(a: Array, b: Array) -> bool:
	return var_to_str(a) == var_to_str(b)


## What actually happened, beside what Simulate predicts. A rule can look perfect in simulation
## and never fire in a real fight — every autogrind defect found on 2026-09-09/10 was invisible
## for exactly that reason.
func _observed_report(rules: Array) -> Array[String]:
	var out: Array[String] = []
	if rules.is_empty():
		return out
	var turns: int = AutobattleSystem.get_rule_eval_count(character_id)
	out.append("")
	## A zero needs its denominator. "fired 0 times" across zero turns is not evidence of a dead
	## rule, and reporting it as one would manufacture the false alarm this panel exists to avoid.
	if turns <= 0:
		out.append("OBSERVED — no turns recorded yet. Fight or grind, then reopen.")
		return out
	out.append("OBSERVED — %d turn%s this session" % [turns, "" if turns == 1 else "s"])
	var fired: Dictionary = AutobattleSystem.get_rule_fire_counts(character_id)
	for i in range(rules.size()):
		var n: int = int(fired.get(i, 0))
		var enabled: bool = bool((rules[i] as Dictionary).get("enabled", true))
		if not enabled:
			out.append("  rule %d  disabled" % [i + 1])
		elif n == 0:
			out.append("  rule %d  never fired" % [i + 1])
		else:
			out.append("  rule %d  fired %d time%s" % [i + 1, n, "" if n == 1 else "s"])
	return out


func _build_simulate_panel(lines: Array[String]) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	## Inside a screen-sized scroll: at a large Text Size the readout outgrew the screen and its bottom rows were unreachable.
	var screen: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	var scroll := ScrollContainer.new()
	scroll.name = "SimulateScroll"
	scroll.position = Vector2(80, 90)
	scroll.size = Vector2(maxf(200.0, screen.x - 160.0), maxf(100.0, screen.y - 90.0 - 40.0))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var box := VBoxContainer.new()
	box.name = "SimulateLines"
	box.custom_minimum_size.x = scroll.size.x - 16.0
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	var title := Label.new()
	title.text = "SIMULATE — what this grid does"
	title.add_theme_font_size_override("font_size", TextScale.scaled(22))
	title.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
	box.add_child(title)
	for line in lines:
		var l := Label.new()
		l.text = line
		l.add_theme_font_size_override("font_size", TextScale.scaled(16))
		l.add_theme_color_override("font_color", Color(0.88, 0.92, 1.0))
		box.add_child(l)
	var hint := Label.new()
	hint.name = "SimulateHint"
	hint.text = "Rules are first-match-wins, top to bottom. Any key closes."
	hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))
	box.add_child(hint)
	for l in box.get_children():
		(l as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return root


## Once laid out: a readout taller than the screen takes its hint out of the scroll, pinned under it, and names the scroll keys.
func _note_simulate_scroll() -> void:
	if _simulate_panel == null or not is_instance_valid(_simulate_panel) or not _simulate_overflows():
		return
	var scroll: ScrollContainer = _simulate_panel.get_node("SimulateScroll")
	var hint: Label = scroll.get_node("SimulateLines/SimulateHint")
	hint.get_parent().remove_child(hint)
	hint.text = "Rules are first-match-wins, top to bottom. Up/Down scrolls; any other key closes."
	## Measured from the font at the scroll's width: out of its VBox the label's cached size is the container's, not its own.
	var fs: int = hint.get_theme_font_size("font_size")
	var hh: float = hint.get_theme_font("font").get_multiline_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, scroll.size.x, fs).y
	scroll.size.y -= hh + 8.0
	hint.custom_minimum_size = Vector2(scroll.size.x, hh)
	hint.position = Vector2(scroll.position.x, scroll.position.y + scroll.size.y + 8.0)
	hint.size = Vector2(scroll.size.x, hh)
	_simulate_panel.add_child(hint)


## True when the readout is taller than its scroll, so Up/Down have somewhere to go.
func _simulate_overflows() -> bool:
	var scroll: ScrollContainer = _simulate_panel.get_node_or_null("SimulateScroll") if _simulate_panel else null
	if scroll == null:
		return false
	var lines: Control = scroll.get_node("SimulateLines")
	return lines.get_combined_minimum_size().y > scroll.size.y + 0.5


## Sampled states, chosen so a player can see their THRESHOLDS fire rather than one snapshot.
func _simulate_states() -> Array:
	return [
		{"label": "full HP", "hp_pct": 1.0, "mp_pct": 1.0},
		{"label": "half HP", "hp_pct": 0.5, "mp_pct": 0.6},
		{"label": "25% HP", "hp_pct": 0.25, "mp_pct": 0.3},
		{"label": "critical, no MP", "hp_pct": 0.1, "mp_pct": 0.0},
	]


## Conditions that read the BATTLEFIELD rather than the caster. A pure probe has no enemies
## and no allies, so evaluating these would answer confidently against an empty field — the
## exact "the UI says something the engine doesn't do" defect. They are reported as
## undecidable instead of guessed.
const _BATTLEFIELD_CONDITIONS: Array[String] = [
	"enemy_count", "enemy_has_status", "not_enemy_has_status", "enemy_weak_to", "enemy_resists", "enemy_hp_percent",
	"enemy_charging", "enemy_signature_in",
	"ally_count", "ally_has_status", "ally_hp_percent", "ally_mp_percent",
	"ally_dead", "ally_fallen",
]

## BattleManager state that is STALE outside a fight, rather than absent. `turn` reads
## current_round, which between battles still holds the LAST fight's final round; `volatility_band`
## reads BattleManager.volatility, which survives the same way. Answering from either is not a guess
## about an unknown — it is a confident answer from another fight's leftovers, so two players with
## identical rules get different readouts. `turn` was simply the first member.
const _ROUND_CONDITIONS: Array[String] = ["turn", "volatility_band"]

## Everything the scratch probe can honestly decide. The three lists together must cover
## CONDITION_TYPES exactly — a condition in none of them is one this readout would GUESS at,
## which is the defect the battlefield list was created to prevent.
const _PROBE_DECIDABLE: Array[String] = [
	"hp_percent", "mp_percent", "ap", "has_status", "not_has_status", "has_buff", "not_has_buff",
	"setup_complete", "item_count", "is_night", "weather", "always",
]


func _rule_needs_battlefield(rule: Dictionary) -> bool:
	return _undecidable_reason(rule) != ""


## Why this rule cannot be simulated, or "" when it can. Returning the REASON rather than a bool
## so the readout can say which kind of unknown it hit — "can't be simulated" with no cause reads
## as a tool failure rather than a fact about the rule.
func _undecidable_reason(rule: Dictionary) -> String:
	for c in (rule.get("conditions", []) as Array):
		var t: String = str((c as Dictionary).get("type", ""))
		if t in _BATTLEFIELD_CONDITIONS:
			return "depends on the battlefield (enemy/ally state) — can't be simulated"
		if t in _ROUND_CONDITIONS:
			return "depends on which round of the fight — can't be simulated from here"
	return ""


## One line per sampled state: which rule wins, and what it does.
func _simulate_report(rules: Array) -> Array[String]:
	var out: Array[String] = []
	if rules.is_empty():
		out.append("This grid has no rules — every turn falls back to a basic attack.")
		return out
	for state in _simulate_states():
		var probe: Combatant = _simulate_probe(state)
		var matched: int = -1
		var blocked: int = -1
		var blocked_reason: String = ""
		for i in range(rules.size()):
			var rule: Dictionary = rules[i]
			if not bool(rule.get("enabled", true)):
				continue
			var why: String = _undecidable_reason(rule)
			if why != "":
				blocked_reason = why
				# Cannot be decided without a real fight, and every rule below it is
				# unreachable until this one is settled — first-match-wins.
				blocked = i
				break
			if AutobattleSystem._evaluate_grid_rule(probe, rule):
				matched = i
				break
		if blocked >= 0:
			out.append("%s  ->  rule %d %s" % [state["label"], blocked + 1, blocked_reason])
			continue
		if matched < 0:
			out.append("%s  ->  no rule matches — falls back to a basic attack" % state["label"])
			continue
		var acts: Array = AutobattleSystem._rule_to_actions(probe, rules[matched])
		out.append("%s  ->  rule %d fires: %s" % [state["label"], matched + 1, _simulate_action_summary(acts)])
	return out


## A scratch Combatant at the sampled state. Never the live one — mutating the edited
## character's HP to answer a UI question is the two-writers class.
## The edited character's party bag, reached through GameLoop: the probe must stay off the live battle state.
func _probe_bag() -> Dictionary:
	var gl: Node = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if gl != null and "party" in gl and combatant in gl.party:
		return ItemSystem.party_inventory(gl.party)
	return combatant.inventory.duplicate()


func _simulate_probe(state: Dictionary) -> Combatant:
	var c: Combatant = Combatant.new()
	if combatant:
		c.combatant_name = combatant.combatant_name
		c.job = combatant.job
		c.max_hp = combatant.max_hp
		c.max_mp = combatant.max_mp
		c.learned_abilities = combatant.learned_abilities.duplicate()
		## knows_ability reads all five provenances, so a probe carrying only `job` answers "no" to
		## anything PURCHASED, LEVEL-UNLOCKED or lent by a SECONDARY JOB — the exact gap struktured
		## reported as "2ndary job does nothing". Harmless while Simulate only evaluated conditions;
		## the moment rule selection consults the kit it would report a bought spell as uncastable.
		c.purchased_abilities = combatant.purchased_abilities.duplicate()
		c.job_level = combatant.job_level
		c.secondary_job = combatant.secondary_job
		## item_count reads the party's one bag, as battle has since .482; the probe must carry that bag, not the caster's own.
		var bag: Dictionary = _probe_bag()
		for item_id in bag.keys():
			c.inventory[item_id] = bag[item_id]
	else:
		c.combatant_name = character_name
		c.max_hp = 100
		c.max_mp = 50
	c.is_alive = true
	c.current_hp = maxi(1, int(c.max_hp * float(state["hp_pct"])))
	c.current_mp = int(c.max_mp * float(state["mp_pct"]))
	return c


func _simulate_action_summary(actions: Array) -> String:
	if actions.is_empty():
		return "(nothing)"
	var names: Array[String] = []
	for a in actions:
		var t: String = str(a.get("type", "?"))
		names.append(str(a.get("ability_id", "")) if t == "ability" and str(a.get("ability_id", "")) != "" else t)
	return ", ".join(names)


func _handle_simulate_input(event: InputEvent, nav: String = "") -> void:
	## A readout taller than the screen scrolls on Up/Down (pad, stick or keys); every other press still closes it.
	if (nav == "ui_up" or nav == "ui_down") and _simulate_overflows():
		var scroll: ScrollContainer = _simulate_panel.get_node("SimulateScroll")
		scroll.scroll_vertical += int(roundf(TextScale.scaled(16) * 3.0)) * (1 if nav == "ui_down" else -1)
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	if not event.is_pressed() or event.is_echo():
		return
	_close_simulate()
	get_viewport().set_input_as_handled()


func _close_simulate() -> void:
	if _simulate_panel and is_instance_valid(_simulate_panel):
		_simulate_panel.queue_free()
	_simulate_panel = null


func _open_rename_profile() -> void:
	"""Open virtual keyboard to rename the current profile"""
	var current_name = AutobattleSystem.get_active_profile_name(character_id)

	# Create keyboard as child of this control
	_keyboard = VirtualKeyboardClass.new()
	_keyboard.size = size
	add_child(_keyboard)
	_keyboard.setup("Rename Profile", current_name, AutobattleSystem.PROFILE_NAME_MAX)

	# Connect signals
	_keyboard.text_submitted.connect(_on_profile_renamed)
	_keyboard.cancelled.connect(_on_rename_cancelled)

	SoundManager.play_ui("menu_select")


func _on_profile_renamed(new_name: String) -> void:
	"""Handle profile rename submission"""
	if _keyboard:
		_keyboard.queue_free()
		_keyboard = null

	var profile_idx = AutobattleSystem.get_active_profile_index(character_id)
	if AutobattleSystem.rename_profile(character_id, profile_idx, new_name):
		print("[PROFILE] Renamed to: %s" % new_name)
		_update_profile_indicator()
		SoundManager.play_ui("menu_select")
	else:
		print("[PROFILE] Failed to rename")
		SoundManager.play_ui("menu_error")


func _on_rename_cancelled() -> void:
	"""Handle rename cancellation"""
	if _keyboard:
		_keyboard.queue_free()
		_keyboard = null
	SoundManager.play_ui("menu_close")


# --- Script sharing (export / import) -------------------------------------
# Surfaces the existing ScriptShareManager API so players can save, load, and
# share autobattle scripts. Files live in user://script_exports/. Mirrors the
# established pattern in AutogrindUI (_export_scripts / _import_scripts).

func _export_script() -> void:
	"""Export the current character's script (and the whole party bundle) to JSON."""
	# Persist any in-progress edits first so the exported file is current.
	_save_script()

	## ⛔ "NOTHING TO EXPORT" IS SAID ABOUT A SCRIPT THE PLAYER IS LOOKING AT. _write_export
	## returns "" when the file would not open, when the write came up short, and when the rename
	## into place failed — each with a precise reason that reached push_warning only — and "" also
	## means "there was nothing to write". Those are opposite situations and the player got one
	## sentence for both, contradicted by the grid on screen. Read the reason right after each
	## call: both of them clear the channel on entry, so the second erases the first's reason.
	var exported := 0
	var refusals: Array = []
	var char_path := ScriptShareManager.export_character_script(character_id)
	if char_path != "":
		exported += 1
	else:
		refusals.append(ScriptShareManager.last_export_reason())

	# Also write a party bundle when a party is available — enables one-file sharing.
	if party.size() > 0:
		var bundle_path := ScriptShareManager.export_all_scripts(party)
		if bundle_path != "":
			exported += 1
		else:
			refusals.append(ScriptShareManager.last_export_reason())

	if exported > 0 and refusals.is_empty():
		_flash_status("Exported %d file(s) to script_exports/" % exported, Color.LIME)
		SoundManager.play_ui("menu_select")
	elif exported > 0:
		## PARTIAL. The character script landing while the party bundle's write failed used to
		## read as an unqualified success — the same defect as the bundle IMPORT fixed in .655.
		_flash_status("Exported %d file(s), %d not written: %s" % [exported, refusals.size(), _first_export_reason(refusals)], Color.YELLOW)
		SoundManager.play_ui("menu_error")
	else:
		_flash_status("Nothing exported: %s" % _first_export_reason(refusals), Color.YELLOW)
		SoundManager.play_ui("menu_error")


func _first_export_reason(refusals: Array) -> String:
	"""First non-empty export refusal reason — _flash_status is one line, so one reason."""
	for r in refusals:
		if str(r) != "":
			return str(r)
	## Visible, not silent: an empty reason has to LOOK empty or a mute refusal reads as designed.
	return "no reason recorded"


func _open_share_picker() -> void:
	"""Open a controller-navigable picker listing exported files to import."""
	if _share_picker and is_instance_valid(_share_picker):
		_share_picker.queue_free()
		_share_picker = null

	var files := ScriptShareManager.list_exports()
	if files.is_empty():
		## A pad player reached this picker through More Actions, and was then told to press a key
		## their hardware does not have — for the verb sitting one row ABOVE the one they just used.
		## The pad route already exists (`_open_more_actions`, whose own comment says "nine verbs
		## below were raw KEY_* only, so a pad could not export... this is the pad's route to them");
		## only this message was left naming the key.
		_flash_status("No export files found — export one first (E, or More Actions ▸ Export)",
			Color.YELLOW)
		SoundManager.play_ui("menu_error")
		return

	_share_picker = Control.new()
	_share_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_share_picker.set_meta("files", files)
	_share_picker.set_meta("selected", 0)
	add_child(_share_picker)
	_build_share_picker(files)
	SoundManager.play_ui("menu_select")


func _build_share_picker(files: Array) -> void:
	"""(Re)build the import picker overlay visuals from the file list."""
	for child in _share_picker.get_children():
		child.queue_free()

	var selected: int = _share_picker.get_meta("selected")

	# Dim backdrop
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.7)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_share_picker.add_child(backdrop)

	# Right-click anywhere cancels the picker (mouse parity with the rest of the editor)
	MenuMouseHelper.add_right_click_cancel(backdrop, func() -> void: _close_share_picker())

	# Panel. Every measure scales with Text Size (100% is the authored 460 x 34/26/46); rows past its room scroll.
	var k: float = float(TextScale.scaled(100)) / 100.0
	var panel_w := minf(460.0 * k, size.x - 40.0)
	var head: float = 34.0 * k
	var foot: float = 46.0 * k
	var step: float = 32.0 * k
	var panel_h := minf(head + foot + files.size() * step, size.y - 80.0)
	var visible: int = maxi(1, floori((panel_h - head - foot) / step))
	var offset: int = MenuScroll.window_offset(selected, visible, files.size(), int(_share_picker.get_meta("offset", 0)))
	_share_picker.set_meta("offset", offset)
	var panel := ColorRect.new()
	panel.color = style.bg
	panel.position = Vector2((size.x - panel_w) / 2.0, (size.y - panel_h) / 2.0)
	panel.size = Vector2(panel_w, panel_h)
	panel.set_meta("share_panel", true)
	_share_picker.add_child(panel)
	_add_pixel_border(panel, panel_w, panel_h)

	var title := Label.new()
	title.text = "IMPORT SCRIPT  -  apply to %s" % character_name
	if files.size() > visible:
		title.text += "   (%d/%d)" % [selected + 1, files.size()]
	title.position = panel.position + Vector2(12, 8)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", style.get("highlight_text", Color.YELLOW))
	_share_picker.add_child(title)

	var list_y := panel.position.y + head
	for i in range(offset, mini(files.size(), offset + visible)):
		var filename: String = files[i]
		var is_sel := i == selected

		var row_bg := ColorRect.new()
		row_bg.position = Vector2(panel.position.x + 8, list_y - 2)
		row_bg.size = Vector2(panel_w - 16, step - 2.0)
		row_bg.color = style.get("highlight_bg", Color(0.3, 0.3, 0.5)) if is_sel else Color(0, 0, 0, 0)
		_share_picker.add_child(row_bg)

		var row := Label.new()
		row.text = "%s %s" % ["▶" if is_sel else "  ", ScriptShareManager.get_export_summary(filename)]
		row.position = Vector2(panel.position.x + 12, list_y)
		row.size = Vector2(panel_w - 24, step - 4.0)
		row.set_meta("share_row", i)
		row.add_theme_font_size_override("font_size", TextScale.scaled(14))
		row.add_theme_color_override("font_color", style.get("highlight_text", Color.YELLOW) if is_sel else style.text)
		row.clip_text = true
		_share_picker.add_child(row)

		# Mouse: click a row to import it immediately
		var idx := i
		MenuMouseHelper.make_clickable(row_bg, idx, panel_w - 16, step - 2.0,
			func() -> void:
				_share_picker.set_meta("selected", idx)
				_apply_share_selection(),
			func() -> void:
				_share_picker.set_meta("selected", idx)
				_build_share_picker(_share_picker.get_meta("files")))

		list_y += step

	var help := Label.new()
	help.text = "\u2191\u2193/D-pad:Select   %s:Import   %s:Cancel" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]
	help.position = Vector2(panel.position.x + 12, panel.position.y + panel_h - 22.0 * k)
	help.add_theme_font_size_override("font_size", TextScale.scaled(14))
	help.add_theme_color_override("font_color", style.text.darkened(0.2))
	_share_picker.add_child(help)


func _handle_share_picker_input(event: InputEvent, nav: String = "") -> void:
	"""Self-contained input for the import picker (keeps grid input frozen while open)."""
	if not _share_picker or not is_instance_valid(_share_picker):
		return

	var files: Array = _share_picker.get_meta("files")
	var selected: int = _share_picker.get_meta("selected")

	if nav == "ui_up":
		_share_picker.set_meta("selected", (selected - 1 + files.size()) % files.size())
		_build_share_picker(files)
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
	elif nav == "ui_down":
		_share_picker.set_meta("selected", (selected + 1) % files.size())
		_build_share_picker(files)
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_apply_share_selection()
		get_viewport().set_input_as_handled()
	elif (event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_menu")) and not event.is_echo():
		_close_share_picker()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_share_picker()
		get_viewport().set_input_as_handled()


func _apply_share_selection() -> void:
	"""Apply the highlighted export file to the current character, then rebuild the grid."""
	if not _share_picker or not is_instance_valid(_share_picker):
		return
	var files: Array = _share_picker.get_meta("files")
	var selected: int = _share_picker.get_meta("selected")
	if selected < 0 or selected >= files.size():
		_close_share_picker()
		return

	var filename: String = files[selected]
	var ok := _import_script_file(filename)
	_close_share_picker()

	if ok:
		_flash_status("Imported %s. Undo: %s" % [filename, _undo_route()], Color.LIME)
		SoundManager.play_ui("menu_select")
	else:
		## The reason exists for a rule-level refusal; say it. "Could not apply" alone is the same
		## unactionable sentence the paste path stopped giving in 530de5d5.
		var why := ScriptShareManager.last_import_reason()
		if why != "":
			_flash_status("Could not apply %s: %s" % [filename, why], Color.YELLOW)
		else:
			_flash_status("Could not apply %s to %s" % [filename, character_name], Color.YELLOW)
		SoundManager.play_ui("menu_error")


func _import_script_file(filename: String) -> bool:
	"""Load filename via ScriptShareManager, apply to current character, reload rules + grid.

	Handles both single-character exports and party bundles (applies the matching
	character's slice). Returns true when the current character's script changed.
	"""
	var data := ScriptShareManager.import_file(filename)
	if data.is_empty():
		return false

	var applied := ScriptShareManager.apply_character_script(character_id, data)
	if not applied:
		return false
	_reload_applied_script()
	return true


func _reload_applied_script() -> void:
	# Reload the freshly-applied script and rebuild the visible grid (shared by file-import and code-paste).
	var before: Array = rules.duplicate(true)
	var at_row := cursor_row
	var at_col := cursor_col
	char_script = AutobattleSystem.get_character_script(character_id)
	rules = char_script.get("rules", []).duplicate(true)
	if rules.size() == 0:
		rules.append(_create_default_rule())
	## An import or paste replaces the whole grid: the delete undo restores it, so one press is never unrecoverable.
	_undo_snapshot = {"of": rules, "rules": before, "row": at_row, "col": at_col}
	cursor_row = 0
	cursor_col = 0
	_scroll_offset = 0.0
	_refresh_grid()


## Shift+E: put a compact share code on the clipboard — paste it anywhere.
func _copy_share_code() -> void:
	_save_script()
	var code := ScriptShareManager.encode_share_code(character_id)
	if code == "":
		_flash_status("Nothing to share — script is empty", Color.YELLOW)
		SoundManager.play_ui("menu_error")
		return
	DisplayServer.clipboard_set(code)
	_flash_status("Share code copied (%d chars) — paste it anywhere" % code.length(), Color.LIME)
	SoundManager.play_ui("menu_select")


## Shift+I: apply a share code from the clipboard to this character.
func _paste_share_code() -> void:
	var code := DisplayServer.clipboard_get()
	if code.strip_edges() == "":
		_flash_status("Clipboard is empty — copy a share code first", Color.YELLOW)
		SoundManager.play_ui("menu_error")
		return
	var data := ScriptShareManager.decode_share_code(code)
	if data.is_empty():
		## "Not a valid share code" is wrong for the commonest refusal: a well-formed code that uses
		## a condition this build does not know. Say which, when the decoder knows.
		var decode_why := ScriptShareManager.last_import_reason()
		_flash_status(decode_why if decode_why != "" else "Not a valid share code", Color.YELLOW)
		SoundManager.play_ui("menu_error")
		return
	if ScriptShareManager.apply_character_script(character_id, data):
		_reload_applied_script()
		var adv := ScriptShareManager.last_import_advisory_text()
		if adv != "":
			_flash_status("Applied, but %s. Undo: %s" % [adv, _undo_route()], Color.YELLOW)
		else:
			_flash_status("Share code applied to %s. Undo: %s" % [character_name, _undo_route()], Color.LIME)
		SoundManager.play_ui("menu_select")
		if PartyChatSystem:
			PartyChatSystem.fire_event_flag("event_flag_share_code_used")
	else:
		var why := ScriptShareManager.last_import_reason()
		_flash_status("Rejected: %s" % (why if why != "" else "no reason reported"), Color.YELLOW)
		SoundManager.play_ui("menu_error")


func _close_share_picker() -> void:
	"""Tear down the import picker overlay and return control to the grid."""
	if _share_picker and is_instance_valid(_share_picker):
		_share_picker.queue_free()
	_share_picker = null
	_update_cursor()


func _open_rule_composer_overlay() -> void:
	"""Open the Rule Composer overlay for the current character's autobattle script."""
	if not LLMContext.compose_offered():
		SoundManager.play_ui("menu_error")
		return
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		return
	_rule_composer_overlay = _RuleComposerOverlayScene.instantiate()
	add_child(_rule_composer_overlay)
	_rule_composer_overlay.installed.connect(_on_composer_installed)
	_rule_composer_overlay.cancelled.connect(_on_composer_cancelled)
	_rule_composer_overlay.open("autobattle", character_id, rules.duplicate(true))
	SoundManager.play_ui("menu_select")


func _on_composer_installed(profile_index: int) -> void:
	"""RuleComposerOverlay confirmed a composition -- reload the grid from the resulting profile."""
	var full_title: String = _composed_title()
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		_rule_composer_overlay.queue_free()
	_rule_composer_overlay = null
	if profile_index >= 0:
		AutobattleSystem.set_active_profile(character_id, profile_index)
	char_script = AutobattleSystem.get_character_script(character_id)
	rules = char_script.get("rules", []).duplicate(true)
	if rules.size() == 0:
		rules.append(_create_default_rule())
	cursor_row = 0
	cursor_col = 0
	_scroll_offset = 0.0
	_build_ui()
	_refresh_grid()
	if profile_index >= 0 and not full_title.is_empty():
		_flash_status("Composed profile \"%s\" installed (slot %d)" % [full_title, profile_index])
	elif profile_index >= 0:
		_flash_status("Composed profile installed (slot %d)" % profile_index)
	else:
		_flash_status("Composed rules applied to current profile")


## The composition's full title, read before the overlay is freed. A profile name is capped (PROFILE_NAME_MAX), so the
## install line is where the player reads the whole title the composer gave it.
func _composed_title() -> String:
	if _rule_composer_overlay == null or not is_instance_valid(_rule_composer_overlay):
		return ""
	var comp = _rule_composer_overlay.get("_last_composition")
	return str((comp as Dictionary).get("name", "")) if comp is Dictionary else ""


func _on_composer_cancelled() -> void:
	"""RuleComposerOverlay was dismissed without installing -- resume the grid."""
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay):
		_rule_composer_overlay.queue_free()
	_rule_composer_overlay = null
	if _grid_container == null:
		if rules.size() == 0:
			rules.append(_create_default_rule())
		cursor_row = 0
		cursor_col = 0
		_scroll_offset = 0.0
		_pad_change_pending = false
		_build_ui()
		_refresh_grid()
	elif _pad_change_pending:
		## Cancelling performs no action, so nothing else would rebuild and a pad that changed
		## under the composer would leave the legend stale for the rest of the session.
		_pad_change_pending = false
		_build_ui()
		_refresh_grid()
	else:
		_update_cursor()


func _show_empty_grid_splash() -> void:
	"""Fresh character with no rules yet -- open the composer directly."""
	_open_rule_composer_overlay()


func _flash_status(text: String, color: Color = Color.LIME) -> void:
	"""Show a transient status message above the legend strip (export/import feedback)."""
	if not _flash_label or not is_instance_valid(_flash_label):
		return
	_flash_label.text = text
	_flash_label.add_theme_color_override("font_color", color)
	_place_flash()
	_flash_label.visible = true
	_flash_timer = 2.5


const FLASH_LEGEND_GAP := 2.0
## The flash's bottom sits FLASH_LEGEND_GAP above the legend strip and its height is its wrapped text's, so more lines
## (a long file name, a big Text Size) push it up over the grid's bottom gap rather than down into the legend.
func _place_flash() -> void:
	var w: float = maxf(100.0, size.x - 32.0)
	var f: Font = _flash_label.get_theme_font("font")
	var px: int = _flash_label.get_theme_font_size("font_size")
	var h: float = 18.0
	if f:
		h = maxf(h, f.get_multiline_string_size(_flash_label.text, HORIZONTAL_ALIGNMENT_CENTER, w, px, -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y)
	_flash_label.size = Vector2(w, ceilf(h))
	_flash_label.position = Vector2(16.0, size.y - _legend_h - FLASH_LEGEND_GAP - ceilf(h))


## One row step, shared by a press and a held repeat so the two can never drift apart.
func _nav_step_row(step: int) -> void:
	var cursor_row_was: int = cursor_row
	cursor_row = clampi(cursor_row + step, 0, maxi(0, rules.size() - 1))
	cursor_col = min(cursor_col, _get_max_col_for_row(cursor_row))
	_update_cursor()
	if cursor_row != cursor_row_was:
		SoundManager.play_ui("menu_move")
	else:
		SoundManager.play_ui("menu_error")


## Every reason this editor must not act on ROW navigation, in ONE place, consulted by _input's
## gates and by the hold-to-repeat below. MenuRepeat polls Input directly, so it inherits none of
## _input's refusals — Win98Menu measured a 2s hold stepping the parent 22 times behind a submenu.
func _row_nav_blocked() -> bool:
	if not visible or is_queued_for_deletion():
		return true
	if _keyboard and is_instance_valid(_keyboard) and _keyboard.visible:
		return true
	if _share_picker and is_instance_valid(_share_picker) and _share_picker.visible:
		return true
	if _option_picker and is_instance_valid(_option_picker) and _option_picker.visible:
		return true
	if _simulate_panel and is_instance_valid(_simulate_panel) and _simulate_panel.visible:
		return true
	if _rule_composer_overlay and is_instance_valid(_rule_composer_overlay) and _rule_composer_overlay.visible:
		return true
	# is_editing owns the modal; _portrait_focused maps up/down to CHARACTER cycling, not rows.
	if is_editing or _portrait_focused:
		return true
	return false


func _process(delta: float) -> void:
	# struktured 2026-08-22 asked for hold-to-repeat; it reached 6 of 30 menus and not this one, whose list caps at MAX_RULES = 32 and has no page jump (both shoulders add rows).
	if _row_nav_blocked():
		_nav_repeat.reset()
	else:
		var action := _nav_repeat.tick(delta)
		if action == "ui_up":
			_nav_step_row(-1)
		elif action == "ui_down":
			_nav_step_row(1)

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_label and is_instance_valid(_flash_label):
			_flash_label.visible = false
