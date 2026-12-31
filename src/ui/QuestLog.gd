extends Control
class_name QuestLog

## QuestLog — full-screen submenu showing story progress.
## Grouped by world chapter with completed/active/upcoming objectives.
## Opened from OverworldMenu.

signal closed()

const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const HEADER_COLOR = Color(0.85, 0.78, 0.45)
const ACTIVE_COLOR = Color(0.95, 0.9, 0.5)
const COMPLETE_COLOR = Color(0.45, 0.8, 0.45)
const LOCKED_COLOR = Color(0.35, 0.35, 0.4)
const LATER_GOALS_TEXT := "More lies ahead."
const TEXT_COLOR = Color(0.9, 0.9, 0.9)

## World chapters with objective progression
const CHAPTERS: Array = [
	# 2026-07-15 content refresh (struktured: "quest log looks outdated to our touch ups with mordaine and masterites") — full W1 arc incl. spotlight duels, Castle Harmonia, Mordaine; dragons listed as optional.
	{
		"title": "Chapter 1 — The Medieval Realm",
		"world_flag": "",
		"objectives": [
			{"flag": "", "text": "Explore Harmonia Village to the west"},
			{"flag": "talked_to_theron", "text": "Speak with Elder Theron in Harmonia"},
			{"flag": "spotlight_unlocked_cleric", "text": "Stand with the Cleric at the village well"},
			{"flag": "chapter3_complete", "text": "Investigate the Whispering Cave"},
			{"flag": "spotlight_unlocked_rogue", "text": "Best the Lockward — the Rogue's trial"},
			{"flag": "spotlight_unlocked_mage", "text": "Read the Prismatic Construct — the Mage's trial (floor 3)"},
			{"flag": "spotlight_unlocked_fighter", "text": "Face the antechamber skeleton — the Fighter's trial (floor 5)"},
			{"flag": "rat_king_defeated", "text": "Defeat the Cave Rat King"},
			# "castle": "news" = done once the castle is revealed · "reveal" = hidden, then done · "secret" = hidden until then
			{"flag": "world1_harmonia_after_cave_complete", "castle": "news", "text": "Tell Harmonia what came out of the cave"},
			{"flag": "world1_harmonia_after_cave_complete", "castle": "reveal", "text": "The castle appears on the ridge — sealed behind four dragon sigils"},
			{"flag": "spotlight_unlocked_bard", "text": "Hear the Bard's voice in Harmonia"},
			{"flag": "fire_dragon_defeated", "text": "Slay Pyrroth, the Ember Wyrm"},
			{"flag": "ice_dragon_defeated", "text": "Slay Glacius, the Frozen Sovereign"},
			{"flag": "lightning_dragon_defeated", "text": "Slay Voltharion, the Storm's Edge"},
			{"flag": "shadow_dragon_defeated", "text": "Slay Umbraxis, the Void Render"},
			{"flag": "castle_warden_defeated", "castle": "secret", "text": "Defeat the Chancellor's Warden"},
			{"flag": "world1_mordaine_defeated", "castle": "secret", "text": "Confront Chancellor Mordaine in Castle Harmonia"},
			{"flag": "world2_prologue_complete", "text": "Enter the Mundane Sprawl"},
		],
		"optional": []
	},
	# Tick 271: W2-W6 entries previously used `w2_entered` /
	# `w2_dungeon_cleared` (and equivalents for W3-W6) — flags that
	# NOTHING in the game ever sets. Every entry past W1 was permanently
	# locked from the player's POV; the entire QuestLog past chapter 1
	# was dead config. The actual flags are `cutscene_flag_world<N>
	# _prologue_complete` (world entry) and `cutscene_flag_world<N>
	# _complete` (world clear). _is_quest_flag_set handles the
	# `cutscene_flag_` prefix automatically, so bare names like
	# `world2_prologue_complete` resolve correctly.
	{
		"title": "Chapter 2 — The Mundane Sprawl",
		"world_flag": "world2_prologue_complete",
		"objectives": [
			{"flag": "world2_prologue_complete", "text": "Explore the suburban neighborhood"},
			{"flag": "world2_complete", "text": "Find the portal to the Clockwork Dominion"},
		]
	},
	{
		"title": "Chapter 3 — The Clockwork Dominion",
		"world_flag": "world3_prologue_complete",
		"objectives": [
			{"flag": "world3_prologue_complete", "text": "Explore the steampunk city"},
			{"flag": "world3_complete", "text": "Find the portal to the Assembly Line"},
		]
	},
	{
		"title": "Chapter 4 — The Assembly Line",
		"world_flag": "world4_prologue_complete",
		"objectives": [
			{"flag": "world4_prologue_complete", "text": "Navigate the industrial complex"},
			{"flag": "world4_complete", "text": "Find the portal to the Source Layer"},
		]
	},
	{
		"title": "Chapter 5 — The Source Layer",
		"world_flag": "world5_prologue_complete",
		"objectives": [
			{"flag": "world5_prologue_complete", "text": "Explore the digital realm"},
			{"flag": "world5_complete", "text": "Find the portal to the Remainder"},
		]
	},
	{
		"title": "Chapter 6 — The Remainder",
		"world_flag": "world6_prologue_complete",
		"objectives": [
			{"flag": "world6_prologue_complete", "text": "Reach the Vertex"},
		]
	},
]

const ARROW_UP := "▲ More"
const ARROW_DOWN := "▼ More"

var _scroll_offset: int = 0
var _max_visible_lines: int = 0
var _total_lines: int = 0
## Set true after the first _build_ui run so subsequent rebuilds (triggered
## by scroll-key input) honor the user's manual scroll instead of snapping
## back to the active objective every keypress.
var _initial_scroll_applied: bool = false


## The page legend, both shoulders named and separated ("Q/W: Page", "LB/RB: Page"); glued, a pad read "LBRB".
static func page_hint(device_name: String = "") -> String:
	return "%s/%s: Page" % [
		InputProfileManager.hint_for_action("battle_defer", device_name),
		InputProfileManager.hint_for_action("battle_advance", device_name)]


func _ready() -> void:
	call_deferred("_build_ui")


## Glyph height at the current text-size preset. A Label will not shrink below font.get_height(), and that extra leading is not ink, so the pitch follows the drawn glyph.
func _glyph_px(base: int) -> float:
	var font_size := TextScale.scaled(base)
	var font: Font = get_theme_font(&"font") if is_inside_tree() else null
	if font == null:
		font = UiFont.display()
	if font == null:
		return float(font_size)
	return font.get_string_size("Ag", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).y


## The font a body Label draws with, so a wrap measured here breaks where the Label would.
func _label_font() -> Font:
	var font: Font = get_theme_font(&"font", &"Label") if is_inside_tree() else null
	return font if font != null else UiFont.display()


## One quest line as the screen lines it needs at its scaled size: words that would run past
## `width` move to a continuation line indented like the first. clip_text stays the last resort for
## a single word wider than the panel. A line that fits returns itself, so 100% is unchanged.
func _wrap_line(line: Dictionary, width: float) -> Array:
	var text: String = str(line["text"])
	var font: Font = _label_font()
	var px: int = TextScale.scaled(int(line["size"]))
	if text.strip_edges() == "" or font == null or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return [line]
	var lead: String = text.substr(0, text.length() - text.strip_edges(true, false).length())
	var out: Array = []
	var cur: String = ""
	for word in text.strip_edges(true, false).split(" ", false):
		var trial: String = (lead + word) if cur == "" else (cur + " " + word)
		if cur != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			out.append(cur)
			trial = lead + word
		cur = trial
	if cur != "":
		out.append(cur)
	var rows: Array = []
	for t in out:
		var row: Dictionary = line.duplicate()
		row["text"] = t
		rows.append(row)
	return rows


func setup() -> void:
	pass


func _build_ui() -> void:
	PadCaptionRefresh.watch(self, _build_ui)  # footer names the pad; rebuild when it comes, goes or is rebound
	for child in get_children():
		child.queue_free()

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0:
		vp_size = Vector2(640, 480)

	# Background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Title bar. 30px held an 18px glyph; Text Size 150% and 200% draw past the separator into the Next line.
	var title_h := maxf(30.0, _glyph_px(18))
	var title = Label.new()
	title.text = "QUEST LOG"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 12)
	title.size = Vector2(vp_size.x, title_h)
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", HEADER_COLOR)
	add_child(title)

	# Separator line. 12 + title + 2px gap was y=44 when the title box was 30.
	var sep_y := 14.0 + title_h
	var sep = ColorRect.new()
	sep.color = BORDER_LIGHT
	sep.position = Vector2(20, sep_y)
	sep.size = Vector2(vp_size.x - 40, 1)
	add_child(sep)

	# "Next:" banner — surface the active objective right at the top so
	# players don't have to scroll past completed chapters to figure out
	# what to do next. Addresses user feedback "I can't figure out what
	# the hell to actually do." Falls back gracefully if all chapters are
	# complete or none are unlocked.
	var next_text = _find_active_objective_text()
	var banner_h: float = 0.0
	var banner_top := sep_y + 8.0
	var next_label_h := maxf(20.0, _glyph_px(14))
	if next_text != "":
		var next_bg_h := next_label_h + 8.0
		var next_bg = ColorRect.new()
		next_bg.name = "NextBannerBG"
		next_bg.color = Color(0.14, 0.16, 0.22, 0.92)
		next_bg.position = Vector2(20, banner_top)
		next_bg.size = Vector2(vp_size.x - 40, next_bg_h)
		add_child(next_bg)
		var next_label = Label.new()
		next_label.name = "NextBanner"
		next_label.text = "▶ Next: " + next_text
		## Wraps inside the banner, which grows to the wrapped height; one line ran off the screen from 125%.
		next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		next_label.position = Vector2(32, banner_top + 4.0)
		next_label.size = Vector2(vp_size.x - 64, next_label_h)
		next_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		next_label.add_theme_color_override("font_color", ACTIVE_COLOR)
		add_child(next_label)
		next_label.size.y = 0.0
		var wrapped_h: float = next_label.get_minimum_size().y
		if next_label.get_line_count() > 1:
			next_label_h = maxf(next_label_h, wrapped_h)
			next_label.size.y = next_label_h
			next_bg_h = next_label_h + 8.0
			next_bg.size.y = next_bg_h
		else:
			next_label.size.y = next_label_h
		banner_h = next_bg_h + 8.0

	# Quest content area. Chapter headers are the tallest body line (base 15). A fixed 20px pitch is shorter than that glyph, and a larger Text Size stacks the next objective through it.
	var content_y: float = banner_top + 4.0 + banner_h if next_text != "" else sep_y + 12.0
	var footer_h := maxf(20.0, _glyph_px(14))
	var footer_y: float = float(vp_size.y) - 8.0 - footer_h
	var content_bottom: float = footer_y - 16.0
	var arrow_px: int = TextScale.scaled(read_size())
	var arrow_size: Vector2 = _label_font().get_string_size(ARROW_UP, HORIZONTAL_ALIGNMENT_LEFT, -1, arrow_px)
	## A marker at the read size can be wider than its 80 px spot; it then moves left to stay 8 px inside the screen, as the footer does.
	var arrow_x: float = minf(vp_size.x - 80.0, vp_size.x - 8.0 - arrow_size.x)
	var line_height: float = maxf(20.0, _glyph_px(15))
	_max_visible_lines = int((content_bottom - content_y) / line_height)

	var logical: Array = _build_quest_lines()
	## Scroll, paging and the window all count SCREEN lines, so a wrapped objective scrolls like any other.
	var lines: Array = []
	var first_row: Array = []
	for line in logical:
		first_row.append(lines.size())
		lines.append_array(_wrap_line(line, vp_size.x - float(line["indent"]) - 20.0))
	_total_lines = lines.size()

	# On first open, snap the scroll viewport so the active objective lands
	# near the top — saves the player from scrolling past completed chapters
	# in late-game runs. Subsequent rebuilds (driven by scroll input) skip
	# this so the user's manual scroll position is preserved.
	if not _initial_scroll_applied:
		var active_idx = _find_active_line_index(logical)
		if active_idx > -1:
			var active_row := int(first_row[active_idx])
			## Open on the goal's chapter header when header..goal fit; else ~2 rows of context above the goal.
			var header_row := _chapter_row_above(logical, first_row, active_idx)
			if header_row > -1 and active_row - header_row < _max_visible_lines:
				_scroll_offset = header_row
			else:
				_scroll_offset = maxi(0, active_row - 2)
		_initial_scroll_applied = true

	# Clamp scroll
	_scroll_offset = clampi(_scroll_offset, 0, maxi(0, _total_lines - _max_visible_lines))

	## The up marker sits on the first row's band at its authored spot. That is clear only while the row's text
	## ends before it; a wrapped line at a large Text Size runs under it. Then the marker takes its own band above
	## the list, and the list starts lower.
	var up_y: float = content_y - 2.0
	if _scroll_offset > 0 and _scroll_offset < lines.size():
		var first: Dictionary = lines[_scroll_offset]
		var first_w: float = _label_font().get_string_size(str(first["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1,
			TextScale.scaled(int(first["size"]))).x
		var first_right: float = float(first["indent"]) + minf(first_w, vp_size.x - float(first["indent"]) - 20.0)
		if first_right > arrow_x:
			var top_edge: float = banner_top + banner_h - 8.0 if next_text != "" else sep_y + 1.0
			content_y = maxf(content_y, top_edge + arrow_size.y)
			up_y = content_y - arrow_size.y
			_max_visible_lines = int((content_bottom - content_y) / line_height)
			_scroll_offset = clampi(_scroll_offset, 0, maxi(0, _total_lines - _max_visible_lines))

	# Render visible lines
	var y = content_y
	for i in range(_scroll_offset, mini(_scroll_offset + _max_visible_lines, lines.size())):
		var line = lines[i]
		var lbl = Label.new()
		lbl.text = line["text"]
		lbl.position = Vector2(line["indent"], y)
		lbl.size = Vector2(vp_size.x - line["indent"] - 20, line_height)
		lbl.add_theme_font_size_override("font_size", TextScale.scaled(int(line["size"])))
		lbl.add_theme_color_override("font_color", line["color"])
		lbl.clip_text = true
		add_child(lbl)
		y += line_height

	# Scroll indicators
	if _scroll_offset > 0:
		var up_arrow = Label.new()
		up_arrow.name = "MoreUp"
		up_arrow.text = ARROW_UP
		up_arrow.position = Vector2(arrow_x, up_y)
		up_arrow.add_theme_font_size_override("font_size", arrow_px)
		up_arrow.add_theme_color_override("font_color", LOCKED_COLOR)
		add_child(up_arrow)

	if _scroll_offset + _max_visible_lines < _total_lines:
		var dn_arrow = Label.new()
		dn_arrow.name = "MoreDown"
		dn_arrow.text = ARROW_DOWN
		dn_arrow.position = Vector2(arrow_x, content_bottom)
		dn_arrow.add_theme_font_size_override("font_size", arrow_px)
		dn_arrow.add_theme_color_override("font_color", LOCKED_COLOR)
		add_child(dn_arrow)

	# Footer
	var footer = Label.new()
	# "B" was right on Nintendo only, and a keyboard player was offered only a mouse.
	## The page control must be ADVERTISED and DERIVED — MenuPaging binds battle_defer/battle_advance,
	## which three families print as L/LB/L1 and R/RB/R1, so a literal would be right on one pad only.
	footer.text = "↑↓/D-pad / Wheel: Scroll    %s    %s / RClick: Close" % [
		page_hint(), InputProfileManager.hint_for_action("ui_cancel")]
	footer.text = KeyLabel.on_tv(footer.text, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.position = Vector2(0, footer_y)
	footer.size = Vector2(vp_size.x, footer_h)
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", LOCKED_COLOR)
	add_child(footer)

	# Mouse: right-click to close. Added LAST so it sits on top of all
	# previously-added children (PASS lets clicks bubble to interactive
	# items; right-click consumed here).
	MenuMouseHelper.add_right_click_cancel(self, func() -> void:
		closed.emit()
		queue_free())


func _build_quest_lines() -> Array:
	var lines: Array = []
	var found_active: bool = false

	for ch_idx in range(CHAPTERS.size()):
		var chapter = CHAPTERS[ch_idx]
		var world_flag = chapter["world_flag"]
		# Tick 337: route through _is_quest_flag_set (delegates to
		# GameState.is_story_flag_set) so a save-format migration that
		# left world2_prologue_complete in only one namespace still
		# unlocks the chapter. Pre-fix bare get_story_flag silently
		# locked the entire chapter section behind a single-store check.
		var chapter_unlocked = (world_flag == "" or _is_quest_flag_set(world_flag))

		# Chapter header
		if chapter_unlocked:
			var all_complete = _is_chapter_complete(chapter)
			var header_color = COMPLETE_COLOR if all_complete else HEADER_COLOR
			var prefix = "✓ " if all_complete else ""
			lines.append({
				"text": prefix + chapter["title"],
				"indent": 24.0,
				"size": 15,
				"color": header_color,
				"chapter": true,
			})

			# Objectives
			var later_hinted := false
			for obj in chapter["objectives"]:
				if _objective_hidden(obj):
					continue
				var is_complete = (obj["flag"] == "" and ch_idx == 0) or _objective_done(obj)

				if is_complete:
					lines.append({
						"text": "  ✓  " + obj["text"],
						"indent": 40.0,
						"size": read_size(),
						"color": COMPLETE_COLOR,
					})
				elif not found_active:
					# First incomplete = active
					found_active = true
					lines.append({
						"text": "  ►  " + obj["text"],
						"indent": 40.0,
						"size": read_size(),
						"color": ACTIVE_COLOR,
					})
				else:
					## Goals past the active one stay unnamed until reached (#1256: the log spoiled all of World 1).
					if not later_hinted:
						later_hinted = true
						lines.append({
							"text": "  ·  " + LATER_GOALS_TEXT,
							"indent": 40.0,
							"size": read_size(),
							"color": LOCKED_COLOR,
						})

			# Optional side-objectives (2026-07-15: W1 dragons) — never claim the ► active marker; ✓ when done, ◇ when open.
			var optionals: Array = chapter.get("optional", [])
			if not optionals.is_empty():
				lines.append({
					"text": "  — Optional —",
					"indent": 40.0,
					"size": read_size(),
					"color": LOCKED_COLOR,
				})
				for opt in optionals:
					var opt_done: bool = _is_quest_flag_set(opt["flag"])
					lines.append({
						"text": ("  ✓  " if opt_done else "  ◇  ") + opt["text"],
						"indent": 40.0,
						"size": read_size(),
						"color": COMPLETE_COLOR if opt_done else TEXT_COLOR,
					})

			# Spacer between chapters
			lines.append({"text": "", "indent": 0.0, "size": 10, "color": LOCKED_COLOR})
		else:
			# Locked chapter
			lines.append({
				"text": "? " + locked_chapter_title(str(chapter["title"])),
				"indent": 24.0,
				"size": 15,
				"color": LOCKED_COLOR,
			})
			lines.append({"text": "", "indent": 0.0, "size": 10, "color": LOCKED_COLOR})

	lines.append_array(_build_side_quest_lines())
	return lines


## Side quests (QuestSystem v1, 2026-07-01): the W1 batch shipped with
## only the HUD tracker line — this section makes the log page the
## canonical review spot. Undiscovered quests stay hidden (spoiler-
## safe: only "active" and "complete" states render).
## A world not yet entered keeps its name: "Chapter 2 — The Mundane Sprawl" reads "Chapter 2 — ???".
## The pixel face snaps (UiFont): below body_px() a row draws 1x, about 7 px, too small to read at 100%. Every read row uses this.
static func read_size() -> int:
	return maxi(14, UiFont.body_px())


static func locked_chapter_title(title: String) -> String:
	var dash := title.find(" — ")
	return (title.substr(0, dash) if dash >= 0 else title) + " — ???"


func _build_side_quest_lines() -> Array:
	var lines: Array = []
	var qs = get_node_or_null("/root/QuestSystem")
	if qs == null:
		return lines
	var active: Array = qs.get_by_state("active")
	var complete: Array = qs.get_by_state("complete")
	lines.append({"text": "SIDE QUESTS", "indent": 24.0, "size": 15, "color": HEADER_COLOR})
	if active.is_empty() and complete.is_empty():
		lines.append({"text": "  ·  None discovered yet.", "indent": 40.0, "size": read_size(), "color": LOCKED_COLOR})
		lines.append({"text": "", "indent": 0.0, "size": 10, "color": LOCKED_COLOR})
		return lines
	for qid in active:
		var q: Dictionary = qs.get_quest(qid)
		var objectives: Array = q.get("objectives", [])
		var idx: int = qs.get_objective_index(qid)
		lines.append({"text": "  ►  " + str(q.get("title", qid)), "indent": 32.0, "size": read_size(), "color": ACTIVE_COLOR})
		if idx < objectives.size():
			var desc: String = str(objectives[idx].get("description", ""))
			if qs.has_method("fetch_progress"):
				var fp: Vector2i = qs.fetch_progress(objectives[idx])
				if fp.y > 0:
					desc += "  [%d/%d]" % [fp.x, fp.y]
			# Roundup tally is saved flags, not a fetch. Prefix it so clip_text cannot eat the count.
			desc = QuestChicken.annotate_objective(desc, objectives[idx])
			lines.append({"text": "      (%d/%d) %s" % [idx + 1, objectives.size(), desc], "indent": 48.0, "size": read_size(), "color": TEXT_COLOR})
		var giver_name: String = str(q.get("giver", {}).get("display_name", ""))
		if giver_name != "":
			lines.append({"text": "      from " + giver_name, "indent": 48.0, "size": read_size(), "color": LOCKED_COLOR})
	for qid in complete:
		var q: Dictionary = qs.get_quest(qid)
		lines.append({"text": "  ✓  " + str(q.get("title", qid)), "indent": 32.0, "size": read_size(), "color": COMPLETE_COLOR})
	lines.append({"text": "", "indent": 0.0, "size": 10, "color": LOCKED_COLOR})
	return lines


func _is_chapter_complete(chapter: Dictionary) -> bool:
	# Tick 334: route through _is_quest_flag_set (same file, line ~334)
	# instead of the bare get_story_flag check. Pre-fix this method
	# silently disagreed with _is_quest_flag_set's dual-namespace lookup:
	# a chapter could have every objective rendered as complete by the
	# objective-paint path (which uses the dual check) yet still appear
	# "in progress" here (which only checked story_flags). The disagreement
	# was invisible until a single objective's flag happened to live ONLY
	# in game_constants["cutscene_flag_..."] — e.g. boss-defeat flags
	# written via _apply_pending_boss_defeat before tick 220 mirrored
	# them. Now the two paths share the same authority.
	for obj in chapter["objectives"]:
		if obj["flag"] != "" and not _objective_done(obj):
			return false
	return true


## Screen row of the nearest chapter header above logical line idx, or -1.
static func _chapter_row_above(logical: Array, first_row: Array, idx: int) -> int:
	for i in range(idx, -1, -1):
		if bool(logical[i].get("chapter", false)):
			return int(first_row[i])
	return -1


func _find_active_line_index(lines: Array) -> int:
	## Returns the index of the first line painted in ACTIVE_COLOR (the "►"
	## current-objective line), or -1 if every objective is complete or
	## locked. Used by _build_ui to auto-scroll the viewport on initial open.
	for i in range(lines.size()):
		if lines[i].get("color") == ACTIVE_COLOR:
			return i
	return -1


func _find_active_objective_text() -> String:
	## Walks the chapter list in story order and returns the first
	## incomplete objective in an unlocked chapter — the "current"
	## objective the player should be pursuing. Empty string if the
	## game is fully complete or no chapter is yet unlocked.
	for chapter in CHAPTERS:
		var world_flag = chapter["world_flag"]
		# Tick 337: route through _is_quest_flag_set (delegates to
		# GameState.is_story_flag_set) so a save-format migration that
		# left world2_prologue_complete in only one namespace still
		# unlocks the chapter. Pre-fix bare get_story_flag silently
		# locked the entire chapter section behind a single-store check.
		var chapter_unlocked = (world_flag == "" or _is_quest_flag_set(world_flag))
		if not chapter_unlocked:
			continue
		for obj in chapter["objectives"]:
			var flag = obj["flag"]
			# Chapter-1 first objective has empty flag and is always "complete"
			# (it's the implicit starting state), so skip it here.
			if flag == "":
				continue
			if not _objective_hidden(obj) and not _objective_done(obj):
				return str(obj["text"])
	return ""


## A row that names the castle stays off the log until Theron has shown it.
func _objective_hidden(obj: Dictionary) -> bool:
	return str(obj.get("castle", "")) in ["reveal", "secret"] and not GameState.castle_harmonia_revealed()


func _objective_done(obj: Dictionary) -> bool:
	if _is_quest_flag_set(str(obj["flag"])):
		return true
	return str(obj.get("castle", "")) in ["news", "reveal"] and GameState.castle_harmonia_revealed()


## Triple-bucket completion check — story_flags, game_constants[cutscene_flag_X], game_constants[X].
func _is_quest_flag_set(flag: String) -> bool:
	if flag == "":
		return false
	# Tick 336: delegate to GameState.is_story_flag_set (canonical
	# dual-namespace helper). See WanderingNPC._flag_set for the same
	# rationale — collapse three near-identical copies of the 3-way
	# check into one source of truth. Wrapper kept so call sites in
	# this file don't churn.
	if GameState.has_method("is_story_flag_set"):
		if GameState.is_story_flag_set(flag):
			return true
		# 2026-07-15: 4th namespace — dungeon boss flags (dragon kills, cave clears) live in game_constants.dungeon_flags and were invisible to the log ("beat the rat king but it shows up as TODO").
		var dflags: Variant = GameState.game_constants.get("dungeon_flags", {})
		return dflags is Dictionary and bool((dflags as Dictionary).get(flag, false))
	# Defensive fallback for partial test harnesses without the helper.
	return GameState.get_story_flag(flag) \
		or GameState.game_constants.get("cutscene_flag_" + flag, false) \
		or GameState.game_constants.get(flag, false)


## Hold-to-repeat. MenuRepeat POLLS Input and inherits none of _input's early returns, so the
## visibility guard below mirrors the press path's rather than relying on it.
var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))

## Lines per arrow step. The log scrolls by LINES, not by selectable rows.
const _SCROLL_LINES := 3


## One owner for the scroll, so the press path and the hold path cannot drift apart.
func _scroll_step(dir: int) -> void:
	var limit: int = maxi(0, _total_lines - _max_visible_lines)
	# Clamped here as well as in _build_ui(), so this owner is correct read on its own.
	var want: int = clampi(_scroll_offset + dir * _SCROLL_LINES, 0, limit)
	if want == _scroll_offset:
		return
	_scroll_offset = want
	_build_ui()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _process(delta: float) -> void:
	if not visible or is_queued_for_deletion():
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action != "":
		_scroll_step(-1 if action == "ui_up" else 1)


func _input(event: InputEvent) -> void:
	if not visible:
		return

	# Page jump (shared MenuPaging: PageUp/PageDown, or the shoulders on a pad). Placed BEFORE the
	# cancel/up/down chain — page_delta matches none of them, and an elif must follow its if.
	# This log scrolls by LINES, so a page is a screenful (_max_visible_lines), not
	# MenuPaging.PAGE_ROWS, which counts rows in the menus that select one. Clamped, never wrapped.
	var page := MenuPaging.page_delta(event) + MenuPaging.remote_page(event)
	if page != 0:
		var before: int = _scroll_offset
		var limit: int = maxi(0, _total_lines - _max_visible_lines)
		_scroll_offset = clampi(_scroll_offset + page * maxi(1, _max_visible_lines), 0, limit)
		if _scroll_offset != before:
			_build_ui()
			if SoundManager:
				SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return

	# Bug fix (2026-04-30): removed ui_accept from the close-conditions
	# (non-standard — Enter is usually confirm, not close). Holding cancel
	# and accept are both echo-guarded so we don't rebuild the UI / play
	# the close cue at echo rate.
	# MenuNav, not a raw read: the stick axis carries no echo flag, so one push scrolled repeatedly.
	var nav := MenuNav.step(event)
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		if SoundManager:
			SoundManager.play_ui("menu_cancel")
		closed.emit()
		queue_free()
		get_viewport().set_input_as_handled()
		return
	elif nav == "ui_up":
		_scroll_step(-1)
		get_viewport().set_input_as_handled()
	elif nav == "ui_down":
		_scroll_step(1)
		get_viewport().set_input_as_handled()
	# Mouse wheel scrolling
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if _scroll_offset > 0:
				_scroll_offset = maxi(0, _scroll_offset - 3)
				_build_ui()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _scroll_offset + _max_visible_lines < _total_lines:
				_scroll_offset += 3
				_build_ui()
			get_viewport().set_input_as_handled()
