extends Control
class_name JobMenu

## Job Menu - Change primary and secondary jobs for party members
## Shows current jobs on left, available jobs on right with stat preview

signal closed()
signal job_changed(combatant: Combatant, job_id: String, is_secondary: bool)

## Character being configured
var character: Combatant = null
## The party L/R cycle through on the slot screen (setup's second argument); [] = no cycling.
var party: Array = []
## Release-edge gate for L/R, EquipmentMenu's shape: an L2/R2 ramp is a burst of pressed events.
var _shoulder_held: bool = false

## UI state
enum Mode { SLOT_SELECT, JOB_SELECT }
var mode: int = Mode.SLOT_SELECT
var selected_slot: int = 0  # 0=primary, 1=secondary
var selected_job_index: int = 0
## Sticky window start for the job list; MenuScroll moves it only when the selection leaves it.
var _job_scroll: int = 0
var _slot_labels: Array = []
var _job_labels: Array = []

## Job slots
const SLOTS = ["Primary Job", "Secondary Job"]

## Style
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
## An EMPTY slot on a row that can be highlighted. It must still read as inactive — dimmer than
## the active colours — AND survive the highlight: DISABLED_COLOR measures 1.46:1 on
## SELECTED_COLOR, so the "(empty)" telling you the slot is free vanished on the very row you
## select to fill it. This is 3.36:1 there, 6.92:1 off it, and 65% of the active blue's
## luminance, so the hierarchy survives too.
const EMPTY_SLOT_COLOR = Color(0.62, 0.64, 0.72)
## In-row information on a row that can be highlighted: readable on SELECTED_COLOR, where the disabled grey is ~1.5:1.
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)
const PRIMARY_COLOR = Color(1.0, 0.85, 0.3)
const SECONDARY_COLOR = Color(0.6, 0.8, 1.0)
const POSITIVE_COLOR = Color(0.4, 0.9, 0.4)
const NEGATIVE_COLOR = Color(0.9, 0.4, 0.4)

## Slot-row geometry. The description WRAPS, so a row is as tall as its own text needs and the
## rows stack by accumulation — see _create_slot_row for why the old fixed pitch could not hold.
## Text Size. Every font below scales and every y derives from the line above it — the character
## panel stepped its five labels by literals (8/28/42/62) while their fonts were raw 16/11/10/12,
## so at 200% the name's 39px line ran through the job label beneath it.
const NAME_FONT := 16
const JOB_FONT := 14
const SEC_FONT := 14
const LEVEL_FONT := 14
const HP_FONT := 14
const PANEL_PAD := 8.0
const PANEL_GAP := 4.0
const SLOT_ROW_MIN_HEIGHT := 56.0
const SLOT_ROW_GAP := 4.0
const SLOT_DESC_X := 24.0
const SLOT_DESC_FONT_SIZE := 14
const SLOT_DESC_RIGHT_PAD := 8.0
const SLOT_DESC_BOTTOM_PAD := 6.0


func _ready() -> void:
	call_deferred("_build_ui")


func setup(target: Combatant, game_party: Array = []) -> void:
	"""Initialize menu with character"""
	character = target
	party = game_party
	call_deferred("_build_ui")


func _build_ui() -> void:
	"""Build the menu UI"""
	for child in get_children():
		child.queue_free()
	_slot_labels.clear()
	_job_labels.clear()

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var viewport_size = get_viewport().get_visible_rect().size
	if viewport_size.x == 0:
		viewport_size = Vector2(640, 480)

	# Character info panel (top left). Its height was a literal 100, so at 200% the HP line drew
	# 120px into it; and the jobs panel's literal 124 top meant a taller character panel would have
	# been overdrawn rather than pushed down. Both derive now, floored at the shipped numbers.
	var char_h: float = maxf(100.0, _character_panel_h())
	var char_panel = _create_character_panel(Vector2(viewport_size.x * 0.35 - 16, char_h))
	char_panel.position = Vector2(16, 16)
	add_child(char_panel)

	# Current jobs panel (left, below character)
	var jobs_y: float = 16.0 + char_h + 8.0
	var jobs_panel = _create_jobs_panel(
		Vector2(viewport_size.x * 0.35 - 16, viewport_size.y - jobs_y - 76.0))
	jobs_panel.position = Vector2(16, jobs_y)
	add_child(jobs_panel)

	# Right panel: stats preview or job list
	var right_panel: Control
	if mode == Mode.SLOT_SELECT:
		right_panel = _create_stats_panel(Vector2(viewport_size.x * 0.65 - 24, viewport_size.y - 80))
	else:
		right_panel = _create_job_list_panel(Vector2(viewport_size.x * 0.65 - 24, viewport_size.y - 80))
	right_panel.position = Vector2(viewport_size.x * 0.35 + 8, 16)
	add_child(right_panel)

	# Right-click cancel
	MenuMouseHelper.add_right_click_cancel(bg, func() -> void:
		if mode == Mode.JOB_SELECT:
			mode = Mode.SLOT_SELECT
			_build_ui()
			SoundManager.play_ui("menu_close")
		else:
			_close_menu()
	)

	# Footer
	var _ok: String = InputProfileManager.hint_for_action("ui_accept")
	var _no: String = InputProfileManager.hint_for_action("ui_cancel")
	var footer_text = ("↑↓/D-pad: Select Slot  %s/Click: Change  %s/RClick: Back" % [_ok, _no] + ("  %s/%s: Member" % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")] if party.size() > 1 else "")) if mode == Mode.SLOT_SELECT else ("↑↓/D-pad: Select  %s/Click: Assign  %s/RClick: Cancel" % [_ok, _no])
	var footer = Label.new()
	footer.text = footer_text
	## A literal 32 off the bottom drew 722 in a 720px viewport at 200%. Floored at 32 so a 100%
	## render does not move it.
	footer.position = Vector2(16, viewport_size.y - maxf(32.0, _job_line_h(12) + 12.0))
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	add_child(footer)


func _job_line_h(base: int) -> float:
	var fs: int = TextScale.scaled(base)
	var f: Font = UiFont.display() if UiFont else ThemeDB.fallback_font
	return float(fs) * 1.4 if f == null else f.get_height(fs)


## Slot-row baselines: caption, then the equipped name, then the wrapped description, each under
## the line above it rather than at a literal 4/18/34.
## A slot row with NO description still has a caption and an equipped-job line, and 56 was a
## literal: at 200% the equipped name alone drew to 68. Floored at the shipped 56.
func _slot_row_min_h() -> float:
	return maxf(SLOT_ROW_MIN_HEIGHT, _slot_equip_y() + _job_line_h(14) + SLOT_DESC_BOTTOM_PAD)


func _slot_caption_y() -> float:
	return 4.0


func _slot_equip_y() -> float:
	# Caption and equipped name both draw at 14px; measure that line, not the leftover 10/12.
	return _slot_caption_y() + _job_line_h(14) + 2.0


func _slot_desc_y() -> float:
	return _slot_equip_y() + _job_line_h(14) + 2.0


## The wrapped height of a job-list description at THIS preset and THIS row width. Same
## instrument as the slot row's: the SCALED size, and the break flags of the mode the label is
## actually in (AUTOWRAP_WORD_SMART is MANDATORY|WORD_BOUND|ADAPTIVE; this call would otherwise
## default to MANDATORY|WORD_BOUND and count fewer lines than the Label draws).
func _job_desc_wrapped_h(desc: String, row_width: float) -> float:
	var fs: int = TextScale.scaled(SLOT_DESC_FONT_SIZE)
	var f: Font = ThemeDB.fallback_font
	if desc == "" or f == null:
		return _job_line_h(SLOT_DESC_FONT_SIZE)
	return f.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT,
		_job_desc_avail(row_width), fs, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y


func _job_desc_avail(row_width: float) -> float:
	return maxf(32.0, row_width - SLOT_DESC_X - SLOT_DESC_RIGHT_PAD)


## What a job-LIST row's four stacked lines actually need, bottom of the description included.
func _job_row_h() -> float:
	return _list_desc_y() + _job_line_h(SLOT_DESC_FONT_SIZE)


## Job-LIST row baselines, same shape: name, stats, abilities, description.
func _list_stats_y() -> float:
	return 4.0 + _job_line_h(14) + 2.0


func _list_abilities_y() -> float:
	return _list_stats_y() + _job_line_h(14) + 2.0


func _list_desc_y() -> float:
	return _list_abilities_y() + _job_line_h(14) + 2.0


## Stats-panel geometry. The fonts here already scaled; the PITCHES did not, so at 125% the
## abilities list stacked on itself and "STATS" ran into the first stat row. Each pitch is the line
## above it plus exactly the gap the literals (32 / 28 / 20 / 16) left at 100%, measured against
## the fallback font — so a 100% render is pixel-identical and every larger preset clears.
func _stats_first_row_y() -> float:
	return 4.0 + _job_line_h(14) + 8.0


func _stats_row_h() -> float:
	return _job_line_h(14) + 11.0


func _stats_header_pitch() -> float:
	return _job_line_h(14) + 4.0


func _stats_ability_pitch() -> float:
	return _job_line_h(14) + 2.0


## What the character panel's five labels actually need. Mirrors _create_character_panel's own
## baselines rather than restating them as numbers — the two must not be able to disagree.
func _character_panel_h() -> float:
	var y: float = PANEL_PAD + _job_line_h(NAME_FONT) + PANEL_GAP
	y += _job_line_h(JOB_FONT) + PANEL_GAP
	if character != null and character.secondary_job_id != "":
		y += _job_line_h(SEC_FONT) + PANEL_GAP
	return y + _job_line_h(HP_FONT) + PANEL_PAD


func _create_character_panel(panel_size: Vector2) -> Control:
	"""Create the character info panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	if not character:
		return panel

	# Character name
	var name_label = Label.new()
	name_label.text = character.combatant_name
	name_label.position = Vector2(PANEL_PAD, PANEL_PAD)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(NAME_FONT))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(name_label)

	# Current job
	var job_name := "Fighter"
	if character.job:
		var pjid: String = str(character.job.get("id", ""))
		job_name = JobSystem.get_job_display_name(pjid) if pjid != "" else str(character.job.get("name", "Fighter"))
	var job_label = Label.new()
	job_label.text = job_name
	var job_y: float = PANEL_PAD + _job_line_h(NAME_FONT) + PANEL_GAP
	job_label.position = Vector2(PANEL_PAD, job_y)
	job_label.add_theme_font_size_override("font_size", TextScale.scaled(JOB_FONT))
	job_label.add_theme_color_override("font_color", PRIMARY_COLOR)
	panel.add_child(job_label)

	# Secondary job
	if character.secondary_job_id != "":
		var sec_label = Label.new()
		sec_label.text = "/ %s" % JobSystem.get_job_display_name(character.secondary_job_id)
		sec_label.position = Vector2(PANEL_PAD, job_y + _job_line_h(JOB_FONT) + PANEL_GAP)
		sec_label.add_theme_font_size_override("font_size", TextScale.scaled(SEC_FONT))
		sec_label.add_theme_color_override("font_color", SECONDARY_COLOR)
		panel.add_child(sec_label)

	# Level
	var level_label = Label.new()
	level_label.text = "Lv %d" % character.job_level
	level_label.position = Vector2(panel_size.x - 50, 8)
	level_label.add_theme_font_size_override("font_size", TextScale.scaled(LEVEL_FONT))
	level_label.add_theme_color_override("font_color", TEXT_COLOR)
	# The authored x is kept while it fits; a wider drawn level moves left so it ends inside the card.
	var lf: Font = UiFont.display()
	if lf:
		level_label.position.x = minf(level_label.position.x, panel_size.x - lf.get_string_size(level_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(LEVEL_FONT)).x - PANEL_PAD)
	panel.add_child(level_label)

	# HP/MP compact
	var hp_label = Label.new()
	hp_label.text = "HP %d/%d  MP %d/%d" % [character.current_hp, character.max_hp, character.current_mp, character.max_mp]
	## Below whichever of job/secondary actually drew.
	var hp_y: float = job_y + _job_line_h(JOB_FONT) + PANEL_GAP
	if character.secondary_job_id != "":
		hp_y += _job_line_h(SEC_FONT) + PANEL_GAP
	hp_label.position = Vector2(PANEL_PAD, hp_y)
	hp_label.add_theme_font_size_override("font_size", TextScale.scaled(HP_FONT))
	hp_label.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(hp_label)

	return panel


func _create_jobs_panel(panel_size: Vector2) -> Control:
	"""Create the current jobs panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "JOBS"
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if not character:
		return panel

	# Job slots. A row is as tall as its own wrapped description needs, so `y` ACCUMULATES instead
	# of multiplying a fixed pitch — with a fixed pitch a two-line description draws over the slot
	# underneath it. The panel has the room: it is viewport.y - 200 tall for two slots.
	var y_offset: float = _stats_first_row_y()  # under the scaled JOBS title, same 14/8 shape
	var row_width: float = panel_size.x - 8
	var y: float = y_offset

	for i in range(SLOTS.size()):
		var slot_row = _create_slot_row(i, row_width)
		var row_h: float = float(slot_row.get_meta("row_height", _slot_row_min_h()))
		slot_row.position = Vector2(4, y)
		slot_row.size = Vector2(row_width, row_h)
		panel.add_child(slot_row)
		_slot_labels.append(slot_row)
		y += row_h + SLOT_ROW_GAP

	return panel


## `row_width` is passed in because the description WRAPS to it, and a Label's wrap width has to
## be known before the Label enters the tree — see the ordering note on the description below.
func _create_slot_row(slot_index: int, row_width: float) -> Control:
	"""Create a job slot row"""
	var row = Control.new()

	# Highlight
	var is_selected = slot_index == selected_slot and mode == Mode.SLOT_SELECT
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if is_selected else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	row.add_child(highlight)

	# Cursor
	var cursor = Label.new()
	cursor.text = ">" if is_selected else " "
	cursor.position = Vector2(4, 14)
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(14))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	cursor.name = "Cursor"
	row.add_child(cursor)

	# Slot label
	var slot_label = Label.new()
	slot_label.text = SLOTS[slot_index]
	slot_label.position = Vector2(24, _slot_caption_y())
	slot_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	slot_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	row.add_child(slot_label)

	# Current job
	var job_name = _get_current_job_name(slot_index)
	var slot_color = PRIMARY_COLOR if slot_index == 0 else SECONDARY_COLOR
	var equip_label = Label.new()
	equip_label.text = job_name
	equip_label.position = Vector2(24, _slot_equip_y())
	equip_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	equip_label.add_theme_color_override("font_color", slot_color if job_name != "(none)" and job_name != "(locked)" else EMPTY_SLOT_COLOR)
	row.add_child(equip_label)

	# Description
	## ⛔ THIS LABEL HAD NO WIDTH, NO `clip_text` AND NO `autowrap_mode`, so it drew at its full
	## CONTENT width inside a panel that is 35% of the viewport. Measured at 1280: 12 of the 14 jobs
	## ran off the panel and over the screen behind it, cleric by 115px and speculator by 111px;
	## even fighter's, the shortest, was 2px past. This is the screen a player opens to choose a job
	## and the description is what they read to choose, so clipping the tail is not an option here —
	## it wraps, and the row grows.
	##
	## 🔑 THE ORDER IS LOAD-BEARING. `Control.size` is clamped UP to the minimum size as it stands
	## at the instant you assign it, so every input to that minimum — `autowrap_mode`, `text` and the
	## font-size OVERRIDE — is set first, and `size` is set BEFORE `add_child`. A wrapping Label that
	## enters the tree at width 0 wraps one character per line and caches a minimum the assignment
	## can no longer get under. (For a label that does NOT wrap the rule is the opposite way round,
	## which is why this one spells it out.)
	var desc = _get_current_job_desc(slot_index)
	var row_height: float = _slot_row_min_h()
	if desc != "":
		var desc_label = Label.new()
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.text = desc
		## ⛔ THIS OVERRIDE WAS RAW while the reservation below measured at the SCALED size, and
		## the comment below asserted it was scaled. Two expressions for one quantity, disagreeing:
		## at 80% the measurement shrank and the label did not, so the text drew 60px into a 56px row;
		## at 200% the Text Size setting never reached the description at all. I banked "a regex-driven
		## font scale cannot see a size used anywhere other than where it is set" after scaling the
		## sites and leaving a measurement raw. This is the same defect with the sides swapped.
		desc_label.add_theme_font_size_override("font_size", TextScale.scaled(SLOT_DESC_FONT_SIZE))
		var avail: float = maxf(32.0, row_width - SLOT_DESC_X - SLOT_DESC_RIGHT_PAD)
		## A width-limited query is the RIGHT instrument here precisely because the label wraps:
		## it answers "how tall is this text at that width", which is what the row must reserve.
		## ⚠️ TWO THINGS MUST MATCH THE NODE, not the authored constant:
		## 1. the SCALED size — the override above is scaled, so measuring at the raw size reserves
		##    for a font nobody is drawing. Two expressions for one quantity.
		## 2. the BREAK FLAGS of the mode the label is actually in. AUTOWRAP_WORD_SMART is
		##    MANDATORY|WORD_BOUND|ADAPTIVE; this call defaults to MANDATORY|WORD_BOUND, so a word
		##    too long for the row would be left unbroken by the measurement and broken by the
		##    Label — fewer lines counted than drawn, and the row under-reserves. (@cowir-autogrind
		##    measured the mirror of this: GRAPHEME_BOUND counting MORE lines than drawn.)
		var wrapped_h: float = desc_label.get_theme_font("font").get_multiline_string_size(
			desc, HORIZONTAL_ALIGNMENT_LEFT, avail, TextScale.scaled(SLOT_DESC_FONT_SIZE), -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
		desc_label.position = Vector2(SLOT_DESC_X, _slot_desc_y())
		desc_label.size = Vector2(avail, wrapped_h)
		desc_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
		row.add_child(desc_label)
		row_height = maxf(_slot_row_min_h(), _slot_desc_y() + wrapped_h + SLOT_DESC_BOTTOM_PAD)
	row.set_meta("row_height", row_height)

	# Mouse click overlay
	## Height from the ROW, not a literal 56: a two-line description makes the row taller and the
	## bottom of a highlighted row would otherwise not answer a click.
	## Width from the ROW too: a literal 200 left the slot's job name and description deaf to the mouse past it.
	MenuMouseHelper.make_clickable(row, slot_index, 200, row_height,
		_on_job_slot_click.bind(slot_index), _on_job_slot_hover.bind(slot_index)).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	return row


func _get_current_job_name(slot_index: int) -> String:
	"""Get name of current job in slot"""
	if not character:
		return "(none)"
	match slot_index:
		0:  # Primary
			if character.job:
				var pjid2: String = str(character.job.get("id", ""))
				return JobSystem.get_job_display_name(pjid2) if pjid2 != "" else str(character.job.get("name", "Fighter"))
			return "(none)"
		1:  # Secondary
			if character.secondary_job_id != "":
				return JobSystem.get_job_display_name(character.secondary_job_id)
			if not JobSystem.is_secondary_job_unlocked():
				return "(locked)"
			return "(none)"
	return "(none)"


func _get_current_job_desc(slot_index: int) -> String:
	"""Get description of current job in slot"""
	if not character:
		return ""
	match slot_index:
		0:
			if character.job:
				return character.job.get("description", "")
		1:
			if character.secondary_job_id != "":
				var sec_job = JobSystem.get_job(character.secondary_job_id)
				return sec_job.get("description", "")
			if not JobSystem.is_secondary_job_unlocked():
				return SECONDARY_LOCKED_HINT
	return ""


func _create_stats_panel(panel_size: Vector2) -> Control:
	"""Create the stats display panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "STATS"
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if not character:
		return panel

	# Stats display
	# MDF is the magic-hit divisor. The comparison row already prints its delta; this panel has to show the total.
	var stats = [
		["ATK", character.attack],
		["DEF", character.defense],
		["MAG", character.magic],
		["MDF", character.magic_defense],
		["SPD", character.speed],
		["HP", character.max_hp],
		["MP", character.max_mp]
	]

	var y_offset: float = _stats_first_row_y()
	var row_height: float = _stats_row_h()
	## The two stat columns: wide enough for the widest cell at THIS preset, never narrower than
	## the 100 the literal reserved. 'MDF: 100' at 200% is wider than 100px and ran into column 2.
	var col_width: float = maxf(100.0, _stats_col_width(stats) + 16.0)

	for i in range(stats.size()):
		var stat = stats[i]
		var col = i % 2
		var row_idx = i / 2

		var stat_label = Label.new()
		stat_label.text = "%s: %d" % [stat[0], stat[1]]
		stat_label.position = Vector2(16 + col * col_width, y_offset + row_idx * row_height)
		stat_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		stat_label.add_theme_color_override("font_color", TEXT_COLOR)
		panel.add_child(stat_label)

	# Abilities from current job. Row count follows the stat list so an added stat cannot land on this header.
	var stat_rows := int((stats.size() + 1) / 2)
	var abilities_y: float = y_offset + float(stat_rows) * row_height + 16.0
	var abilities_title = Label.new()
	abilities_title.text = "Job Abilities:"
	abilities_title.position = Vector2(8, abilities_y)
	abilities_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	abilities_title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(abilities_title)

	abilities_y += _stats_header_pitch()
	if character.job and character.job.has("abilities"):
		for ability_id in character.job["abilities"]:
			var ability = JobSystem.get_ability(ability_id)
			var icon := AbilityIcons.make_rect(str(ability_id), 16)
			icon.name = "AbilityIcon_%s" % ability_id  # siblings on one panel: a shared name would be auto-renamed
			icon.position = Vector2(14, abilities_y)
			panel.add_child(icon)
			var ability_label = Label.new()
			ability_label.text = ability.get("name", ability_id.replace("_", " ").capitalize())
			ability_label.position = Vector2(34, abilities_y)
			ability_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			ability_label.add_theme_color_override("font_color", TEXT_COLOR)
			panel.add_child(ability_label)
			abilities_y += _stats_ability_pitch()

	return panel


## The widest "ATK: 10"-shaped cell, measured with the font that will draw it rather than by
## len() — len() is a proxy for width and it is the selector that missed five short cells at 125%
## in a neighbouring menu today.
func _stats_col_width(stats: Array) -> float:
	var fs: int = TextScale.scaled(14)
	var f: Font = UiFont.display() if UiFont else ThemeDB.fallback_font
	if f == null:
		return 0.0
	var widest := 0.0
	for stat in stats:
		var w: float = f.get_string_size("%s: %d" % [stat[0], stat[1]],
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		widest = maxf(widest, w)
	return widest


func _create_job_list_panel(panel_size: Vector2) -> Control:
	"""Create the available jobs selection panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var slot_name = "PRIMARY JOB" if selected_slot == 0 else "SECONDARY JOB"
	var title = Label.new()
	title.text = "SELECT %s" % slot_name
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", Color.YELLOW)
	panel.add_child(title)

	# Get available jobs
	var available_jobs = _get_available_jobs()

	if available_jobs.is_empty():
		var empty_label = Label.new()
		empty_label.text = "No jobs available"
		empty_label.position = Vector2(16, _stats_first_row_y())
		empty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty_label)
		return panel

	## ⛔ `item_height` WAS A LITERAL 70 WITH THE ROW 66 TALL, while the row's own description
	## baseline plus its line height reaches 70 at 100% and 129 at 200%. So every job row drew its
	## description out through its own bottom edge AT THE SHIPPED DEFAULT, and from 125% into the
	## next row's job NAME. Eight of eight rows, every preset.
	##
	## The row now absorbs the 4px that used to sit between rows, because the description was
	## already drawing there: at 100% the PITCH and the visible row count are unchanged (70px, 8
	## rows) and the only difference is that the highlight covers the text it belongs to.
	var y_offset: float = _stats_first_row_y()  # under the scaled SELECT <SLOT> title
	var row_width: float = panel_size.x - 8
	## The pitch is set by the TALLEST description in the list, not by the first one. A uniform
	## pitch sized from one row is the render-samples-one-row-of-the-catalog error with the grid
	## doing the sampling: cleric's description wraps to more lines than fighter's at every preset.
	var tallest := 0.0
	for jid in available_jobs:
		var jd = JobSystem.get_job(str(jid))
		var d: String = str(jd.get("description", "")) if jd is Dictionary else ""
		tallest = maxf(tallest, _job_desc_wrapped_h(d, row_width))
	var item_height: float = maxf(70.0, _list_desc_y() + tallest + 4.0)
	var max_visible = int((panel_size.y - y_offset - 8.0) / item_height)

	# Handle scroll offset
	_job_scroll = MenuScroll.window_offset(selected_job_index, max_visible, available_jobs.size(), _job_scroll)
	var scroll_offset = _job_scroll

	for i in range(min(available_jobs.size() - scroll_offset, max_visible)):
		var job_idx = i + scroll_offset
		var job_id = available_jobs[job_idx]
		var job_row = _create_job_row(job_id, job_idx, row_width)
		job_row.position = Vector2(4, y_offset + float(i) * item_height)
		job_row.size = Vector2(panel_size.x - 8, item_height)
		panel.add_child(job_row)
		_job_labels.append(job_row)

	return panel


const SECONDARY_LOCKED_HINT := "Unlocks after defeating the first boss."


## #763: the secondary slot can't be opened while locked. A legacy save that
## already HAS a secondary keeps it (we never strip), and may still edit it.
func is_slot_locked(slot_index: int) -> bool:
	if slot_index != 1 or character == null:
		return false
	return character.secondary_job_id == "" and not JobSystem.is_secondary_job_unlocked()


func _get_available_jobs() -> Array:
	"""Get all available job IDs, excluding the other slot's current job.
	Advanced (type 1) and Meta (type 2) jobs require debug mode."""
	var jobs_list = []
	var exclude_id = ""
	var debug_mode = GameState.debug_log_enabled if GameState else false

	# Don't allow same job in both slots
	if selected_slot == 0 and character.secondary_job_id != "":
		exclude_id = character.secondary_job_id
	elif selected_slot == 1 and character.job:
		exclude_id = character.job.get("id", "")

	# For secondary slot, add "(None)" option to allow unequipping
	if selected_slot == 1:
		jobs_list.append("__none__")

	for job_id in JobSystem.jobs:
		if job_id == exclude_id:
			continue
		## Tick 467: route through JobSystem.is_job_unlocked instead
		## of the old debug-mode-only gate. The helper reads
		## jobs.json's unlock_condition field (story chapter / boss
		## count / completion / achievement) so progressing through
		## the story actually surfaces advanced + meta jobs at the
		## right narrative beats. Debug mode still passes the check
		## (preserves the dev shortcut). debug_mode local kept as a
		## belt-and-suspenders for callers that toggle mid-frame.
		if not JobSystem.is_job_unlocked(job_id) and not debug_mode:
			continue
		jobs_list.append(job_id)

	return jobs_list


func _create_job_row(job_id: String, index: int, row_width: float = 0.0) -> Control:
	"""Create a job selection row"""
	var row = Control.new()
	var is_none = job_id == "__none__"
	var job_data = {} if is_none else JobSystem.get_job(job_id)

	# Highlight
	var is_selected = index == selected_job_index
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if is_selected else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	row.add_child(highlight)

	# Cursor
	var cursor = Label.new()
	cursor.text = ">" if is_selected else " "
	cursor.position = Vector2(4, 16)
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(14))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	cursor.name = "Cursor"
	row.add_child(cursor)

	# Handle "(None)" entry for secondary slot
	if is_none:
		var none_label = Label.new()
		none_label.text = "(None)"
		none_label.position = Vector2(24, 4)
		none_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		none_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
		row.add_child(none_label)
		var none_desc = Label.new()
		none_desc.text = "Remove secondary job"
		none_desc.position = Vector2(24, _list_stats_y())
		none_desc.add_theme_font_size_override("font_size", TextScale.scaled(14))
		## ⛔ WAS AN INLINE `Color(0.5, 0.5, 0.6)` — 2.17:1 on SELECTED_COLOR. Same defect as the
		## one fixed across three menus in .687, and these two survived it because they are a
		## LITERAL rather than DISABLED_COLOR, so the sweep that found the others could not see
		## them, and because `_create_job_row` only builds in JOB_SELECT mode, which that guard
		## never entered. SUBTITLE_COLOR reads 4.61:1 here and 9.47:1 off the highlight.
		none_desc.add_theme_color_override("font_color", SUBTITLE_COLOR)
		row.add_child(none_desc)
		return row

	## Tick 139: same JSON-float-vs-int-enum class as the ItemsMenu
	## tick 138 fix. job_data.get("type") returns float from JSON;
	## match against int literals never matches, so advanced and
	## meta jobs silently rendered with NO type tag — players couldn't
	## distinguish them in the menu. int() coercion fixes the match.
	var job_type: int = int(job_data.get("type", 0))
	var type_tag = ""
	var tag_color = PRIMARY_COLOR if selected_slot == 0 else SECONDARY_COLOR
	match job_type:
		1:
			type_tag = " [ADV]"
			tag_color = Color(0.4, 0.9, 0.4)  # Green for advanced
		2:
			type_tag = " [META]"
			tag_color = Color(0.9, 0.4, 0.9)  # Purple for meta

	var name_label = Label.new()
	name_label.text = JobSystem.get_job_display_name(job_id) + type_tag
	name_label.position = Vector2(24, 4)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", tag_color)
	row.add_child(name_label)

	# Stat changes preview
	if is_selected and selected_slot == 0:
		var stat_text = _get_stat_comparison(job_data)
		if stat_text != "":
			var stats_label = Label.new()
			stats_label.text = stat_text
			stats_label.position = Vector2(24, _list_stats_y())
			stats_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			stats_label.add_theme_color_override("font_color", TEXT_COLOR)
			row.add_child(stats_label)

	# Abilities list
	var abilities_text = ""
	if job_data.has("abilities"):
		var ability_names = []
		for ability_id in job_data["abilities"]:
			var ability = JobSystem.get_ability(ability_id)
			ability_names.append(ability.get("name", ability_id.replace("_", " ").capitalize()))
		abilities_text = ", ".join(ability_names)

	if abilities_text != "":
		var abilities_label = Label.new()
		abilities_label.text = abilities_text
		abilities_label.position = Vector2(24, _list_abilities_y())
		abilities_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		abilities_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
		row.add_child(abilities_label)

	# Description
	var desc = job_data.get("description", "")
	if desc != "":
		## ⛔ THIS LABEL HAD NO WIDTH, NO `clip_text` AND NO `autowrap_mode`, exactly like the
		## slot row's description before .683 — so it drew at its full CONTENT width: 534px at
		## 100%, 830px at 150% and 1067px at 200%, inside an 800px row. This is the screen you
		## read to choose a job, so the tail cannot be clipped; it wraps and the row grows.
		##
		## 🔑 ORDER IS LOAD-BEARING: `size` is clamped UP to the minimum as it stands when you
		## assign it, so autowrap_mode, text and the font-size OVERRIDE are all set before `size`,
		## and `size` before `add_child` — a wrapping Label that enters the tree at width 0 wraps
		## one character per line and caches a minimum the assignment can no longer get under.
		var desc_label = Label.new()
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.text = desc
		desc_label.add_theme_font_size_override("font_size", TextScale.scaled(SLOT_DESC_FONT_SIZE))
		var desc_w: float = _job_desc_avail(row_width if row_width > 0.0 else 800.0)
		desc_label.position = Vector2(SLOT_DESC_X, _list_desc_y())
		desc_label.size = Vector2(desc_w, _job_desc_wrapped_h(desc, row_width))
		desc_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
		row.add_child(desc_label)

	# Mouse click overlay, anchored to the row: a literal 300 x 66 left the right of every job and a tall row's foot deaf.
	MenuMouseHelper.make_clickable(row, index, 300, 66,
		_on_job_click.bind(index), _on_job_hover.bind(index)).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	return row


func _get_stat_comparison(new_job: Dictionary) -> String:
	"""Compare stats between current job and new job"""
	if not character or not character.job:
		return ""

	var current_mods = character.job.get("stat_modifiers", {})
	var new_mods = new_job.get("stat_modifiers", {})
	var parts = []

	# Must cover every stat ANY job modifies — test_job_stat_comparison derives that set from jobs.json rather than naming stats, because fixing magic_defense alone left max_mp (spread 30..100, a 70-point swing) equally invisible.
	for stat_name in ["attack", "defense", "magic", "magic_defense", "speed", "max_hp", "max_mp"]:
		var current_val = current_mods.get(stat_name, 0)
		var new_val = new_mods.get(stat_name, 0)
		var diff = new_val - current_val
		if diff != 0:
			# Tick 211: shared StatNames handles HP/MP acronyms — local max_hp guard no longer needed.
			parts.append("%s%d %s" % ["+" if diff > 0 else "", diff, StatNames.short_code(stat_name)])

	return "  ".join(parts)


## Where the pointer stood when a non-mouse step last rebuilt the rows: the fresh row under a STILL pointer fires
## mouse_entered, and that hover must not snap the selection back. Cleared once the pointer moves.
var _hover_hold = null


## True while the pointer has not moved since a non-mouse step rebuilt the rows; a real move clears the hold.
func _hover_is_a_still_pointer() -> bool:
	if _hover_hold != null and get_global_mouse_position() == _hover_hold:
		return true
	_hover_hold = null
	return false


## One owner per list, so the two cannot drift.
func _nav_step_slot(step: int) -> void:
	_hover_hold = get_global_mouse_position()
	selected_slot = (selected_slot + step + SLOTS.size()) % SLOTS.size()
	_build_ui()
	SoundManager.play_ui("menu_move")


func _nav_step_job(step: int, jobs: Array) -> void:
	if jobs.is_empty():
		return
	_hover_hold = get_global_mouse_position()
	selected_job_index = (selected_job_index + step + jobs.size()) % jobs.size()
	_build_ui()
	SoundManager.play_ui("menu_move")


## Hold-to-repeat. MenuRepeat POLLS Input and inherits none of _input's early returns, so the
## visibility guard below mirrors the press path's rather than relying on it.
var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))


func _process(delta: float) -> void:
	if _shoulder_held and not Input.is_action_pressed("battle_defer") and not Input.is_action_pressed("battle_advance"):
		_shoulder_held = false
	if not visible or is_queued_for_deletion():
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action == "":
		return
	var step := -1 if action == "ui_up" else 1
	if mode == Mode.SLOT_SELECT:
		_nav_step_slot(step)
	else:
		_nav_step_job(step, _get_available_jobs())


func _input(event: InputEvent) -> void:
	"""Handle menu input"""
	if not visible:
		return

	## The wheel steps the slot or job list one row through its own step owner, as Up/Down do; the rows took clicks but ignored it.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		var notch: int = -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		if mode == Mode.SLOT_SELECT:
			_nav_step_slot(notch)
		else:
			_nav_step_job(notch, _get_available_jobs())
		get_viewport().set_input_as_handled()
		return

	if mode == Mode.SLOT_SELECT:
		_handle_slot_input(event)
	else:
		_handle_job_input(event)


func _handle_slot_input(event: InputEvent) -> void:
	"""Handle input in slot selection mode"""
	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis and an axis carries no
	# echo flag — so one push used to step the cursor five rows.
	var nav := MenuNav.step(event, true)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step_slot(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		var jobs = [] if is_slot_locked(selected_slot) else _get_available_jobs()
		if jobs.size() > 0:
			mode = Mode.JOB_SELECT
			selected_job_index = 0
			_build_ui()
			SoundManager.play_ui("menu_select")
		else:
			SoundManager.play_ui("menu_error")
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_menu()
		get_viewport().set_input_as_handled()

	# L/R = previous/next member, as on every overworld-menu screen. Slot screen only: the job
	# list below keeps L/R for paging, the same split EquipmentMenu makes.
	elif event.is_action_pressed("battle_defer") and not event.is_echo():
		if not _shoulder_held:
			_shoulder_held = true
			_cycle_character(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("battle_advance") and not event.is_echo():
		if not _shoulder_held:
			_shoulder_held = true
			_cycle_character(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_released("battle_defer") or event.is_action_released("battle_advance"):
		_shoulder_held = false


func _cycle_character(dir: int) -> void:
	if party.size() < 2:
		return
	var idx: int = party.find(character)
	if idx == -1:
		return
	character = party[wrapi(idx + dir, 0, party.size())]
	mode = Mode.SLOT_SELECT
	selected_job_index = 0
	_job_scroll = 0
	_build_ui()
	SoundManager.play_ui("menu_move")


func _handle_job_input(event: InputEvent) -> void:
	"""Handle input in job selection mode"""
	var jobs = _get_available_jobs()

	var nav := MenuNav.step(event, true)
	# page_delta CONSUMES the trigger axis, so it is read ONCE here beside nav, never in a branch.
	var page := MenuPaging.page_delta(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step_job(-1 if nav == "ui_up" else 1, jobs)
		get_viewport().set_input_as_handled()

	# Windowed list, up to 14 jobs plus "(None)"; both shoulders are free here, unlike EquipmentMenu where L/R cycle the party member.
	elif page != 0:
		if jobs.size() > 0:
			# Clamped, not wrapped: a page jump past the end is disorienting (AbilitiesMenu's ruling).
			var page_from: int = selected_job_index
			selected_job_index = clampi(selected_job_index + page * MenuPaging.PAGE_ROWS, 0, jobs.size() - 1)
			_build_ui()
			MenuPaging.play_step_cue(page_from, selected_job_index)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_assign_selected_job()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		mode = Mode.SLOT_SELECT
		_build_ui()
		SoundManager.play_ui("menu_close")
		get_viewport().set_input_as_handled()


func _assign_selected_job() -> void:
	"""Assign the selected job to the character"""
	var jobs = _get_available_jobs()
	if selected_job_index >= jobs.size():
		return

	var job_id = jobs[selected_job_index]
	var success = false

	# Save current profile before any job change
	var old_key = character.get_profile_key()
	character.save_current_profile()
	# Gear the player actually owns. assign_job may gift a Bard an empty-hand scythe after this; that gift is not a bag item.
	var owned_gear := _equipped_gear_snapshot()

	# Handle removing secondary job
	if job_id == "__none__":
		character.secondary_job = null
		character.secondary_job_id = ""
		_adopt_job_profile(old_key, owned_gear)
		job_changed.emit(character, "", true)
		SoundManager.play_ui("menu_select")
		mode = Mode.SLOT_SELECT
		_build_ui()
		return

	if selected_slot == 0:
		success = JobSystem.assign_job(character, job_id)
	else:
		success = JobSystem.assign_secondary_job(character, job_id)

	if success:
		var waiting: String = unequipped_grant_notice(JobSystem.last_grant_left_unequipped.size())
		_adopt_job_profile(old_key, owned_gear)
		job_changed.emit(character, job_id, selected_slot == 1)
		SoundManager.play_ui("menu_select")
		mode = Mode.SLOT_SELECT
		_build_ui()
		if waiting != "":
			## On the PARENT: this menu frees its own children on every rebuild, and the next keypress rebuilds.
			var host: Node = get_parent() if get_parent() != null else self
			Toast.show(host, waiting)
	else:
		SoundManager.play_ui("menu_error")


## What the player is told when a job taught passives the full bar could not take. "" when there is nothing to say.
static func unequipped_grant_notice(count: int) -> String:
	if count <= 0:
		return ""
	if count == 1:
		return "Learned 1 passive — your passive slots are full. Equip it from Abilities."
	return "Learned %d passives — your passive slots are full. Equip them from Abilities." % count


## One owner for the profile swap. load_profile recalculates; fork_profile does not, so every arm recalcs after the swap.
func _adopt_job_profile(old_key: String, owned_gear: Dictionary) -> void:
	var new_key := character.get_profile_key()
	if character.job_profiles.has(new_key):
		# Resolve the trade before load_profile equips anything, so a missing piece is never worn for a recalc.
		_exchange_profile_gear_with_pool(new_key, owned_gear, _equipped_gear_snapshot())
		character.load_profile(new_key)
	else:
		character.fork_profile(old_key, new_key)
	character.recalculate_stats()


func _equipped_gear_snapshot() -> Dictionary:
	return {
		"weapon": character.equipped_weapon,
		"armor": character.equipped_armor,
		"accessory": character.equipped_accessory,
	}


func _pool_key_for_slot(slot_name: String) -> String:
	if slot_name == "accessory":
		return "accessories"
	return slot_name + "s"


## Trade each saved slot with the bag once, before load_profile wears it. A piece the bag does not hold stays out of the profile. Owned gear is the player's, taken before this change; a same-call gift (Bard scythe) is worn but is not returned to the bag when a saved loadout replaces it.
func _exchange_profile_gear_with_pool(profile_key: String, owned_gear: Dictionary, worn_gear: Dictionary) -> void:
	var raw_profile: Variant = character.job_profiles.get(profile_key, null)
	if not (raw_profile is Dictionary):
		return
	var profile: Dictionary = raw_profile
	var gl := _game_loop()
	if gl == null or not ("equipment_pool" in gl):
		return
	var pool: Dictionary = gl.equipment_pool
	for slot_name in ["weapon", "armor", "accessory"]:
		var slot := str(slot_name)
		var desired := str(profile.get(slot, ""))
		var worn_id := str(worn_gear.get(slot, ""))
		var owned_id := str(owned_gear.get(slot, ""))
		if desired == worn_id:
			# Join gift already wears the piece this profile left in the bag — drop that copy or the player owns two.
			if desired != "" and owned_id != desired:
				var gifted_raw: Variant = pool.get(_pool_key_for_slot(slot), null)
				if gifted_raw is Array and (gifted_raw as Array).has(desired):
					(gifted_raw as Array).erase(desired)
			continue
		var raw: Variant = pool.get(_pool_key_for_slot(slot), null)
		if not (raw is Array):
			profile[slot] = worn_id
			continue
		var bag: Array = raw
		if desired != "" and not bag.has(desired):
			profile[slot] = worn_id
			continue
		if desired != "":
			bag.erase(desired)
		if owned_id != "" and owned_id != desired:
			bag.append(owned_id)
		profile[slot] = desired


func _game_loop() -> Node:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameLoop")


func _on_job_slot_click(slot_index: int) -> void:
	"""Handle mouse click on a job slot"""
	if mode != Mode.SLOT_SELECT:
		return
	selected_slot = slot_index
	var jobs = [] if is_slot_locked(selected_slot) else _get_available_jobs()
	if jobs.size() > 0:
		mode = Mode.JOB_SELECT
		selected_job_index = 0
		_build_ui()
		SoundManager.play_ui("menu_select")
	else:
		SoundManager.play_ui("menu_error")


func _on_job_slot_hover(slot_index: int) -> void:
	"""Handle mouse hover on a job slot"""
	if mode != Mode.SLOT_SELECT or _hover_is_a_still_pointer():
		return
	if slot_index != selected_slot:
		selected_slot = slot_index
		_build_ui()
		SoundManager.play_ui("menu_move")


func _on_job_click(index: int) -> void:
	"""Handle mouse click on a job"""
	if mode != Mode.JOB_SELECT:
		return
	selected_job_index = index
	_assign_selected_job()


func _on_job_hover(index: int) -> void:
	"""Handle mouse hover on a job"""
	if mode != Mode.JOB_SELECT or _hover_is_a_still_pointer():
		return
	if index != selected_job_index:
		selected_job_index = index
		_build_ui()
		SoundManager.play_ui("menu_move")


func _close_menu() -> void:
	"""Close the job menu"""
	SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()
