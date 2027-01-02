extends Control
class_name WorldMapMenu

## WorldMapMenu — shows discovered worlds, current location, completion %.
## Accessible from the overworld menu (Start → World Map).
## Display-only: no teleporting from here (that's the debug teleport menu).

signal closed()

const WORLD_DATA := [
	{"id": 1, "name": "The Old Kingdom",  "theme": "Medieval",   "color": Color(0.6, 0.85, 0.5)},
	{"id": 2, "name": "The Mundane Sprawl","theme": "Suburban",  "color": Color(0.9, 0.8, 0.5)},
	{"id": 3, "name": "The Clockwork Dominion", "theme": "Steampunk", "color": Color(0.7, 0.55, 0.35)},
	{"id": 4, "name": "The Assembly Line",  "theme": "Industrial","color": Color(0.55, 0.55, 0.65)},
	{"id": 5, "name": "The Source Layer",   "theme": "Digital",  "color": Color(0.4, 0.75, 1.0)},
	{"id": 6, "name": "The Remainder",      "theme": "Abstract", "color": Color(0.85, 0.6, 0.95)},
]

## Flags that represent key progression within a world.
## Each flag present = +1 towards completion.
## Tick 272: per-world boss-defeat flags now correctly placed (same bug
## class as tick 241's ChapterTitles W3/W4 misplacement). Pre-fix W3's
## list referenced `cutscene_flag_warden_industrial_defeated` — the W4
## Industrial Warden flag — so the W3 progress bar would tick up when
## the player beat the W4 boss instead of W3's actual boss (Tempo).
## Each world's boss-defeat flag now matches the dungeon that emits it:
##   W2: warden_suburban (suburban underground)
##   W3: tempo_steampunk (steampunk mechanism)
##   W4: warden_industrial (assembly core) — back in its correct world
##   W5: arbiter_futuristic (root process)
##   W6: world6_calibrant_defeat_complete (null chamber)
const PROGRESS_FLAGS := {
	1: ["cutscene_flag_prologue_complete", "cutscene_flag_chapter1_complete",
		"cutscene_flag_chapter3_complete", "cutscene_flag_rat_king_defeated",
		"cutscene_flag_chapter4_complete", "cutscene_flag_chapter9_complete",
		"cutscene_flag_world1_mordaine_defeated"],
	2: ["cutscene_flag_world2_prologue_complete", "cutscene_flag_world2_chapter1_complete",
		"cutscene_flag_world2_chapter2_complete", "cutscene_flag_world2_chapter3_complete",
		"cutscene_flag_warden_suburban_defeated",
		"cutscene_flag_arbiter_suburban_defeated", "cutscene_flag_curator_suburban_defeated",
		"cutscene_flag_chapter11_complete"],
	3: ["cutscene_flag_world3_prologue_complete", "cutscene_flag_world3_chapter1_complete",
		"cutscene_flag_world3_chapter2_complete", "cutscene_flag_world3_chapter3_complete",
		"cutscene_flag_tempo_steampunk_defeated", "cutscene_flag_world3_chapter5_complete"],
	4: ["cutscene_flag_world4_prologue_complete", "cutscene_flag_world4_chapter1_complete",
		"cutscene_flag_world4_chapter2_complete", "cutscene_flag_world4_chapter3_complete",
		"cutscene_flag_warden_industrial_defeated",
		"cutscene_flag_world4_chapter4_complete", "cutscene_flag_world4_chapter5_complete"],
	5: ["cutscene_flag_world5_prologue_complete", "cutscene_flag_world5_chapter1_complete",
		"cutscene_flag_world5_chapter2_complete", "cutscene_flag_world5_chapter3_complete",
		"cutscene_flag_arbiter_futuristic_defeated",
		"cutscene_flag_world5_chapter4_complete", "cutscene_flag_world5_chapter5_complete"],
	6: ["cutscene_flag_world6_prologue_complete", "cutscene_flag_world6_chapter1_complete",
		"cutscene_flag_world6_chapter2_complete", "cutscene_flag_world6_chapter3_complete",
		"cutscene_flag_world6_calibrant_defeat_complete"],
}

const BG_COLOR := Color(0.04, 0.04, 0.08, 0.95)
const PANEL_COLOR := Color(0.08, 0.08, 0.14)
const BORDER_LIGHT := Color(0.65, 0.75, 0.9)
const BORDER_SHADOW := Color(0.2, 0.25, 0.4)
const TEXT_COLOR := Color(0.9, 0.95, 1.0)
const DIM_COLOR := Color(0.5, 0.55, 0.7)
const LOCKED_COLOR := Color(0.3, 0.3, 0.4)

var _selected: int = 0
var _atlas: Control = null  ## the open WorldAtlasView, which owns input until it closes
var _world_cards: Array[Control] = []
var _current_world: int = 1
## The Text Size layout factor this menu was last built at (layout_k).
var _k: float = 1.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_current_world = _detect_current_world()
	_selected = clamp(_current_world - 1, 0, WORLD_DATA.size() - 1)
	_build_ui()
	_highlight()
	PadCaptionRefresh.watch(self, _refresh_for_pad)  # footer names the pad; rebuild when it comes, goes or is rebound


## A pad rebuild redraws the cards AND re-applies the highlight, which _build_ui alone leaves off.
func _refresh_for_pad() -> void:
	_build_ui()
	_highlight()


func _detect_current_world() -> int:
	# Where the player is standing. A prologue scan named the furthest world reached, so a return portal left YOU ARE HERE on a world they had left.
	if not GameState or not ("current_world" in GameState):
		return 1
	return clampi(int(GameState.current_world), 1, 6)


func _is_world_unlocked(world_id: int) -> bool:
	if not GameState:
		return world_id == 1
	if world_id == 1:
		return true
	var prev_complete := "cutscene_flag_world%d_complete" % (world_id - 1)
	if world_id == 2:
		prev_complete = "cutscene_flag_world1_mordaine_defeated"
	return GameState.game_constants.get(prev_complete, false)


func _get_completion(world_id: int) -> Vector2i:
	"""Returns (done, total) for a world's progress flags."""
	var flags: Array = PROGRESS_FLAGS.get(world_id, [])
	if flags.is_empty():
		return Vector2i(0, 0)
	var done := 0
	for flag in flags:
		if GameState and GameState.game_constants.get(flag, false):
			done += 1
	return Vector2i(done, flags.size())


## The layout factor for Text Size: the setting's factor, capped where the header, three card rows and two bottom lines
## still fit the screen height (their authored stack is 382 px per unit plus a 16 px top). Fonts AND geometry use it, so
## the text always fits the boxes it is drawn in. Exactly 1.0 at 100%; on 1280x720, 2.0 caps near 1.84.
static func layout_k(vp: Vector2) -> float:
	var k := float(TextScale.scaled(100)) / 100.0
	if vp.y <= 0.0:
		return k
	return minf(k, (vp.y - 16.0) / 382.0)


## A base font size at the layout factor.
static func px(base: int, k: float) -> int:
	return maxi(1, int(round(base * k)))


func _build_ui() -> void:
	for child in get_children():
		if child != _atlas:  # an open map survives a pad rebuild; it closed under the player's eyes
			child.queue_free()
	_world_cards.clear()

	var vp := get_viewport_rect().size
	if vp.x <= 0:
		vp = Vector2(1280, 720)
	_k = layout_k(vp)
	var k := _k

	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)

	# Header
	var header := Label.new()
	header.text = "World Map"
	header.position = Vector2(24, 16)
	header.add_theme_font_size_override("font_size", px(26, k))
	header.size = Vector2(300, 32) * k
	header.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	header.clip_text = false
	header.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(header)

	# Build world cards — 2 columns, 3 rows
	var card_w := int((vp.x - 72) / 2)
	var card_h := 82.0 * k
	var gap := 12.0 * k
	var start_x := 24
	var start_y := 16.0 + 48.0 * k

	for i in WORLD_DATA.size():
		var world: Dictionary = WORLD_DATA[i]
		var col: int = i % 2
		var row: int = i / 2
		var card := _build_card(world, Vector2(card_w, card_h))
		card.position = Vector2(
			start_x + col * (card_w + gap),
			start_y + row * (card_h + gap),
		)
		add_child(card)
		_world_cards.append(card)
		# Mouse: click-to-select, hover-to-highlight
		MenuMouseHelper.make_clickable(card, i, card_w, card_h,
			func() -> void: _on_card_clicked(),
			func() -> void: _on_card_hovered(i))

	# Name the current world from the same table its card reads. MapSystem.current_map_id is unset on the overworld and
	# stale in interiors, so the footer said "World 1 — Unknown" under a card titled The Old Kingdom.
	var loc := Label.new()
	loc.text = "Current: World %d — %s" % [_current_world, world_name(_current_world)]
	loc.position = Vector2(24, vp.y - 56.0 * k)
	loc.add_theme_font_size_override("font_size", px(14, k))
	loc.size = Vector2(vp.x - 48, 20.0 * k)
	loc.add_theme_color_override("font_color", DIM_COLOR)
	add_child(loc)

	# Footer
	var footer := Label.new()
	## Frozen Nintendo letter — see BestiaryMenu; same footer shape, same defect (2026-09-16).
	footer.text = "↑↓←→ / Wheel: Select   %s / Click: Open Map   %s / RClick: Close" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]
	footer.text = KeyLabel.on_tv(footer.text)
	footer.position = Vector2(24, vp.y - 32.0 * k)
	footer.add_theme_font_size_override("font_size", px(read_size(), k))
	footer.size = Vector2(vp.x - 48, 20.0 * k)
	footer.add_theme_color_override("font_color", DIM_COLOR)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(footer)

	# Mouse: right-click anywhere on the panel to close.
	# Added LAST so it's on top of card click handlers (PASS lets clicks
	# propagate to cards, but right-click is consumed here).
	MenuMouseHelper.add_right_click_cancel(self, _close)
	if _atlas != null and is_instance_valid(_atlas):
		move_child(_atlas, -1)  # and stays drawn over the rebuilt list


func _build_card(world: Dictionary, sz: Vector2) -> Control:
	var world_id: int = world.id
	var unlocked: bool = _is_world_unlocked(world_id)
	var completion: Vector2i = _get_completion(world_id) if unlocked else Vector2i(0, 0)
	var pct: int = int(float(completion.x) / float(max(completion.y, 1)) * 100.0)
	var is_current: bool = world_id == _current_world

	var k := _k
	var card := Control.new()
	card.custom_minimum_size = sz
	card.size = sz

	# Background
	var bg := ColorRect.new()
	bg.name = "CardBG"
	bg.color = PANEL_COLOR
	bg.size = sz
	card.add_child(bg)

	# Bevel
	for edge in [
		{"pos": Vector2(0, 0), "size": Vector2(sz.x, 2), "color": BORDER_LIGHT},
		{"pos": Vector2(0, 0), "size": Vector2(2, sz.y), "color": BORDER_LIGHT},
		{"pos": Vector2(0, sz.y - 2), "size": Vector2(sz.x, 2), "color": BORDER_SHADOW},
		{"pos": Vector2(sz.x - 2, 0), "size": Vector2(2, sz.y), "color": BORDER_SHADOW},
	]:
		var r := ColorRect.new()
		r.color = edge.color
		r.position = edge.pos
		r.size = edge.size
		card.add_child(r)

	# Color accent bar (left edge)
	var accent := ColorRect.new()
	accent.color = world.color if unlocked else LOCKED_COLOR
	accent.position = Vector2(2, 2)
	accent.size = Vector2(6, sz.y - 4)
	card.add_child(accent)

	# World number + name
	var title := Label.new()
	if unlocked:
		title.text = "W%d  %s" % [world_id, world.name]
	else:
		title.text = "W%d  ???" % world_id
	title.position = Vector2(16, 8) * k
	title.add_theme_font_size_override("font_size", px(18, k))
	title.size = Vector2(sz.x - 32.0 * k, 24.0 * k)
	title.add_theme_color_override("font_color", TEXT_COLOR if unlocked else LOCKED_COLOR)
	title.clip_text = false
	title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	card.add_child(title)

	# Theme subtitle
	var sub := Label.new()
	sub.text = world.theme if unlocked else "Locked"
	sub.position = Vector2(16, 34) * k
	sub.add_theme_font_size_override("font_size", px(read_size(), k))
	sub.size = Vector2(sz.x - 32.0 * k, 18.0 * k)
	sub.add_theme_color_override("font_color", DIM_COLOR if unlocked else LOCKED_COLOR)
	card.add_child(sub)

	# Progress bar + percentage
	if unlocked and completion.y > 0:
		var bar_w: float = sz.x - 100.0 * k
		var bar_x: float = 16.0 * k
		var bar_y: float = 58.0 * k

		var bar_bg := ColorRect.new()
		bar_bg.color = Color(0.15, 0.15, 0.2)
		bar_bg.position = Vector2(bar_x, bar_y)
		bar_bg.size = Vector2(bar_w, 10.0 * k)
		card.add_child(bar_bg)

		var bar_fill := ColorRect.new()
		bar_fill.color = world.color.darkened(0.2)
		bar_fill.position = Vector2(bar_x, bar_y)
		bar_fill.size = Vector2(bar_w * float(completion.x) / float(completion.y), 10.0 * k)
		card.add_child(bar_fill)

		var pct_label := Label.new()
		pct_label.text = "%d%%" % pct
		pct_label.position = Vector2(bar_x + bar_w + 8.0 * k, bar_y - 4.0 * k)
		pct_label.add_theme_font_size_override("font_size", px(14, k))
		pct_label.size = Vector2(60, 18) * k
		pct_label.add_theme_color_override("font_color", TEXT_COLOR)
		card.add_child(pct_label)

	# Current world indicator
	if is_current:
		var marker := Label.new()
		marker.text = "YOU ARE HERE"
		marker.add_theme_font_size_override("font_size", px(read_size(), k))
		marker.add_theme_color_override("font_color", world.color)
		# RIGHT-ANCHORED BY MEASUREMENT, not by a right-aligned box: a Label's box can hold a minimum cached at the default
		# 16 px (measured 113 px for a 96 px box at 0.8x), and right-aligning inside it pushed the text past the card. Placed
		# left-aligned at (box right edge - text width), the drawn text ends where the authored 120 px box did.
		var f: Font = title.get_theme_font("font")
		var mw: float = f.get_string_size(marker.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px(read_size(), k)).x if f else 120.0 * k
		var right_edge: float = sz.x - 20.0 * k
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		marker.position = Vector2(right_edge - mw, 10.0 * k)
		# A long title reaches the marker once Text Size grows (W2's at the 2.0 cap): drop the marker to the subtitle row,
		# whose world themes are short, ONLY then, so every title that already fits keeps the authored corner.
		if f:
			var title_end: float = title.position.x + f.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
			if title_end + 8.0 * k > marker.position.x:
				marker.position.y = sub.position.y
		card.add_child(marker)

	return card


func _highlight() -> void:
	for i in _world_cards.size():
		var card: Control = _world_cards[i]
		var bg: ColorRect = card.get_node_or_null("CardBG")
		if bg:
			if i == _selected:
				bg.color = Color(0.14, 0.18, 0.28)
			else:
				bg.color = PANEL_COLOR


func _input(event: InputEvent) -> void:
	# Visibility guard — don't process input when the menu is hidden
	# (still in scene tree but not shown).
	if not visible:
		return
	# The open map owns input until it closes.
	if _atlas != null and is_instance_valid(_atlas):
		return

	if event.is_action_pressed("ui_accept") and not event.is_echo():
		open_map(_selected + 1)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close()
		get_viewport().set_input_as_handled()
		return

	# Mouse wheel to navigate (wraps via MenuMouseHelper)
	var wheel_idx := MenuMouseHelper.handle_scroll_wheel(event, _selected, WORLD_DATA.size())
	if wheel_idx >= 0:
		_selected = wheel_idx
		_highlight()
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return

	var cols := 2
	var rows := 3
	var old := _selected

	# MenuNav, not a raw read. This is a GRID, so all four directions matter — and the helper
	# latches the two axes independently, which a single latch would get wrong: holding a vertical
	# would swallow a horizontal step. The echo guard here never saw the stick at all.
	match MenuNav.step(event):
		"ui_up":
			if _selected >= cols:
				_selected -= cols
		"ui_down":
			if _selected + cols < WORLD_DATA.size():
				_selected += cols
		"ui_left":
			if _selected % cols > 0:
				_selected -= 1
		"ui_right":
			if _selected % cols < cols - 1 and _selected + 1 < WORLD_DATA.size():
				_selected += 1

	if _selected != old:
		_highlight()
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()


func _on_card_clicked() -> void:
	open_map(_selected + 1)


## Opens the map of `world_id` over this list; a world with nothing walked or unlocked yet only clicks.
func open_map(world_id: int) -> bool:
	if not _is_world_unlocked(world_id) or not WorldAtlas.has_map(world_id):
		if SoundManager:
			SoundManager.play_ui("menu_select")
		return false
	if SoundManager:
		SoundManager.play_ui("menu_select")
	var view := WorldAtlasView.new()
	view.setup(world_id)
	view.closed.connect(func() -> void: _atlas = null)
	_atlas = view
	add_child(view)
	return true


func _on_card_hovered(idx: int) -> void:
	if idx == _selected:
		return
	_selected = idx
	_highlight()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _close() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()


static func world_name(world_id: int) -> String:
	for w in WORLD_DATA:
		if int(w["id"]) == world_id:
			return str(w["name"])
	return "Unknown"


## 14, or the pixel face's smallest 2x size if larger, so a face change cannot leave this text at its small step.
static func read_size() -> int:
	return maxi(14, UiFont.body_px())
