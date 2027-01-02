extends Control
class_name FastTravelMenu

## FastTravelMenu — player-facing crystal-to-crystal warp (old queue item 4).
##
## Lists save crystals the player has ACTIVATED (GameState.activated_crystals,
## keyed by map_id — a crystal activates the first time you save at it).
## Warping costs gold scaling with world-tier distance. Debug TeleportMenu
## stays separate — this is the diegetic, gated, paid version.
##
## Emits `teleport_requested(map_id, spawn_point)` on a paid pick; the caller
## (SavePoint) routes it to GameLoop._on_area_transition.

signal teleport_requested(map_id: String, spawn_point: String)
signal closed()

## map_id → world tier for cost scaling. Prefix-matched, first hit wins.
const WORLD_TIERS: Dictionary = {
	"overworld": 1, "harmonia": 1, "whispering": 1, "castle": 1,
	"ice_dragon": 1, "fire_dragon": 1, "shadow_dragon": 1, "lightning_dragon": 1,
	"frosthold": 1, "eldertree": 1, "grimhollow": 1, "sandrift": 1, "ironhaven": 1,
	"scriptura": 1, "backwards": 1,
	"tavern": 1, "inn_interior": 1, "shop_interior": 1, "blacksmith": 1,
	"suburban": 2, "maple": 2, "enrichment": 2,
	"steampunk": 3, "brasston": 3,
	"industrial": 4, "rivet": 4, "assembly": 4,
	"futuristic": 5, "node_prime": 5, "root_process": 5,
	"abstract": 6, "vertex": 6, "null_chamber": 6,
}

const BASE_COST: int = 50
const COST_PER_TIER: int = 100

const ROW_HEIGHT: int = 28
const BG_COLOR = Color(0.05, 0.05, 0.10, 0.95)
const PANEL_COLOR = Color(0.10, 0.10, 0.15)
const SELECTED_COLOR = Color(0.20, 0.30, 0.50)
const TEXT_COLOR = Color(1.00, 1.00, 1.00)
const GOLD_COLOR = Color(1.00, 0.90, 0.30)
const DISABLED_COLOR = Color(0.40, 0.40, 0.40)

## Injected by the caller: where the player currently is (excluded + cost anchor).
var current_map_id: String = "overworld"

var _rows: Array = []              # {id, label, spawn, cost, affordable}
var _selected: int = 0
var _highlight_refs: Array = []

## Rows were added to the panel at an absolute y with nothing clipping or scrolling, so past the
## ~16 that fit they drew OUTSIDE the panel while the cursor walked off with them — and the
## subtitle advertises L/R paging, which jumps ten rows at a time into exactly that region.
## 32 crystals are activatable (13 villages + 9 dungeons + 10 overworlds).
## TeleportMenu renders the same destination list through a ScrollContainer; this is that.
var _scroll: ScrollContainer
var _content: Control
var _row_y: Array = []
var _viewport_height: float = 0.0
var _cursor_refs: Array = []


static func world_tier_for(map_id: String) -> int:
	for prefix in WORLD_TIERS:
		if map_id.begins_with(prefix):
			return WORLD_TIERS[prefix]
	return 1


static func travel_cost(from_map: String, to_map: String) -> int:
	return BASE_COST + COST_PER_TIER * abs(world_tier_for(from_map) - world_tier_for(to_map))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_collect_rows()
	_build_ui()
	PadCaptionRefresh.watch(self, _refresh_for_pad)  # the paging hint names the pad; rebuild when it comes, goes or is rebound


## _build_ui appends to the panel and the row refs without clearing, so a pad rebuild clears them first. Rows and selection stay.
func _refresh_for_pad() -> void:
	for c in get_children():
		c.queue_free()
	_highlight_refs.clear()
	_cursor_refs.clear()
	_scroll = null
	_build_ui()


## The spot a fast travel to map_id arrives at: its teleport entry's spot, else "default".
static func spot_for(map_id: String) -> String:
	for dest in TeleportMenu.DESTINATIONS:
		if dest["id"] == map_id:
			return str(dest.get("spawn", "default"))
	return "default"


func _collect_rows() -> void:
	_rows.clear()
	var meta: Dictionary = {}
	for dest in TeleportMenu.DESTINATIONS:
		meta[dest["id"]] = dest
	var gold: int = GameState.get_gold()
	for map_id in GameState.activated_crystals:
		if map_id == current_map_id:
			continue
		var m: Dictionary = meta.get(map_id, {})
		var label: String = m.get("label", str(map_id).replace("_", " ").capitalize())
		var spawn: String = spot_for(map_id)
		var cost: int = travel_cost(current_map_id, map_id)
		_rows.append({"id": map_id, "label": label, "spawn": spawn,
			"cost": cost, "affordable": gold >= cost})
	_rows.sort_custom(func(a, b): return a["cost"] < b["cost"])


## ⛔ DERIVED, UPWARD ONLY, and kept PARALLEL to TeleportMenu's helpers on purpose: these two
## screens render the same destination list and `test_fast_travel_scrolls_to_its_selection` carries
## a ratchet against them diverging. This screen scrolls, so rows may grow freely.
func _tf() -> float:
	return maxf(1.0, float(TextScale.scaled(100)) / 100.0)


func _line_h(base: int) -> float:
	var fnt: Font = get_theme_font("font", "Label")
	return fnt.get_height(TextScale.scaled(base)) if fnt else float(base) + 4.0


func _row_h() -> int:
	return int(maxf(float(ROW_HEIGHT), _line_h(read_size()) + 6.0))


## The right-hand cost column, measured from THE COSTS THIS MENU IS SHOWING. 100 is the authored
## width and the floor. Same shape as TeleportMenu's id column, where a fixed width left the name
## column with exactly ZERO margin at 2.0x -- touching, which a non-overlap check passes.
## The first version measured a made-up "99999 G"; costs are bounded by BASE_COST + COST_PER_TIER
## per tier step, so an invented string reserves space for a price the game cannot charge.
func _cost_col_w() -> float:
	var fnt: Font = get_theme_font("font", "Label")
	if fnt == null:
		return 100.0
	var px: int = TextScale.scaled(read_size())
	var w: float = 0.0
	for row in _rows:
		w = maxf(w, fnt.get_string_size("%d G" % int((row as Dictionary).get("cost", 0)),
			HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return maxf(100.0, w + 8.0)


## The gold readout's band. Gold is UNBOUNDED, so this is the one header value whose width is not
## knowable from a constant -- it is measured from what the player actually holds, floored at the
## authored 120. A fixed box here clips the number a purchase decision depends on.
func _gold_col_w() -> float:
	var fnt: Font = get_theme_font("font", "Label")
	if fnt == null:
		return 120.0
	var w: float = fnt.get_string_size("%d G" % GameState.get_gold(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(read_size())).x
	return maxf(120.0, w + 8.0)


## The name column's left edge, and the gold readout's band in the header.
## The panel widens so the longest shown name keeps a margin from the cost column, as TeleportMenu's does. 0.52 is the authored fraction and the floor.
func _panel_w_frac() -> float:
	var fnt: Font = get_theme_font("font", "Label")
	if size.x <= 0.0 or fnt == null:
		return 0.52
	var name_w: float = 0.0
	for row in _rows:
		name_w = maxf(name_w, fnt.get_string_size(str((row as Dictionary).get("label", "")),
			HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(read_size())).x)
	# name column + name width + an 8 px margin + the cost column and its 10 px inset + the list's 32 px of panel padding.
	var needed: float = _name_x() + name_w + 8.0 + _cost_col_w() + 10.0 + 32.0
	return clampf(needed / size.x, 0.52, 0.96)


func _name_x() -> float:
	return maxf(26.0, 26.0 * _tf())


func _sub_y() -> float:
	return 32.0 * _tf()


func _list_top() -> float:
	return maxf(60.0, _sub_y() + _line_h(11) + 6.0)


func _build_ui() -> void:
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	MenuMouseHelper.add_right_click_cancel(bg, _close)

	var panel = Control.new()
	var pw: float = _panel_w_frac()
	panel.position = Vector2(size.x * (1.0 - pw) * 0.5, size.y * 0.14)
	panel.size = Vector2(size.x * pw, size.y * 0.72)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)
	RetroPanel.add_border(panel, panel.size, RetroPanel.BORDER_LIGHT, RetroPanel.BORDER_SHADOW)

	var title = Label.new()
	title.text = "CRYSTAL WARP"
	title.position = Vector2(16, 8)
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", Color(0.55, 0.80, 1.0))
	panel.add_child(title)

	var gold_label = Label.new()
	gold_label.text = "%d G" % GameState.get_gold()
	gold_label.position = Vector2(panel.size.x - _gold_col_w() - 16.0, 10)
	gold_label.size = Vector2(_gold_col_w(), _line_h(14) + 6.0)
	gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_label.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
	gold_label.add_theme_color_override("font_color", GOLD_COLOR)
	panel.add_child(gold_label)

	var sub = Label.new()
	sub.text = "Warp between attuned crystals — cost scales with distance    (%s/%s to page)" % [
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"),
	]
	sub.text = KeyLabel.on_tv(sub.text, true).replace("()", "").strip_edges()
	sub.position = Vector2(16, _sub_y())
	sub.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
	sub.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(sub)

	if _rows.is_empty():
		var empty = Label.new()
		empty.text = "No other attuned crystals yet.\nSave at crystals across the worlds to attune them."
		empty.position = Vector2(16, 72)
		empty.size = Vector2(panel.size.x - 32, 60)
		empty.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
		empty.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty)
		return

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(16, _list_top())
	_scroll.size = Vector2(panel.size.x - 32, panel.size.y - _list_top() - 8.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(_scroll)
	_viewport_height = _scroll.size.y

	_content = Control.new()
	_content.custom_minimum_size = Vector2(_scroll.size.x, _rows.size() * _row_h())
	_scroll.add_child(_content)

	_row_y.clear()
	var y: float = 0.0
	for i in range(_rows.size()):
		var row = _rows[i]
		var item = Control.new()
		item.position = Vector2(0, y)
		item.size = Vector2(_scroll.size.x, _row_h() - 2)
		item.mouse_filter = Control.MOUSE_FILTER_STOP

		var hl = ColorRect.new()
		hl.color = Color.TRANSPARENT
		hl.size = item.size
		item.add_child(hl)

		var cursor = Label.new()
		cursor.text = "  "
		cursor.position = Vector2(4, 3)
		cursor.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
		cursor.add_theme_color_override("font_color", Color.YELLOW)
		item.add_child(cursor)

		var name_label = Label.new()
		name_label.text = row["label"]
		name_label.position = Vector2(_name_x(), 3)
		name_label.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
		name_label.add_theme_color_override("font_color",
			TEXT_COLOR if row["affordable"] else DISABLED_COLOR)
		item.add_child(name_label)

		var cost_label = Label.new()
		cost_label.text = "%d G" % row["cost"]
		cost_label.position = Vector2(item.size.x - _cost_col_w() - 10.0, 3)
		cost_label.size = Vector2(_cost_col_w(), _row_h() - 6)
		cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost_label.add_theme_font_size_override("font_size", TextScale.scaled(read_size()))
		cost_label.add_theme_color_override("font_color",
			GOLD_COLOR if row["affordable"] else DISABLED_COLOR)
		item.add_child(cost_label)

		## One height for the click target and the drawn row.
		MenuMouseHelper.make_clickable(item, i, int(item.size.x), _row_h() - 2,
			_on_row_click.bind(i), _on_row_hover.bind(i))

		_content.add_child(item)
		_highlight_refs.append(hl)
		_cursor_refs.append(cursor)
		_row_y.append(y)
		y += _row_h()

	_update_selection()


func _input(event: InputEvent) -> void:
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
	# Attuned crystals accumulate all game, so this list grows; same page jump as every other long menu.
	elif page != 0:
		_move(page * MenuPaging.PAGE_ROWS)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_pick()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close()
		get_viewport().set_input_as_handled()


func _move(delta: int) -> void:
	if _rows.is_empty():
		return
	var n = _rows.size()
	_selected = ((_selected + delta) % n + n) % n
	_update_selection()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _update_selection() -> void:
	for i in range(_highlight_refs.size()):
		_highlight_refs[i].color = SELECTED_COLOR if i == _selected else Color.TRANSPARENT
		_cursor_refs[i].text = "▶ " if i == _selected else "  "
	_scroll_selection_into_view()


## Keep the selected crystal on screen. Without this, L/R paging moves the cursor ten rows into
## territory the panel does not show.
func _scroll_selection_into_view() -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	if _selected < 0 or _selected >= _row_y.size():
		return
	var row_y: float = _row_y[_selected]
	var view_top: float = _scroll.scroll_vertical
	var view_bot: float = view_top + _viewport_height - _row_h()
	if row_y < view_top:
		_scroll.scroll_vertical = int(row_y)
	elif row_y > view_bot:
		_scroll.scroll_vertical = int(row_y - _viewport_height + _row_h())


func _pick() -> void:
	if _rows.is_empty() or _selected >= _rows.size():
		return
	var row = _rows[_selected]
	if not row["affordable"]:
		if SoundManager:
			SoundManager.play_ui("menu_error")
		return
	if not GameState.spend_gold(row["cost"]):
		if SoundManager:
			SoundManager.play_ui("menu_error")
		return
	if SoundManager:
		SoundManager.play_ui("menu_select")
		# crystal-to-crystal dimensional whoosh (cowir-sfx msg 2160)
		SoundManager.play_ui("portal_enter")
	teleport_requested.emit(row["id"], row["spawn"])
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
