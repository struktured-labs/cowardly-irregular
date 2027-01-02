extends Control
class_name TeleportMenu

## TeleportMenu — destination picker for field Teleport and Debug Teleport.
## Reusable from OverworldMenu and SettingsMenu (and any future entry point).
## Supports gamepad, keyboard, AND mouse — fully accessible per project rule.
##
## Emits `teleport_requested(map_id, spawn_point)` when the user picks a
## destination. Caller should connect, close us via `closed` (or directly
## emit it), and route the request to GameLoop._on_teleport_requested.

signal teleport_requested(map_id: String, spawn_point: String)
signal closed()

const DESTINATIONS: Array = [
	# --- World 1: Medieval ---
	{"id": "overworld",              "label": "Medieval Overworld",   "spawn": "default",     "section": "World 1: Medieval"},
	{"id": "harmonia_village",       "label": "Harmonia Village",     "spawn": "default",     "section": ""},
	{"id": "whispering_cave",        "label": "Whispering Cave",      "spawn": "default",     "section": ""},
	{"id": "castle_harmonia",        "label": "Castle Harmonia (Mordaine)", "spawn": "default", "section": ""},
	# --- World 2: Suburban ---
	{"id": "suburban_overworld",     "label": "Suburban Sprawl",      "spawn": "entrance",    "section": "World 2: Suburban"},
	{"id": "maple_heights_village",  "label": "Maple Heights",        "spawn": "default",     "section": ""},
	{"id": "suburban_underground",   "label": "Suburban Underground", "spawn": "default",     "section": ""},
	# --- World 3: Steampunk ---
	{"id": "steampunk_overworld",    "label": "Steampunk Region",     "spawn": "default",     "section": "World 3: Steampunk"},
	{"id": "brasston_village",       "label": "Brasston",             "spawn": "default",     "section": ""},
	{"id": "steampunk_mechanism",    "label": "The Grand Mechanism",  "spawn": "default",     "section": ""},
	# --- World 4: Industrial ---
	{"id": "industrial_overworld",   "label": "Industrial Zone",      "spawn": "entrance",    "section": "World 4: Industrial"},
	{"id": "rivet_row_village",      "label": "Rivet Row",            "spawn": "default",     "section": ""},
	{"id": "assembly_core",          "label": "Assembly Core",        "spawn": "default",     "section": ""},
	# --- World 5: Futuristic ---
	{"id": "futuristic_overworld",   "label": "Futuristic Plane",     "spawn": "entrance",    "section": "World 5: Futuristic"},
	{"id": "node_prime_village",     "label": "Node Prime",           "spawn": "default",     "section": ""},
	{"id": "root_process",           "label": "Root Process",         "spawn": "default",     "section": ""},
	# --- World 6: Abstract ---
	{"id": "abstract_overworld",     "label": "Abstract Domain",      "spawn": "entrance",    "section": "World 6: Abstract"},
	{"id": "vertex_village",         "label": "The Vertex",           "spawn": "default",     "section": ""},
	{"id": "null_chamber",           "label": "Null Chamber",         "spawn": "default",     "section": ""},
	# --- Dragon caves (W1 sub-dungeons placed on the medieval overworld) ---
	{"id": "ice_dragon_cave",        "label": "Glacial Sanctum",      "spawn": "default",     "section": "Dragon Caves (W1)"},
	{"id": "fire_dragon_cave",       "label": "Infernal Grotto",      "spawn": "default",     "section": ""},
	{"id": "shadow_dragon_cave",     "label": "Abyssal Hollow",       "spawn": "default",     "section": ""},
	{"id": "lightning_dragon_cave",  "label": "Stormspire Cavern",    "spawn": "default",     "section": ""},
	{"id": "backwards_warren",       "label": "The Backwards Warren", "spawn": "default",     "section": ""},
	# --- Other villages ---
	{"id": "frosthold_village",      "label": "Frosthold Village",    "spawn": "default",     "section": "More Villages"},
	{"id": "eldertree_village",      "label": "Eldertree Village",    "spawn": "default",     "section": ""},
	{"id": "grimhollow_village",     "label": "Grimhollow Village",   "spawn": "default",     "section": ""},
	{"id": "sandrift_village",       "label": "Sandrift Village",     "spawn": "default",     "section": ""},
	{"id": "ironhaven_village",      "label": "Ironhaven Village",    "spawn": "default",     "section": ""},
	# --- Interiors ---
	{"id": "tavern_interior",        "label": "Tavern (Harmonia)",    "spawn": "entrance",     "section": "Interiors"},
	{"id": "harmonia_chapel",        "label": "Chapel (Harmonia)",    "spawn": "entrance",    "section": ""},
	{"id": "harmonia_library",       "label": "Library (Harmonia)",   "spawn": "entrance",    "section": ""},
	{"id": "eldertree_hollow",       "label": "The Hollow (Eldertree)","spawn": "entrance",   "section": ""},
	{"id": "frosthold_warden_hut",   "label": "Warden's Hut (Frosthold)","spawn": "entrance", "section": ""},
	{"id": "sandrift_glassmaker",    "label": "Glassmaker (Sandrift)", "spawn": "entrance",    "section": ""},
	{"id": "grimhollow_witch_hut",   "label": "Witch's Hut (Grimhollow)","spawn": "entrance",  "section": ""},
	{"id": "ironhaven_watchtower",   "label": "Watchtower (Ironhaven)","spawn": "entrance",  "section": ""},
	{"id": "maple_heights_arcade",   "label": "Arcade (Maple Heights)","spawn": "entrance",   "section": ""},
	{"id": "brasston_clockwork_loft","label": "Clockwork Loft (Brasston)","spawn": "entrance","section": ""},
	{"id": "rivet_row_union_hall",   "label": "Union Hall (Rivet Row)", "spawn": "entrance",    "section": ""},
	{"id": "node_prime_daemon_lounge","label": "Daemon Lounge (Node Prime)","spawn": "entrance","section": ""},
	{"id": "vertex_threshold",       "label": "The Threshold (Vertex)","spawn": "entrance",   "section": ""},
	# --- Scriptura capital district (W1) ---
	{"id": "scriptura_plaza",        "label": "Scriptura Plaza",      "spawn": "entrance",    "section": "Scriptura (W1)"},
	{"id": "scriptura_guild",        "label": "Scriptweaver's Guild", "spawn": "entrance",    "section": ""},
	{"id": "scriptura_bookshop",     "label": "Aldrin's Books",       "spawn": "entrance",    "section": ""},
	# --- W2 quest locations ---
	{"id": "maple_heights_strip_mall", "label": "Birchwood Commons (Strip Mall)", "spawn": "entrance", "section": "W2 Quest Spots"},
	{"id": "maple_community_center",   "label": "Community Center (Maple Heights)", "spawn": "entrance", "section": ""},
	{"id": "enrichment_annex",         "label": "Enrichment Annex", "spawn": "entrance", "section": ""},
]

const ROW_HEIGHT: int = 26
const SECTION_HEADER_HEIGHT: int = 24
const ITEM_PADDING_X: int = 24

const BG_COLOR = Color(0.05, 0.05, 0.10, 0.95)
const PANEL_COLOR = Color(0.10, 0.10, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.20, 0.30, 0.50)
const TEXT_COLOR = Color(1.00, 1.00, 1.00)
const SECTION_COLOR = Color(0.85, 0.75, 0.30)
const DISABLED_COLOR = Color(0.40, 0.40, 0.40)
## A destination's area line sits on a row that can be highlighted (disabled grey: ~1.5:1 there).
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)

var _selected: int = 0
var _row_refs: Array = []          # Control nodes per destination
var _highlight_refs: Array = []    # ColorRect highlight per destination
var _cursor_refs: Array = []       # Cursor label per destination
var _row_global_y: Array = []      # Y position (panel-local) per destination, for scroll
var _scroll_offset: float = 0.0
var _content_height: float = 0.0
var _viewport_height: float = 0.0
var _scroll: ScrollContainer
var _content: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()


func _build_ui() -> void:
	PadCaptionRefresh.watch(self, _build_ui)  # the instructions name the pad; rebuild when it comes, goes or is rebound
	for child in get_children():
		child.queue_free()
	_row_refs.clear()
	_highlight_refs.clear()
	_cursor_refs.clear()
	_row_global_y.clear()

	# Full-screen dim background; right-click to cancel.
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	MenuMouseHelper.add_right_click_cancel(bg, _close)

	# Panel — centered, slightly less than full screen for breathing room
	var panel = Control.new()
	panel.position = Vector2((size.x - size.x * _panel_w_frac()) * 0.5, size.y * 0.06)
	panel.size = Vector2(size.x * _panel_w_frac(), size.y * 0.88)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)
	RetroPanel.add_border(panel, panel.size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "DEBUG TELEPORT"
	title.position = Vector2(16, 8)
	if _menu_font():
		title.add_theme_font_override("font", _menu_font())
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", Color.YELLOW)
	panel.add_child(title)

	# Subtitle / instructions (mention all input methods)
	var sub = Label.new()
	sub.name = "Instructions"
	## Wrap and font size are set BEFORE the text: text set first cached a one-line minimum (1018 px at the default size) that the width was clamped up to (adhoc 25890).
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _menu_font():
		sub.add_theme_font_override("font", _menu_font())
	sub.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
	sub.add_theme_color_override("font_color", DISABLED_COLOR)
	sub.text = "Pick a destination — ↑/↓ or Mouse-wheel/Click,  %s/%s to page,  Enter/%s/Click to warp,  Esc/%s/RClick back" % [
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"),
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel"),
	]
	sub.text = KeyLabel.on_tv(sub.text, true)
	sub.position = Vector2(16, _sub_y())
	var sub_font: Font = _menu_font()
	_sub_h = sub_font.get_multiline_string_size(sub.text, HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 32.0, TextScale.scaled(read_size())).y if sub_font else 0.0
	sub.size = Vector2(panel.size.x - 32.0, 0)
	panel.add_child(sub)

	# Scroll container (so list works at any vertical resolution)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(8, _list_top())
	_scroll.size = Vector2(panel.size.x - 16, panel.size.y - _list_top() - 24.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(_scroll)

	_content = Control.new()
	_content.custom_minimum_size = Vector2(panel.size.x - 32, 0)  # Width minus a bit for scrollbar
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_content)

	# Build rows + section headers
	var y: float = 4.0
	var current_section: String = ""
	for i in range(DESTINATIONS.size()):
		var dest = DESTINATIONS[i]
		var section: String = dest.get("section", "")
		if section != "" and section != current_section:
			# Section header
			var header = Label.new()
			header.text = "── %s ──" % section
			header.position = Vector2(8, y)
			if _menu_font():
				header.add_theme_font_override("font", _menu_font())
			header.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
			header.add_theme_color_override("font_color", SECTION_COLOR)
			_content.add_child(header)
			y += _section_h()
			current_section = section
		_row_global_y.append(y)
		_add_row(i, y)
		y += _row_h()

	_content.custom_minimum_size = Vector2(panel.size.x - 32, y + 8)
	_content_height = y + 8
	_viewport_height = _scroll.size.y

	_update_selection()


## ⛔ GEOMETRY DERIVED, UPWARD ONLY -- a text size may not shrink a shipped box, so the factor is
## floored at 1.0 while the FONTS still scale below it. This screen has a ScrollContainer, so a
## taller list is absorbed rather than made unreachable; that is why rows here may grow freely
## where ControlsMenu's had to be capped by the space.
func _tf() -> float:
	return maxf(1.0, float(TextScale.scaled(100)) / 100.0)


func _menu_font() -> Font:
	if UiFont:
		return UiFont.body()
	return get_theme_font("font", "Label")


func _line_h(base: int) -> float:
	var fnt: Font = _menu_font()
	return fnt.get_height(TextScale.scaled(base)) if fnt else float(base) + 4.0


func _row_h() -> int:
	return int(maxf(float(ROW_HEIGHT), _line_h(read_size()) + 6.0))


func _section_h() -> int:
	return int(maxf(float(SECTION_HEADER_HEIGHT), _line_h(read_size()) + 6.0))


## ⛔ THE PANEL WIDENS SO BOTH COLUMNS KEEP ROOM. Measured at 2.0x without this: the longest
## destination name ends at 481 and the id column starts at 481 -- EXACTLY TOUCHING, zero margin.
## A non-overlap arm passes on that and the next slightly longer name overlaps silently, so the
## margin is the thing to guarantee rather than the absence of a collision. 0.64 is the authored
## fraction and the floor.
func _panel_w_frac() -> float:
	if size.x <= 0.0:
		return 0.64
	var fnt: Font = _menu_font()
	var name_w: float = 0.0
	if fnt:
		for dest in DESTINATIONS:
			name_w = maxf(name_w, fnt.get_string_size(str((dest as Dictionary).get("label", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(read_size())).x)
	var needed: float = float(ITEM_PADDING_X) * _tf() + name_w + NAME_ID_GAP * _tf() \
		+ _id_col_w() + 28.0
	return clampf(needed / size.x, 0.64, 0.96)


## The air a destination name keeps between itself and the map-id column.
const NAME_ID_GAP: float = 16.0


## The right-hand map-id column, measured from the ids it actually holds. 216 is the authored width
## and the floor, so 100% is untouched -- and the derivation DOES bind above it: measured
## 216 at 1.0x, 217 at 1.5x, 286 at 2.0x for 'node_prime_daemon_lounge'.
func _id_col_w() -> float:
	var fnt: Font = _menu_font()
	var w: float = 0.0
	if fnt:
		var px: int = TextScale.scaled(read_size())
		for dest in DESTINATIONS:
			w = maxf(w, fnt.get_string_size(str((dest as Dictionary).get("id", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return maxf(216.0, w + 8.0)


## The list's top edge, below the title and subtitle, which both scale.
func _sub_y() -> float:
	return 32.0 * _tf()


## Height of the wrapped instruction line, set while the header is built (0 until then).
var _sub_h: float = 0.0


func _list_top() -> float:
	return maxf(56.0, _sub_y() + maxf(_line_h(11), _sub_h) + 6.0)


func _add_row(idx: int, y: float) -> void:
	var dest = DESTINATIONS[idx]
	var item = Control.new()
	item.position = Vector2(8, y)
	item.size = Vector2(_content.custom_minimum_size.x - 16, _row_h() - 2)
	item.mouse_filter = Control.MOUSE_FILTER_STOP

	var hl = ColorRect.new()
	hl.color = Color.TRANSPARENT
	hl.size = item.size
	item.add_child(hl)

	var cursor = Label.new()
	cursor.text = "  "
	cursor.position = Vector2(4, 2)
	if _menu_font():
		cursor.add_theme_font_override("font", _menu_font())
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	item.add_child(cursor)

	var label = Label.new()
	label.text = dest["label"]
	label.position = Vector2(float(ITEM_PADDING_X) * _tf(), 2)
	if _menu_font():
		label.add_theme_font_override("font", _menu_font())
	label.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	item.add_child(label)

	# Show map_id in light gray, right-aligned, useful as debug reference
	var id_label = Label.new()
	id_label.text = dest["id"]
	id_label.position = Vector2(item.size.x - _id_col_w() - 4.0, 2)
	id_label.size = Vector2(_id_col_w(), _row_h() - 4)
	id_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _menu_font():
		id_label.add_theme_font_override("font", _menu_font())
	id_label.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
	id_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	item.add_child(id_label)

	# Per-row mouse: hover + click both work
	## The click target reads the same height as the drawn row -- two spellings land a click on a
	## different row than the one under the pointer once the rows grow.
	MenuMouseHelper.make_clickable(item, idx, int(item.size.x), _row_h() - 2,
		_on_row_click.bind(idx), _on_row_hover.bind(idx))

	_content.add_child(item)
	_row_refs.append(item)
	_highlight_refs.append(hl)
	_cursor_refs.append(cursor)


func _input(event: InputEvent) -> void:
	# Key + gamepad navigation; mouse handled per-row via MenuMouseHelper
	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis as well as the d-pad, and
	# an axis carries no echo flag — so one stick push used to step the cursor five rows.
	var nav := MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event) + MenuPaging.remote_page(event)
	## The wheel is an Up/Down step (clamped, silent at an end), as in the other long lists; it did nothing here.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		nav = "ui_up" if event.button_index == MOUSE_BUTTON_WHEEL_UP else "ui_down"
	if nav == "ui_up" or nav == "ui_down":
		_move(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()
	# ui_page_up/ui_page_down are Godot built-ins with a KEYBOARD default and no pad binding, so
	# this menu's fast scroll did nothing on a controller. MenuPaging carries both.
	elif page != 0:
		_move(page * MenuPaging.PAGE_ROWS)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_home") and not event.is_echo():
		_selected = 0
		_update_selection()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_end") and not event.is_echo():
		_selected = DESTINATIONS.size() - 1
		_update_selection()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_pick()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close()
		get_viewport().set_input_as_handled()


func _move(delta: int) -> void:
	var n = DESTINATIONS.size()
	_selected = ((_selected + delta) % n + n) % n
	_update_selection()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _update_selection() -> void:
	for i in range(_highlight_refs.size()):
		_highlight_refs[i].color = SELECTED_COLOR if i == _selected else Color.TRANSPARENT
		_cursor_refs[i].text = "▶ " if i == _selected else "  "
	# Auto-scroll to keep selection visible
	if _scroll and _selected < _row_global_y.size():
		var row_y: float = _row_global_y[_selected]
		var view_top = _scroll.scroll_vertical
		var view_bot = view_top + _viewport_height - _row_h()
		if row_y < view_top:
			_scroll.scroll_vertical = int(row_y - 8)
		elif row_y > view_bot:
			_scroll.scroll_vertical = int(row_y - _viewport_height + _row_h() + 8)


func _pick() -> void:
	var dest = DESTINATIONS[_selected]
	print("[TELEPORT] Warping to: %s (%s)" % [dest["label"], dest["id"]])
	if SoundManager:
		SoundManager.play_ui("menu_select")
	teleport_requested.emit(dest["id"], dest["spawn"])
	closed.emit()
	queue_free()


func _on_row_click(idx: int) -> void:
	_selected = idx
	_update_selection()
	_pick()


func _on_row_hover(idx: int) -> void:
	if idx != _selected:
		_selected = idx
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")


func _close() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_cancel")
	closed.emit()
	queue_free()


## 14, or the pixel face's smallest 2x size if larger, so a face change cannot leave this text at its small step.
static func read_size() -> int:
	return maxi(14, UiFont.body_px())
