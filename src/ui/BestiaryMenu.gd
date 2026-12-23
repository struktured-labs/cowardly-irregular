extends Control
class_name BestiaryMenu

## BestiaryMenu — discovered-monster viewer accessible from OverworldMenu.
## Left pane: scrollable list of seen monsters sorted by level.
## Right pane: idle sprite + stats + flavor text.
## D-pad to navigate, B to close.

signal closed()

const BG_COLOR := Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR := Color(0.1, 0.1, 0.15)
const BORDER_LIGHT := RetroPanel.BORDER_LIGHT
const BORDER_SHADOW := RetroPanel.BORDER_SHADOW
const HIGHLIGHT_COLOR := Color(0.2, 0.3, 0.5)
const TEXT_COLOR := Color(1.0, 1.0, 1.0)
const DIM_COLOR := Color(0.6, 0.65, 0.75)
const ACCENT := Color(0.6, 0.85, 1.0)
# Tick 194: dark blue-gray silhouette for undefeated entries (classic Pokémon-style "you've seen it but haven't dropped it").
const SILHOUETTE_COLOR := Color(0.12, 0.14, 0.20, 1.0)

var _entries: Array = []  # from BestiarySystem.get_seen_entries_sorted()
# Tick 267: sort-mode cycle. Press Left to advance: Level → Kills →
# Name → Level. Header gains a "(Sort: <mode>)" suffix when not on
# the default Level mode (avoid noise on first open).
const _SORT_CYCLE: Array[String] = ["level", "kills", "name"]
var _sort_mode_idx: int = 0
var _selected: int = 0
var _row_nodes: Array = []

var _list_container: VBoxContainer = null
var _scroll: ScrollContainer = null
var _detail_name: Label = null
var _detail_epithet: Label = null
var _detail_level: Label = null
var _detail_stats: Label = null
var _detail_weak: Label = null
var _detail_immune: Label = null
var _detail_resist: Label = null
var _detail_rewards: Label = null  # "EXP: N  Gold: G"
var _detail_drops: Label = null    # "Drops: bone 50%, ether 15%"
var _detail_tactic: Label = null   # "One-shot: <authored setup_hint>"
var _detail_flavor: Label = null
var _detail_sprite: AnimatedSprite2D = null
var _detail_sprite_bg: ColorRect = null
var _detail_placeholder: Label = null
var _count_label: Label = null
## Detail body scrolls when enlarged text (or a wrapping one-shot hint) is taller than the pane.
var _detail_scroll: ScrollContainer = null
var _detail_content: Control = null
var _footer: Label = null
var _footer_base: String = ""
## Reserved after the longest hint is measured, so a scroll suffix cannot grow the footer into the panes.
var _footer_slot: Rect2 = Rect2()
var _detail_stick_y: float = 0.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_entries = BestiarySystem.get_seen_entries_sorted(_SORT_CYCLE[_sort_mode_idx])
	_build_ui()
	_refresh_detail()
	PadCaptionRefresh.watch(self, _refresh_footer_for_pad)  # footer names the pad; re-derive it when it comes, goes or is rebound
	# Sizes aren't valid during _build_ui, so defer the first scroll-to-selected
	# until after layout settles to avoid scrolling against zero-size rows.
	call_deferred("_scroll_to_selected")


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)

	var viewport := get_viewport_rect().size
	if viewport.x == 0:
		viewport = Vector2(1280, 720)

	# Title + count in top bar
	var header := Label.new()
	header.name = "ScreenTitle"
	header.text = "Bestiary"
	header.add_theme_font_size_override("font_size", TextScale.scaled(26))
	header.add_theme_color_override("font_color", ACCENT)
	header.clip_text = false
	header.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(header)

	## Tick 148: header now reports BOTH seen and defeated counts so
	## the autobattle player has a progression metric they can scan
	## at a glance. Seen = encountered (full bestiary list size).
	## Defeated = killed (full intel unlocked). Format: "12/88 seen
	## · 7/88 defeated" — em-dash visually anchors the split.
	## Tick 149: narrow viewport (<= 720px wide) collapses to the
	## short form "12/88 seen" to avoid overlap with the "Bestiary"
	## title label (which ends at x=324). Web build can render at
	## arbitrary viewport sizes; without this guard the count text
	## ran into the title at viewports ≤ ~600px.
	var counts: Vector2i = BestiarySystem.discovery_counts()
	var defeated_counts: Vector2i = BestiarySystem.defeat_counts()
	# Tick 263: total kills aggregate. Reads as "· 124 kills" appended
	# to the seen/defeated line so the player sees their cumulative
	# grind tally at a glance — autobattle planners care about this.
	# Hidden when zero (no "· 0 kills" noise) and on narrow viewports
	# where the seen/defeated split is already collapsed for space.
	var total_kills: int = BestiarySystem.total_kills()
	_count_label = Label.new()
	_count_label.name = "ScreenCounter"
	var narrow_viewport: bool = viewport.x <= 720
	if narrow_viewport:
		_count_label.text = "%d/%d seen" % [counts.x, counts.y]
	else:
		var base_text: String = "%d/%d seen · %d/%d defeated" % [counts.x, counts.y, defeated_counts.x, defeated_counts.y]
		if total_kills > 0:
			base_text += " · %d kills" % total_kills
		# Tick 267: surface current sort mode when non-default.
		# Press Left to cycle. Skipped on the default "level" mode
		# to keep the header clean for fresh save / first-open UX.
		var sort_mode: String = _SORT_CYCLE[_sort_mode_idx]
		if sort_mode != "level":
			base_text += " · [Sort: %s]" % sort_mode.capitalize()
		_count_label.text = base_text
	_count_label.add_theme_font_size_override("font_size", TextScale.scaled(16))
	_count_label.add_theme_color_override("font_color", DIM_COLOR)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count_label.clip_text = false
	_count_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(_count_label)
	var header_bottom := MenuChrome.place_header(header, _count_label, viewport.x, 16.0, false, 24.0)

	# Footer is measured before the panes so a two-line hint at 200% does not cover them.
	_footer = Label.new()
	_footer.name = "ScreenFooter"
	_footer_base = _footer_base_text()
	_footer.text = _footer_base + "    Shift+↑↓ / R-Stick: Scroll"
	_footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_footer.add_theme_color_override("font_color", DIM_COLOR)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer)
	_footer_slot = MenuChrome.place_footer(_footer, viewport, 24.0)
	_footer.text = _footer_base
	MenuChrome.fit_footer_text(_footer, _footer_slot)

	var panel_top := header_bottom + 12.0
	var panel_h := maxf(80.0, _footer_slot.position.y - 12.0 - panel_top)

	# Left panel: monster list
	var list_panel := _make_panel(Vector2(24, panel_top), Vector2(viewport.x * 0.35, panel_h))
	add_child(list_panel)

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(12, 12)
	_scroll.size = list_panel.size - Vector2(24, 24)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(_scroll)

	_list_container = VBoxContainer.new()
	_list_container.size_flags_horizontal = SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list_container)

	_populate_list()

	# Right panel: detail view
	var detail_x: float = viewport.x * 0.38 + 24
	var detail_panel := _make_panel(
		Vector2(detail_x, panel_top),
		Vector2(viewport.x - detail_x - 24, panel_h),
	)
	add_child(detail_panel)

	_build_detail(detail_panel)
	# Panes are built after the hint so they can stop above it; keep the hint in front.
	move_child(_footer, get_child_count() - 1)


func _make_panel(pos: Vector2, sz: Vector2) -> Control:
	var panel := Control.new()
	panel.position = pos
	panel.custom_minimum_size = sz
	panel.size = sz

	var bg := ColorRect.new()
	bg.color = PANEL_COLOR
	bg.set_anchors_preset(PRESET_FULL_RECT)
	panel.add_child(bg)

	# Bevel borders
	for edge in [
		{"pos": Vector2(0, 0), "size": Vector2(sz.x, 2), "color": BORDER_LIGHT},
		{"pos": Vector2(0, 0), "size": Vector2(2, sz.y), "color": BORDER_LIGHT},
		{"pos": Vector2(0, sz.y - 2), "size": Vector2(sz.x, 2), "color": BORDER_SHADOW},
		{"pos": Vector2(sz.x - 2, 0), "size": Vector2(2, sz.y), "color": BORDER_SHADOW},
	]:
		var rect := ColorRect.new()
		rect.color = edge.color
		rect.position = edge.pos
		rect.size = edge.size
		panel.add_child(rect)

	return panel


func _populate_list() -> void:
	for child in _list_container.get_children():
		child.queue_free()
	_row_nodes.clear()

	if _entries.is_empty():
		var empty := Label.new()
		empty.text = "No monsters discovered yet.\nEncounter them in battle to fill the Bestiary."
		empty.add_theme_font_size_override("font_size", TextScale.scaled(15))
		empty.add_theme_color_override("font_color", DIM_COLOR)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(0, 80)
		_list_container.add_child(empty)
		return

	for entry in _entries:
		var row := Label.new()
		row.text = "  Lv %d  %s" % [entry.level, entry.name]
		row.add_theme_font_size_override("font_size", TextScale.scaled(17))
		row.add_theme_color_override("font_color", TEXT_COLOR)
		row.custom_minimum_size = Vector2(0, 28)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.clip_text = false
		row.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_list_container.add_child(row)
		_row_nodes.append(row)
		# Mouse: hover-to-select + click-to-confirm. Use the row index AT
		# THE TIME OF BUILD, not the live _row_nodes.size() — late-binding
		# would resolve to the final size for every row.
		var idx: int = _row_nodes.size() - 1
		var btn := Button.new()
		btn.flat = true
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.mouse_entered.connect(_on_row_hover.bind(idx))
		btn.pressed.connect(_on_row_click.bind(idx))
		row.add_child(btn)

	_selected = clamp(_selected, 0, _row_nodes.size() - 1)
	_highlight_row()


func _highlight_row() -> void:
	## Tick 147: dimmed text + leading "?" for seen-but-not-defeated.
	## Quick visual scan reveals which entries are full-intel vs
	## sighting-only.
	for i in _row_nodes.size():
		var row: Label = _row_nodes[i]
		if not is_instance_valid(row):
			continue
		var entry: Dictionary = _entries[i]
		var defeated: bool = bool(entry.get("defeated", false))
		var name_token: String = entry.name if defeated else "? " + entry.name
		if i == _selected:
			row.add_theme_color_override("font_color", ACCENT)
			row.text = "▸ Lv %d  %s" % [entry.level, name_token]
		else:
			## Dim un-defeated entries to ~55% brightness so the list
			## visually separates "killed" from "merely seen".
			var color: Color = TEXT_COLOR if defeated else Color(TEXT_COLOR.r * 0.55, TEXT_COLOR.g * 0.55, TEXT_COLOR.b * 0.55, TEXT_COLOR.a)
			row.add_theme_color_override("font_color", color)
			row.text = "  Lv %d  %s" % [entry.level, name_token]


func _scroll_to_selected() -> void:
	# Keep the highlighted row inside the visible window so keyboard/gamepad
	# navigation doesn't lose track of the selection as it scrolls off-screen.
	if _scroll == null:
		return
	if _selected < 0 or _selected >= _row_nodes.size():
		return
	if not is_instance_valid(_row_nodes[_selected]):
		return
	_scroll.ensure_control_visible(_row_nodes[_selected])


func _build_detail(parent: Control) -> void:
	# Inset past the 2px bevel so the scrollbar does not paint over the frame.
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.position = Vector2(2, 2)
	_detail_scroll.size = parent.size - Vector2(4, 4)
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	parent.add_child(_detail_scroll)
	_detail_content = Control.new()
	_detail_content.custom_minimum_size = _detail_scroll.size
	_detail_content.size = _detail_scroll.size
	_detail_scroll.add_child(_detail_content)
	var host := _detail_content
	var margin := 20
	var sprite_size := 180

	# Sprite preview background square (upper-left of detail panel)
	_detail_sprite_bg = ColorRect.new()
	_detail_sprite_bg.color = Color(0.02, 0.03, 0.08, 0.8)
	_detail_sprite_bg.position = Vector2(margin, margin)
	_detail_sprite_bg.size = Vector2(sprite_size, sprite_size)
	host.add_child(_detail_sprite_bg)

	_detail_sprite = AnimatedSprite2D.new()
	_detail_sprite.position = _detail_sprite_bg.position + _detail_sprite_bg.size * 0.5
	host.add_child(_detail_sprite)

	_detail_placeholder = Label.new()
	_detail_placeholder.text = "?"
	_detail_placeholder.position = _detail_sprite_bg.position
	_detail_placeholder.size = _detail_sprite_bg.size
	_detail_placeholder.add_theme_font_size_override("font_size", TextScale.scaled(96))
	_detail_placeholder.add_theme_color_override("font_color", Color(0.35, 0.4, 0.5))
	_detail_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_placeholder.visible = false
	host.add_child(_detail_placeholder)
	_seat_placeholder_glyph()
	call_deferred("_seat_placeholder_glyph")

	var text_x: float = margin + sprite_size + 20
	var text_w: float = _detail_scroll.size.x - text_x - margin

	_detail_name = Label.new()
	_detail_name.position = Vector2(text_x, margin)
	_detail_name.size = Vector2(text_w, 32)
	_detail_name.add_theme_font_size_override("font_size", TextScale.scaled(24))
	_detail_name.add_theme_color_override("font_color", ACCENT)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_name.clip_text = false
	_detail_name.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_name)

	_detail_epithet = Label.new()
	_detail_epithet.position = Vector2(text_x, margin + 32)
	_detail_epithet.size = Vector2(text_w, 22)
	_detail_epithet.add_theme_font_size_override("font_size", TextScale.scaled(15))
	_detail_epithet.add_theme_color_override("font_color", DIM_COLOR)
	_detail_epithet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_epithet.clip_text = false
	_detail_epithet.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_epithet)

	_detail_level = Label.new()
	_detail_level.position = Vector2(text_x, margin + 58)
	_detail_level.size = Vector2(text_w, 22)
	_detail_level.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_level.add_theme_color_override("font_color", TEXT_COLOR)
	_detail_level.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_level.clip_text = false
	_detail_level.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_level)

	_detail_stats = Label.new()
	_detail_stats.position = Vector2(text_x, margin + 86)
	_detail_stats.size = Vector2(text_w, 48)
	_detail_stats.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_stats.add_theme_color_override("font_color", TEXT_COLOR)
	_detail_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.add_child(_detail_stats)

	_detail_weak = Label.new()
	_detail_weak.position = Vector2(text_x, margin + 140)
	_detail_weak.size = Vector2(text_w, 24)
	_detail_weak.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_weak.add_theme_color_override("font_color", Color(1.0, 0.6, 0.6))
	_detail_weak.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_weak.clip_text = false
	_detail_weak.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_weak)

	_detail_immune = Label.new()
	_detail_immune.position = Vector2(text_x, margin + 152)
	_detail_immune.size = Vector2(text_w, 24)
	_detail_immune.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_immune.add_theme_color_override("font_color", Color(0.533, 0.667, 1.0))
	_detail_immune.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_immune.clip_text = false
	_detail_immune.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_immune)

	_detail_resist = Label.new()
	_detail_resist.position = Vector2(text_x, margin + 164)
	_detail_resist.size = Vector2(text_w, 24)
	_detail_resist.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_resist.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	_detail_resist.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_resist.clip_text = false
	_detail_resist.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_resist)

	# Rewards (EXP + Gold) — high-priority autobattle/autogrind intel so
	# players can plan farming runs. Amber color matches gold counter in
	# PartyStatusScreen for visual "progression resources" consistency.
	_detail_rewards = Label.new()
	_detail_rewards.position = Vector2(text_x, margin + 188)
	_detail_rewards.size = Vector2(text_w, 22)
	_detail_rewards.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_rewards.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	_detail_rewards.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_rewards.clip_text = false
	_detail_rewards.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	host.add_child(_detail_rewards)

	# Drop table with chance percentages, autowrap so a long droplist
	# wraps below the sprite area instead of overflowing the panel.
	_detail_drops = Label.new()
	_detail_drops.position = Vector2(text_x, margin + 212)
	_detail_drops.size = Vector2(text_w, 32)
	_detail_drops.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_drops.add_theme_color_override("font_color", Color(0.85, 0.9, 0.75))
	_detail_drops.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.add_child(_detail_drops)

	_detail_tactic = Label.new()
	_detail_tactic.position = Vector2(text_x, margin + 244)
	_detail_tactic.size = Vector2(text_w, 44)
	_detail_tactic.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_detail_tactic.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	_detail_tactic.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	host.add_child(_detail_tactic)

	# Flavor text sits below the sprite & stats, full width
	_detail_flavor = Label.new()
	_detail_flavor.position = Vector2(margin, margin + sprite_size + 20)
	_detail_flavor.size = Vector2(_detail_scroll.size.x - margin * 2, _detail_scroll.size.y - sprite_size - margin * 3 - 12)
	_detail_flavor.add_theme_font_size_override("font_size", TextScale.scaled(15))
	_detail_flavor.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	_detail_flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_flavor.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	host.add_child(_detail_flavor)


func _refresh_detail() -> void:
	if _entries.is_empty() or _selected < 0 or _selected >= _entries.size():
		_detail_name.text = ""
		_detail_epithet.text = ""
		_detail_level.text = ""
		_detail_stats.text = ""
		_detail_weak.text = ""
		_detail_immune.text = ""
		_detail_resist.text = ""
		_detail_rewards.text = ""
		_detail_drops.text = ""
		_detail_flavor.text = ""
		_detail_sprite.visible = false
		_detail_placeholder.visible = true
		return

	var entry: Dictionary = _entries[_selected]
	## Tick 147: seen-but-not-defeated = intel withheld. Player sees
	## the silhouette + name + level (gleaned from sighting) but
	## stats / weaknesses / resistances / rewards / drops show "???"
	## until they actually kill it. Makes the bestiary feel like
	## progression — discover → defeat → unlock full intel.
	var defeated: bool = bool(entry.get("defeated", false))
	_detail_name.text = entry.name
	_detail_epithet.text = entry.epithet if entry.epithet != "" else ""
	_detail_level.text = "Level %d" % entry.level

	if defeated:
		var stats: Dictionary = entry.stats
		# M.DEF earns its place here: magic damage divides by magic_defense,
		# not defense (the is_magical branch of Combatant.take_damage), and
		# Protect no longer mitigates magic — so DEF alone tells a player
		# nothing about how a caster will land. All 98 monsters carry an
		# explicit magic_defense; this panel was never updated when the
		# stat went live.
		_detail_stats.text = "HP %d   MP %d   ATK %d   DEF %d   MAG %d   M.DEF %d   SPD %d" % [
			stats.get("max_hp", 0),
			stats.get("max_mp", 0),
			stats.get("attack", 0),
			stats.get("defense", 0),
			stats.get("magic", 0),
			# Mirror Combatant's fallback exactly (int(defense * 0.5)) so the
			# bestiary can never advertise a number combat doesn't use.
			stats.get("magic_defense", int(stats.get("defense", 0) * 0.5)),
			stats.get("speed", 0),
		]
		_detail_weak.text = "Weak: %s" % (", ".join(_caps(entry.weaknesses)) if not entry.weaknesses.is_empty() else "—")
		var raw_imm: Variant = entry.get("immunities", [])
		var immunities: Array = raw_imm if raw_imm is Array else []
		_detail_immune.text = "Immune: %s" % (", ".join(_caps(immunities)) if not immunities.is_empty() else "—")
		_detail_resist.text = "Resist: %s" % (", ".join(_caps(entry.resistances)) if not entry.resistances.is_empty() else "—")
		var exp_r: int = int(entry.get("exp_reward", 0))
		var gold_r: int = int(entry.get("gold_reward", 0))
		# Tick 262: per-monster kill counter — autobattle-planning hint
		# ("how many bones have I farmed off this slime?"). Only shown
		# in the defeated branch since the count is by definition 0 for
		# seen-but-not-killed. Reads "Killed: X" appended to rewards.
		var defeat_count: int = int(entry.get("defeat_count", 0))
		var rewards_text: String = "EXP: %d   Gold: %d G" % [exp_r, gold_r]
		if defeat_count > 0:
			rewards_text += "   Killed: %d" % defeat_count
		_detail_rewards.text = rewards_text
		_detail_drops.text = _format_drops(entry.get("drops", []), entry.get("one_shot_reward", null))
		# The authored one-shot tactic, shown only once the player has actually beaten
		# the monster — it is advice about a fight you have had, not a spoiler for one
		# you have not. Blank for the 56 monsters with no one_shot block.
		var hint: String = str(entry.get("one_shot_hint", ""))
		_detail_tactic.text = ("One-shot: %s" % hint) if hint != "" else ""
	else:
		_detail_stats.text = "HP ???   MP ???   ATK ???   DEF ???   MAG ???   M.DEF ???   SPD ???"
		_detail_weak.text = "Weak: ???"
		_detail_immune.text = "Immune: ???"
		_detail_resist.text = "Resist: ???"
		_detail_rewards.text = "EXP: ???   Gold: ???"
		_detail_drops.text = "Drops: ???   (defeat to unlock)"
		_detail_tactic.text = ""

	# Tick 193: flavor area now actually displays flavor (silent bug — never assigned in positive path) + prepends location hint for completionist navigation.
	# Tick 260: adds "Last seen: <location>" derived from the most recent
	# encounter (mark_seen / mark_defeated forwards MapSystem.current_map
	# _id). Shown only when non-empty AND the player has actually engaged
	# (defeated path or any seen-record carrying location data).
	var pools: Array = entry.get("pools", [])
	var last_location: String = str(entry.get("last_location", ""))
	var flavor: String = str(entry.get("flavor", ""))
	var blocks: PackedStringArray = []
	if pools.size() > 0:
		blocks.append("Found in: %s" % ", ".join(PackedStringArray(pools)))
	if last_location != "":
		blocks.append("Last seen: %s" % last_location)
	if flavor != "":
		blocks.append(flavor)
	_detail_flavor.text = "\n\n".join(blocks)

	_reflow_detail_column()
	if _detail_scroll != null:
		_detail_scroll.scroll_vertical = 0
	_load_sprite(entry.id)
	# Tick 194: silhouette undefeated entries so the visual gate matches the text intel gate (tick 147 docstring said "silhouette" but sprite shipped full-color).
	_detail_sprite.modulate = Color.WHITE if defeated else SILHOUETTE_COLOR


## Stack the detail column from MEASURED text height, not fixed offsets.
##
## Every y here used to be a literal (stats at +86 in a 48px box, weak at
## +140, resist at +164 …), which encodes an assumption that each label is
## exactly one line tall. Two things broke that:
##
##   * the x10 stat rescale — max_hp reached 16500, so the stat string got
##     long enough to wrap;
##   * TextScale, which multiplies every font by a PLAYER-CHOSEN
##     accessibility factor (0.8 / 1.0 / 1.25 / 1.5 / 2.0) while the boxes
##     stayed fixed.
##
## Measured on the shipped build before this fix, worst-case stat line:
##   scale 1.00  1 line   29px in a 48px box   fits
##   scale 1.50  2 lines  88px in a 48px box   40px cut off
##   scale 2.00  2 lines 116px in a 48px box   68px cut off
##
## So a player who enlarged the text — the players who most need to read it
## — lost half of every monster's stats, and the overflow ran under Weak and
## Resist. Stacking from the measured text height needs no per-scale constants,
## which is the point: a threshold tuned for 2.0 would just break again at
## the next preset.
##
## Flavor is full width, so it has to start BELOW this column. It used to sit
## at a fixed y under the sprite (margin + 180 + 20). Immune, the kill tally,
## and the one-shot hint grew the column past that line, and at the default
## text size Resist, EXP/Gold, the drop rates, and the tactic drew on top of
## the paragraph. The tactic's own y was a literal too, so a wrapping drop
## line landed on the hint.
##
## Height is lines * line_height PLUS the theme line_spacing between lines.
## `lines * line_height` alone is short by spacing * (lines - 1). Measured on
## Mordaine at 125%: the hint wraps to 4 lines, that product is 128px, and the
## label's real minimum is 137px. The extra 9px eats the 6px gap and overlaps
## the lore, whose remaining box is already shorter than one line (0 visible
## lines). A second reflow does not heal it — the formula is stably short.
## At 150% and 200% the correctly sized column is taller than the pane, so
## the lore lives in _detail_scroll instead of being clipped to nothing.
func _reflow_detail_column() -> void:
	_layout_detail_column(0.0)
	if _detail_scroll == null or _detail_flavor == null:
		_sync_scroll_hint()
		return
	var bottom := _detail_flavor.position.y + _detail_flavor.size.y + 12.0
	if bottom > _detail_scroll.size.y + 0.5:
		var gutter := _detail_scroll.get_v_scroll_bar().size.x
		if gutter < 1.0:
			gutter = 12.0
		_layout_detail_column(gutter)
	_fit_detail_content()
	_sync_scroll_hint()


## Stack name through lore. `gutter` is the scrollbar width reserved once the
## body is taller than the pane, so the second pass wraps against the width
## the player will actually have.
func _layout_detail_column(gutter: float) -> void:
	var gap := 6.0
	var margin := 20.0
	var view_w := _detail_scroll.size.x if _detail_scroll != null else 0.0
	if view_w <= 1.0 and _detail_flavor != null and _detail_flavor.get_parent() != null:
		view_w = (_detail_flavor.get_parent() as Control).size.x
	var content_w := maxf(1.0, view_w - gutter)
	var text_x := _detail_name.position.x if _detail_name != null else margin
	var text_w := maxf(1.0, content_w - text_x - margin)
	var full_w := maxf(1.0, content_w - margin * 2.0)
	var y: float = _detail_name.position.y if _detail_name != null else margin
	# Empty rows still take a line. A Label clamps size.y back up to its
	# font height, so collapsing them to 0 leaves the next row underneath.
	for label in [_detail_name, _detail_epithet, _detail_level, _detail_stats, _detail_weak, _detail_immune, _detail_resist, _detail_rewards, _detail_drops, _detail_tactic]:
		if label == null:
			continue
		label.position.y = y
		label.custom_minimum_size = Vector2.ZERO
		label.size.x = text_w
		var h := _text_block_height(label, text_w)
		label.custom_minimum_size = Vector2(0, h)
		label.size.y = h
		y += h + gap
	if _detail_flavor == null:
		return
	var flavor_y := y
	if _detail_sprite_bg != null:
		var under_sprite := _detail_sprite_bg.position.y + _detail_sprite_bg.size.y + margin
		if flavor_y < under_sprite:
			flavor_y = under_sprite
	_detail_flavor.position = Vector2(margin, flavor_y)
	_detail_flavor.custom_minimum_size = Vector2.ZERO
	_detail_flavor.size.x = full_w
	var flavor_h := _text_block_height(_detail_flavor, full_w)
	_detail_flavor.custom_minimum_size = Vector2(0, flavor_h)
	_detail_flavor.size.y = flavor_h
	_detail_flavor.clip_text = true


## Lines times line height, plus the theme's line_spacing between them.
## The shaper's line count does not depend on the label's current height.
## `lines * line_height` alone is short by spacing * (lines - 1), and the
## label then grows into the next row. Take the label minimum too, read
## from a tall box so a short rect cannot hide wrapped lines.
func _text_block_height(label: Label, width: float) -> float:
	var line_h := label.get_line_height()
	var spacing := float(label.get_theme_constant("line_spacing"))
	var lines := 1
	var text := label.text
	if text != "" and width > 1.0:
		var font: Font = label.get_theme_font("font")
		var font_size := label.get_theme_font_size("font_size")
		if font != null and font_size > 0:
			var tp := TextParagraph.new()
			tp.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
			tp.width = width
			tp.add_string(text, font, font_size)
			lines = maxi(1, tp.get_line_count())
	label.size.x = width
	label.size.y = 4000.0
	lines = maxi(lines, label.get_line_count())
	var h := line_h * float(lines) + spacing * float(maxi(0, lines - 1))
	var wanted := label.get_minimum_size().y
	if wanted > h:
		h = wanted
	return h


func _fit_detail_content() -> void:
	if _detail_scroll == null or _detail_content == null or _detail_flavor == null:
		return
	var bottom := _detail_flavor.position.y + _detail_flavor.size.y + 12.0
	var gutter := 0.0
	if bottom > _detail_scroll.size.y + 0.5:
		gutter = _detail_scroll.get_v_scroll_bar().size.x
		if gutter < 1.0:
			gutter = 12.0
	var w := maxf(1.0, _detail_scroll.size.x - gutter)
	_detail_content.custom_minimum_size = Vector2(w, bottom)
	_detail_content.size = Vector2(w, bottom)


func _detail_overflows() -> bool:
	if _detail_scroll == null or _detail_content == null:
		return false
	return _detail_content.custom_minimum_size.y > _detail_scroll.size.y + 1.0


func _footer_base_text() -> String:
	return KeyLabel.on_tv("↑↓ / Wheel: Select    %s/%s: Page    %s / RClick: Close    (hover to preview)" % [
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"),
		InputProfileManager.hint_for_action("ui_cancel")])


## Only the footer names the pad, so a pad change re-derives it in place: no rebuild, so the list, detail and scroll stay put.
func _refresh_footer_for_pad() -> void:
	if _footer == null or not is_instance_valid(_footer):
		return
	_footer_base = _footer_base_text()
	_footer.text = ""
	_sync_scroll_hint()


func _sync_scroll_hint() -> void:
	if _footer == null:
		return
	var text := _footer_base
	if _detail_overflows():
		text += "    Shift+↑↓ / R-Stick: Scroll"
	if _footer.text == text:
		return
	_footer.text = text
	if _footer_slot.size.y > 0.0:
		MenuChrome.fit_footer_text(_footer, _footer_slot)


func _detail_scroll_step() -> float:
	if _detail_flavor != null:
		return maxf(24.0, _detail_flavor.get_line_height())
	return 32.0


func _scroll_detail_by(dy: float) -> void:
	if _detail_scroll == null:
		return
	var bar := _detail_scroll.get_v_scroll_bar()
	var max_offset := 0.0
	if bar != null:
		max_offset = maxf(0.0, bar.max_value - bar.page)
	_detail_scroll.scroll_vertical = int(clampf(_detail_scroll.scroll_vertical + dy, 0.0, max_offset))


func _pointer_scrolls_detail(event: InputEventMouseButton) -> bool:
	if not _detail_overflows() or _detail_scroll == null:
		return false
	return _detail_scroll.get_global_rect().has_point(event.position)


func _process(delta: float) -> void:
	if absf(_detail_stick_y) < 0.5 or not _detail_overflows():
		return
	_scroll_detail_by(_detail_stick_y * 360.0 * delta)


func _format_drops(drops: Array, one_shot) -> String:
	# Tick 195: explicit chance-DESC sort with name-ASC tiebreak so display is stable across saves and monsters.json reorders. Common drops first matches autobattle-planning mental model.
	var rows: Array = []
	for d in drops:
		if not d is Dictionary:
			continue
		var item: String = str(d.get("item", ""))
		var chance: float = float(d.get("chance", 0.0))
		if item == "":
			continue
		rows.append({"item": item, "chance": chance, "name": _resolve_item_display_name(item)})
	rows.sort_custom(func(a, b):
		if a.chance != b.chance:
			return a.chance > b.chance
		return a.name < b.name
	)
	# Tick 256: ★ marks any drop with base chance < 10% (same threshold
	# as tick 250's event_flag_rare_drop_found — consistent semantics
	# across "this is a rare drop" UX). Legend appended only when at
	# least one rare row exists so the legend isn't noise on common-
	# only drop tables.
	var parts: PackedStringArray = []
	var has_rare: bool = false
	for r in rows:
		var pct: int = int(round(r.chance * 100.0))
		var marker: String = " ★" if r.chance < 0.10 else ""
		if marker != "":
			has_rare = true
		parts.append("%s %d%%%s" % [r.name, pct, marker])
	var base: String = "Drops: %s" % (", ".join(parts) if parts.size() > 0 else "—")
	if has_rare:
		base += "   (★ = rare)"
	# one_shot_reward (rare bonus, set in monsters.json for special enemies)
	# appended as "(one-shot: <item>)" so it's visually distinct from the
	# regular percentage drops.
	if one_shot != null and str(one_shot) != "":
		var os_str: String = str(one_shot)
		if os_str != "Null" and os_str != "null":
			base += "   (One-shot: %s)" % _resolve_item_display_name(os_str)
	return base


## Tick 135: thin wrapper around ItemNameResolver. Local helper
## stays to preserve the existing call sites; logic moved to the
## shared resolver so future leak fixes touch one file.
func _resolve_item_display_name(item_id: String) -> String:
	return ItemNameResolver.resolve(item_id)


## The label cannot be shorter than the font, which is taller than the portrait, so control-centering leaves the '?' low. Shift by the drawn glyph instead.
func _seat_placeholder_glyph() -> void:
	if _detail_placeholder == null or _detail_sprite_bg == null:
		return
	var box := Rect2(_detail_sprite_bg.position, _detail_sprite_bg.size)
	_detail_placeholder.position = box.position
	_detail_placeholder.size = box.size
	var ink := _placeholder_ink_local(_detail_placeholder)
	if ink.size.x < 1.0 or ink.size.y < 1.0:
		return
	_detail_placeholder.position += box.get_center() - (_detail_placeholder.position + ink.get_center())


func _placeholder_ink_local(label: Label) -> Rect2:
	var font: Font = label.get_theme_font("font")
	if font == null or label.text.is_empty():
		return Rect2()
	var fs := label.get_theme_font_size("font_size")
	var bounds := label.get_character_bounds(0)
	if bounds.size.x < 1.0 or bounds.size.y < 1.0:
		return Rect2()
	var tp := TextParagraph.new()
	tp.add_string(label.text, font, fs)
	if tp.get_line_count() < 1:
		return Rect2()
	var asc := tp.get_line_ascent(0)
	var dsc := tp.get_line_descent(0)
	var font_h := font.get_height(fs)
	if asc + dsc < font_h:
		var diff := font_h - (asc + dsc)
		asc += diff / 2.0
		dsc += diff - (diff / 2.0)
	var ts := TextServerManager.get_primary_interface()
	var ch := label.text.unicode_at(0)
	for rid in font.get_rids():
		var idx := ts.font_get_glyph_index(rid, fs, ch, 0)
		if idx == 0:
			continue
		var gsz: Vector2 = ts.font_get_glyph_size(rid, Vector2i(fs, 0), idx)
		var goff: Vector2 = ts.font_get_glyph_offset(rid, Vector2i(fs, 0), idx)
		if gsz.x < 1.0 or gsz.y < 1.0:
			continue
		return Rect2(Vector2(bounds.position.x, bounds.position.y + asc) + goff, gsz)
	return Rect2()


func _load_sprite(monster_id: String) -> void:
	var frames: SpriteFrames = HybridSpriteLoader.load_monster_sprite_frames(monster_id)
	if frames == null or frames.get_animation_names().size() == 0:
		_detail_sprite.visible = false
		_detail_placeholder.visible = true
		return

	_detail_sprite.sprite_frames = frames
	var anim := "idle" if frames.has_animation("idle") else frames.get_animation_names()[0]
	_detail_sprite.animation = anim
	_detail_sprite.play(anim)

	# Scale to fit the 180px preview box while preserving aspect
	var tex: Texture2D = frames.get_frame_texture(anim, 0)
	# Facing is DECLARED: manifest flip_h wins, frame size is only the fallback convention
	_detail_sprite.flip_h = HybridSpriteLoader.monster_faces_party(monster_id, tex != null and tex.get_height() <= 128)
	if tex:
		var sz := tex.get_size()
		var max_dim: float = max(sz.x, sz.y)
		if max_dim > 0:
			var target: float = 160.0
			var scale: float = target / max_dim
			_detail_sprite.scale = Vector2(scale, scale)
	_detail_sprite.visible = true
	_detail_placeholder.visible = false


## One owner for a row step, so the two directions cannot drift apart.
## ⛔ THE CUE LIVES HERE. Arrow/stick navigation was SILENT while the page jump in this same file
## beeped and every sibling menu beeps on move — ItemsMenu, AbilitiesMenu, JobMenu, EquipmentMenu.
## On a controller-first game the pad path was the one without feedback.
func _nav_step(step: int) -> void:
	if _row_nodes.is_empty():
		return
	_selected = (_selected + step + _row_nodes.size()) % _row_nodes.size()
	_highlight_row()
	_scroll_to_selected()
	_refresh_detail()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _input(event: InputEvent) -> void:
	if _entries.is_empty():
		if event.is_action_pressed("ui_cancel"):
			_close()
			get_viewport().set_input_as_handled()
		# Right-click cancel even with empty list
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_close()
			get_viewport().set_input_as_handled()
		return
	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis as well as the d-pad, and
	# an axis carries no echo flag — so one stick push used to step the cursor five rows.
	# Shift+arrows and the right stick scroll the detail. Up/down stay on the list —
	# shoulders already page it — so enlarged lore stays reachable without a second focus.
	if event is InputEventKey and event.pressed and (event as InputEventKey).shift_pressed and _detail_overflows():
		var keycode := (event as InputEventKey).keycode
		if keycode == KEY_UP or keycode == KEY_DOWN:
			_scroll_detail_by(_detail_scroll_step() * (-1.0 if keycode == KEY_UP else 1.0))
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadMotion and (event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_Y:
		var axis_value := (event as InputEventJoypadMotion).axis_value
		_detail_stick_y = 0.0 if absf(axis_value) < 0.5 else axis_value
		get_viewport().set_input_as_handled()
		return
	var nav := MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()
	elif page != 0:
		## 113 monsters at one row per press. Clamped, not wrapped like the arrows above: a page jump
		## is "move a screenful", and wrapping from the top to the tail is a different intent.
		var page_from: int = _selected
		_selected = clampi(_selected + page * MenuPaging.PAGE_ROWS, 0, _row_nodes.size() - 1)
		_highlight_row()
		_scroll_to_selected()
		_refresh_detail()
		if SoundManager:
			MenuPaging.play_step_cue(page_from, _selected)
		get_viewport().set_input_as_handled()
	elif nav == "ui_left":
		# Tick 267: cycle sort mode (Level → Kills → Name → Level).
		# Press Left advances; Right could un-cycle but most one-axis
		# cycle UIs are direction-agnostic, so we keep input minimal.
		_sort_mode_idx = (_sort_mode_idx + 1) % _SORT_CYCLE.size()
		_re_sort_and_refresh()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		# Wheel over the overflowing detail scrolls lore; everywhere else the owner steps the list.
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _pointer_scrolls_detail(event):
				var wheel_dir := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
				_scroll_detail_by(_detail_scroll_step() * 3.0 * wheel_dir)
			else:
				_nav_step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_close()
			get_viewport().set_input_as_handled()


func _on_row_hover(idx: int) -> void:
	if idx < 0 or idx >= _row_nodes.size():
		return
	if idx == _selected:
		return
	_selected = idx
	_highlight_row()
	_scroll_to_selected()
	_refresh_detail()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _on_row_click(idx: int) -> void:
	# Hover already moves selection; click is a confirm — but bestiary
	# has no "confirm" action, just close on a second click of the same row.
	if idx < 0 or idx >= _row_nodes.size():
		return
	if idx == _selected:
		# Already selected — could expand detail or do nothing. Nothing for now.
		pass
	else:
		_selected = idx
		_highlight_row()
		_scroll_to_selected()
		_refresh_detail()


func _close() -> void:
	closed.emit()
	queue_free()


# Tick 267: re-fetch entries with the current sort mode then rebuild
# the list. Resets selection to top so the player sees the new
# leader of the sort. Detail panel + scroll re-sync via the normal
# _build_ui flow.
func _re_sort_and_refresh() -> void:
	_entries = BestiarySystem.get_seen_entries_sorted(_SORT_CYCLE[_sort_mode_idx])
	_selected = 0
	for child in get_children():
		child.queue_free()
	_build_ui()
	_refresh_detail()
	call_deferred("_scroll_to_selected")


## Capitalize element ids for display — matches BattleUIManager's "Weak: Fire" casing.
func _caps(ids: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	for e in ids:
		out.append(str(e).capitalize())
	return out
