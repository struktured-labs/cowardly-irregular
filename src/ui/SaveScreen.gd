extends Control
class_name SaveScreen

## SaveScreen - FF-style save/load interface with slot display
## Shows 3 main slots + quick save slot with party portraits, levels, location, playtime

signal closed()
signal save_completed(slot: int)
signal load_completed(slot: int)

const CharacterPortraitClass = preload("res://src/ui/CharacterPortrait.gd")

## Portrait PNG map — matches CutsceneDialogue's PORTRAIT_SPRITES so party
## faces on save slots look the same as in dialogue. Unmapped jobs
## (advanced/meta) auto-crop a bust from the job's idle sheet below.
const PORTRAIT_PNGS := {
	"fighter": "res://assets/sprites/portraits/fighter.png",
	"cleric": "res://assets/sprites/portraits/cleric.png",
	"mage": "res://assets/sprites/portraits/mage.png",
	"rogue": "res://assets/sprites/portraits/rogue.png",
	"bard": "res://assets/sprites/portraits/bard.png",
}
const SLOT_PORTRAIT_SIZE := 32

## Mode
enum Mode { SAVE, LOAD }
var current_mode: Mode = Mode.SAVE

## Party reference (for customization lookups when saving)
var party: Array = []

## UI state
var selected_slot: int = 0
var _slot_panels: Array = []

## Styling (Win98 pixel border style)
const BG_COLOR = Color(0.02, 0.02, 0.08, 0.95)
const PANEL_COLOR = Color(0.08, 0.08, 0.12)
const BORDER_BRIGHT = Color(0.5, 0.5, 0.7)
const BORDER_SHADOW = Color(0.2, 0.2, 0.3)
const SELECTED_COLOR = Color(0.2, 0.25, 0.4)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
const EMPTY_COLOR = Color(0.5, 0.5, 0.5)
## Everything inside a slot card (location, time, date, job, HP) sits on a card that can be highlighted; the disabled
## grey was ~1.9:1 there, on the very slot you are about to save over or load.
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)
## LOAD mode's empty slot stays visibly dimmer than SAVE mode's (it is not a target), but legible on the highlight.
const NO_SAVE_COLOR = Color(0.6, 0.6, 0.66)
# Tick 198: HP-bar 3-tier band + KO visual.
const HP_HIGH_COLOR := Color(0.35, 0.90, 0.35)    # green: >= 60%
const HP_MID_COLOR := Color(0.95, 0.85, 0.30)     # yellow: 30..60%
const HP_LOW_COLOR := Color(0.90, 0.30, 0.30)     # red: < 30%
const KO_NAME_COLOR := Color(0.85, 0.35, 0.35)    # dim red for dead party members


func _ready() -> void:
	call_deferred("_build_ui")


func setup(mode: Mode, game_party: Array = []) -> void:
	"""Initialize the save screen"""
	current_mode = mode
	party = game_party
	call_deferred("_build_ui")


func _build_ui() -> void:
	"""Build the save/load screen UI"""
	for child in get_children():
		child.queue_free()
	_slot_panels.clear()

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0 or vp_size.y == 0:
		vp_size = Vector2(640, 480)

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Title
	var title = Label.new()
	title.text = "SAVE GAME" if current_mode == Mode.SAVE else "LOAD GAME"
	title.position = Vector2(vp_size.x / 2 - 60, 16)
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", Color.YELLOW)
	add_child(title)

	# Slot panels. Every row inside a slot is placed from the text it holds, measured in the face it draws
	# (_measure_slot_layout): the pixel face draws a 14 px line 24 tall at 100% and 36 tall at 200%, and the
	# fixed rows put the job line on the name, the HP numbers under the slot's bottom edge and the slot's
	# name ("Quick Save") on the story line. 96 is still the floor, so five rows fit 720p at 100%.
	var slot_width = vp_size.x - 64
	_measure_slot_layout(slot_width)
	var slot_height: float = _slot_height
	var start_y: float = maxf(60.0, ceilf(16.0 + _line_size(TextScale.scaled(18)).y + 4.0))
	## A section caption sits a line above its panel, and the gap before it leaves room for it. The face inks rows 4..22
	## of its line, so a caption 2 px less than a line above the panel ends its letters where the panel begins: at 100%
	## that is 22, which keeps main's 32 px gap and every slot's place (404 / 532).
	var caption_off: float = maxf(18.0, ceilf(_line_size(TextScale.scaled(14)).y) - 2.0)
	var section_gap: float = maxf(32.0, caption_off + 8.0)
	var footer_y: float = vp_size.y - maxf(32.0, _line_size(TextScale.scaled(14)).y + 8.0)

	## The slots scroll between the title and the footer once they no longer fit; at 100% they fit and nothing scrolls.
	var scroll := ScrollContainer.new()
	scroll.name = "SlotScroll"
	scroll.position = Vector2(0, start_y)
	scroll.size = Vector2(vp_size.x, maxf(40.0, footer_y - 4.0 - start_y))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(scroll)
	_slot_scroll = scroll
	var list := Control.new()
	list.name = "SlotList"
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(list)

	# Main slots (0, 1, 2); y below is in screen terms, placed into the list at y - start_y.
	for i in range(SaveSystem.MAX_SAVE_SLOTS):
		var slot_panel = _create_slot_panel(i, Vector2(slot_width, slot_height))
		slot_panel.position = Vector2(32, i * (slot_height + 12))
		list.add_child(slot_panel)
		_slot_panels.append(slot_panel)

	# Quick save slot (slot 99)
	var quick_save_y: float = start_y + SaveSystem.MAX_SAVE_SLOTS * (slot_height + 12) - 12 + section_gap
	var qs_label = Label.new()
	qs_label.text = "Quick Save"
	qs_label.position = Vector2(32, quick_save_y - caption_off - start_y)
	qs_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	qs_label.add_theme_color_override("font_color", DISABLED_COLOR)
	list.add_child(qs_label)

	var quick_panel = _create_slot_panel(SaveSystem.QUICK_SAVE_SLOT, Vector2(slot_width, slot_height))
	quick_panel.position = Vector2(32, quick_save_y - start_y)
	list.add_child(quick_panel)
	_slot_panels.append(quick_panel)

	# Autosave slot (98) — loadable here; save-mode selection is refused (system-managed)
	var auto_y: float = quick_save_y + slot_height + section_gap
	var as_label = Label.new()
	as_label.text = "Autosave"
	as_label.position = Vector2(32, auto_y - caption_off - start_y)
	as_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	as_label.add_theme_color_override("font_color", DISABLED_COLOR)
	list.add_child(as_label)
	var auto_panel = _create_slot_panel(SaveSystem.AUTO_SAVE_SLOT, Vector2(slot_width, slot_height))
	auto_panel.position = Vector2(32, auto_y - start_y)
	list.add_child(auto_panel)
	_slot_panels.append(auto_panel)
	list.custom_minimum_size = Vector2(0, auto_y + slot_height - start_y)

	# Right-click cancel (the list covers the background between the slots, so it carries its own)
	MenuMouseHelper.add_right_click_cancel(bg, _close)
	MenuMouseHelper.add_right_click_cancel(list, _close)

	# Footer help
	var footer = Label.new()
	_footer = footer
	_set_footer_text(footer)
	PadCaptionRefresh.watch(self, _refresh_captions_for_pad)  # footer + confirm hint name the pad; re-derive them in place
	footer.position = Vector2(32, footer_y)
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	add_child(footer)

	_update_selection()


## Where a slot's rows go, measured by _measure_slot_layout at the current Text Size.
var _slot_scroll: ScrollContainer = null
var _slot_height: float = 96.0
## One 14 px line's box, and the pitch between lines: the pixel face inks rows 4..22 of a 24 px box, so lines
## 20 apart never touch (a descender ends 2 px above the next line's capitals). 24 / 20 at 100%, 36 / 30 at 200%.
var _line_h: float = 24.0
var _pitch: float = 20.0
var _header_y: float = 2.0
var _text_x: float = 80.0
var _party_y: float = 26.0
## A member card: name, "Lv.N Job", then the HP bar with its numbers beside it (or under it when five cards
## would not fit across the slot). Cards wrap to a second row before they leave the slot.
var _card_size: Vector2 = Vector2(130, 60)
var _card_gap: float = 10.0
var _cards_per_row: int = 5
var _hp_beside: bool = true
var _bar_w: float = 56.0


## One line of `text` at `px`, measured by a Label in this screen (so in the face the slots draw).
func _line_size(px: int, text: String = "Ag") -> Vector2:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	add_child(l)
	var sz := l.get_minimum_size()
	remove_child(l)
	l.free()
	return sz


func _text_w(text: String) -> float:
	return _line_size(TextScale.scaled(14), text).x


## The header of a filled slot fits on one line (name, story, location, then play time and date at the right)
## when the text allows; otherwise the location and date take a second line.
func _header_fits_one_line(panel_w: float, info: Dictionary) -> bool:
	var left: float = _text_x + _text_w(_story_line(info)) + _pitch + _text_w(String(info.get("location_name", "Unknown")))
	## The same widths _build_filled_slot gives the play time and date boxes (text + 8).
	var right: float = _text_w(str(info.get("play_time_formatted", "00:00:00"))) + 8.0 + _pitch + _text_w(_format_save_date(str(info.get("save_date", "")))) + 8.0
	return left + _pitch <= panel_w - 12.0 - right


func _measure_slot_layout(panel_w: float) -> void:
	_line_h = ceilf(_line_size(TextScale.scaled(14)).y)
	_pitch = maxf(1.0, _line_h - roundf(_line_h / 6.0))
	var widest_name: float = 0.0
	for slot in [0, SaveSystem.MAX_SAVE_SLOTS - 1, SaveSystem.QUICK_SAVE_SLOT, SaveSystem.AUTO_SAVE_SLOT]:
		widest_name = maxf(widest_name, _text_w(_slot_label(slot)))
	_text_x = maxf(80.0, ceilf(12.0 + widest_name + _pitch))
	## Every filled slot gets the same rows, so the header takes two lines if any one slot needs them.
	var two_lines := false
	var name_w: float = 0.0
	var job_w: float = 0.0
	for slot in _all_slots():
		var info: Dictionary = _save_info_for(slot)
		if info.is_empty():
			continue
		if not _header_fits_one_line(panel_w, info):
			two_lines = true
		for m in info.get("party_summary", []):
			name_w = maxf(name_w, _text_w(str(m.get("name", "???"))))
			job_w = maxf(job_w, _text_w("Lv.%d %s" % [m.get("level", 1), m.get("job", "Fighter")]))
	_party_y = ceilf(_header_y + (_pitch if two_lines else 0.0) + _line_h)
	## Cards: numbers beside the bar when five fit across, else under it, else wrap to another row.
	_bar_w = maxf(40.0, roundf(_line_h * 7.0 / 3.0))
	var hp_w: float = _text_w("9999/9999")
	var avail: float = panel_w - 16.0 - 8.0
	var beside_w: float = 36.0 + maxf(maxf(name_w, job_w), _bar_w + 6.0 + hp_w)
	var under_w: float = 36.0 + maxf(maxf(name_w, job_w), maxf(_bar_w, hp_w))
	_hp_beside = 5.0 * beside_w + 4.0 * _card_gap <= avail
	var card_w: float = beside_w if _hp_beside else under_w
	_card_size = Vector2(ceilf(maxf(130.0, card_w)), ceilf((2.0 if _hp_beside else 3.0) * _pitch + _line_h))
	_cards_per_row = clampi(int(floor((avail + _card_gap) / (_card_size.x + _card_gap))), 1, 5)
	var rows: int = int(ceil(5.0 / float(_cards_per_row)))
	var party_h: float = rows * _card_size.y + (rows - 1) * 6.0
	_slot_height = maxf(96.0, ceilf(_party_y + party_h + 6.0))


func _all_slots() -> Array:
	var out: Array = range(SaveSystem.MAX_SAVE_SLOTS)
	out.append(SaveSystem.QUICK_SAVE_SLOT)
	out.append(SaveSystem.AUTO_SAVE_SLOT)
	return out


func _story_line(save_info: Dictionary) -> String:
	var chapter := int(save_info.get("chapter", 0))
	var chapter_title := String(save_info.get("chapter_title", ""))
	var world_index := int(save_info.get("world", 1))
	var world_name := String(save_info.get("world_name", ""))
	var story_line := ""
	if world_name != "":
		story_line = "W%d %s" % [world_index, world_name]
	if chapter_title != "":
		story_line += "  ·  Ch.%d  %s" % [chapter, chapter_title]
	elif chapter > 0:
		story_line += "  ·  Ch.%d" % chapter
	return story_line


func _create_slot_panel(slot: int, panel_size: Vector2) -> Control:
	"""Create a save slot panel"""
	var panel = Control.new()
	panel.size = panel_size
	panel.set_meta("slot", slot)

	# Background
	var bg = ColorRect.new()
	bg.color = PANEL_COLOR
	bg.size = panel_size
	bg.name = "Background"
	panel.add_child(bg)

	# Border
	_add_pixel_border(panel, panel_size)

	# Get save info
	var actual_slot = slot if slot != SaveSystem.QUICK_SAVE_SLOT else SaveSystem.QUICK_SAVE_SLOT
	var save_info = _save_info_for(actual_slot)

	if save_info.is_empty():
		# Empty slot
		_build_empty_slot(panel, panel_size, slot)
	else:
		# Filled slot
		_build_filled_slot(panel, panel_size, slot, save_info)

	# Mouse click overlay (use _slot_panels.size() as index since we append right after)
	var slot_idx = _slot_panels.size()
	MenuMouseHelper.make_clickable(panel, slot_idx, panel_size.x, panel_size.y,
		_on_save_slot_click.bind(slot_idx), _on_save_slot_hover.bind(slot_idx))

	return panel



func _slot_label(slot: int) -> String:
	if slot == SaveSystem.AUTO_SAVE_SLOT:
		return "Autosave"
	if slot == SaveSystem.QUICK_SAVE_SLOT:
		return "Quick Save"
	return "Slot %d" % (slot + 1)

func _build_empty_slot(panel: Control, panel_size: Vector2, slot: int) -> void:
	"""Build an empty slot display"""
	var slot_label = Label.new()
	var slot_text = _slot_label(slot)
	slot_label.text = slot_text
	slot_label.position = Vector2(12, 8)
	slot_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	slot_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	panel.add_child(slot_label)

	# Tick 196: in SAVE mode "- Empty -" means "available target"; in LOAD mode it means "unavailable". Differentiate the two visually so LOAD users don't click + get an error Toast.
	var empty_label = Label.new()
	empty_label.text = "- Empty -" if current_mode == Mode.SAVE else "- No save -"
	empty_label.position = Vector2(panel_size.x / 2 - 40, panel_size.y / 2 - 14)
	empty_label.add_theme_font_size_override("font_size", TextScale.scaled(16))
	empty_label.add_theme_color_override("font_color", SUBTITLE_COLOR if current_mode == Mode.SAVE else NO_SAVE_COLOR)
	panel.add_child(empty_label)
	if current_mode == Mode.LOAD:
		# Add a dimmer subhint so the unloadable state reads at a glance.
		var hint = Label.new()
		hint.text = "(nothing to load)"
		hint.position = Vector2(panel_size.x / 2 - 58, panel_size.y / 2 + 10)
		hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
		hint.add_theme_color_override("font_color", NO_SAVE_COLOR)
		panel.add_child(hint)


func _build_filled_slot(panel: Control, panel_size: Vector2, slot: int, save_info: Dictionary) -> void:
	"""Build a filled slot display with party info"""
	# Slot header
	var slot_label = Label.new()
	var slot_text = _slot_label(slot)
	slot_label.text = slot_text
	slot_label.position = Vector2(12, _header_y)
	slot_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	slot_label.add_theme_color_override("font_color", Color.YELLOW)
	panel.add_child(slot_label)

	# World + Chapter name + location (derived from ChapterTitles)
	var location := String(save_info.get("location_name", "Unknown"))
	var story_line := _story_line(save_info)
	var play_time = str(save_info.get("play_time_formatted", "00:00:00"))
	var save_date = str(save_info.get("save_date", ""))
	var date_text := _format_save_date(save_date) if save_date != "" else ""
	var time_fs: int = TextScale.scaled(14)
	## Cowir Pixel is wider than the face the 90px reserve was measured against, so
	## "09/07 20:32" was clipped (~118px needed, 78px box at 100%). Size the column
	## from the text itself; never shrink the face.
	var time_col: float = _timestamp_column_width([play_time, date_text], time_fs)
	var time_box: float = maxf(8.0, time_col - 8.0)
	## One header line when the slot's text fits across (story, location, then time and date at the right);
	## else the location and the date go a line down. _party_y was measured for whichever every slot needs.
	var one_line: bool = _party_y < _header_y + _pitch + _line_h
	var story_w: float = _text_w(story_line)
	var date_w: float = _text_w(date_text) + 8.0 if date_text != "" else 0.0
	var time_w: float = _text_w(play_time) + 8.0

	var story_label = Label.new()
	story_label.text = story_line
	story_label.position = Vector2(_text_x, _header_y)
	story_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	story_label.add_theme_color_override("font_color", TEXT_COLOR)
	story_label.clip_text = false
	story_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	panel.add_child(story_label)

	var loc_label = Label.new()
	loc_label.text = location
	loc_label.position = Vector2(_text_x + story_w + _pitch, _header_y) if one_line else Vector2(_text_x, _header_y + _pitch)
	loc_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	loc_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	loc_label.clip_text = false
	loc_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	panel.add_child(loc_label)

	# Play time and save date (right side): side by side on one line, else stacked in one column.
	var time_pos := Vector2(panel_size.x - 12.0 - date_w - (_pitch if date_w > 0.0 else 0.0) - time_w, _header_y) if one_line \
		else Vector2(panel_size.x - time_col, _header_y)
	var date_pos := Vector2(panel_size.x - 12.0 - date_w, _header_y) if one_line \
		else Vector2(panel_size.x - time_col, _header_y + _pitch)
	var time_label = Label.new()
	time_label.text = play_time
	## ORDER: clip_text and the font override are set BEFORE `size`, because an
	## assigned width is clamped up to the minimum as it stands at that moment.
	time_label.clip_text = true
	time_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	time_label.add_theme_font_size_override("font_size", time_fs)
	time_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	time_label.position = time_pos
	time_label.size = Vector2(time_w if one_line else time_box, _line_h)
	panel.add_child(time_label)

	# Save date
	if save_date != "":
		var date_label = Label.new()
		date_label.text = date_text
		date_label.clip_text = true
		date_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		date_label.add_theme_font_size_override("font_size", time_fs)
		date_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
		date_label.position = date_pos
		date_label.size = Vector2(date_w if one_line else time_box, _line_h)
		panel.add_child(date_label)

	# Party portraits and info (under the header; cards wrap to a second row before they leave the slot)
	var party_summary = save_info.get("party_summary", [])
	var portrait_x = 16
	var portrait_y = _party_y

	# Tick 268: strict-5 party — was capped at 4, silently truncating
	# the Bard (or whoever was at index 4) from the save-slot preview.
	for i in range(min(party_summary.size(), 5)):
		var member = party_summary[i]
		var member_panel = _create_party_member_display(member, i)
		var col: int = i % _cards_per_row
		var row: int = floori(float(i) / float(_cards_per_row))
		member_panel.position = Vector2(portrait_x + col * (_card_size.x + _card_gap), portrait_y + row * (_card_size.y + 6.0))
		panel.add_child(member_panel)

	# If no party data, show placeholder
	if party_summary.is_empty():
		var no_party = Label.new()
		no_party.text = "(No party data)"
		no_party.position = Vector2(16, _party_y)
		no_party.add_theme_font_size_override("font_size", TextScale.scaled(14))
		no_party.add_theme_color_override("font_color", SUBTITLE_COLOR)
		panel.add_child(no_party)


# Tick 198/229: 3-tier HP band — green ≥ 60%, yellow ≥ 30%, red below. Routes through AccessibilityPalette so color-blind mode swaps green→cyan + red→magenta (yellow stays — already colorblind-safe).
static func _hp_fill_color(hp_pct: float) -> Color:
	if hp_pct >= 0.6:
		return AccessibilityPalette.hp_high()
	if hp_pct >= 0.3:
		return AccessibilityPalette.hp_mid()
	return AccessibilityPalette.hp_low()


# Tick 197: ISO-8601 'YYYY-MM-DDTHH:MM:SS' → 'MM/DD HH:MM'. Single fallback path replaces the prior inner-if/else with a silent fall-through hole.

## Wide enough for the play time and save date in the current face, and never
## narrower than the original scaled 90px column.
func _timestamp_column_width(texts: Array, font_size: int) -> float:
	var f: Font = get_theme_font("font")
	var need: float = 0.0
	if f != null:
		for s in texts:
			if str(s) == "":
				continue
			need = maxf(need, f.get_string_size(str(s), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	need += 8.0
	return maxf(need, float(TextScale.scaled(90)))


## A slot's metadata. The one read, so a layout test can supply a save without writing one to user://.
func _save_info_for(slot: int) -> Dictionary:
	return SaveSystem.get_save_info(slot)


static func _format_save_date(save_date: String) -> String:
	if save_date == "":
		return ""
	var date_parts: PackedStringArray = save_date.split("T")
	if date_parts.size() >= 2:
		var ymd: PackedStringArray = date_parts[0].split("-")
		var hms: PackedStringArray = date_parts[1].split(":")
		if ymd.size() >= 3 and hms.size() >= 2:
			return "%s/%s %s:%s" % [ymd[1], ymd[2], hms[0], hms[1]]
	# Either no 'T' separator, OR ymd/hms malformed — trim to 16 chars as last resort.
	return save_date.substr(0, 16)


func _create_party_member_display(member: Dictionary, _index: int) -> Control:
	"""Create a mini party member display with portrait"""
	var container = Control.new()
	container.size = _card_size

	var job_id = member.get("job_id", "fighter")
	var portrait: Control = _make_slot_portrait(job_id)
	portrait.position = Vector2(0, 0)
	container.add_child(portrait)

	# Name
	var name_label = Label.new()
	name_label.text = member.get("name", "???")
	name_label.position = Vector2(36, 0)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(name_label)

	# Level and Job
	var level = member.get("level", 1)
	var job = member.get("job", "Fighter")
	var job_label = Label.new()
	job_label.text = "Lv.%d %s" % [level, job]
	job_label.position = Vector2(36, _pitch)
	job_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	job_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	container.add_child(job_label)

	# HP bar
	var hp = member.get("hp", 0)
	var max_hp = member.get("max_hp", 1)
	var hp_pct = float(hp) / float(max_hp) if max_hp > 0 else 0.0
	# Tick 198: 3-tier color band (green/yellow/red) replaces binary green/red — smoother visual progression. KO state surfaces a name-color + bar-text swap so dead members read at a glance instead of just "0/N" small text.
	var ko: bool = hp <= 0
	if ko:
		name_label.add_theme_color_override("font_color", KO_NAME_COLOR)

	var hp_bg = ColorRect.new()
	hp_bg.color = Color(0.1, 0.1, 0.1)
	## The bar sits on the third line's letters, centred on their capitals (rows 4..18 of a 24 px line).
	var bar_y: float = 2.0 * _pitch + roundf(_line_h * 11.0 / 24.0) - 4.0
	hp_bg.position = Vector2(36, bar_y)
	hp_bg.size = Vector2(_bar_w, 8)
	container.add_child(hp_bg)

	var hp_fill = ColorRect.new()
	hp_fill.color = _hp_fill_color(hp_pct)
	hp_fill.position = Vector2(36, bar_y)
	hp_fill.size = Vector2(_bar_w * hp_pct, 8)
	container.add_child(hp_fill)

	var hp_text = Label.new()
	hp_text.text = "— KO —" if ko else "%d/%d" % [hp, max_hp]
	hp_text.position = Vector2(36 + _bar_w + 6.0, 2.0 * _pitch) if _hp_beside else Vector2(36, 3.0 * _pitch)
	hp_text.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hp_text.add_theme_color_override("font_color", KO_NAME_COLOR if ko else SUBTITLE_COLOR)
	container.add_child(hp_text)

	return container


func _add_pixel_border(panel: Control, panel_size: Vector2) -> void:
	"""Add Win98-style pixel border"""
	var top = ColorRect.new()
	top.color = BORDER_BRIGHT
	top.position = Vector2(0, 0)
	top.size = Vector2(panel_size.x, 2)
	panel.add_child(top)

	var left = ColorRect.new()
	left.color = BORDER_BRIGHT
	left.position = Vector2(0, 0)
	left.size = Vector2(2, panel_size.y)
	panel.add_child(left)

	var bottom = ColorRect.new()
	bottom.color = BORDER_SHADOW
	bottom.position = Vector2(0, panel_size.y - 2)
	bottom.size = Vector2(panel_size.x, 2)
	panel.add_child(bottom)

	var right = ColorRect.new()
	right.color = BORDER_SHADOW
	right.position = Vector2(panel_size.x - 2, 0)
	right.size = Vector2(2, panel_size.y)
	panel.add_child(right)


func _update_selection() -> void:
	"""Update visual selection state"""
	for i in range(_slot_panels.size()):
		var panel = _slot_panels[i]
		var bg = panel.get_node_or_null("Background")
		if bg:
			bg.color = SELECTED_COLOR if i == selected_slot else PANEL_COLOR
	## Keep the picked slot on screen once the list scrolls (at 200% the autosave starts below the fold).
	if _slot_scroll != null and is_instance_valid(_slot_scroll) and selected_slot < _slot_panels.size():
		_slot_scroll.ensure_control_visible(_slot_panels[selected_slot])


## One owner for a slot step.
func _nav_step(step: int) -> void:
	if _slot_panels.is_empty():
		return
	selected_slot = (selected_slot + step + _slot_panels.size()) % _slot_panels.size()
	_update_selection()
	SoundManager.play_ui("menu_move")


func _input(event: InputEvent) -> void:
	"""Handle input"""
	if not visible:
		return

	# Overwrite confirmation dialog takes priority
	if _confirm_overlay and is_instance_valid(_confirm_overlay):
		if event.is_action_pressed("ui_accept") and not event.is_echo():
			var slot = _confirm_overlay.get_meta("slot")
			_confirm_overlay.queue_free()
			_confirm_overlay = null
			_do_save(slot)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_cancel") and not event.is_echo():
			_confirm_overlay.queue_free()
			_confirm_overlay = null
			SoundManager.play_ui("menu_close")
			get_viewport().set_input_as_handled()
		return

	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis (and left/right its X),
	# and an axis carries no echo flag — so one push used to step the cursor five times.
	var nav := MenuNav.step(event, true)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_handle_confirm()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close()
		get_viewport().set_input_as_handled()


var _confirm_overlay: Control = null  # Overwrite confirmation dialog
var _footer: Label = null
var _confirm_hint: Label = null


## Each legend is written as one `.text = "…"` literal, which is the form test_legend_claims_are_wired reads.
func _set_footer_text(footer: Label) -> void:
	footer.text = "↑↓/D-pad:Select  %s/Click:Confirm  %s/RClick:Cancel" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]
	footer.text = KeyLabel.on_tv(footer.text)


func _set_confirm_hint_text(hint: Label) -> void:
	hint.text = "%s/Enter: Confirm    %s/Esc: Cancel" % [
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel"),
	]
	hint.text = KeyLabel.on_tv(hint.text)


## A pad change re-derives the two captions IN PLACE: a rebuild frees every child, the open overwrite dialog with it.
func _refresh_captions_for_pad() -> void:
	if _footer != null and is_instance_valid(_footer) and not _footer.is_queued_for_deletion():
		_set_footer_text(_footer)
	if _confirm_hint != null and is_instance_valid(_confirm_hint) and not _confirm_hint.is_queued_for_deletion():
		_set_confirm_hint_text(_confirm_hint)


func _handle_confirm() -> void:
	"""Handle slot selection"""
	if selected_slot >= _slot_panels.size():
		return
	var panel = _slot_panels[selected_slot]
	var slot = panel.get_meta("slot")

	if current_mode == Mode.SAVE:
		if slot == SaveSystem.AUTO_SAVE_SLOT:
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, "Autosave is system-managed — pick another slot")
			return
		# Check if slot already has data — show overwrite confirmation
		if SaveSystem.save_exists(slot):
			_show_overwrite_confirmation(slot)
		else:
			_do_save(slot)

	else:  # Mode.LOAD
		if SaveSystem.save_exists(slot):
			# Refuse a partyless file before it can replace the live map and gold but leave the old party in play.
			if SaveSystem.is_slot_resumable(slot) and SaveSystem.load_game(slot):
				SoundManager.play_ui("menu_select")
				load_completed.emit(slot)
				_close()
			else:
				SoundManager.play_ui("menu_error")
				Toast.show_warning(self, "Load failed: save file unreadable or corrupt")
		else:
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, "Load failed: that slot has no save")


func _do_save(slot: int) -> void:
	"""Execute save to slot."""
	if SaveSystem.save_game(slot):
		# Was menu_select, immediately replaced by menu_close on the same UI player.
		SaveSystem.after_saved(slot, SoundManager.play_ui_payoff.bind("save_crystal_activate"))
		save_completed.emit(slot)
		_close()
	else:
		SoundManager.play_ui("menu_error")
		# save_failed already toasts the real blocker. A second banner here blamed a battle for every refusal, including a save opened inside a room.


func _show_overwrite_confirmation(slot: int) -> void:
	"""Show confirmation dialog before overwriting a save."""
	if _confirm_overlay:
		return

	_confirm_overlay = Control.new()
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm_overlay)

	var dim = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.add_child(dim)

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0:
		vp_size = Vector2(640, 480)

	var box = ColorRect.new()
	box.color = PANEL_COLOR
	box.size = Vector2(320, 120)
	box.position = Vector2((vp_size.x - 320) / 2, (vp_size.y - 120) / 2)
	_confirm_overlay.add_child(box)
	_add_pixel_border(box, box.size)

	var slot_name = _slot_label(slot)
	var msg = Label.new()
	msg.text = "Overwrite %s?" % slot_name
	msg.position = Vector2(box.position.x + 40, box.position.y + 20)
	msg.add_theme_font_size_override("font_size", TextScale.scaled(16))
	msg.add_theme_color_override("font_color", Color.YELLOW)
	_confirm_overlay.add_child(msg)

	var hint = Label.new()
	_confirm_hint = hint
	_set_confirm_hint_text(hint)
	hint.position = Vector2(box.position.x + 40, box.position.y + 70)
	hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hint.add_theme_color_override("font_color", DISABLED_COLOR)
	_confirm_overlay.add_child(hint)

	# Store slot for confirmation handler
	_confirm_overlay.set_meta("slot", slot)
	SoundManager.play_ui("menu_select")


func _on_save_slot_click(index: int) -> void:
	"""Handle mouse click on a save slot"""
	# Bug fix (2026-04-30): if the overwrite-confirmation overlay is up,
	# clicks on slots underneath it would change selection AND silently
	# call _handle_confirm (which short-circuits but only after mutating
	# selected_slot). Now we ignore slot clicks entirely while the overlay
	# is visible.
	if _confirm_overlay and is_instance_valid(_confirm_overlay):
		return
	selected_slot = index
	_update_selection()
	_handle_confirm()


func _on_save_slot_hover(index: int) -> void:
	"""Handle mouse hover on a save slot"""
	# Same overlay gate — hovering shouldn't change selection while a modal
	# confirm is up.
	if _confirm_overlay and is_instance_valid(_confirm_overlay):
		return
	if index != selected_slot:
		selected_slot = index
		_update_selection()
		SoundManager.play_ui("menu_move")


func _close() -> void:
	"""Close the save screen"""
	SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()


func _make_slot_portrait(job_id: String) -> Control:
	"""Portrait priority: dedicated PNG → auto-cropped bust from
	assets/sprites/jobs/<id>/idle.png → procedural CharacterPortrait.
	Matches CutsceneDialogue's resolution so save slots and dialogue
	show the same face."""
	var tex: Texture2D = null
	# Resolver, so a slot's face matches the world rather than always reading medieval
	var png_path: String = HybridSpriteLoader.portrait_path(job_id) if PORTRAIT_PNGS.has(job_id) else ""
	if png_path != "" and ResourceLoader.exists(png_path):
		tex = load(png_path)
	if tex == null:
		tex = _bust_from_job_sheet(job_id)

	if tex != null:
		# 2026-07-14 playtest: EXPAND_IGNORE_SIZE + KEEP_ASPECT_CENTERED left the 256×256 portrait rendering at native size — the fighter armor tiled across the whole slot as a chaotic body band. Scale the TextureRect explicitly via .scale so the rendered size honors SLOT_PORTRAIT_SIZE regardless of texture native dims.
		var rect := TextureRect.new()
		# Resampled to the slot first: a .scale of 0.125 on 256px art under NEAREST drops 7 pixels in 8.
		tex = HybridSpriteLoader.fitted_portrait(tex, Vector2(SLOT_PORTRAIT_SIZE, SLOT_PORTRAIT_SIZE))
		rect.texture = tex
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var tex_w: float = float(tex.get_width())
		var tex_h: float = float(tex.get_height())
		var s: float = SLOT_PORTRAIT_SIZE / maxf(tex_w, tex_h)
		rect.scale = Vector2(s, s)
		return rect

	# Fallback: procedural
	return CharacterPortraitClass.new(null, job_id, CharacterPortraitClass.PortraitSize.SMALL)


static var _bust_cache: Dictionary = {}

static func _bust_from_job_sheet(job_id: String) -> Texture2D:
	if job_id.is_empty():
		return null
	# FLAGGED DEFAULT (struktured away): busts wear the CURRENT world's form, not the
	# world the save was made in. Revisit if he wants per-save world forms.
	var _bust_w := HybridSpriteLoader.current_world_suffix()
	var cache_key := "%s:%s" % [job_id, _bust_w]
	if _bust_cache.has(cache_key):
		return _bust_cache[cache_key]
	var sheet_path := HybridSpriteLoader.job_asset_path(job_id, "idle", _bust_w)
	if not ResourceLoader.exists(sheet_path):
		_bust_cache[cache_key] = null
		return null
	var sheet := load(sheet_path) as Texture2D
	if sheet == null:
		_bust_cache[cache_key] = null
		return null
	var size: Vector2 = sheet.get_size()
	var frame: int = int(size.y)
	if frame <= 0:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	# Frame-relative crops framed empty space: the Fighter's head starts 47% down this box.
	atlas.region = Rect2(HybridSpriteLoader.bust_region(sheet_path, frame, 0.55))
	_bust_cache[cache_key] = atlas
	return atlas
