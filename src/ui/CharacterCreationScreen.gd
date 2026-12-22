extends Control
class_name CharacterCreationScreen

## CharacterCreationScreen - Full-screen UI for character customization
## Supports the strict-5 party (Fighter/Cleric/Rogue/Mage/Bard) with gamepad navigation.
## Tab count is dynamic — driven by party_customizations.size() — so it tracks
## whatever CharacterCustomization.create_default_party_with_script returns.

signal creation_complete(party_customizations: Array)
signal creation_skipped()

const CustomizationScript = preload("res://src/character/CharacterCustomization.gd")

## Current state
var current_character_index: int = 0
var current_option_index: int = 0
var party_customizations: Array = []  # Array of CharacterCustomization objects

## UI constants
const PANEL_WIDTH: int = 620
## 85 (where the option list starts) + 11 rows x OPTION_HEIGHT + 10 x 4 separation = 389, plus 70
## for the instruction line at -60 and the buttons at -35.
##
## At 440 the list ended at 389 and the instructions start at 380, so "[↑↓] Option  [←→] Change …"
## was drawn straight through the "Job 2" row — on the second screen a player ever sees, at the
## DEFAULT text size. A guard arm computes this requirement from OPTIONS, so adding a twelfth
## option reds rather than silently overlapping again.
## Not taller: any height over 466 caps panel_scale below 1.5 on 720p, and 150% would draw the same size as 200%.
## The two-line instruction bar fits in this height instead, by ink (see _build_ui).
const PANEL_HEIGHT: int = 460
const OPTION_HEIGHT: int = 24
## The START / SKIP row's distance up from the panel's bottom: 33, not main's 35, so a two-line instruction bar's BOX
## starts at 389, where the option list's ends (test_a_footer_is_not_drawn_over_the_content_above_it), and its last
## letters still end above the buttons' capitals. The buttons' own descenders end at 449, inside the 460 panel.
const BUTTON_ROW_UP: int = 33
## Every panel font, at every Text Size: panel_scale is the only growth (a scaled font here grew twice).
const PANEL_TEXT_PX: int = 14
## The least gap the scaled panel keeps from each screen edge.
const SCREEN_EDGE := 10.0
const MAX_NAME_LENGTH: int = 8

## Available options per character
const OPTIONS: Array[String] = [
	"name",
	"eye_shape",
	"eyebrow_style",
	"nose_shape",
	"mouth_style",
	"hair_style",
	"hair_color",
	"skin_tone",
	"personality",
	"starting_job_1",
	"starting_job_2"
]

## Letter grid for name input (classic FF style)
const NAME_CHARS: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz0123456789"
const NAME_GRID_COLS: int = 13
const NAME_GRID_ROW_H: int = 18
const NAME_GRID_TOP: int = 30
const NAME_GRID_PAD: int = 8

## Job options
const AVAILABLE_JOBS: Array[String] = ["fighter", "cleric", "mage", "bard", "rogue"]

## UI elements
var _panel: Control = null
var _title_label: Label = null
var _character_tabs: HBoxContainer = null
var _options_container: VBoxContainer = null
var _preview_sprite: Control = null
var _confirm_button: Label = null
var _skip_button: Label = null
var _input_blocked: bool = false
var _name_editing: bool = false
## What the name was when the grid opened, so clearing it and confirming restores rather than blanks.
var _name_before_edit: String = ""
## Last-resort floor when even the prior name was empty (a save authored before this guard).
const DEFAULT_NAME := "Hero"
var _name_grid: Control = null
var _name_grid_hint: Label = null
var _instructions: Label = null
var _name_cursor_x: int = 0
var _name_cursor_y: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# Initialize with default party
	party_customizations = CustomizationScript.create_default_party_with_script(CustomizationScript)

	_build_ui()
	_update_display()

	# Block input briefly to prevent accidental selection
	_input_blocked = true
	await get_tree().create_timer(0.3).timeout
	_input_blocked = false


## The panel's scale for Text Size: the WHOLE panel grows (every row, value and arrow sits at an absolute x, so text
## alone would collide), capped where it still fits the screen. 1.0 at 100%; on 1280x720, 2.0 caps near 1.52.
static func panel_scale(vp: Vector2) -> float:
	var k := float(TextScale.scaled(100)) / 100.0
	if vp.x <= 0.0 or vp.y <= 0.0:
		return k
	var fit := minf((vp.x - 2.0 * SCREEN_EDGE) / float(PANEL_WIDTH), (vp.y - 2.0 * SCREEN_EDGE) / float(PANEL_HEIGHT))
	return minf(k, fit)


func _build_ui() -> void:
	"""Build the character creation UI"""
	# Dark background
	var bg = ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Main panel
	_panel = Control.new()
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	var k := panel_scale(get_viewport_rect().size)
	_panel.scale = Vector2.ONE * k
	_panel.position = (get_viewport_rect().size - Vector2(PANEL_WIDTH, PANEL_HEIGHT) * k) / 2
	add_child(_panel)

	# Panel background
	var panel_bg = ColorRect.new()
	panel_bg.color = Color(0.12, 0.12, 0.18)
	panel_bg.size = Vector2(PANEL_WIDTH, PANEL_HEIGHT)
	panel_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(panel_bg)

	# Border
	_add_border(_panel, Vector2(PANEL_WIDTH, PANEL_HEIGHT))

	# Title
	_title_label = Label.new()
	_title_label.text = "CHARACTER CREATION"
	_title_label.position = Vector2(20, 15)
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	_panel.add_child(_title_label)

	# Character tabs
	_character_tabs = HBoxContainer.new()
	_character_tabs.position = Vector2(20, 45)
	_character_tabs.add_theme_constant_override("separation", 10)
	_panel.add_child(_character_tabs)

	# Tab width shrinks as party grows so 5 tabs still fit the panel.
	# Was 100px fixed for the 4-tab layout; 84px keeps 5 tabs + the 10px
	# separation inside the previous footprint.
	var tab_count: int = party_customizations.size()
	var tab_width: int = 100 if tab_count <= 4 else 84
	for i in range(tab_count):
		var tab_container = Control.new()
		tab_container.custom_minimum_size = Vector2(tab_width, 24)

		var tab = Label.new()
		tab.name = "TabLabel"
		tab.text = party_customizations[i].name
		tab.custom_minimum_size = Vector2(tab_width, 24)
		tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
		tab_container.add_child(tab)

		# Tab click overlay
		MenuMouseHelper.make_clickable(tab_container, i, tab_width, 24,
			_on_char_tab_click.bind(i), func() -> void: pass)

		_character_tabs.add_child(tab_container)

	# Options container
	_options_container = VBoxContainer.new()
	_options_container.position = Vector2(20, 85)
	_options_container.add_theme_constant_override("separation", 4)
	_panel.add_child(_options_container)

	# Create option rows
	for i in range(OPTIONS.size()):
		var row = _create_option_row(OPTIONS[i])
		_options_container.add_child(row)
		MenuMouseHelper.make_clickable(row, i, 360, OPTION_HEIGHT,
			_on_option_click.bind(i), _on_option_hover.bind(i))

	# Preview area
	var preview_bg = ColorRect.new()
	preview_bg.color = Color(0.08, 0.08, 0.12)
	preview_bg.position = Vector2(400, 85)
	preview_bg.size = Vector2(180, 220)
	_panel.add_child(preview_bg)

	var preview_label = Label.new()
	preview_label.text = "PREVIEW"
	preview_label.position = Vector2(400, 85)
	preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_label.custom_minimum_size = Vector2(180, 20)
	preview_label.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	preview_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	_panel.add_child(preview_label)

	_preview_sprite = Control.new()
	_preview_sprite.position = Vector2(450, 150)
	_panel.add_child(_preview_sprite)

	# Instructions
	var instructions = Label.new()
	_instructions = instructions
	instructions.position = Vector2(20, PANEL_HEIGHT - 60)
	instructions.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	instructions.add_theme_color_override("font_color", Color(0.5, 0.5, 0.6))
	_panel.add_child(instructions)
	_apply_instructions(instructions)
	PadCaptionRefresh.watch(self, _refresh_captions_for_pad)  # the bar and the name grid name the pad; re-derive them in place

	# Confirm button
	_confirm_button = Label.new()
	_confirm_button.text = "[ START ADVENTURE ]"
	_confirm_button.position = Vector2(20, PANEL_HEIGHT - BUTTON_ROW_UP)
	_confirm_button.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	_confirm_button.add_theme_color_override("font_color", Color(0.4, 0.8, 0.4))
	_panel.add_child(_confirm_button)

	# Confirm button click overlay
	var confirm_container = Control.new()
	confirm_container.position = Vector2(20, PANEL_HEIGHT - BUTTON_ROW_UP)
	confirm_container.size = Vector2(200, 20)
	_panel.add_child(confirm_container)
	MenuMouseHelper.make_clickable(confirm_container, 0, 200, 20,
		_confirm_creation, func() -> void: pass)

	# Skip button
	_skip_button = Label.new()
	_skip_button.text = "[ SKIP - Use Defaults ]"
	_skip_button.position = Vector2(300, PANEL_HEIGHT - BUTTON_ROW_UP)
	_skip_button.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	_skip_button.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	_panel.add_child(_skip_button)

	# Skip button click overlay
	var skip_container = Control.new()
	skip_container.position = Vector2(300, PANEL_HEIGHT - BUTTON_ROW_UP)
	skip_container.size = Vector2(200, 20)
	_panel.add_child(skip_container)
	MenuMouseHelper.make_clickable(skip_container, 0, 200, 20,
		_skip_creation, func() -> void: pass)


## The bar's text, derived from the live bindings and packed onto the lines the panel holds. The build and a pad change
## both come here, so it starts from the one-line seat: a bar that wrapped before and fits now must not keep the wrap's.
func _apply_instructions(instructions: Label) -> void:
	instructions.position = Vector2(20, PANEL_HEIGHT - 60)
	instructions.remove_theme_constant_override("line_spacing")
	# "A"/"B" are the EAST/SOUTH faces — right on Nintendo only — and "START" is the Xbox name for
	# what Nintendo calls Plus and PlayStation Options. Skip was advertised nowhere at all.
	instructions.text = "[↑↓] Option  [←→] Change  [%s] Next Char  [%s] Back  [%s] Confirm  [%s] Skip" % [
		## ⚠️ THE FALLBACKS WERE INVERTED TOO, not just the derivation: "Z" for accept and "X"
		## for cancel are the pre-2026-09-29 letters. Every other site in src/ already passes
		## the post-ruling pair -- ControlsMenu:302-303, BattleScene:2334, CutsceneDialogue:45.
		## Only reachable when an action has NO key event, so it was latent rather than live
		## once _route derives; left inverted it would resurface the defect on an unbound action.
		_route("ui_accept", "X"), _route("ui_cancel", "Z"), _route("ui_menu", "Enter"), _skip_route()]
	# A TV remote has no Start or Tab; its OK on the last character confirms.
	if KeyLabel.tv_remote and Input.get_connected_joypads().is_empty():
		instructions.text = "[↑↓] Option  [←→] Change  [%s] Next Char  [%s] Back" % [
			_route("ui_accept", "X"), _route("ui_cancel", "Z")]
	## In the pixel face the six routes are 720 px wide at 100%, and the panel is 620: the last two drew 120 px past its
	## right edge. So whole routes go on as many lines as the panel holds, and two lines fit the 36 px between the option
	## list and the buttons BY INK: the face inks rows 4..22 of a line, so lines pitched line - line/6 apart (20 at 100%)
	## never touch, and the bar's last letters end just above START ADVENTURE's capitals. Applied only when its first
	## letters still clear the last option row's (they do at every Text Size, since the panel's text is one size);
	## otherwise the bar would stay one line.
	var lh: float = instructions.get_minimum_size().y
	var wrapped: String = _wrap_routes(instructions, float(PANEL_WIDTH - 40))
	var lines: int = wrapped.count("\n") + 1
	if lines > 1:
		var pitch: float = lh - roundf(lh / 6.0)
		var button_ink_top: float = float(PANEL_HEIGHT - BUTTON_ROW_UP) + lh * 4.0 / 24.0
		var top: float = button_ink_top - lh * 22.0 / 24.0 - pitch * float(lines - 1)
		var n: int = OPTIONS.size()
		var list_ink_bottom: float = 85.0 + float(n * OPTION_HEIGHT + (n - 1) * 4) - lh * 2.0 / 24.0
		if top + lh * 4.0 / 24.0 >= list_ink_bottom:
			instructions.text = wrapped
			instructions.add_theme_constant_override("line_spacing", int(pitch - lh))
			instructions.position = Vector2(20, floorf(top))


## The bar's routes ("[↑↓] Option", "[X] Next Char", ...) packed onto as few lines as fit `width`, never split inside
## a route. Measured with the label's own font, so it holds in whatever face draws it.
static func _wrap_routes(label: Label, width: float) -> String:
	var f: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	if f == null:
		return label.text
	var lines: Array = []
	var line := ""
	for route in label.text.split("  ", false):
		var trial: String = route if line == "" else line + "  " + route
		if line != "" and f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			lines.append(line)
			line = route
		else:
			line = trial
	if line != "":
		lines.append(line)
	return "\n".join(lines)


func _add_border(parent: Control, size: Vector2) -> void:
	"""Add retro-style border"""
	var border_color = Color(0.4, 0.4, 0.5)
	var thickness = 2

	# Top
	var top = ColorRect.new()
	top.color = border_color.lightened(0.2)
	top.position = Vector2(0, 0)
	top.size = Vector2(size.x, thickness)
	parent.add_child(top)

	# Bottom
	var bottom = ColorRect.new()
	bottom.color = border_color.darkened(0.2)
	bottom.position = Vector2(0, size.y - thickness)
	bottom.size = Vector2(size.x, thickness)
	parent.add_child(bottom)

	# Left
	var left = ColorRect.new()
	left.color = border_color.lightened(0.2)
	left.position = Vector2(0, 0)
	left.size = Vector2(thickness, size.y)
	parent.add_child(left)

	# Right
	var right = ColorRect.new()
	right.color = border_color.darkened(0.2)
	right.position = Vector2(size.x - thickness, 0)
	right.size = Vector2(thickness, size.y)
	parent.add_child(right)


func _create_option_row(option: String) -> Control:
	"""Create a single option row"""
	var row = Control.new()
	row.custom_minimum_size = Vector2(360, OPTION_HEIGHT)
	row.name = "Option_%s" % option

	# Label
	var label = Label.new()
	label.name = "Label"
	label.text = _get_option_label(option)
	label.position = Vector2(0, 4)
	label.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	row.add_child(label)

	# Value
	var value = Label.new()
	value.name = "Value"
	value.text = ""
	value.position = Vector2(120, 4)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	value.custom_minimum_size = Vector2(200, 20)
	value.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	row.add_child(value)

	# Selection indicator
	var cursor = Label.new()
	cursor.name = "Cursor"
	cursor.text = "▶"
	cursor.position = Vector2(-15, 4)
	cursor.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	cursor.add_theme_color_override("font_color", Color(0.9, 0.8, 0.3))
	cursor.visible = false
	row.add_child(cursor)

	# Arrows for changing value
	var left_arrow = Label.new()
	left_arrow.name = "LeftArrow"
	left_arrow.text = "◀"
	left_arrow.position = Vector2(105, 4)
	left_arrow.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	left_arrow.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))
	left_arrow.visible = false
	row.add_child(left_arrow)

	var right_arrow = Label.new()
	right_arrow.name = "RightArrow"
	right_arrow.text = "▶"
	right_arrow.position = Vector2(300, 4)
	right_arrow.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	right_arrow.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))
	right_arrow.visible = false
	row.add_child(right_arrow)

	return row


func _get_option_label(option: String) -> String:
	"""Get display label for option"""
	match option:
		"name": return "Name:"
		"eye_shape": return "Eyes:"
		"eyebrow_style": return "Brows:"
		"nose_shape": return "Nose:"
		"mouth_style": return "Mouth:"
		"hair_style": return "Hair:"
		"hair_color": return "Color:"
		"skin_tone": return "Skin:"
		"personality": return "Nature:"
		"starting_job_1": return "Job 1:"
		"starting_job_2": return "Job 2:"
	return option.capitalize()


func _update_display() -> void:
	"""Update all display elements"""
	if party_customizations.size() == 0:
		return

	var current = party_customizations[current_character_index]

	# Update tabs
	for i in range(_character_tabs.get_child_count()):
		var tab_container = _character_tabs.get_child(i)
		var tab = tab_container.get_node_or_null("TabLabel")
		if not tab:
			continue
		var char_name = party_customizations[i].name if i < party_customizations.size() else "Char %d" % (i + 1)
		tab.text = char_name
		if i == current_character_index:
			tab.add_theme_color_override("font_color", Color(0.9, 0.8, 0.3))
		else:
			tab.add_theme_color_override("font_color", Color(0.5, 0.5, 0.6))

	# Update options
	for i in range(_options_container.get_child_count()):
		if i >= OPTIONS.size():
			break  # Bounds check to prevent array out of bounds
		var row = _options_container.get_child(i)
		var option = OPTIONS[i]
		var value_label = row.get_node("Value")
		var cursor = row.get_node("Cursor")
		var left_arrow = row.get_node("LeftArrow")
		var right_arrow = row.get_node("RightArrow")

		value_label.text = _get_option_value(current, option)
		cursor.visible = (i == current_option_index)
		left_arrow.visible = (i == current_option_index)
		right_arrow.visible = (i == current_option_index)

		if i == current_option_index:
			value_label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.8))
		else:
			value_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))

	# Update preview
	_update_preview(current)


func _get_option_value(custom, option: String) -> String:
	"""Get display value for option"""
	match option:
		"name":
			return custom.name
		"eye_shape":
			return CustomizationScript.get_eye_shape_name(custom.eye_shape)
		"eyebrow_style":
			return CustomizationScript.get_eyebrow_style_name(custom.eyebrow_style)
		"nose_shape":
			return CustomizationScript.get_nose_shape_name(custom.nose_shape)
		"mouth_style":
			return CustomizationScript.get_mouth_style_name(custom.mouth_style)
		"hair_style":
			return CustomizationScript.get_hair_style_name(custom.hair_style)
		"hair_color":
			return _get_color_name(custom.hair_color, CustomizationScript.HAIR_COLORS)
		"skin_tone":
			return _get_color_name(custom.skin_tone, CustomizationScript.SKIN_TONES)
		"personality":
			return "%s (%s)" % [
				CustomizationScript.get_personality_name(custom.personality),
				CustomizationScript.get_personality_description(custom.personality)
			]
		"starting_job_1":
			return custom.starting_jobs[0].capitalize() if custom.starting_jobs.size() > 0 else "None"
		"starting_job_2":
			return custom.starting_jobs[1].capitalize() if custom.starting_jobs.size() > 1 else "None"
	return ""


func _get_color_name(color: Color, presets: Array[Color]) -> String:
	"""Get name for a color from presets"""
	for i in range(presets.size()):
		if presets[i].is_equal_approx(color):
			if presets == CustomizationScript.HAIR_COLORS:
				match i:
					0: return "Black"
					1: return "Brown"
					2: return "Blonde"
					3: return "Red"
					4: return "Silver"
					5: return "Blue"
					6: return "Green"
					7: return "Pink"
			else:  # Skin tones
				match i:
					0: return "Light"
					1: return "Fair"
					2: return "Medium"
					3: return "Tan"
					4: return "Dark"
	return "Custom"


func _update_preview(custom) -> void:
	"""Update the character preview sprite with face details"""
	# Clear existing preview
	for child in _preview_sprite.get_children():
		child.queue_free()

	# Face base (oval shape approximation)
	var face = ColorRect.new()
	face.color = custom.skin_tone
	face.size = Vector2(56, 64)
	face.position = Vector2(-28, 0)
	_preview_sprite.add_child(face)

	# Hair (varies by style)
	var hair = ColorRect.new()
	hair.color = custom.hair_color
	match custom.hair_style:
		CustomizationScript.HairStyle.SHORT:
			hair.size = Vector2(60, 20)
			hair.position = Vector2(-30, -15)
		CustomizationScript.HairStyle.LONG:
			hair.size = Vector2(64, 45)
			hair.position = Vector2(-32, -20)
		CustomizationScript.HairStyle.SPIKY:
			hair.size = Vector2(70, 30)
			hair.position = Vector2(-35, -25)
		CustomizationScript.HairStyle.BRAIDED:
			hair.size = Vector2(58, 35)
			hair.position = Vector2(-29, -18)
		CustomizationScript.HairStyle.PONYTAIL:
			hair.size = Vector2(55, 25)
			hair.position = Vector2(-27, -18)
		CustomizationScript.HairStyle.MOHAWK:
			hair.size = Vector2(20, 40)
			hair.position = Vector2(-10, -35)
	_preview_sprite.add_child(hair)

	# Eyes (varies by shape)
	var eye_color = Color(0.2, 0.2, 0.3)
	var eye_left = ColorRect.new()
	var eye_right = ColorRect.new()
	eye_left.color = eye_color
	eye_right.color = eye_color
	match custom.eye_shape:
		CustomizationScript.EyeShape.NORMAL:
			eye_left.size = Vector2(8, 6)
			eye_right.size = Vector2(8, 6)
		CustomizationScript.EyeShape.NARROW:
			eye_left.size = Vector2(10, 3)
			eye_right.size = Vector2(10, 3)
		CustomizationScript.EyeShape.WIDE:
			eye_left.size = Vector2(10, 8)
			eye_right.size = Vector2(10, 8)
		CustomizationScript.EyeShape.CLOSED:
			eye_left.size = Vector2(10, 2)
			eye_right.size = Vector2(10, 2)
	eye_left.position = Vector2(-20, 18)
	eye_right.position = Vector2(6, 18)
	_preview_sprite.add_child(eye_left)
	_preview_sprite.add_child(eye_right)

	# Eyebrows (varies by style)
	var brow_color = custom.hair_color.darkened(0.3)
	var brow_left = ColorRect.new()
	var brow_right = ColorRect.new()
	brow_left.color = brow_color
	brow_right.color = brow_color
	match custom.eyebrow_style:
		CustomizationScript.EyebrowStyle.NORMAL:
			brow_left.size = Vector2(10, 2)
			brow_right.size = Vector2(10, 2)
		CustomizationScript.EyebrowStyle.THICK:
			brow_left.size = Vector2(12, 4)
			brow_right.size = Vector2(12, 4)
		CustomizationScript.EyebrowStyle.THIN:
			brow_left.size = Vector2(10, 1)
			brow_right.size = Vector2(10, 1)
		CustomizationScript.EyebrowStyle.ARCHED:
			brow_left.size = Vector2(10, 2)
			brow_right.size = Vector2(10, 2)
	brow_left.position = Vector2(-21, 12)
	brow_right.position = Vector2(5, 12)
	_preview_sprite.add_child(brow_left)
	_preview_sprite.add_child(brow_right)

	# Nose (varies by shape)
	var nose = ColorRect.new()
	nose.color = custom.skin_tone.darkened(0.15)
	match custom.nose_shape:
		CustomizationScript.NoseShape.NORMAL:
			nose.size = Vector2(6, 10)
		CustomizationScript.NoseShape.SMALL:
			nose.size = Vector2(4, 6)
		CustomizationScript.NoseShape.POINTED:
			nose.size = Vector2(5, 12)
		CustomizationScript.NoseShape.BROAD:
			nose.size = Vector2(10, 8)
	nose.position = Vector2(-nose.size.x / 2, 28)
	_preview_sprite.add_child(nose)

	# Mouth (varies by style)
	var mouth = ColorRect.new()
	match custom.mouth_style:
		CustomizationScript.MouthStyle.NEUTRAL:
			mouth.color = Color(0.6, 0.3, 0.3)
			mouth.size = Vector2(12, 3)
		CustomizationScript.MouthStyle.SMILE:
			mouth.color = Color(0.7, 0.4, 0.4)
			mouth.size = Vector2(16, 4)
		CustomizationScript.MouthStyle.FROWN:
			mouth.color = Color(0.5, 0.25, 0.25)
			mouth.size = Vector2(14, 3)
		CustomizationScript.MouthStyle.SMIRK:
			mouth.color = Color(0.65, 0.35, 0.35)
			mouth.size = Vector2(10, 3)
	mouth.position = Vector2(-mouth.size.x / 2, 45)
	_preview_sprite.add_child(mouth)

	# Name under preview
	var name_label = Label.new()
	name_label.text = custom.name
	name_label.position = Vector2(-40, 75)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.custom_minimum_size = Vector2(80, 20)
	name_label.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	_preview_sprite.add_child(name_label)

	# Job info
	var job_label = Label.new()
	job_label.text = "%s / %s" % [
		custom.starting_jobs[0].capitalize() if custom.starting_jobs.size() > 0 else "",
		custom.starting_jobs[1].capitalize() if custom.starting_jobs.size() > 1 else ""
	]
	job_label.position = Vector2(-50, 95)
	job_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	job_label.custom_minimum_size = Vector2(100, 20)
	job_label.add_theme_font_size_override("font_size", PANEL_TEXT_PX)
	job_label.add_theme_color_override("font_color", Color(0.6, 0.8, 0.6))
	_preview_sprite.add_child(job_label)


func _input(event: InputEvent) -> void:
	if _input_blocked:
		return

	# MenuNav, not a raw read: the stick's Y axis carries no echo flag, so one push advanced the option 5 times (measured: dpad 1, stick 5).
	var nav: String = MenuNav.step(event)

	# ⛔ Read BEFORE the name-grid dispatch and passed down — step() CONSUMES, so the grid
	# cannot read the event again.
	# Name editing mode
	if _name_editing:
		_handle_name_input(event, nav)
		return

	# Navigation - check echo to prevent rapid-fire when holding keys
	if nav == "ui_up":
		current_option_index = (current_option_index - 1) if current_option_index > 0 else OPTIONS.size() - 1
		SoundManager.play_ui("menu_move")
		_update_display()
		get_viewport().set_input_as_handled()

	elif nav == "ui_down":
		current_option_index = (current_option_index + 1) % OPTIONS.size()
		SoundManager.play_ui("menu_move")
		_update_display()
		get_viewport().set_input_as_handled()

	# Allow echo on left/right for faster option cycling
	elif nav == "ui_left":
		_change_option(-1)
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		_change_option(1)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		if OPTIONS[current_option_index] == "name":
			_start_name_editing()
		else:
			_next_character()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_previous_character()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_menu") and not event.is_echo():  # Start button
		_confirm_creation()
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_TAB:
		_skip_creation()
		get_viewport().set_input_as_handled()

	# Skip had TWO routes and neither worked on a pad: KEY_TAB and a mouse-click overlay. The screen
	# draws "[ SKIP - Use Defaults ]" and a pad player could not take it — and it is not the same as
	# confirming, since skip emits creation_skipped (-> _create_party) while Start emits
	# creation_complete (-> _create_party_from_customizations). The north face is free here:
	# ui_accept/ui_cancel hold east/south and ui_menu is Start.
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		_skip_creation()
		get_viewport().set_input_as_handled()


func _change_option(direction: int) -> void:
	"""Change the current option value"""
	var current = party_customizations[current_character_index]
	var option = OPTIONS[current_option_index]

	match option:
		"name":
			_start_name_editing()

		"eye_shape":
			var shapes = CustomizationScript.EyeShape.values()
			if shapes.size() > 0:
				var idx = max(0, shapes.find(current.eye_shape))
				idx = (idx + direction) % shapes.size()
				if idx < 0: idx = shapes.size() - 1
				current.eye_shape = shapes[idx]

		"eyebrow_style":
			var styles = CustomizationScript.EyebrowStyle.values()
			if styles.size() > 0:
				var idx = max(0, styles.find(current.eyebrow_style))
				idx = (idx + direction) % styles.size()
				if idx < 0: idx = styles.size() - 1
				current.eyebrow_style = styles[idx]

		"nose_shape":
			var shapes = CustomizationScript.NoseShape.values()
			if shapes.size() > 0:
				var idx = max(0, shapes.find(current.nose_shape))
				idx = (idx + direction) % shapes.size()
				if idx < 0: idx = shapes.size() - 1
				current.nose_shape = shapes[idx]

		"mouth_style":
			var styles = CustomizationScript.MouthStyle.values()
			if styles.size() > 0:
				var idx = max(0, styles.find(current.mouth_style))
				idx = (idx + direction) % styles.size()
				if idx < 0: idx = styles.size() - 1
				current.mouth_style = styles[idx]

		"hair_style":
			var styles = CustomizationScript.HairStyle.values()
			if styles.size() > 0:
				var idx = max(0, styles.find(current.hair_style))
				idx = (idx + direction) % styles.size()
				if idx < 0: idx = styles.size() - 1
				current.hair_style = styles[idx]

		"hair_color":
			var colors = CustomizationScript.HAIR_COLORS
			if colors.size() > 0:
				var idx = _find_color_index(current.hair_color, colors)
				idx = (idx + direction) % colors.size()
				if idx < 0: idx = colors.size() - 1
				current.hair_color = colors[idx]

		"skin_tone":
			var tones = CustomizationScript.SKIN_TONES
			if tones.size() > 0:
				var idx = _find_color_index(current.skin_tone, tones)
				idx = (idx + direction) % tones.size()
				if idx < 0: idx = tones.size() - 1
				current.skin_tone = tones[idx]

		"personality":
			var types = CustomizationScript.Personality.values()
			if types.size() > 0:
				var idx = max(0, types.find(current.personality))
				idx = (idx + direction) % types.size()
				if idx < 0: idx = types.size() - 1
				current.personality = types[idx]

		"starting_job_1":
			if AVAILABLE_JOBS.size() > 0:
				var idx = max(0, AVAILABLE_JOBS.find(current.starting_jobs[0]))
				idx = (idx + direction) % AVAILABLE_JOBS.size()
				if idx < 0: idx = AVAILABLE_JOBS.size() - 1
				current.starting_jobs[0] = AVAILABLE_JOBS[idx]

		"starting_job_2":
			if AVAILABLE_JOBS.size() > 0:
				var idx = max(0, AVAILABLE_JOBS.find(current.starting_jobs[1]))
				idx = (idx + direction) % AVAILABLE_JOBS.size()
				if idx < 0: idx = AVAILABLE_JOBS.size() - 1
				current.starting_jobs[1] = AVAILABLE_JOBS[idx]

	SoundManager.play_ui("menu_select")
	_update_display()


func _find_color_index(color: Color, presets: Array[Color]) -> int:
	"""Find index of color in presets"""
	for i in range(presets.size()):
		if presets[i].is_equal_approx(color):
			return i
	return 0


func _start_name_editing() -> void:
	"""Start editing name with letter grid (FF-style)"""
	var _cur = party_customizations[current_character_index] if current_character_index < party_customizations.size() else null
	_name_before_edit = str(_cur.name) if _cur != null else ""
	_name_editing = true
	_name_cursor_x = 0
	_name_cursor_y = 0
	_show_name_grid()
	SoundManager.play_ui("menu_select")


func _show_name_grid() -> void:
	"""Show the letter selection grid"""
	if _name_grid:
		_name_grid.queue_free()

	## NAME_CHARS outgrew the 4 rows the literal 100px box was built for, so z0123456789 drew outside it.
	## The 14px pixel face draws a ~24px line, taller than NAME_GRID_ROW_H (18), so the pitch is
	## measured from the face rather than left as a constant the letters then overflow.
	var rows: int = (NAME_CHARS.length() + NAME_GRID_COLS - 1) / NAME_GRID_COLS
	var letter_px: int = PANEL_TEXT_PX
	var row_h: int = NAME_GRID_ROW_H
	var grid_font: Font = UiFont.display()
	if grid_font != null:
		row_h = maxi(NAME_GRID_ROW_H, int(ceili(float(grid_font.get_height(letter_px)))))
	var letters_bottom: int = NAME_GRID_TOP + rows * row_h
	var btn_y: int = letters_bottom + 4
	var hint_y: int = btn_y + row_h
	var box_h: int = hint_y + row_h

	_name_grid = Control.new()
	_name_grid.position = Vector2(20, PANEL_HEIGHT - box_h - NAME_GRID_PAD)
	_panel.add_child(_name_grid)

	# Background - solid color for readability
	var bg = ColorRect.new()
	bg.color = Color(0.08, 0.06, 0.15, 1.0)
	bg.size = Vector2(560, box_h)
	_name_grid.add_child(bg)

	# Border for visual clarity
	var border = ColorRect.new()
	border.color = Color(0.4, 0.35, 0.5)
	border.size = Vector2(564, box_h + 4)
	border.position = Vector2(-2, -2)
	border.z_index = -1
	_name_grid.add_child(border)

	# Current name display
	var name_label = Label.new()
	name_label.name = "NameDisplay"
	name_label.text = "Name: " + party_customizations[current_character_index].name + "_"
	name_label.position = Vector2(10, 5)
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.5))
	_name_grid.add_child(name_label)

	# Letter grid
	var grid_start_y = NAME_GRID_TOP
	for row_idx in range(rows):
		for col_idx in range(NAME_GRID_COLS):
			var char_idx = row_idx * NAME_GRID_COLS + col_idx
			if char_idx >= NAME_CHARS.length():
				break
			var c = NAME_CHARS[char_idx]
			var letter = Label.new()
			letter.name = "Char_%d_%d" % [row_idx, col_idx]
			letter.text = c if c != " " else "_"
			letter.position = Vector2(15 + col_idx * 22, grid_start_y + row_idx * row_h)
			letter.size = Vector2(22, row_h)
			letter.add_theme_font_size_override("font_size", letter_px)
			_name_grid.add_child(letter)

	# Special buttons: [DEL] [OK]
	var del_btn = Label.new()
	del_btn.name = "DelBtn"
	del_btn.text = "[DEL]"
	del_btn.position = Vector2(320, btn_y)
	del_btn.size = Vector2(56, row_h)
	del_btn.add_theme_font_size_override("font_size", letter_px)
	_name_grid.add_child(del_btn)

	var ok_btn = Label.new()
	ok_btn.name = "OkBtn"
	ok_btn.text = "[OK]"
	ok_btn.position = Vector2(380, btn_y)
	ok_btn.size = Vector2(48, row_h)
	ok_btn.add_theme_font_size_override("font_size", letter_px)
	_name_grid.add_child(ok_btn)

	# Instructions
	var hint = Label.new()
	_name_grid_hint = hint
	_set_name_grid_hint(hint)
	hint.position = Vector2(10, hint_y)
	hint.size = Vector2(540, row_h)
	hint.add_theme_font_size_override("font_size", letter_px)
	hint.add_theme_color_override("font_color", Color(0.5, 0.5, 0.6))
	_name_grid.add_child(hint)

	_update_name_grid_cursor()


func _set_name_grid_hint(hint: Label) -> void:
	hint.text = "[D-pad] Move  %s Select  %s Delete  %s Done" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel"), InputProfileManager.hint_for_action("ui_menu")]


## In place, not a rebuild: a rebuild would drop the open name grid and the name half-typed in it.
func _refresh_captions_for_pad() -> void:
	if _instructions != null and is_instance_valid(_instructions) and not _instructions.is_queued_for_deletion():
		_apply_instructions(_instructions)
	if _name_grid_hint != null and is_instance_valid(_name_grid_hint) and not _name_grid_hint.is_queued_for_deletion():
		_set_name_grid_hint(_name_grid_hint)


func _update_name_grid_cursor() -> void:
	"""Update cursor highlighting in name grid"""
	if not _name_grid:
		return

	var rows = (NAME_CHARS.length() + NAME_GRID_COLS - 1) / NAME_GRID_COLS

	# Reset all letter colors
	for row_idx in range(rows):
		for col_idx in range(NAME_GRID_COLS):
			var letter = _name_grid.get_node_or_null("Char_%d_%d" % [row_idx, col_idx])
			if letter:
				letter.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))

	# Highlight special buttons
	var del_btn = _name_grid.get_node_or_null("DelBtn")
	var ok_btn = _name_grid.get_node_or_null("OkBtn")
	if del_btn:
		del_btn.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
	if ok_btn:
		ok_btn.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))

	# Highlight current selection
	if _name_cursor_y < rows:
		var letter = _name_grid.get_node_or_null("Char_%d_%d" % [_name_cursor_y, _name_cursor_x])
		if letter:
			letter.add_theme_color_override("font_color", Color(1.0, 1.0, 0.3))
	elif _name_cursor_y == rows:
		# Special button row
		if _name_cursor_x == 0 and del_btn:
			del_btn.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
		elif _name_cursor_x == 1 and ok_btn:
			ok_btn.add_theme_color_override("font_color", Color(0.5, 1.0, 0.5))


func _handle_name_input(event: InputEvent, nav: String = "") -> void:
	"""Handle gamepad/keyboard input for name grid"""
	var current = party_customizations[current_character_index]
	var rows = (NAME_CHARS.length() + NAME_GRID_COLS - 1) / NAME_GRID_COLS
	var max_rows = rows + 1  # +1 for special buttons row

	if nav == "ui_up":
		_name_cursor_y = (_name_cursor_y - 1) if _name_cursor_y > 0 else max_rows - 1
		if _name_cursor_y == rows:
			_name_cursor_x = mini(_name_cursor_x, 1)  # Only 2 buttons
		SoundManager.play_ui("menu_move")
		_update_name_grid_cursor()
		get_viewport().set_input_as_handled()

	elif nav == "ui_down":
		_name_cursor_y = (_name_cursor_y + 1) % max_rows
		if _name_cursor_y == rows:
			_name_cursor_x = mini(_name_cursor_x, 1)  # Only 2 buttons
		SoundManager.play_ui("menu_move")
		_update_name_grid_cursor()
		get_viewport().set_input_as_handled()

	elif nav == "ui_left":
		if _name_cursor_y < rows:
			_name_cursor_x = (_name_cursor_x - 1) if _name_cursor_x > 0 else NAME_GRID_COLS - 1
		else:
			_name_cursor_x = (_name_cursor_x - 1) if _name_cursor_x > 0 else 1
		SoundManager.play_ui("menu_move")
		_update_name_grid_cursor()
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		if _name_cursor_y < rows:
			_name_cursor_x = (_name_cursor_x + 1) % NAME_GRID_COLS
		else:
			_name_cursor_x = (_name_cursor_x + 1) % 2
		SoundManager.play_ui("menu_move")
		_update_name_grid_cursor()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept"):
		if _name_cursor_y < rows:
			# Add letter
			var char_idx = _name_cursor_y * NAME_GRID_COLS + _name_cursor_x
			if char_idx < NAME_CHARS.length() and current.name.length() < MAX_NAME_LENGTH:
				current.name += NAME_CHARS[char_idx]
				_update_name_display_in_grid()
				SoundManager.play_ui("menu_select")
		elif _name_cursor_y == rows:
			if _name_cursor_x == 0:
				# DEL
				if current.name.length() > 0:
					current.name = current.name.substr(0, current.name.length() - 1)
					_update_name_display_in_grid()
					SoundManager.play_ui("menu_cancel")
			else:
				# OK
				_close_name_grid()
				SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel"):
		# Android Back abandons the edit. DEL remains available in the grid.
		if event.has_meta("android_back"):
			current.name = _name_before_edit
			_close_name_grid()
		elif current.name.length() > 0:
			current.name = current.name.substr(0, current.name.length() - 1)
			_update_name_display_in_grid()
			SoundManager.play_ui("menu_cancel")
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_menu"):
		# Start = done
		_close_name_grid()
		SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()


func _update_name_display_in_grid() -> void:
	"""Update the name display in the grid"""
	if not _name_grid:
		return
	var name_label = _name_grid.get_node_or_null("NameDisplay")
	if name_label:
		name_label.text = "Name: " + party_customizations[current_character_index].name + "_"


func _close_name_grid() -> void:
	"""Close the name editing grid"""
	# ⛔ A NAME CAN BE BACKSPACED TO NOTHING: both deletion paths guard `length() > 0`, which stops at
	# zero rather than at one, and _confirm_creation emits with no validation. A nameless PC reaches
	# AutobattleSystem._get_character_id as "" — and every empty-named PC shares that one id.
	var current = party_customizations[current_character_index] if current_character_index < party_customizations.size() else null
	if current != null and str(current.name).strip_edges() == "":
		current.name = _name_before_edit if _name_before_edit != "" else DEFAULT_NAME
	_name_editing = false
	if _name_grid:
		_name_grid.queue_free()
		_name_grid = null
	_update_display()


func _next_character() -> void:
	"""Move to next character"""
	if current_character_index < 3:
		current_character_index += 1
		current_option_index = 0
		SoundManager.play_ui("menu_expand")
		_update_display()
	else:
		_confirm_creation()


func _previous_character() -> void:
	"""Move to previous character"""
	if current_character_index > 0:
		current_character_index -= 1
		current_option_index = 0
		SoundManager.play_ui("menu_cancel")
		_update_display()


func _on_char_tab_click(index: int) -> void:
	"""Handle mouse click on a character tab"""
	if _name_editing:
		return
	if index != current_character_index and index < party_customizations.size():
		current_character_index = index
		current_option_index = 0
		SoundManager.play_ui("menu_expand")
		_update_display()


func _on_option_click(index: int) -> void:
	"""Handle mouse click on an option row"""
	if _name_editing or _input_blocked:
		return
	current_option_index = index
	if OPTIONS[index] == "name":
		_start_name_editing()
	else:
		_change_option(1)
	_update_display()


func _on_option_hover(index: int) -> void:
	"""Handle mouse hover on an option row"""
	if _name_editing or _input_blocked:
		return
	if index != current_option_index:
		current_option_index = index
		SoundManager.play_ui("menu_move")
		_update_display()


func _confirm_creation() -> void:
	"""Confirm and complete character creation"""
	SoundManager.play_ui("menu_select")
	creation_complete.emit(party_customizations)
	queue_free()


## Key first, then the pad's own name for the button when one is connected — the dual-vocabulary
## convention this screen already used, with the pad half derived instead of frozen to Nintendo.
## ⛔ THE KEYBOARD HALF WAS A FROZEN LITERAL AND IT WENT INVERTED. The pad half derived
## correctly through hint_for_action; `key` was hardcoded at the call site -- "Z" for ui_accept
## and "X" for ui_cancel -- which was true before struktured's 2026-09-29 emulator ruling and is
## exactly backwards after it. With no pad attached this returned `key` outright, so the first
## screen a new player sees told them "[Z] Next Char  [X] Back" while X confirms and Z goes back.
## Measured in tools/menu_shots.gd's own render before this change.
## 📌 DERIVE EVERY SIGNAL A CAPTION CARRIES, NOT THE CONVENIENT ONE: this is one caption with a
## pad fact and a KEYBOARD fact, and deriving only the pad half left the other free to rot.
## `key` is now a FALLBACK for an action with no key event, never the answer.
func _route(action: String, key: String) -> String:
	var kb: String = InputProfileManager.first_key_label(action, key)
	if Input.get_connected_joypads().is_empty():
		return kb
	var pad: String = InputProfileManager.hint_for_action(action)
	return "%s/%s" % [kb, pad] if pad != "" and pad != kb else kb


func _skip_route() -> String:
	if Input.get_connected_joypads().is_empty():
		return "Tab"
	var pad: String = InputProfileManager.button_name_for_index(JOY_BUTTON_Y)
	return "Tab/%s" % pad if pad != "" else "Tab"


func _skip_creation() -> void:
	"""Skip creation and use defaults"""
	SoundManager.play_ui("menu_cancel")
	creation_skipped.emit()
	queue_free()
