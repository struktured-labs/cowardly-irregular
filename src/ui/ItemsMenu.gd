extends Control
class_name ItemsMenu

## Items Menu - Use consumable items outside of battle
## Shows inventory on left, item details on right

signal closed()
signal item_used(item_id: String, target: Combatant)

## Party reference
var party: Array = []

## Inventory reference (item_id -> quantity)
var inventory: Dictionary = {}

## UI state
var selected_item_index: int = 0
var selected_target_index: int = 0
var mode: int = 0  # 0 = item list, 1 = target selection
var _item_list: Array = []  # Array of {id, quantity} for display
## Ids that were NEW when the menu opened: their tag stays drawn for this visit even after the cursor clears them.
var _new_at_open: Dictionary = {}
## First visible row of the item window. MenuScroll needs the PREVIOUS offset to decide whether
## the window must move at all, so this is stored rather than recomputed.
var _item_scroll: int = 0
var _item_labels: Array = []
var _target_labels: Array = []

## Style (match SettingsMenu)
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
## In-row information on a row that can be highlighted: readable on SELECTED_COLOR, where the disabled grey is ~1.5:1.
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)
const HEAL_COLOR = Color(0.4, 0.9, 0.4)
const MP_COLOR = Color(0.4, 0.8, 1.0)
const BUFF_COLOR = Color(1.0, 0.8, 0.3)
## Tick 138: OFFENSIVE damage items (bombs, lightning bolts) read
## as physical-damage red-orange — matches AbilitiesMenu's
## PHYSICAL_COLOR semantic. META items (Scriptweaver shards / save
## fragments / reality-edit catalysts) get the same magenta as
## meta abilities so the player visually groups them.
const OFFENSIVE_COLOR = Color(1.0, 0.5, 0.3)
const META_COLOR = Color(0.95, 0.4, 0.95)


func _ready() -> void:
	call_deferred("_build_ui")


func setup(game_party: Array, party_inventory: Dictionary = {}) -> void:
	"""Initialize menu with party and inventory data"""
	party = game_party

	# Aggregate inventory from party members if not provided
	if party_inventory.is_empty():
		for member in party:
			if member.has_method("get") and "inventory" in member:
				for item_id in member.inventory:
					if inventory.has(item_id):
						inventory[item_id] += member.inventory[item_id]
					else:
						inventory[item_id] = member.inventory[item_id]
			elif "inventory" in member:
				for item_id in member.inventory:
					if inventory.has(item_id):
						inventory[item_id] += member.inventory[item_id]
					else:
						inventory[item_id] = member.inventory[item_id]
	else:
		inventory = party_inventory

	_new_at_open.clear()
	if GameState:
		for id in GameState.unseen_items:
			_new_at_open[id] = true

	# Build item list (only usable outside battle)
	_build_item_list()
	call_deferred("_build_ui")


## The one rule for which items this list shows: known, and usable outside battle. OverworldMenu asks it too, so its
## NEW marker never counts an item that has no row here to be seen on.
static func lists_item(item_id: String) -> bool:
	var item_data = ItemSystem.get_item(item_id)
	if item_data.is_empty():
		return false
	return item_data.get("category", ItemSystem.ItemCategory.CONSUMABLE) != ItemSystem.ItemCategory.OFFENSIVE


func _build_item_list() -> void:
	"""Build list of usable items from inventory"""
	_item_list.clear()

	for item_id in inventory:
		if inventory[item_id] <= 0:
			continue

		if not lists_item(str(item_id)):
			continue
		var item_data = ItemSystem.get_item(item_id)

		_item_list.append({
			"id": item_id,
			"quantity": inventory[item_id],
			"data": item_data
		})

	# Sort by category then name
	_item_list.sort_custom(_sort_items)


func _sort_items(a: Dictionary, b: Dictionary) -> bool:
	var cat_a = a["data"].get("category", 0)
	var cat_b = b["data"].get("category", 0)
	if cat_a != cat_b:
		return cat_a < cat_b
	return a["data"]["name"] < b["data"]["name"]


func _build_ui() -> void:
	"""Build the menu UI"""
	PadCaptionRefresh.watch(self, _build_ui)  # footer names the pad; rebuild when it comes, goes or is rebound
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_item_labels.clear()
	_target_labels.clear()

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x == 0:
		viewport_size = Vector2(640, 480)

	var footer = Label.new()
	footer.name = "ScreenFooter"
	var _ok: String = InputProfileManager.hint_for_action("ui_accept")
	var _no: String = InputProfileManager.hint_for_action("ui_cancel")
	## Paging is advertised only in list mode, because only the item list pages — a party of five
	## needs no page jump, and a footer promising one there would be a caption for nothing.
	var _pg: String = "%s/%s" % [InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance")]
	footer.text = ("↑↓: Select  %s: Page  %s/Click: Use  %s/RClick: Back" % [_pg, _ok, _no]) if mode == 0 \
		else ("↑↓: Select Target  %s/Click: Confirm  %s/RClick: Cancel" % [_ok, _no])
	footer.text = KeyLabel.on_tv(footer.text, true)
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	add_child(footer)
	var footer_rect := MenuChrome.place_footer(footer, viewport_size, 16.0)
	var panel_h := maxf(80.0, footer_rect.position.y - 16.0 - 16.0)

	# Panels are parented before their titles so TextScale measures the live font.
	var items_panel = _create_items_panel(Vector2(viewport_size.x * 0.5 - 24, panel_h), Vector2(16, 16))
	var details_panel = _create_details_panel(Vector2(viewport_size.x * 0.5 - 24, panel_h), Vector2(viewport_size.x * 0.5 + 8, 16))
	move_child(footer, get_child_count() - 1)

	# Right-click cancel
	MenuMouseHelper.add_right_click_cancel(bg, func() -> void:
		if mode == 1:
			mode = 0
			_build_ui()
			SoundManager.play_ui("menu_close")
		else:
			_close_menu()
	)

	_update_selection()


func _create_items_panel(panel_size: Vector2, at: Vector2) -> Control:
	"""Create the items list panel"""
	var panel = Control.new()
	panel.size = panel_size
	panel.position = at
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.name = "ScreenTitle"
	title.text = "ITEMS"
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)
	var title_sz := MenuChrome.lock(title)
	title.position = Vector2(8, 4)

	# Item list starts under the title. A fixed 28px row ran through the enlarged title.
	var y_offset = int(title.position.y + title_sz.y + 6.0)
	var item_height = _item_row_height()
	var max_visible = int((panel_size.y - y_offset - 8) / item_height)

	if _item_list.is_empty():
		var empty_label = Label.new()
		empty_label.text = "No items"
		empty_label.position = Vector2(16, y_offset)
		empty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty_label)
	else:
		# WINDOWED. This rendered range(0, max_visible) and highlighted `i == selected_item_index`,
		# so past the first screenful NO row matched: the cursor vanished and the player was using
		# items they could not see. 172 items exist; paging reaches the back half in two pulls.
		_item_scroll = MenuScroll.window_offset(
			selected_item_index, max_visible, _item_list.size(), _item_scroll)
		for i in range(_item_scroll, mini(_item_list.size(), _item_scroll + max_visible)):
			var item = _item_list[i]
			var item_control = _create_item_row(item, i)
			item_control.position = Vector2(4, y_offset + (i - _item_scroll) * item_height)
			item_control.size = Vector2(panel_size.x - 8, item_height)
			panel.add_child(item_control)
			_item_labels.append(item_control)

	return panel


func _create_item_row(item: Dictionary, index: int) -> Control:
	"""Create a single item row"""
	var row = Control.new()

	# Highlight
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_item_index and mode == 0 else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	row.add_child(highlight)

	# Cursor
	var cursor = Label.new()
	cursor.text = ">" if index == selected_item_index and mode == 0 else " "
	cursor.position = Vector2(4, 2)
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(14))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	cursor.name = "Cursor"
	row.add_child(cursor)

	var icon := ItemIcons.make_rect(str(item.get("id", "")), 32)
	icon.position = Vector2(16, 0)
	row.add_child(icon)

	# Item name with category color. Anchored so a long name stops before the count.
	var name_label = Label.new()
	name_label.text = item["data"]["name"]
	name_label.anchor_right = 1.0
	name_label.offset_left = 52
	name_label.offset_top = 0
	name_label.offset_right = -52
	name_label.offset_bottom = _item_row_height()
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", _get_item_color(item["data"]))
	name_label.name = "Name"
	row.add_child(name_label)

	if _new_at_open.has(str(item.get("id", ""))):
		var tag_w: float = NewItemTag.width(10) + 6.0
		var tag := NewItemTag.make(10)
		tag.anchor_left = 1.0
		tag.anchor_right = 1.0
		tag.offset_left = -52.0 - tag_w
		tag.offset_right = -52.0
		tag.offset_top = 0
		tag.offset_bottom = _item_row_height()
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(tag)
		name_label.offset_right = -52.0 - tag_w - 4.0

	# Quantity sits on the right edge of the row, not a fixed x that long names run into.
	var qty_label = Label.new()
	qty_label.text = "x%d" % item["quantity"]
	qty_label.anchor_left = 1.0
	qty_label.anchor_right = 1.0
	qty_label.offset_left = -48
	qty_label.offset_top = 0
	qty_label.offset_right = -6
	qty_label.offset_bottom = 32
	qty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	qty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	qty_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	qty_label.name = "Quantity"
	row.add_child(qty_label)

	# Mouse click overlay. Anchored: a literal 220 left the rest of the row (the name's tail, the count) deaf to the mouse.
	var hit := MenuMouseHelper.make_clickable(row, index, 220, 32,
		_on_item_click.bind(index), _on_item_hover.bind(index))
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	return row


func _get_item_color(item_data: Dictionary) -> Color:
	## Tick 138: every ItemCategory now has an explicit branch.
	## Pre-fix OFFENSIVE (3) and META (4) silently fell through to
	## TEXT_COLOR (white) despite both appearing in items.json —
	## so bomb_fragment / corrupt_save / similar entries read as
	## "neutral white" in the menu instead of their semantic
	## damage/meta color.
	## Coerce to int: JSON.parse returns numeric category as float
	## (3.0), but the enum compares as int. Without int() the match
	## arms never hit and EVERY item rendered through the default —
	## i.e. ALL items appeared as TEXT_COLOR (white). The pre-tick-138
	## "CONSUMABLE = HEAL_COLOR" code was effectively dead. Verified
	## by the OFFENSIVE runtime test that failed with the explicit
	## branches alone, then passed after this coercion was added.
	var category = int(item_data.get("category", ItemSystem.ItemCategory.CONSUMABLE))
	match category:
		ItemSystem.ItemCategory.CONSUMABLE:
			return HEAL_COLOR
		ItemSystem.ItemCategory.CURATIVE:
			return MP_COLOR
		ItemSystem.ItemCategory.BUFF:
			return BUFF_COLOR
		ItemSystem.ItemCategory.OFFENSIVE:
			return OFFENSIVE_COLOR
		ItemSystem.ItemCategory.META:
			return META_COLOR
		_:
			return TEXT_COLOR


func _create_details_panel(panel_size: Vector2, at: Vector2) -> Control:
	"""Create the item details / target selection panel"""
	var panel = Control.new()
	panel.size = panel_size
	panel.position = at
	panel.name = "DetailsPanel"
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	if mode == 0:
		# Show item details
		_populate_item_details(panel, panel_size)
	else:
		# Show target selection
		_populate_target_selection(panel, panel_size)

	return panel



func _body_font_size() -> int:
	return TextScale.scaled(UiFont.body_px())


func _body_line_height() -> int:
	return int(ceili(UiFont.display().get_height(_body_font_size())))


func _item_row_height() -> int:
	# 32 matches the item icon; grow when the 2x (or larger) face needs more.
	return maxi(32, _body_line_height() + 8)


func _text_block_height(label: Label, width: float) -> int:
	# Width first, then ask the Label how many lines it actually wraps to — the Font
	# helper and the Label do not always agree on the pixel face.
	label.size = Vector2(width, 0)
	var lines := maxi(1, label.get_line_count())
	var gap := int(label.get_theme_constant("line_spacing"))
	var h: int = lines * label.get_line_height() + maxi(0, lines - 1) * gap
	return maxi(h, _body_line_height())


func _populate_item_details(panel: Control, panel_size: Vector2) -> void:
	"""Show details for selected item"""
	var title = Label.new()
	title.text = "DETAILS"
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)
	var title_sz := MenuChrome.lock(title)
	title.position = Vector2(8, 4)
	var content_shift := maxf(0.0, title.position.y + title_sz.y + 6.0 - 28.0)

	if _item_list.is_empty() or selected_item_index >= _item_list.size():
		var empty = Label.new()
		empty.text = "Select an item"
		empty.position = Vector2(16, 32 + content_shift)
		empty.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty)
		return

	var item = _item_list[selected_item_index]
	var item_data = item["data"]

	var detail_icon := ItemIcons.make_rect(str(item.get("id", "")), 32)
	detail_icon.position = Vector2(16, 28)
	panel.add_child(detail_icon)

	# Item name, centered on the icon
	var name_label = Label.new()
	name_label.text = item_data["name"]
	name_label.position = Vector2(52, 28)
	name_label.size = Vector2(panel_size.x - 70, maxi(32, _body_line_height()))
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", _get_item_color(item_data))
	panel.add_child(name_label)

	# Description
	var block_w: float = panel_size.x - 32.0
	# Positions are in unshifted space; content_shift is applied to every child at the end.
	var y: float = 28.0 + float(maxi(32, _body_line_height())) + 4.0

	var desc_label = Label.new()
	desc_label.name = "Description"
	desc_label.text = _description_of(str(item.get("id", "")), item_data)
	desc_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	desc_label.add_theme_color_override("font_color", TEXT_COLOR)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	## ⛔ SIZE AFTER add_child, NOT BEFORE. A Label entering the tree recomputes its rect, and the
	## content width wins over an offset assigned beforehand.
	panel.add_child(desc_label)
	var desc_h: int = _text_block_height(desc_label, block_w)
	desc_label.position = Vector2(16, y)
	desc_label.size = Vector2(block_w, desc_h)
	y += float(desc_h) + 8.0

	## Tick 430: surface authored item flavor text below the description in a softer color so it
	## reads as flavor, not gameplay info. Height comes from the wrapped face, not a 48/60px band
	## that assumed the old 1x 10px type.
	var flavor_text: String = str(item_data.get("flavor", ""))
	if flavor_text != "":
		var flavor_label = Label.new()
		flavor_label.name = "Flavor"
		flavor_label.text = flavor_text
		flavor_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		# Dimmed text — flavor reads as background lore, not gameplay info.
		flavor_label.add_theme_color_override("font_color", DISABLED_COLOR)
		flavor_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		panel.add_child(flavor_label)
		var flavor_h: int = _text_block_height(flavor_label, block_w)
		flavor_label.position = Vector2(16, y)
		flavor_label.size = Vector2(block_w, flavor_h)
		y += float(flavor_h) + 8.0

	# Effects breakdown
	var effects_y: int = int(y)
	var effect_stride: int = _body_line_height() + 2
	if item_data.has("effects"):
		var effects = item_data["effects"]

		if effects.has("heal_hp"):
			var eff_label = Label.new()
			eff_label.text = "Restores %d HP" % effects["heal_hp"]
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", HEAL_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("heal_hp_percent"):
			var eff_label = Label.new()
			eff_label.text = "Restores %d%% HP" % effects["heal_hp_percent"]
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", HEAL_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("heal_mp"):
			var eff_label = Label.new()
			eff_label.text = "Restores %d MP" % effects["heal_mp"]
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", MP_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("heal_mp_percent"):
			var eff_label = Label.new()
			eff_label.text = "Restores %d%% MP" % effects["heal_mp_percent"]
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", MP_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("cure_status"):
			var eff_label = Label.new()
			eff_label.text = "Cures: %s" % ", ".join(effects["cure_status"])
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", MP_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("cure_all_status"):
			var eff_label = Label.new()
			eff_label.text = "Cures all status effects"
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", MP_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("revive"):
			var eff_label = Label.new()
			eff_label.text = "Revives fallen ally"
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", Color.YELLOW)
			panel.add_child(eff_label)
			effects_y += effect_stride

		if effects.has("add_buff"):
			var buff = effects["add_buff"]
			var eff_label = Label.new()
			eff_label.text = "%s for %d turns" % [buff["type"].replace("_", " ").capitalize(), buff["duration"]]
			eff_label.position = Vector2(16, effects_y)
			eff_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			eff_label.add_theme_color_override("font_color", BUFF_COLOR)
			panel.add_child(eff_label)
			effects_y += effect_stride

	# Target type
	var target_type = item_data.get("target_type", ItemSystem.TargetType.SINGLE_ALLY)
	var target_text = _get_target_type_text(target_type)
	var target_label = Label.new()
	target_label.name = "Target"
	target_label.text = "Target: %s" % target_text
	target_label.position = Vector2(16, effects_y + 8)
	target_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	target_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(target_label)
	if content_shift > 0.0:
		for child in panel.get_children():
			if child == title or child is ColorRect:
				continue
			if child is Control:
				(child as Control).position.y += content_shift


func _get_target_type_text(target_type: int) -> String:
	## Tick 139: same double-bug class as the tick 138 _get_item_color
	## fix. JSON.parse returns target_type as float (2.0); the match
	## arms use int enum (2) — without int() coercion at the call site
	## (already typed `int` here, but callers pass the raw float) the
	## match never matches and every item rendered "Target: Unknown".
	## Plus: SINGLE_ENEMY and ALL_ENEMIES had NO branches at all,
	## even after coercion they would fall through to "Unknown" for
	## OFFENSIVE items (bombs, lightning bolts, etc).
	var t: int = int(target_type)
	match t:
		ItemSystem.TargetType.SINGLE_ALLY:
			return "Single Ally"
		ItemSystem.TargetType.ALL_ALLIES:
			return "All Allies"
		ItemSystem.TargetType.SINGLE_ENEMY:
			return "Single Enemy"
		ItemSystem.TargetType.ALL_ENEMIES:
			return "All Enemies"
		ItemSystem.TargetType.SELF:
			return "Self"
		_:
			return "Unknown"


func _populate_target_selection(panel: Control, _panel_size: Vector2) -> void:
	"""Show target selection for using item"""
	var title = Label.new()
	title.text = "SELECT TARGET"
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", Color.YELLOW)
	panel.add_child(title)

	var item = _item_list[selected_item_index]
	var item_data = item["data"]
	var target_type = item_data.get("target_type", ItemSystem.TargetType.SINGLE_ALLY)

	# For "all allies" items, just show confirmation
	if target_type == ItemSystem.TargetType.ALL_ALLIES:
		var all_label = Label.new()
		all_label.text = "Use %s on all party members?" % item_data["name"]
		all_label.position = Vector2(16, 40)
		all_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		all_label.add_theme_color_override("font_color", TEXT_COLOR)
		panel.add_child(all_label)

		var confirm_label = Label.new()
		confirm_label.text = "%s Confirm  %s Cancel" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]
		confirm_label.position = Vector2(16, 70)
		confirm_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		confirm_label.add_theme_color_override("font_color", Color.YELLOW)
		panel.add_child(confirm_label)
		return

	# Show party members to select from
	var y_offset = 32
	_target_labels.clear()

	for i in range(party.size()):
		var member = party[i]
		var target_row = _create_target_row(member, i)
		target_row.position = Vector2(8, y_offset + i * 50)
		target_row.size = Vector2(280, 48)
		panel.add_child(target_row)
		_target_labels.append(target_row)


func _create_target_row(member: Combatant, index: int) -> Control:
	"""Create a target selection row"""
	var row = Control.new()

	# Highlight
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_target_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	row.add_child(highlight)

	# Cursor
	var cursor = Label.new()
	cursor.text = ">" if index == selected_target_index else " "
	cursor.position = Vector2(4, 14)
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(14))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	cursor.name = "Cursor"
	row.add_child(cursor)

	# Name
	var name_label = Label.new()
	name_label.text = member.combatant_name
	name_label.position = Vector2(24, 4)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", TEXT_COLOR if member.is_alive else Color.RED)
	row.add_child(name_label)

	# HP bar
	var hp_text = Label.new()
	hp_text.text = "HP: %d/%d" % [member.current_hp, member.max_hp]
	hp_text.position = Vector2(24, 20)
	hp_text.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hp_text.add_theme_color_override("font_color", HEAL_COLOR if member.get_hp_percentage() > 30 else Color.RED)
	row.add_child(hp_text)

	# MP bar
	var mp_text = Label.new()
	mp_text.text = "MP: %d/%d" % [member.current_mp, member.max_mp]
	mp_text.position = Vector2(24, 32)
	mp_text.add_theme_font_size_override("font_size", TextScale.scaled(14))
	mp_text.add_theme_color_override("font_color", MP_COLOR)
	row.add_child(mp_text)

	# KO indicator
	if not member.is_alive:
		var ko_label = Label.new()
		ko_label.text = "[KO]"
		ko_label.position = Vector2(140, 4)
		ko_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		ko_label.add_theme_color_override("font_color", Color.RED)
		row.add_child(ko_label)

	# Mouse click overlay
	MenuMouseHelper.make_clickable(row, index, 280, 48,
		_on_target_click.bind(index), _on_target_hover.bind(index))

	return row


## The cursor resting on a row is the player seeing it: the item stops being news (its tag stays for this visit).
func _note_seen_under_cursor() -> void:
	if GameState and selected_item_index >= 0 and selected_item_index < _item_list.size():
		GameState.mark_seen(str(_item_list[selected_item_index].get("id", "")))


func _update_selection() -> void:
	"""Update visual selection state"""
	if mode == 0:
		_note_seen_under_cursor()
		# Update item list selection
		for i in range(_item_labels.size()):
			var row = _item_labels[i]
			var highlight = row.get_node_or_null("Highlight")
			var cursor = row.get_node_or_null("Cursor")
			# _item_labels holds the WINDOW; row i is absolute row _item_scroll + i.
			var absolute: int = _item_scroll + i
			if highlight:
				highlight.color = SELECTED_COLOR if absolute == selected_item_index else Color.TRANSPARENT
			if cursor:
				cursor.text = ">" if absolute == selected_item_index else " "
	else:
		# Update target selection
		for i in range(_target_labels.size()):
			var row = _target_labels[i]
			var highlight = row.get_node_or_null("Highlight")
			var cursor = row.get_node_or_null("Cursor")
			if highlight:
				highlight.color = SELECTED_COLOR if i == selected_target_index else Color.TRANSPARENT
			if cursor:
				cursor.text = ">" if i == selected_target_index else " "


## Hold-to-repeat on the item list. MenuRepeat POLLS Input, so it inherits NONE of _input's
## early returns — _nav_blocked() has to mirror them or a hold navigates a hidden menu.
var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))


func _nav_blocked() -> bool:
	if not visible or is_queued_for_deletion():
		return true
	# Target mode indexes _item_list; the press path got there through a non-empty check, a poll did not.
	if mode != 0 and (selected_item_index < 0 or selected_item_index >= _item_list.size()):
		return true
	return false


func _process(delta: float) -> void:
	if _nav_blocked():
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action == "":
		return
	var step := -1 if action == "ui_up" else 1
	if mode == 0:
		_nav_step_item(step)
	else:
		var item = _item_list[selected_item_index]
		_nav_step_target(step, item["data"].get("target_type", ItemSystem.TargetType.SINGLE_ALLY))


func _input(event: InputEvent) -> void:
	"""Handle menu input"""
	if not visible:
		return

	if mode == 0:
		_handle_item_list_input(event)
	else:
		_handle_target_selection_input(event)


func _handle_item_list_input(event: InputEvent) -> void:
	"""Handle input in item list mode"""
	# Mouse wheel scrolling
	var wheel_idx = MenuMouseHelper.handle_scroll_wheel(event, selected_item_index, _item_list.size())
	if wheel_idx >= 0:
		selected_item_index = wheel_idx
		_build_ui()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return

	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis as well as the d-pad, and
	# an axis carries no echo flag — so one stick push used to step the cursor five rows.
	var nav := MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event) + MenuPaging.remote_page(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step_item(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()

	elif page != 0:
		## 172 items at one row per press. Clamped, not wrapped like the arrows above.
		if _item_list.size() > 0:
			var page_from: int = selected_item_index
			selected_item_index = clampi(
				selected_item_index + page * MenuPaging.PAGE_ROWS,
				0, _item_list.size() - 1)
			_build_ui()
			MenuPaging.play_step_cue(page_from, selected_item_index)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		if _item_list.size() > 0:
			_begin_target_select()
		else:
			SoundManager.play_ui("menu_error")
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_menu()
		get_viewport().set_input_as_handled()


## One owner per list, so the press path and any later caller cannot drift.
func _nav_step_item(step: int) -> void:
	if _item_list.is_empty():
		return
	selected_item_index = (selected_item_index + step + _item_list.size()) % _item_list.size()
	_build_ui()
	SoundManager.play_ui("menu_move")


func _nav_step_target(step: int, target_type) -> void:
	if target_type == ItemSystem.TargetType.ALL_ALLIES or party.is_empty():
		return
	selected_target_index = (selected_target_index + step + party.size()) % party.size()
	_update_selection()
	SoundManager.play_ui("menu_move")


func _handle_target_selection_input(event: InputEvent) -> void:
	"""Handle input in target selection mode"""
	var item = _item_list[selected_item_index]
	var target_type = item["data"].get("target_type", ItemSystem.TargetType.SINGLE_ALLY)

	var nav := MenuNav.step(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step_target(-1 if nav == "ui_up" else 1, target_type)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_use_selected_item()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		# Back to item list
		mode = 0
		_build_ui()
		SoundManager.play_ui("menu_close")
		get_viewport().set_input_as_handled()


func _use_selected_item() -> void:
	"""Use the selected item on target(s)"""
	if selected_item_index >= _item_list.size():
		return

	var item = _item_list[selected_item_index]
	var item_data = item["data"]
	var target_type = item_data.get("target_type", ItemSystem.TargetType.SINGLE_ALLY)

	var targets: Array[Combatant] = []

	if target_type == ItemSystem.TargetType.ALL_ALLIES:
		for member in party:
			targets.append(member)
	else:
		if selected_target_index < party.size():
			targets.append(party[selected_target_index])

	# Check if item can be used (e.g., can't use Phoenix Down on alive character)
	if item_data.get("effects", {}).has("revive"):
		var valid_target = false
		for target in targets:
			if not target.is_alive:
				valid_target = true
				break
		if not valid_target:
			SoundManager.play_ui("menu_error")
			# Same sentence as the battle item row. The percent on Phoenix Down is the HP they stand up with; this menu does not spend it on someone still standing.
			var why := "Cannot revive — no KO'd target"
			if ItemSystem:
				var specific := str(ItemSystem.ineffective_use_reason(item.get("id", ""), targets, true))
				if specific != "":
					why = specific
			Toast.show_warning(self, why)
			return

	# F3: save_point_only items refuse deep-dungeon use (fine at crystals and outside dungeons).
	var block: String = ItemSystem.field_use_blocked_reason(item.get("id", ""))
	if block != "":
		SoundManager.play_ui("menu_error")
		Toast.show_warning(self, block)
		if PartyChatSystem:
			PartyChatSystem.fire_event_flag("event_flag_tent_blocked")
		return

	# A full-HP potion, a cure with nothing to cure, a Smoke Bomb on the field: use_item still returns true and the item was spent. Refuse first and say which.
	if ItemSystem:
		var noop := ItemSystem.ineffective_use_reason(item.get("id", ""), targets)
		if noop != "":
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, noop)
			return

	# Use the item
	if party.is_empty():
		return
	var user = party[0]  # Party leader uses items
	if ItemSystem and ItemSystem.use_item(user, item.get("id", ""), targets):
		# Decrement inventory
		inventory[item["id"]] -= 1
		if inventory[item["id"]] <= 0:
			inventory.erase(item["id"])

		# Also decrement from first party member with this item
		for member in party:
			if "inventory" in member and member.inventory.has(item["id"]):
				member.inventory[item["id"]] -= 1
				if member.inventory[item["id"]] <= 0:
					member.inventory.erase(item["id"])
				break

		item_used.emit(item["id"], targets[0] if targets.size() > 0 else null)
		# Play appropriate sound based on item type
		var item_effects = item["data"].get("effects", {})
		if bool(item_effects.get("escape_dungeon", false)):
			Toast.show_success(self, ItemSystem.dungeon_escape_use_message())
			SoundManager.play_ui("portal_enter")
			var game_loop = get_tree().root.get_node_or_null("GameLoop")
			if game_loop and game_loop.has_method("escape_current_dungeon"):
				game_loop.escape_current_dungeon()
			return
		if item_effects.has("heal_hp") or item_effects.has("heal_hp_percent") or item_effects.has("heal_mp") or item_effects.has("heal_mp_percent"):
			SoundManager.play_ui("heal")
		else:
			SoundManager.play_ui("menu_select")

		# struktured 2026-07-16: stay in target-select for repeat use ("apply more than 1 potion without reselecting") — kick back only when stock runs out or no member can still benefit.
		_build_item_list()
		var still_stocked: bool = inventory.has(item["id"])
		if still_stocked and _item_still_useful(item["data"]):
			_build_ui()  # refresh HP rows + counts, stay in target mode
		else:
			mode = 0
			selected_item_index = clampi(selected_item_index, 0, max(0, _item_list.size() - 1))
			_build_ui()
	else:
		SoundManager.play_ui("menu_error")
		# Unknown id or an item with no effects field. A heal that changes nothing is refused above, before this call.
		Toast.show_warning(self, "Item had no effect")


## True while someone can still benefit. A full bar, no KO, or no matching ailment (permakilled does not count) returns to the item list.
func _item_still_useful(item_data: Dictionary) -> bool:
	var fx: Dictionary = item_data.get("effects", {})
	if fx.get("revive", false):
		for m in party:
			if m and not m.is_alive:
				return true
		return false
	if fx.has("heal_hp") or fx.has("heal_hp_percent"):
		for m in party:
			if m and m.is_alive and m.current_hp < m.max_hp:
				return true
		return false
	if fx.has("heal_mp") or fx.has("heal_mp_percent"):
		for m in party:
			if m and m.is_alive and m.current_mp < m.max_mp:
				return true
		return false
	if bool(fx.get("cure_all_status", false)):
		for m in party:
			if not m:
				continue
			for status_id in m.status_effects:
				if str(status_id) != "permakilled":
					return true
		return false
	var cure_list: Array = fx.get("cure_status", []) if fx.get("cure_status", []) is Array else []
	if not cure_list.is_empty():
		for m in party:
			if not m:
				continue
			for status_id in cure_list:
				if m.has_status(str(status_id)):
					return true
		return false
	return true


## Enter target select on the first ally this item would actually change. A full-HP leader no longer hides a hurt ally one row down. Nobody it can help leaves the cursor on the first member, where confirm still explains the refusal.
func _begin_target_select() -> void:
	mode = 1
	selected_target_index = _first_target_the_item_can_help()
	_build_ui()
	SoundManager.play_ui("menu_select")


## Index of the first party member a confirm would spend this item on. Revive skips anyone still standing — the field menu refuses that even when the bundled heal would land.
func _first_target_the_item_can_help() -> int:
	if selected_item_index < 0 or selected_item_index >= _item_list.size() or party.is_empty() or ItemSystem == null:
		return 0
	var item: Dictionary = _item_list[selected_item_index]
	var item_data: Dictionary = item.get("data", {})
	if int(item_data.get("target_type", ItemSystem.TargetType.SINGLE_ALLY)) == ItemSystem.TargetType.ALL_ALLIES:
		return 0
	var item_id := str(item.get("id", ""))
	var revives := bool(item_data.get("effects", {}).get("revive", false))
	for i in range(party.size()):
		var member = party[i]
		if member == null or not is_instance_valid(member):
			continue
		if revives and bool(member.is_alive):
			continue
		if str(ItemSystem.ineffective_use_reason(item_id, [member])) == "":
			return i
	return 0


func _on_item_click(index: int) -> void:
	"""Handle mouse click on an item"""
	if mode != 0:
		return
	selected_item_index = index
	if _item_list.size() > 0:
		_begin_target_select()


func _on_item_hover(index: int) -> void:
	"""Handle mouse hover on an item"""
	if mode != 0:
		return
	if index != selected_item_index:
		selected_item_index = index
		_build_ui()
		SoundManager.play_ui("menu_move")


func _on_target_click(index: int) -> void:
	"""Handle mouse click on a target"""
	if mode != 1:
		return
	selected_target_index = index
	_update_selection()
	_use_selected_item()


func _on_target_hover(index: int) -> void:
	"""Handle mouse hover on a target"""
	if mode != 1:
		return
	if index != selected_target_index:
		selected_target_index = index
		_update_selection()
		SoundManager.play_ui("menu_move")


func _close_menu() -> void:
	"""Close the items menu"""
	SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()


## The Fool Card's text says it gains a mark in each world; here is how many it has.
static func _description_of(item_id: String, item_data: Dictionary) -> String:
	var said := str(item_data.get("description", "No description"))
	if item_id == "fool_card" and GameState:
		var marks := int(GameState.game_constants.get("cutscene_flag_fool_card_marks", 0))
		if marks > 0:
			said += " Marks so far: %d." % marks
	return said
