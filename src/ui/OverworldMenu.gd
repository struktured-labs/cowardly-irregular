extends Control
class_name OverworldMenu

const SettingsMenuScript = preload("res://src/ui/SettingsMenu.gd")

## Overworld Menu - Standard JRPG pause menu
## Shows party stats on left, menu options on right
## Triggered by X button on overworld

const CharacterPortraitClass = preload("res://src/ui/CharacterPortrait.gd")
const SaveScreenClass = preload("res://src/ui/SaveScreen.gd")
const ItemsMenuClass = preload("res://src/ui/ItemsMenu.gd")
const EquipmentMenuClass = preload("res://src/ui/EquipmentMenu.gd")
const AbilitiesMenuClass = preload("res://src/ui/AbilitiesMenu.gd")
const StatusMenuClass = preload("res://src/ui/StatusMenu.gd")
const JobMenuClass = preload("res://src/ui/JobMenu.gd")
const QuestLogClass = preload("res://src/ui/QuestLog.gd")
const CutsceneGalleryClass = preload("res://src/ui/CutsceneGallery.gd")
const BestiaryMenuClass = preload("res://src/ui/BestiaryMenu.gd")
const WorldMapMenuClass = preload("res://src/ui/WorldMapMenu.gd")
const PartyStatusScreenClass = preload("res://src/ui/PartyStatusScreen.gd")

signal closed()
signal menu_action(action: String, target: Combatant)
signal quit_to_title()
signal start_boss_battle(boss_id: String)
signal teleport_requested(target_map: String, spawn_point: String)
signal party_leader_changed(new_index: int)

## Menu options (built dynamically in setup to include debug options)
var _menu_options: Array = []

const BASE_MENU_OPTIONS = [
	{"id": "quest_log", "label": "Quest Log", "enabled": true},
	{"id": "party", "label": "Party", "enabled": true},
	{"id": "items", "label": "Items", "enabled": true},
	{"id": "equipment", "label": "Equipment", "enabled": true},
	{"id": "jobs", "label": "Jobs", "enabled": true},
	{"id": "status", "label": "Status", "enabled": true},
	{"id": "abilities", "label": "Abilities", "enabled": true},
	## #525 (struktured 2026-12-05): one tap, the healers top the party off for the least MP. AutoHeal owns the math.
	{"id": "auto_heal", "label": "Auto-Heal", "enabled": true},
	{"id": "lenses", "label": "Lenses", "enabled": true},
	# Auto Toggle = sticky global on/off (mouse path to the same thing
	# Minus button does — added per user feedback 2026-05-03 for mouse
	# users who can't easily tell which gamepad button toggles).
	# Label updated dynamically in _build_ui based on current state.
	{"id": "autobattle_toggle", "label": "Auto: …", "enabled": true},
	{"id": "autobattle", "label": "Auto Rules", "enabled": true},
	{"id": "autogrind", "label": "Autogrind", "enabled": true},
	{"id": "cutscene_gallery", "label": "Theater", "enabled": true},
	{"id": "bestiary", "label": "Bestiary", "enabled": true},
	{"id": "formations", "label": "Formations", "enabled": true},
	{"id": "records", "label": "Records", "enabled": true},
	{"id": "world_map", "label": "World Map", "enabled": true},
	{"id": "save", "label": "Save", "enabled": true},
	{"id": "load", "label": "Load", "enabled": true},
	## Top-level so the reference is reachable in game, directly above Settings and never first (struktured 2026-11-19).
	{"id": "controls", "label": "Controls", "enabled": true},
	{"id": "settings", "label": "Settings", "enabled": true},
]

## Party reference
var party: Array = []

## UI state
var _footer: Label = null
## #525: the Auto-Heal result, shown in the info block at the bottom of the menu panel (no toast over the rows).
var _readout_lines: Array = []
var _readout_ok: bool = true
var _readout_box: Control = null
var selected_index: int = 0
var selected_character: int = 0
var _menu_labels: Array = []
## Entry id -> its NEW tag, so the in-place refresh can hide it once the player has looked inside.
var _news_tags: Dictionary = {}
var _party_panels: Array = []
var _submenu_open: bool = false
## What _hide_main_ui actually hid, so the restore cannot un-hide something the menu wanted hidden.
var _hidden_by_submenu: Array[Control] = []
var _nav_repeat := MenuRepeat.new()
var _ui_built: bool = false
## The companion's tip, a child so a submenu hides it with the rest; null before he joins or with the tips off.
var _companion_popup: CompanionMenuPopup = null
var _companion_popup_tried: bool = false
var _menu_panel: Control = null
# Axis-only: an L2/R2 ramp has no echo flag, so one pull used to lap a 5-person party.
var _defer_axis_held: bool = false
var _advance_axis_held: bool = false

## Cached node references for fast updates
var _highlight_refs: Array = []
var _cursor_refs: Array = []
var _card_bg_refs: Array = []
## The party list's scroll window and its "▼ 2 more" line, when five or more members outgrow the panel.
var _party_scroll: ScrollContainer = null
var _party_more: Label = null

## Style
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
## A party card's job line: subdued under the white name, but readable on the selected card's blue too
## (DISABLED_COLOR there measured ~1.5:1 and the job vanished on whichever card you were on).
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)

## Row geometry inputs. The label font is the one thing Text Size scales, so everything else is
## derived from it — see _menu_row_h.
const MENU_FONT_SIZE := 14
const MENU_LABEL_X := 24.0
const MENU_CURSOR_X := 4.0
const NEWS_TAG_GAP := 8.0
const MENU_ROW_PAD_X := 24.0
const MENU_ROW_GAP := 4.0
const MENU_COL_GAP := 8.0
const STAT_BAR_W := 60.0
## How the rows are laid out this build (see menu_layout); read by _update_selection and by the guards.
var _menu_windowed := false
var _menu_per_col := 0
## Columns the rows are laid out in (menu_layout "cols"). Left/right step between them; one column, they do nothing.
var _menu_cols := 1
var _menu_pitch := 0.0
var _menu_first := 0
var _menu_window: Control = null
var _menu_title: Label = null
var _menu_more_up: Button = null
var _menu_more_down: Button = null
var _built_touch_target := 0
var _footer_needs_room := false
const INFO_FONT_SIZE := 14
const HEAL_READOUT_COLOR := Color(0.55, 1.0, 0.55)
const INFO_FX_FONT_SIZE := 14


## What opens and closes this menu lives in FieldMenuKey, which hints can read without loading every menu.
const FIELD_MENU_ACTION := FieldMenuKey.FIELD_MENU_ACTION
const TOGGLE_PAD_BUTTON := FieldMenuKey.TOGGLE_PAD_BUTTON
const TOGGLE_KEY := FieldMenuKey.TOGGLE_KEY


static func is_toggle_event(event: InputEvent) -> bool:
	return FieldMenuKey.is_toggle_event(event)


func _ready() -> void:
	# Defer UI build to ensure size is set
	call_deferred("_build_ui")
	modulate.a = 0.0
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.15).set_ease(Tween.EASE_OUT)


## Refresh the autobattle toggle label live based on AutobattleSystem state.
## Called externally when autobattle is toggled via gamepad/keyboard so the
## label doesn't go stale while the menu is open. Walks _menu_options and
## flips the label, then rebuilds the UI.
func refresh_autobattle_label() -> void:
	if party.is_empty():
		return
	var any_auto_on: bool = false
	for member in party:
		var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(char_id):
			any_auto_on = true
			break
	for opt in _menu_options:
		if opt.get("id", "") == "autobattle_toggle":
			opt["label"] = "Auto: ON" if any_auto_on else "Auto: OFF"
			break
	_ui_built = false
	_build_ui()


func setup(game_party: Array) -> void:
	"""Initialize menu with party data"""
	party = game_party
	# Build menu options (add debug teleport if enabled)
	_menu_options = BASE_MENU_OPTIONS.duplicate(true)
	# Render the autobattle toggle label live based on current state.
	# Walks party[] and asks AutobattleSystem if any are enabled.
	var any_auto_on := false
	for member in party:
		var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(char_id):
			any_auto_on = true
			break
	for opt in _menu_options:
		if opt.get("id", "") == "autobattle_toggle":
			opt["label"] = "Auto: ON" if any_auto_on else "Auto: OFF"
			break
	## The companion's row exists only while he walks with the party; its label is CompanionData's.
	if CompanionAsk.is_available():
		_menu_options.insert(1, {"id": "companion_ask", "label": CompanionData.ask_label(), "enabled": true})
	# Party Chat opens on L or a click, and a TV remote has neither.
	if KeyLabel.remote_only() and PartyChatSystem.has_available_chats():
		_menu_options.insert(1, {"id": "party_chat", "label": "Party Chat", "enabled": true})
	# The shoulders pick whose Equipment, Jobs, Status, Abilities and Auto Rules open. A remote reached only the first hero's.
	if KeyLabel.remote_only() and party.size() > 1:
		var before: int = _menu_options.map(func(o): return o["id"]).find("equipment")
		_menu_options.insert(before, {"id": "whose", "label": _whose_label(), "enabled": true})
	# At a save crystal a pad warps with R; this row is a remote's way.
	if KeyLabel.remote_only() and is_inside_tree() and get_tree().get_nodes_in_group("save_points").any(func(c): return c is SavePoint and c.can_warp()):
		_menu_options.insert(1, {"id": "crystal_warp", "label": "Warp", "enabled": true})
	# struktured 2026-08-22: always visible. Whether it should be player-facing is DEFERRED.
	_menu_options.append({"id": "teleport", "label": "Teleport", "enabled": true})
	_refresh_auto_heal_row()
	# Force full rebuild with new party data
	_ui_built = false
	call_deferred("_build_ui")


func _build_ui() -> void:
	"""Build the menu UI (build once, update in place on subsequent calls)"""
	if _ui_built:
		_update_party_stats()
		_update_selection()
		_refresh_news_tags()
		return

	# Clear existing
	for child in get_children():
		if child != _companion_popup:
			child.queue_free()
	_menu_labels.clear()
	_news_tags.clear()
	_party_panels.clear()
	_party_scroll = null
	_party_more = null
	_highlight_refs.clear()
	_cursor_refs.clear()
	_card_bg_refs.clear()

	# Get viewport size for layout calculations
	var viewport_size = get_viewport().get_visible_rect().size
	if viewport_size.x == 0 or viewport_size.y == 0:
		viewport_size = Vector2(640, 480)  # Fallback

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Reserve the longer two-column caption before choosing a layout. A
	# 36 px line already ran off the old fixed 32 px footer at 200%.
	_footer = Label.new()
	_footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_footer.add_theme_color_override("font_color", SUBTITLE_COLOR)
	_footer.text = _footer_text(true)
	add_child(_footer)
	_place_footer(viewport_size)
	var reserve := maxf(PARTY_FOOTER_RESERVE, viewport_size.y - _footer.position.y + 20.0)
	var party_panel_size = Vector2(viewport_size.x * 0.45 - 24, viewport_size.y - reserve)
	var party_panel = _create_party_panel(party_panel_size)
	party_panel.position = Vector2(16, 16)
	party_panel.size = party_panel_size
	add_child(party_panel)

	# Menu options (right side - 55% of screen)
	var menu_panel_size = Vector2(viewport_size.x * 0.55 - 24, viewport_size.y - reserve)
	var menu_panel = _create_menu_panel(menu_panel_size)
	menu_panel.position = Vector2(viewport_size.x * 0.45 + 8, 16)
	menu_panel.size = menu_panel_size
	add_child(menu_panel)
	_menu_panel = menu_panel

	# Right-click to close menu
	MenuMouseHelper.add_right_click_cancel(bg, _close_menu)

	# Footer help text
	_footer.text = _footer_text()
	_place_footer(viewport_size)
	# Built once; this screen opens ControlsMenu as a child and stayed frozen behind it.
	if not InputProfileManager.bindings_changed.is_connected(_refresh_footer):
		InputProfileManager.bindings_changed.connect(_refresh_footer)
	# …and a pad LEAVING changes the caption without changing a binding, so both signals refresh it.
	if not InputProfileManager.input_device_changed.is_connected(_refresh_footer.unbind(1)):
		InputProfileManager.input_device_changed.connect(_refresh_footer.unbind(1))

	# Cache node references for fast updates
	for item in _menu_labels:
		_highlight_refs.append(item.get_node("Highlight"))
		_cursor_refs.append(item.get_node("Cursor"))
	for card in _party_panels:
		_card_bg_refs.append(card.get_node("Background"))

	_footer_needs_room = false
	_built_touch_target = TextScale.touch_target_px
	_ui_built = true
	_update_selection()
	_show_companion_popup()


## Everything the companion's tip must not cover: each row, each party card, and every line of text on the screen.
func companion_popup_keep_out() -> Array:
	var out: Array = []
	var window: Rect2 = _menu_window.get_global_rect() if _menu_windowed and _menu_window != null and is_instance_valid(_menu_window) else Rect2()
	for item in _menu_labels:
		if not is_instance_valid(item):
			continue
		var rect: Rect2 = (item as Control).get_global_rect()
		if window.has_area():
			rect = rect.intersection(window)
		if rect.has_area():
			out.append(rect)
	for card in _party_panels:
		if is_instance_valid(card):
			out.append((card as Control).get_global_rect())
	_collect_label_rects(self, out)
	return out


func _collect_label_rects(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child == _companion_popup or _menu_labels.has(child) or _party_panels.has(child):
			continue
		if child is Label and (child as Label).is_visible_in_tree():
			var label := child as Label
			var size_now: Vector2 = label.size.max(label.get_minimum_size())
			if label.clip_text and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
				var font_px: int = label.get_theme_font_size("font_size")
				size_now.x = minf(label.size.x, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x)  # a clipped line's words, not its stretched box
			out.append(Rect2(label.global_position, size_now))
		_collect_label_rects(child, out)


## Once per open: the tip slides into a free corner of the menu panel. A rebuild only lifts it back above the new panels.
func _show_companion_popup() -> void:
	if _companion_popup != null and is_instance_valid(_companion_popup):
		move_child(_companion_popup, -1)
		return
	if _companion_popup_tried or _menu_panel == null or not CompanionMenuPopup.enabled():
		return
	_companion_popup_tried = true
	var popup := CompanionMenuPopup.new()
	popup.name = "CompanionMenuPopup"
	add_child(popup)
	## A line too long for any free corner hands the open to the next topic, so a long answer never silences him.
	for attempt in CompanionMenuPopup.SUGGEST_TOPICS.size():
		var line := CompanionMenuPopup.next_suggestion({"party_jobs": CompanionAsk.jobs_of(party)})
		if line != "" and popup.present(line, _menu_panel.get_global_rect(), companion_popup_keep_out()):
			_companion_popup = popup
			return
	popup.queue_free()


## Backing out to the field lets him slide away after the menu is gone; any other exit takes him with it.
func _release_companion_popup(animate: bool) -> void:
	if _companion_popup == null or not is_instance_valid(_companion_popup):
		_companion_popup = null
		return
	var popup := _companion_popup
	_companion_popup = null
	if animate and popup.visible and is_inside_tree():
		popup.dismiss_detached()
	else:
		popup.queue_free()


## The line height the card's literal offsets were authored around: a 14 px name in the shipped face.
const CARD_DESIGN_NAME_LINE := 20.0


## Party-card geometry factor, from the name's MEASURED line height (a larger Text Size and a taller face both make room), in 5% steps: the card was laid out in literals for a 10-14 px font, so at 200% its lines overprinted. Upward only, like TeleportMenu._tf.
func _card_k() -> float:
	var f: Font = _menu_font()
	var line: float = float(TextScale.scaled(read_px())) * 1.36 if f == null else f.get_height(TextScale.scaled(read_px()))
	return maxf(1.0, snappedf(line / CARD_DESIGN_NAME_LINE, 0.05))


func _create_party_panel(panel_size: Vector2) -> Control:
	"""Create the party status panel"""
	var panel = Control.new()

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	# Border
	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "PARTY"
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	# Gold readout, right-aligned on the title row (struktured 2026-08-18: "ur gold should be visible in the main menu")
	var gold_lbl = Label.new()
	gold_lbl.name = "GoldLabel"
	gold_lbl.text = "%d G" % (GameState.get_gold() if GameState and GameState.has_method("get_gold") else 0)
	var mf: Font = _menu_font()
	var title_w: float = mf.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(14)).x if mf != null else title.get_minimum_size().x
	gold_lbl.position = Vector2(8 + title_w + 8, 4)
	gold_lbl.size = Vector2(maxf(0.0, panel_size.x - 24 - title_w), 20.0 * _card_k())
	gold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	gold_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	panel.add_child(gold_lbl)

	# Party member cards. Pack five into the panel when the natural 148.8 px
	# cards (24 px line at 100%) would overflow: shrink the 8 px gap, then the
	# title slack, then drop the empty ailment band. Font and row steps stay.
	# Scroll only when even that compact stack still overflows (200% at 720p).
	var packed: Dictionary = _pack_party_cards(party.size(), panel_size.y)
	var card_height: float = packed.height
	var y_offset: float = packed.title
	var card_gap: float = packed.gap
	var card_pitch: float = card_height + card_gap

	var card_host: Node = panel
	var content_h: float = y_offset + party.size() * card_height + maxf(0.0, float(party.size() - 1)) * card_gap
	var needs_scroll: bool = party.size() > 0 and content_h > panel_size.y - 4.0
	if needs_scroll:
		var scroll := ScrollContainer.new()
		scroll.position = Vector2(0, y_offset)
		scroll.size = Vector2(panel_size.x, panel_size.y - y_offset - 4)
		var inner_h: float = party.size() * card_height + maxf(0.0, float(party.size() - 1)) * card_gap + 4.0
		## Cards that do not all fit give up one line at the bottom to say how many are out of sight, and which way.
		if inner_h > scroll.size.y:
			var more_px: int = TextScale.scaled(INFO_FONT_SIZE)
			var more_h: float = mf.get_height(more_px) if mf != null else float(more_px) * 1.36
			scroll.size.y -= more_h + 2.0
			_party_more = Label.new()
			_party_more.name = "PartyMore"
			_party_more.position = Vector2(8, scroll.position.y + scroll.size.y + 1.0)
			_party_more.size = Vector2(panel_size.x - 16, more_h)
			_party_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_party_more.add_theme_font_size_override("font_size", more_px)
			_party_more.add_theme_color_override("font_color", SUBTITLE_COLOR)
			panel.add_child(_party_more)
		_party_scroll = scroll
		scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _update_party_more())
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var inner := Control.new()
		inner.custom_minimum_size = Vector2(panel_size.x - 8, inner_h)
		scroll.add_child(inner)
		panel.add_child(scroll)
		card_host = inner
		y_offset = 0.0  # cards are now positioned relative to the scroll content

	for i in range(party.size()):
		var member = party[i]
		var card = _create_character_card(member, i, card_height)
		card.position = Vector2(4, y_offset + i * card_pitch)
		card.size = Vector2(panel_size.x - 8, card_height)
		# Beveled border using job color
		var job_color = _get_job_color(member).lightened(0.5)
		var job_shadow = _get_job_color(member).darkened(0.3)
		RetroPanel.add_border(card, card.size, job_color, job_shadow)
		card_host.add_child(card)
		_party_panels.append(card)

	_update_party_more()
	return panel


## Members whose card is not wholly inside the party window: x above it, y below it.
func party_out_of_view() -> Vector2i:
	if _party_scroll == null or not is_instance_valid(_party_scroll):
		return Vector2i.ZERO
	var top: float = float(_party_scroll.scroll_vertical)
	var bottom: float = top + _party_scroll.size.y
	var out := Vector2i.ZERO
	for card in _party_panels:
		var c := card as Control
		if c.position.y < top - 0.5:
			out.x += 1
		elif c.position.y + c.size.y > bottom + 0.5:
			out.y += 1
	return out


func _update_party_more() -> void:
	if _party_more == null or not is_instance_valid(_party_more):
		return
	var out: Vector2i = party_out_of_view()
	var parts: Array = []
	if out.x > 0:
		parts.append("▲ %d" % out.x)
	if out.y > 0:
		parts.append("▼ %d" % out.y)
	_party_more.text = "" if parts.is_empty() else " ".join(parts) + " more"


## The party card's 100% text size: the pixel face's body step, so a developer face never draws it 1x (41708); 14 at the shipped nominal.
static func read_px() -> int:
	return maxi(14, UiFont.body_px())


func _create_character_card(member: Combatant, index: int, card_h: float = -1.0) -> Control:
	"""Create a character status card"""
	var card = Control.new()

	var is_leader = (index == GameState.party_leader_index)

	# Card background
	var card_bg = ColorRect.new()
	card_bg.color = SELECTED_COLOR if index == selected_character else Color(0.08, 0.08, 0.12)
	card_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_bg.name = "Background"
	card.add_child(card_bg)

	# Leader star indicator (top-right corner of card)
	var leader_label = Label.new()
	leader_label.name = "LeaderStar"
	leader_label.text = "★" if is_leader else ""
	var k: float = _card_k()
	var star_px: int = TextScale.scaled(read_px())
	var mf: Font = _menu_font()
	## Seated above the card's bottom border by its DRAWN line: the face steps the star to 2x at 150% while k still follows the name.
	var star_h: float = mf.get_height(star_px) if mf != null else 18.0 * k
	leader_label.position = Vector2(4, minf(82.0 * k, 100.0 * k - RetroPanel.TILE_SIZE - star_h))
	leader_label.add_theme_font_size_override("font_size", star_px)
	leader_label.add_theme_color_override("font_color", Color.YELLOW)
	card.add_child(leader_label)

	# Character portrait (left)
	var job_id = member.job.get("id", "fighter") if member.job else "fighter"
	var custom = member.get("customization") if "customization" in member else null
	var portrait = CharacterPortraitClass.new(custom, job_id, CharacterPortraitClass.PortraitSize.MEDIUM)
	portrait.name = "Portrait"
	portrait.position = Vector2(4, 4)
	card.add_child(portrait)

	# Name and job
	var name_label = Label.new()
	name_label.name = "NameLabel"
	name_label.text = member.combatant_name
	name_label.position = Vector2(58, 4.0 * k)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	card.add_child(name_label)

	var job_label = Label.new()
	job_label.name = "JobLabel"
	job_label.text = card_job_text(member)
	job_label.position = Vector2(58, 22.0 * k)  # 2 below the name's 20-line: a name's g/y touched the job's capitals at 20 (ink-measured)
	job_label.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	job_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
	card.add_child(job_label)

	# HP Bar
	var hp_bar = _create_stat_bar("HP", member.current_hp, member.max_hp, Color.LIME, Color.RED)
	hp_bar.name = "HPBar"
	# Seated under the job line it DRAWS: at 150% the face steps the 10 px job to 2x while k still follows the name, and its g reached the HP label.
	var hp_y: float = _card_hp_y()
	hp_bar.position = Vector2(58, hp_y)
	card.add_child(hp_bar)

	# MP Bar
	var mp_bar = _create_stat_bar("MP", member.current_mp, member.max_mp, Color.CYAN, Color.DARK_CYAN)
	mp_bar.name = "MPBar"
	mp_bar.position = Vector2(58, hp_y + _card_row_step())
	card.add_child(mp_bar)

	# EXP progress indicator
	var exp_row = _create_exp_indicator(member)
	exp_row.name = "EXPRow"
	exp_row.position = Vector2(58, hp_y + 2.0 * _card_row_step())
	card.add_child(exp_row)

	# Dead indicator — always-present, visibility toggled per is_alive so a later Phoenix Down refresh (via _update_party_stats) can clear the overlay without a full rebuild (playtest 2026-07-15: Bard KO status persisted after in-menu revive because the overlay/label were only appended on first build).
	var dead_overlay = ColorRect.new()
	dead_overlay.name = "DeadOverlay"
	dead_overlay.color = Color(0.3, 0.0, 0.0, 0.5)
	dead_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_overlay.visible = not member.is_alive
	card.add_child(dead_overlay)

	var dead_label = Label.new()
	dead_label.name = "DeadLabel"
	dead_label.text = "KO"
	dead_label.position = Vector2(4, 56.0 * k)
	dead_label.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	dead_label.add_theme_color_override("font_color", Color.RED)
	dead_label.visible = not member.is_alive
	card.add_child(dead_label)

	# Poison and silence stay on the combatant after the fight. The card already says KO; this names the rest.
	# When five cards pack to the body height (no reserved ailment band), the line sits under
	# the 48 px portrait so it stays inside the card without growing the row.
	var ailment_label := Label.new()
	ailment_label.name = "AilmentLabel"
	ailment_label.text = StatusNames.list_line(member.status_effects)
	ailment_label.visible = ailment_label.text != ""

	var ailment_y: float = hp_y + 3.0 * _card_row_step()
	var ailment_x: float = 58.0
	var ailment_w: float = 180.0 * k
	if card_h > 0.0 and ailment_y + maxf(14.0 * k, _card_line10()) > card_h + 0.5:
		ailment_y = 4.0 + 48.0 + 2.0
		if not member.is_alive:
			ailment_y = maxf(ailment_y, 56.0 * k + maxf(14.0 * k, _card_line10()))
		ailment_y = minf(ailment_y, maxf(0.0, card_h - maxf(14.0 * k, _card_line10()) - 2.0))
		ailment_x = 4.0
		ailment_w = 50.0
	ailment_label.position = Vector2(ailment_x, ailment_y)
	ailment_label.size = Vector2(ailment_w, 14.0 * k)
	ailment_label.clip_text = true
	ailment_label.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	ailment_label.add_theme_color_override("font_color", Color(0.85, 0.45, 0.9))
	card.add_child(ailment_label)

	return card


## The 10 px stat line as the face DRAWS it; the stat rows step by it, not by k, which follows the 14 px name.
func _card_line10() -> float:
	var f: Font = _menu_font()
	return f.get_height(TextScale.scaled(read_px())) if f else 14.0 * _card_k()


func _card_hp_y() -> float:
	return maxf(36.0 * _card_k(), 22.0 * _card_k() + _card_line10())


## HP to MP to EXP to ailment: the shipped 16 px step, or the drawn line when the face draws it taller (r7: 4.8 px overlap at 150%).
func _card_row_step() -> float:
	return maxf(16.0 * _card_k(), _card_line10())


## Tall enough for the ailment row, the last one; 100 px at 100% exactly as shipped.
func _card_height() -> float:
	return maxf(100.0 * _card_k(), _card_hp_y() + 3.0 * _card_row_step() + maxf(14.0 * _card_k(), _card_line10()) + 2.0 * _card_k())


const CARD_GAP := 8.0
const CARD_GAP_MIN := 2.0
## Dead pixels under the footer that the party panel used to leave unused. Panel height is viewport minus this.
const PARTY_FOOTER_RESERVE := 56.0


## Title row: the shipped 28 px times k, or just under the drawn PARTY/gold line when that is taller.
func _party_title_h() -> float:
	var f: Font = _menu_font()
	var px: int = TextScale.scaled(14)
	var line: float = f.get_height(px) if f != null else 20.0 * _card_k()
	return maxf(28.0 * _card_k(), 4.0 + line + 2.0)


## Name, job, HP, MP, and EXP — the rows a card always shows. Used when five members must
## fit the panel: the empty ailment band is dropped and the line moves under the portrait.
func _card_body_height() -> float:
	return _card_hp_y() + 2.0 * _card_row_step() + maxf(14.0 * _card_k(), _card_line10()) + 2.0 * _card_k()


## Shrink gap, then title slack, then the empty ailment band, just enough for `count` cards
## to sit in `panel_h`. If even the compact stack cannot fit, return that compact stack and
## let the caller scroll (200% at 720p). Four members keep the shipped card at every size.
func _pack_party_cards(count: int, panel_h: float) -> Dictionary:
	var title: float = _party_title_h()
	var height: float = _card_height()
	var gap: float = CARD_GAP
	if count <= 0:
		return {"title": title, "height": height, "gap": gap}
	# Four or fewer keep the shipped card, even if a large Text Size has to scroll.
	# Compact packing is only how five members fit the panel without scrolling.
	if count < 5:
		return {"title": title, "height": height, "gap": gap}
	var avail: float = panel_h - 4.0
	var need: float = title + float(count) * height + maxf(0.0, float(count - 1)) * gap
	if need <= avail:
		return {"title": title, "height": height, "gap": gap}
	gap = CARD_GAP_MIN
	need = title + float(count) * height + maxf(0.0, float(count - 1)) * gap
	if need <= avail:
		return {"title": title, "height": height, "gap": gap}
	var f: Font = _menu_font()
	var line: float = f.get_height(TextScale.scaled(read_px())) if f != null else 20.0 * _card_k()
	var title_min: float = 4.0 + line
	title = title_min
	need = title + float(count) * height + maxf(0.0, float(count - 1)) * gap
	if need <= avail:
		return {"title": title, "height": height, "gap": gap}
	var body: float = _card_body_height()
	var leftover: float = avail - title - maxf(0.0, float(count - 1)) * gap
	if leftover >= float(count) * body:
		return {"title": title, "height": leftover / float(count), "gap": gap}
	return {"title": title, "height": body, "gap": gap}


static func _stat_fraction(current: int, maximum: int) -> float:
	return clampf(float(current) / maximum, 0.0, 1.0) if maximum > 0 else 0.0


func _create_stat_bar(label: String, current: int, maximum: int, color_full: Color, color_low: Color) -> Control:
	"""Create a labeled stat bar"""
	var k: float = _card_k()
	var container = Control.new()
	container.size = Vector2(120.0 * k, 14.0 * k)

	# Label
	var lbl = Label.new()
	lbl.text = label
	lbl.position = Vector2(0, 0)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	lbl.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(lbl)

	# Bar background
	var bar_bg = ColorRect.new()
	bar_bg.color = Color(0.1, 0.1, 0.1)
	bar_bg.position = Vector2(24.0 * k, 2.0 * k)
	bar_bg.size = Vector2(STAT_BAR_W * k, 10.0 * k)
	container.add_child(bar_bg)

	# Bar fill
	var fill_pct := _stat_fraction(current, maximum)
	var bar_fill = ColorRect.new()
	bar_fill.name = "Fill"
	bar_fill.color = color_full if fill_pct > 0.3 else color_low
	bar_fill.position = Vector2(24.0 * k, 2.0 * k)
	bar_fill.size = Vector2(STAT_BAR_W * k * fill_pct, 10.0 * k)
	container.add_child(bar_fill)

	# Value text
	var value = Label.new()
	value.name = "Value"
	value.text = "%d/%d" % [current, maximum]
	value.position = Vector2(88.0 * k, 0)
	value.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	value.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(value)

	return container


## The card's job line, blank when the job IS the name (W1's "Fighter"), since the name line already says it.
static func card_job_text(member: Combatant) -> String:
	var job_name: String = member.job_display_name()
	return "" if BattleUIManager.job_is_name(member.combatant_name, job_name) else job_name


func _create_exp_indicator(member: Combatant) -> Control:
	"""Create a compact level + EXP pip indicator"""
	var container = Control.new()
	container.size = Vector2(160.0 * _card_k(), 14.0 * _card_k())

	var job_level = member.job_level if "job_level" in member else 1
	# Read the REAL Combatant fields. Pre-fix this read member.experience and
	# member.exp_to_next_level — neither exists (the field is job_exp; the
	# threshold is job_level*100), so both `in` checks failed and the pips were
	# permanently stuck at 0/100 = empty regardless of actual level/EXP.
	var current_exp = member.job_exp if "job_exp" in member else 0
	var next_exp = job_level * 100  # gain_job_exp threshold; job_exp resets each level

	var lbl = Label.new()
	lbl.text = "Lv%d" % job_level
	lbl.position = Vector2(0, 0)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	lbl.add_theme_color_override("font_color", Color(0.8, 0.8, 1.0))
	container.add_child(lbl)

	var pip_count = 5
	var exp_pct = float(current_exp) / float(next_exp) if next_exp > 0 else 0.0
	var filled_pips = int(exp_pct * pip_count)
	var pip_str = ""
	for i in range(pip_count):
		pip_str += "■" if i < filled_pips else "□"

	var pips = Label.new()
	pips.text = pip_str
	var level_width := UiFont.display().get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(read_px())).x
	pips.position = Vector2(level_width + 6.0 * _card_k(), 0)
	pips.add_theme_font_size_override("font_size", TextScale.scaled(read_px()))
	pips.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	container.add_child(pips)

	return container


## Row geometry derived from the SCALED label font, not from a literal.
##
## ⛔ WAS `item_height = 28` with 200x24 items and a 180x24 highlight, while the label inside is
## `TextScale.scaled(14)`. Text Size offers 200% (TEXT_SIZE_PRESETS tops out at 2.0), where that
## font is 28px on a 24px row at a 28px pitch — so the rows of the most-used menu in the game
## collided with each other and the labels ran outside their own highlight. Nothing guarded it:
## no test named OverworldMenu and a text scale together.
##
## Mirrors SettingsMenu's `_line_h` / `_row_font` pair rather than inventing a third spelling.
func _menu_font() -> Font:
	return UiFont.display()


func _menu_row_h() -> float:
	var fs: int = TextScale.scaled(MENU_FONT_SIZE)
	var f: Font = _menu_font()
	var line: float = float(fs) * 1.4 if f == null else f.get_height(fs)
	return maxf(24.0, line + 6.0)


## Where a row's label starts: MENU_LABEL_X, or past the cursor arrow when a larger Text Size makes the arrow wider than that.
func _menu_label_x() -> float:
	var f: Font = _menu_font()
	if f == null:
		return MENU_LABEL_X
	return maxf(MENU_LABEL_X, MENU_CURSOR_X + f.get_string_size("▶", HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(MENU_FONT_SIZE)).x + 2.0)


## Wide enough for the longest option at the current scale, bounded by the panel.
func _menu_row_w(panel_w: float) -> float:
	var fs: int = TextScale.scaled(MENU_FONT_SIZE)
	var f: Font = _menu_font()
	var widest := 0.0
	if f != null:
		for o in _menu_options:
			var w: float = f.get_string_size(str(o["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if _option_has_news(o):
				w += NEWS_TAG_GAP + NewItemTag.width(MENU_FONT_SIZE)
			widest = maxf(widest, w)
	return clampf(_menu_label_x() + widest + MENU_ROW_PAD_X, 200.0, maxf(200.0, panel_w - 16.0))


## The menu's "Location:" line: the same place name the save slot shows. It said "Overworld" in every village, cave and room (#1255).
static func location_line(map_id: String) -> String:
	return "Location: %s" % (SaveSystem.location_display_name(map_id) if map_id != "" else "Unknown")


## Line step for the info block under the rows (play time, location, corruption). Same reason as
## _menu_row_h: those lines are TextScale.scaled(14) stepped by a literal 16, which the font
## outgrows at 150% and above.
func _info_step() -> float:
	var fs: int = TextScale.scaled(INFO_FONT_SIZE)
	var f: Font = _menu_font()
	var line: float = float(fs) * 1.4 if f == null else f.get_height(fs)
	return maxf(16.0, line + 2.0)


func _create_menu_panel(panel_size: Vector2) -> Control:
	"""Create the menu options panel"""
	var panel = Control.new()

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	# Border
	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	_menu_title = title
	title.text = "MENU"
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	# Menu items. Pitch and width come from the scaled font, so a larger Text Size moves the rows
	# apart instead of stacking them on top of each other.
	var line_h := _menu_row_h()
	var y_offset: float = maxf(32.0, 4.0 + line_h)
	var row_h := maxf(line_h, TextScale.touch_target_px)
	var row_w: float = _menu_row_w(panel_size.x)
	var item_height: float = row_h + MENU_ROW_GAP
	var step: float = _info_step()
	var corr_lines: Array = _corruption_summary(GameState.corruption_level, GameState.corruption_effects)

	## The rows ran past the panel's bottom border (25 at a 28 px floor need 732 px of 640; struktured 2026-11-12): the info block is pinned to the bottom and the rows fit above it.
	var info_y: float = panel_size.y - (2 + corr_lines.size()) * step - 8.0
	var layout: Dictionary = menu_layout(_menu_options.size(), item_height, row_w, panel_size.x - 16.0, info_y - 8.0 - y_offset)
	_menu_windowed = bool(layout["windowed"])
	_menu_per_col = int(layout["per_col"])
	_menu_cols = int(layout["cols"])
	_menu_pitch = item_height
	_menu_first = 0
	_menu_window = null
	_menu_more_up = null
	_menu_more_down = null
	var row_host: Control = panel
	if _menu_windowed:
		_menu_window = Control.new()
		_menu_window.name = "MenuWindow"
		_menu_window.clip_contents = true
		_menu_window.position = Vector2(8, y_offset)
		# The arrows have their own column. A tap on one must never open
		# the option underneath, even at the largest reading size.
		var window_h := _menu_per_col * item_height - MENU_ROW_GAP
		var page_w := minf(row_h, panel_size.x * 0.3)
		var page_h := minf(row_h, (window_h - MENU_ROW_GAP) * 0.5)
		# Keep the page controls near the words, clear of the virtual pad
		# on the far right of a landscape phone.
		row_w = minf(maxf(row_w, panel_size.x * 0.5), panel_size.x - 16.0 - MENU_COL_GAP - page_w)
		_menu_window.size = Vector2(row_w, window_h)
		panel.add_child(_menu_window)
		row_host = _menu_window
		var page_x := 8.0 + row_w + MENU_COL_GAP
		_menu_more_up = _page_button(-1, Vector2(page_x, y_offset), Vector2(page_w, page_h))
		_menu_more_down = _page_button(1, Vector2(page_x, y_offset + window_h - page_h), Vector2(page_w, page_h))
		panel.add_child(_menu_more_up)
		panel.add_child(_menu_more_down)

	for i in range(_menu_options.size()):
		var option = _menu_options[i]
		var item = _create_menu_item(option, i, row_w, row_h)
		if _menu_windowed:
			item.position = Vector2(0, i * item_height)
		else:
			item.position = Vector2(8.0 + floori(float(i) / _menu_per_col) * (row_w + MENU_COL_GAP), y_offset + (i % _menu_per_col) * item_height)
		row_host.add_child(item)
		_menu_labels.append(item)

	# Game info, pinned to the panel's bottom
	var play_time = Label.new()
	play_time.text = "Play Time: %s" % _format_play_time()
	play_time.position = Vector2(8, info_y)
	play_time.add_theme_font_size_override("font_size", TextScale.scaled(14))
	play_time.add_theme_color_override("font_color", SUBTITLE_COLOR)
	panel.add_child(play_time)

	var location = Label.new()
	location.text = location_line(str(MapSystem.current_map_id) if MapSystem and "current_map_id" in MapSystem else "")
	location.position = Vector2(8, info_y + step)
	## A long place name at a large Text Size ends in "…" at the panel's edge rather than past its border.
	location.clip_text = true
	location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	location.anchor_right = 1.0  # the line follows its panel's width, which is set after it is built
	location.offset_right = -8.0
	location.add_theme_font_size_override("font_size", TextScale.scaled(14))
	location.add_theme_color_override("font_color", SUBTITLE_COLOR)
	panel.add_child(location)

	# Corruption readout (2026-07-02): outside autogrind UI the player
	# had NO surface showing corruption — a save-threatening core
	# mechanic. Hidden at zero so untouched players meet it diegetically.
	if corr_lines.size() > 0:
		var corr = Label.new()
		corr.text = str(corr_lines[0])
		corr.position = Vector2(8, info_y + step * 2.0)
		corr.add_theme_font_size_override("font_size", TextScale.scaled(14))
		corr.add_theme_color_override("font_color", Color(0.85, 0.3, 0.45))
		panel.add_child(corr)
		if corr_lines.size() > 1:
			var fx_label = Label.new()
			fx_label.text = str(corr_lines[1])
			## ⛔ WAS A LITERAL `Vector2(190, 14)` WITH `clip_text`. clip_text takes the text out of
			## the minimum size, so unlike every other Label here this box does NOT clamp up to its
			## content — it really is 14px tall, and a scaled(10) font is 20px at 200%, so the
			## corruption effects line was cut off vertically by the box meant to hold it.
			fx_label.position = Vector2(8, info_y + step * 3.0)
			fx_label.add_theme_font_size_override("font_size", TextScale.scaled(INFO_FX_FONT_SIZE))
			var fx_fs: int = TextScale.scaled(INFO_FX_FONT_SIZE)
			var fx_f: Font = _menu_font()
			var fx_line: float = float(fx_fs) * 1.4 if fx_f == null else fx_f.get_height(fx_fs)
			fx_label.size = Vector2(190, maxf(14.0, fx_line))
			fx_label.clip_text = true
			fx_label.add_theme_color_override("font_color", Color(0.7, 0.35, 0.45))
			panel.add_child(fx_label)

	## Auto-Heal's readout: sits where the info lines are (and in the free space above them when the rows leave
	## any), drawn over play time / location while it is up, gone when the cursor leaves the row.
	var rows_bottom: float = info_y if _menu_windowed else y_offset + _menu_per_col * item_height
	_readout_box = _build_readout_box(panel, panel_size, minf(rows_bottom + 6.0, info_y), step)
	_apply_readout()
	return panel


func _build_readout_box(panel: Control, panel_size: Vector2, top: float, step: float) -> Control:
	var box := Control.new()
	box.name = "AutoHealReadout"
	box.position = Vector2(8, top)
	box.size = Vector2(panel_size.x - 16.0, maxf(step, panel_size.y - 8.0 - top))
	box.clip_contents = true
	box.visible = false
	var bg := ColorRect.new()
	bg.color = PANEL_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(bg)
	var lbl := Label.new()
	lbl.name = "Lines"
	lbl.position = Vector2(0, 0)
	lbl.size = box.size
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.clip_text = true
	lbl.max_lines_visible = maxi(1, int(floor(box.size.y / step)))
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(INFO_FONT_SIZE))
	box.add_child(lbl)
	panel.add_child(box)
	return box


## Show the readout lines (headline first). Green headline on success, orange on a refusal.
func show_readout(lines: Array, ok: bool = true) -> void:
	_readout_lines = lines.duplicate()
	_readout_ok = ok
	_apply_readout()


func clear_readout() -> void:
	_readout_lines.clear()
	_apply_readout()


func _apply_readout() -> void:
	if _readout_box == null or not is_instance_valid(_readout_box):
		return
	_readout_box.visible = not _readout_lines.is_empty()
	var lbl := _readout_box.get_node_or_null("Lines") as Label
	if lbl == null:
		return
	var texts: Array[String] = []
	for l in _readout_lines:
		texts.append(str(l))
	lbl.text = "\n".join(texts)
	lbl.add_theme_color_override("font_color", HEAL_READOUT_COLOR if _readout_ok else Color(1.0, 0.6, 0.3))


## [] at zero corruption; ["Corruption: N% (k effects)"] plus an
## optional pretty-named effects line otherwise. Static for testability.
static func _corruption_summary(level: float, effects: Array) -> Array:
	if level <= 0.0:
		return []
	var pct: int = int(round(level * 100.0))
	var fx: int = effects.size()
	var head: String = "Corruption: %d%%" % pct
	if fx > 0:
		head += " (%d effect%s)" % [fx, "" if fx == 1 else "s"]
	var lines: Array = [head]
	if fx > 0:
		var names: Array = []
		for e in effects:
			names.append(str(e).replace("_", " ").capitalize())
		lines.append("  " + ", ".join(names))
	return lines


## An entry holds something the player has not looked at yet. Only ids still owned AND shown inside count, so a
## potion drunk before it was seen, or a bomb the field Items list never lists, cannot light the entry forever.
func _option_has_news(option: Dictionary) -> bool:
	if GameState == null:
		return false
	match str(option.get("id", "")):
		"items":
			var owned: Array = []
			for member in party:
				if member != null and "inventory" in member:
					for item_id in member.inventory:
						if int(member.inventory[item_id]) > 0 and ItemsMenu.lists_item(str(item_id)):
							owned.append(str(item_id))
			return GameState.any_unseen_in(owned)
		"equipment":
			var gear: Array = []
			for entries in _shared_equipment_pool().values():
				gear.append_array(entries)
			return GameState.any_unseen_in(gear)
	return false


func _refresh_news_tags() -> void:
	for o in _menu_options:
		var tag = _news_tags.get(str(o.get("id", "")))
		if tag != null and is_instance_valid(tag):
			tag.visible = _option_has_news(o)


## How `count` rows fit a box: balanced COLUMNS when they fit side by side (every option visible), else ONE column in a window `per_col` rows tall.
static func menu_layout(count: int, pitch: float, row_w: float, avail_w: float, avail_h: float) -> Dictionary:
	var fit: int = maxi(1, int(floor((avail_h + MENU_ROW_GAP) / maxf(pitch, 1.0))))
	if count <= fit:
		return {"windowed": false, "cols": 1, "per_col": maxi(count, 1)}
	var cols: int = int(ceil(float(count) / float(fit)))
	if cols * row_w + (cols - 1) * MENU_COL_GAP <= avail_w:
		return {"windowed": false, "cols": cols, "per_col": int(ceil(float(count) / float(cols)))}
	return {"windowed": true, "cols": 1, "per_col": fit}


func _page_button(direction: int, at: Vector2, target_size: Vector2) -> Button:
	var button := Button.new()
	button.text = "▲" if direction < 0 else "▼"
	button.position = at
	button.size = target_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", TextScale.scaled(INFO_FONT_SIZE))
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = SELECTED_COLOR.lightened(0.12) if state == "hover" else SELECTED_COLOR
		style.set_border_width_all(2)
		style.border_color = BORDER_LIGHT if state == "pressed" else BORDER_SHADOW
		if state == "pressed":
			style.bg_color = PANEL_COLOR
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(_page_options.bind(direction))
	return button


func _page_options(direction: int) -> void:
	if _submenu_open or not _menu_windowed:
		return
	var next := clampi(_menu_first + direction * _menu_per_col, 0, _menu_labels.size() - _menu_per_col)
	if next == _menu_first:
		return
	selected_index += next - _menu_first
	_menu_first = next
	_update_selection()
	SoundManager.play_ui("menu_move")


## Windowed only: slide the rows so the selected one is inside the window, and show which way more rows lie.
func _follow_menu_cursor() -> void:
	if not _menu_windowed or _menu_window == null or not is_instance_valid(_menu_window):
		return
	_menu_first = clampi(_menu_first, selected_index - _menu_per_col + 1, selected_index)
	_menu_first = clampi(_menu_first, 0, maxi(_menu_labels.size() - _menu_per_col, 0))
	# The cursor can scroll one item at a time, so show the actual range.
	_menu_title.text = "MENU   %d-%d / %d" % [_menu_first + 1, _menu_first + _menu_per_col, _menu_labels.size()]
	for i in range(_menu_labels.size()):
		(_menu_labels[i] as Control).position.y = (i - _menu_first) * _menu_pitch
	if _menu_more_up != null:
		_menu_more_up.visible = _menu_first > 0
	if _menu_more_down != null:
		_menu_more_down.visible = _menu_first + _menu_per_col < _menu_labels.size()


func _create_menu_item(option: Dictionary, index: int, row_w: float, row_h: float) -> Control:
	"""Create a single menu item. `row_w`/`row_h` are derived from the scaled font by the caller."""
	var item = Control.new()
	item.size = Vector2(row_w, row_h)
	var text_y := 2.0 + floorf((row_h - _menu_row_h()) * 0.5)

	# Selection highlight
	## Anchored, not sized: the row's own width is the only correct answer at any Text Size, and a
	## literal cannot be one. Same idiom as JobMenu and AbilitiesMenu.
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	item.add_child(highlight)

	# Cursor indicator
	var cursor = Label.new()
	cursor.text = "▶" if index == selected_index else " "
	cursor.position = Vector2(MENU_CURSOR_X, text_y)
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(MENU_FONT_SIZE))
	cursor.add_theme_color_override("font_color", Color.YELLOW if option["enabled"] else DISABLED_COLOR)
	cursor.name = "Cursor"
	item.add_child(cursor)

	# Label
	var label = Label.new()
	label.text = option["label"]
	label.position = Vector2(_menu_label_x(), text_y)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", TEXT_COLOR if option["enabled"] else DISABLED_COLOR)
	label.name = "Label"
	item.add_child(label)

	if str(option.get("id", "")) in ["items", "equipment"]:
		var tag := NewItemTag.make(MENU_FONT_SIZE)
		var fs: int = TextScale.scaled(MENU_FONT_SIZE)
		var f: Font = _menu_font()
		var label_w: float = float(str(option["label"]).length() * fs) if f == null else f.get_string_size(str(option["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		tag.position = Vector2(_menu_label_x() + label_w + NEWS_TAG_GAP, text_y)
		tag.visible = _option_has_news(option)
		item.add_child(tag)
		_news_tags[str(option["id"])] = tag

	# Mouse click overlay
	## From the ROW, not a literal 180x24: at 200% the row is taller and wider than that, so the
	## bottom of a highlighted row did not answer a click.
	MenuMouseHelper.make_clickable(item, index, row_w, row_h,
		_on_menu_click.bind(index), _on_menu_hover.bind(index))

	return item


func _get_job_color(member: Combatant) -> Color:
	"""Get color based on job"""
	if not member.job:
		return Color(0.3, 0.3, 0.5)
	match member.job.get("id", ""):
		"fighter": return Color(0.4, 0.2, 0.2)
		"cleric": return Color(0.4, 0.4, 0.2)
		"rogue": return Color(0.2, 0.4, 0.2)
		"mage": return Color(0.3, 0.2, 0.4)
		"bard": return Color(0.42, 0.36, 0.1)
		_: return Color(0.3, 0.3, 0.5)


func _format_play_time() -> String:
	"""Format play time from GameState"""
	if GameState:
		return GameState.get_playtime_formatted()
	return "00:00:00"


func _update_party_stats() -> void:
	"""Update dynamic content in party cards without rebuilding the tree"""
	for i in range(min(party.size(), _party_panels.size())):
		var member = party[i]
		var card = _party_panels[i]

		var name_lbl = card.get_node_or_null("NameLabel")
		if name_lbl:
			name_lbl.text = member.combatant_name

		var job_lbl = card.get_node_or_null("JobLabel")
		if job_lbl:
			job_lbl.text = card_job_text(member)
		# Job text refreshes in place; the face was baked at open and kept the previous job.
		_refresh_card_portrait(card, member)

		var hp_bar = card.get_node_or_null("HPBar")
		if hp_bar:
			var hp_fill = hp_bar.get_node_or_null("Fill")
			var hp_value = hp_bar.get_node_or_null("Value")
			var hp_pct := _stat_fraction(member.current_hp, member.max_hp)
			if hp_fill:
				hp_fill.size.x = STAT_BAR_W * _card_k() * hp_pct
				hp_fill.color = Color.LIME if hp_pct > 0.3 else Color.RED
			if hp_value:
				hp_value.text = "%d/%d" % [member.current_hp, member.max_hp]

		var mp_bar = card.get_node_or_null("MPBar")
		if mp_bar:
			var mp_fill = mp_bar.get_node_or_null("Fill")
			var mp_value = mp_bar.get_node_or_null("Value")
			var mp_pct := _stat_fraction(member.current_mp, member.max_mp)
			if mp_fill:
				mp_fill.size.x = STAT_BAR_W * _card_k() * mp_pct
				mp_fill.color = Color.CYAN if mp_pct > 0.3 else Color.DARK_CYAN
			if mp_value:
				mp_value.text = "%d/%d" % [member.current_mp, member.max_mp]

		# Refresh KO overlay + label — matches the always-present nodes stamped by _create_party_card.
		var dead_overlay = card.get_node_or_null("DeadOverlay")
		if dead_overlay:
			dead_overlay.visible = not member.is_alive
		var dead_label = card.get_node_or_null("DeadLabel")
		if dead_label:
			dead_label.visible = not member.is_alive
		var ailment_label = card.get_node_or_null("AilmentLabel")
		if ailment_label:
			ailment_label.text = StatusNames.list_line(member.status_effects)
			ailment_label.visible = ailment_label.text != ""
	_refresh_auto_heal_row()


## The card is rebuilt only when the menu opens. A job change closes back onto that card, so the face has to follow the job the label already reads.
func _refresh_card_portrait(card: Control, member: Combatant) -> void:
	var job_id := "fighter"
	if member.job is Dictionary:
		job_id = str((member.job as Dictionary).get("id", "fighter"))
	var portrait := card.get_node_or_null("Portrait")
	if portrait != null and str(portrait.get("job_id")) == job_id:
		return
	var at := 0
	if portrait != null:
		at = portrait.get_index()
		card.remove_child(portrait)
		portrait.free()
	var custom = member.get("customization") if "customization" in member else null
	var fresh := CharacterPortraitClass.new(custom, job_id, CharacterPortraitClass.PortraitSize.MEDIUM)
	fresh.name = "Portrait"
	fresh.position = Vector2(4, 4)
	card.add_child(fresh)
	if at < card.get_child_count():
		card.move_child(fresh, at)


func _update_selection() -> void:
	"""Update visual selection state using cached references"""
	if not _readout_lines.is_empty() and (selected_index < 0 or selected_index >= _menu_options.size() or str(_menu_options[selected_index].get("id", "")) != "auto_heal"):
		clear_readout()
	for i in range(_highlight_refs.size()):
		_highlight_refs[i].color = SELECTED_COLOR if i == selected_index else Color.TRANSPARENT
		_cursor_refs[i].text = "▶" if i == selected_index else " "
	_follow_menu_cursor()

	for i in range(_card_bg_refs.size()):
		_card_bg_refs[i].color = SELECTED_COLOR if i == selected_character else Color(0.08, 0.08, 0.12)
	# A party that scrolls keeps the selected card in view.
	if selected_character >= 0 and selected_character < _party_panels.size():
		var card: Control = _party_panels[selected_character]
		var scroller := card.get_parent().get_parent() as ScrollContainer if is_instance_valid(card) and card.get_parent() != null else null
		if scroller != null:
			scroller.ensure_control_visible(card)


## One navigation step plus its feedback, shared by a keypress and a held repeat so the
## two can never drift apart.
func _nav_step(action: String) -> void:
	match action:
		"ui_up":
			selected_index = (selected_index - 1 + _menu_options.size()) % _menu_options.size()
		"ui_down":
			selected_index = (selected_index + 1) % _menu_options.size()
		## struktured 2026-11-29: "left/right on dpad need to go back to just left right on menus instead
		## of cycling the characters … just let L/R cycle characters in every screen". Left/right move
		## between the row COLUMNS; the character is the shoulders' job (_cycle_character).
		"ui_left", "ui_right":
			var to: int = column_step(selected_index, -1 if action == "ui_left" else 1, _menu_options.size(), _menu_cols, _menu_per_col)
			if to == selected_index:
				return
			selected_index = to
		_:
			return
	_update_selection()
	SoundManager.play_ui("menu_move")


## Where left/right land in a column-major grid of `count` rows, `per_col` to a column. One column
## (or windowed) = no move. Right from a row the last, shorter column does not reach lands on that
## column's bottom row, as a grid menu does; anything else off the grid holds still.
static func column_step(index: int, dir: int, count: int, cols: int, per_col: int) -> int:
	if cols <= 1 or per_col <= 0 or count <= 0:
		return index
	var to: int = index + dir * per_col
	if to < 0:
		return index
	if to >= count:
		var last: int = count - 1
		return last if dir > 0 and floori(float(last) / per_col) > floori(float(index) / per_col) else index
	return to


## True when this shoulder press should step the character. A trigger ramp is many presses; only the first counts.
func _shoulder_axis_step(event: InputEvent, which: String) -> bool:
	if not (event is InputEventJoypadMotion):
		return true
	if which == "defer":
		if _defer_axis_held:
			return false
		_defer_axis_held = true
	else:
		if _advance_axis_held:
			return false
		_advance_axis_held = true
	return true


## L/R: the highlighted party card, i.e. who Equipment / Jobs / Status / Abilities open on. Was the
## d-pad's job; the shoulders used to cycle the overworld LEADER here, which he called "a waste".
func _whose_label() -> String:
	return "Hero: %s" % party[clampi(selected_character, 0, party.size() - 1)].combatant_name


func _cycle_character(delta: int) -> void:
	if party.size() < 2:
		return
	selected_character = wrapi(selected_character + delta, 0, party.size())
	for opt in _menu_options:
		if opt.get("id", "") == "whose":
			opt["label"] = _whose_label()
			_ui_built = false
			_build_ui()
	_update_selection()
	SoundManager.play_ui("menu_move")


## The overworld leader now changes from the Party screen (Confirm on a member), not from L/R here.
func _set_leader(index: int) -> void:
	if index < 0 or index >= party.size() or index == int(GameState.party_leader_index):
		return
	GameState.party_leader_index = index
	_ui_built = false
	party_leader_changed.emit(index)


## Hold-to-repeat. These guards MIRROR _input's — without them a hold would keep stepping
## the menu underneath an open submenu or during the fade-in, which _input explicitly refuses.
func _process(delta: float) -> void:
	# Before the early return: a release during a submenu or fade must still clear the latch.
	if _defer_axis_held and not Input.is_action_pressed("battle_defer"):
		_defer_axis_held = false
	if _advance_axis_held and not Input.is_action_pressed("battle_advance"):
		_advance_axis_held = false
	# Rotation changes how many picture pixels fit under a finger. Rebuilding
	# while a submenu owns the screen would also free that submenu.
	var relayout := _footer_needs_room or _built_touch_target != TextScale.touch_target_px
	if relayout and _ui_built and visible and not _submenu_open and not is_queued_for_deletion():
		_ui_built = false
		_build_ui()
	# is_queued_for_deletion too: none of these hide before queue_free(), so a menu closed
	# mid-hold stays visible one more frame and the ramped repeat steps a dying node.
	if not visible or is_queued_for_deletion() or modulate.a < 1.0 or _submenu_open or party.is_empty():
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action != "":
		_nav_step(action)


func _input(event: InputEvent) -> void:
	"""Handle menu input"""
	if not visible:
		return

	# Ignore input during the 0.15s fade-in tween so a held confirm can't
	# pick a stale option while the panel is invisible.
	## LEAVING is exempt. The guard defends against picking an UNSEEN ROW, which closing is not, and
	## it swallowed Back for the whole fade — measured ~160ms, every press in it silently lost. Open
	## the menu, change your mind, press Back, nothing happens. Confirm and navigation stay blocked.
	if modulate.a < 1.0:
		if not event.is_echo() and (event.is_action_pressed("ui_cancel") or is_toggle_event(event)):
			_close_menu()
			get_viewport().set_input_as_handled()
		return

	# Submenus handle their own input now (including the standalone
	# TeleportMenu that replaced the inline teleport logic). Just bail.
	if _submenu_open:
		return

	if party.is_empty():
		return

	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis as well as the d-pad, and
	# an axis carries no echo flag — so one stick push used to step the cursor five rows.
	var nav := MenuNav.step(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(nav)
		get_viewport().set_input_as_handled()

	elif nav == "ui_left":
		_nav_step("ui_left")
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		_nav_step("ui_right")
		get_viewport().set_input_as_handled()

	elif event.is_action_released("battle_defer"):
		_defer_axis_held = false
	elif event.is_action_released("battle_advance"):
		_advance_axis_held = false

	# L shoulder / battle_defer = previous character. Buttons stay unlatched: one press, one step.
	elif event.is_action_pressed("battle_defer") and not event.is_echo():
		if _shoulder_axis_step(event, "defer"):
			_cycle_character(-1)
		get_viewport().set_input_as_handled()

	# R shoulder / battle_advance = next character. Same axis gate as defer.
	elif event.is_action_pressed("battle_advance") and not event.is_echo():
		if _shoulder_axis_step(event, "advance"):
			_cycle_character(1)
		get_viewport().set_input_as_handled()

	# Confirm
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		var option = _menu_options[selected_index]
		if str(option.get("id", "")) == "auto_heal":
			_handle_menu_action("auto_heal")
		elif option["enabled"]:
			_handle_menu_action(option["id"])
			SoundManager.play_ui("menu_select")
		else:
			SoundManager.play_ui("menu_error")
		get_viewport().set_input_as_handled()

	# Close menu
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_menu()
		get_viewport().set_input_as_handled()

	# The toggle key closes too, as the pad's north face does
	elif event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == TOGGLE_KEY:
		_close_menu()
		get_viewport().set_input_as_handled()

	# The pad button that opened the menu closes it, as the toggle key does
	elif event is InputEventJoypadButton and is_toggle_event(event):
		_close_menu()
		get_viewport().set_input_as_handled()


func _handle_menu_action(action_id: String) -> void:
	"""Handle menu option selection"""
	var target = party[selected_character] if selected_character < party.size() else null

	match action_id:
		"quest_log":
			_open_quest_log()
		"party":
			_open_party_status()
		"items":
			_open_items_menu()
		"equipment":
			_open_equipment_menu(target)
		"jobs":
			_open_jobs_menu(target)
		"status":
			_open_status_menu(target)
		"abilities":
			_open_abilities_menu(target)
		"auto_heal":
			_auto_heal()
		"lenses":
			_open_lens_menu()
		"autobattle":
			menu_action.emit("autobattle", target)
			_release_companion_popup(false)
			_close_menu()
		"autobattle_toggle":
			# Mouse path to the global sticky toggle (same effect as Minus).
			# Emitting menu_action triggers GameLoop._toggle_all_autobattle,
			# which already calls refresh_autobattle_label() back into us
			# (via the audit-fix in 8c58e1b). No need to duplicate the
			# label-derivation logic here. Don't close the menu — user
			# might want to see the new state in the label and toggle
			# again or do something else.
			menu_action.emit("autobattle_toggle", null)
		"autogrind":
			menu_action.emit("autogrind", null)
			_release_companion_popup(false)
			_close_menu()
		"save":
			_open_save_screen(SaveScreenClass.Mode.SAVE)
		"load":
			_open_save_screen(SaveScreenClass.Mode.LOAD)
		"cutscene_gallery":
			_open_cutscene_gallery()
		"bestiary":
			_open_bestiary()
		"formations":
			_open_formations()
		"records":
			_open_records()
		"world_map":
			_open_world_map()
		"controls":
			_open_controls()
		"settings":
			_open_settings()
		"teleport":
			_open_teleport_menu()
		"companion_ask":
			_open_companion_ask()
		"party_chat":
			menu_action.emit("party_chat", null)
			_close_menu()
		"whose":
			_cycle_character(1)
		"crystal_warp":
			menu_action.emit("crystal_warp", null)
			_close_menu()
		_:
			## A row with no arm is a DEAD ROW: the player selects it and nothing happens, silently.
			## Four lanes hit this shape on 2026-10-12 (a match with no else, a two-branch
			## classifier, a positive-match set, a shared `_:`); this one was correct and unguarded.
			push_warning("[OverworldMenu] no dispatch arm for menu row '%s' — the row does nothing" % action_id)


## #525: cast the plan, refresh the cards in place, and write the result into the menu's info block
## (struktured 2026-12-05: no toast over the rows). The menu stays open.
## Grey the Auto-Heal row when it cannot help (already topped off, or no payable spell and no eligible item).
## Called when the menu opens and whenever party HP/MP/inventory is refreshed in place.
func _refresh_auto_heal_row() -> void:
	var usable: bool = AutoHeal.can_act(party)
	for i in range(_menu_options.size()):
		if str(_menu_options[i].get("id", "")) != "auto_heal":
			continue
		_menu_options[i]["enabled"] = usable
		if i < _menu_labels.size() and is_instance_valid(_menu_labels[i]):
			var item: Control = _menu_labels[i]
			var label := item.get_node_or_null("Label") as Label
			var cursor := item.get_node_or_null("Cursor") as Label
			var color: Color = TEXT_COLOR if usable else DISABLED_COLOR
			if label:
				label.add_theme_color_override("font_color", color)
			if cursor:
				cursor.add_theme_color_override("font_color", Color.YELLOW if usable else DISABLED_COLOR)
		break


func _auto_heal() -> void:
	var r: Dictionary = AutoHeal.run(party)
	var ok: bool = bool(r.get("ok", false))
	AutoHeal.play_feedback(r)
	show_readout(r.get("lines", [str(r.get("text", ""))]), ok)
	_update_party_stats()


func _open_cutscene_gallery() -> void:
	_submenu_open = true
	var gallery = CutsceneGalleryClass.new()
	gallery.set_anchors_preset(Control.PRESET_FULL_RECT)
	gallery.closed.connect(_on_submenu_closed)
	add_child(gallery)
	_hide_main_ui(gallery)


## ⛔ FOUR DERIVED CAPTIONS, BUILT ONCE. Character cycling binds battle_defer/battle_advance, so a
## profile cycle moves the shoulders too — this is not only the face-convention case. ControlsMenu
## opens as a child of this screen, so every one of them could go stale while the player watched.
func _footer_text(reserve_columns: bool = false) -> String:
	if RealPads.touch_only():
		return "Tap to open    %s: Close    %s/%s: Character" % [
			InputProfileManager.hint_for_action("ui_cancel"),
			InputProfileManager.hint_for_action("battle_defer"),
			InputProfileManager.hint_for_action("battle_advance")]
	## ←→ is named only when there is a second column for it to reach.
	return KeyLabel.on_tv(("↑↓: Select" if not reserve_columns and _menu_cols <= 1 else "↑↓←→: Select") + "  %s/Click: Confirm  %s/RClick: Close  %s/%s: Character" % [
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel"),
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance")])


func _place_footer(bounds: Vector2) -> void:
	MenuChrome.fit_footer_text(_footer, Rect2(16, bounds.y - 32.0, bounds.x - 32.0, 28.0))


func _refresh_footer() -> void:
	if _footer and is_instance_valid(_footer):
		_footer.text = _footer_text()
		_place_footer(get_viewport().get_visible_rect().size)
		_footer_needs_room = is_instance_valid(_menu_panel) and _footer.position.y < _menu_panel.get_rect().end.y + 4.0


func _open_controls() -> void:
	_submenu_open = true
	var ControlsMenuScript = load("res://src/ui/ControlsMenu.gd")
	if not ControlsMenuScript:
		# Never leave the flag stuck true — it would swallow ui_cancel forever.
		# Same defensive shape as SettingsMenu._open_controls_menu.
		_submenu_open = false
		return
	var controls = ControlsMenuScript.new()
	controls.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls.closed.connect(_on_submenu_closed)
	add_child(controls)
	_hide_main_ui(controls)


func _open_companion_ask() -> void:
	_submenu_open = true
	var ask := CompanionAskMenu.new()
	ask.context = {"party_jobs": CompanionAsk.jobs_of(party)}
	ask.closed.connect(_on_submenu_closed)
	add_child(ask)
	_hide_main_ui(ask)


func _open_bestiary() -> void:
	_submenu_open = true
	var bestiary = BestiaryMenuClass.new()
	bestiary.set_anchors_preset(Control.PRESET_FULL_RECT)
	bestiary.closed.connect(_on_submenu_closed)
	add_child(bestiary)
	_hide_main_ui(bestiary)


func _open_lens_menu() -> void:
	_submenu_open = true
	var lens_menu = load("res://src/ui/LensMenu.gd").new()
	lens_menu.party = party
	lens_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	lens_menu.closed.connect(_on_submenu_closed)
	add_child(lens_menu)
	_hide_main_ui(lens_menu)


func _open_formations() -> void:
	_submenu_open = true
	var formations = load("res://src/ui/FormationsMenu.gd").new()
	formations.party = party
	formations.set_anchors_preset(Control.PRESET_FULL_RECT)
	formations.closed.connect(_on_submenu_closed)
	add_child(formations)
	_hide_main_ui(formations)


func _open_records() -> void:
	_submenu_open = true
	var records = load("res://src/ui/RecordsMenu.gd").new()
	records.set_anchors_preset(Control.PRESET_FULL_RECT)
	records.closed.connect(_on_submenu_closed)
	add_child(records)
	_hide_main_ui(records)


func _open_world_map() -> void:
	_submenu_open = true
	var world_map = WorldMapMenuClass.new()
	world_map.set_anchors_preset(Control.PRESET_FULL_RECT)
	world_map.closed.connect(_on_submenu_closed)
	add_child(world_map)
	_hide_main_ui(world_map)


func _open_quest_log() -> void:
	_submenu_open = true
	var quest_log = QuestLogClass.new()
	quest_log.set_anchors_preset(Control.PRESET_FULL_RECT)
	quest_log.setup()
	quest_log.closed.connect(_on_submenu_closed)
	add_child(quest_log)
	_hide_main_ui(quest_log)


func _open_save_screen(mode: int) -> void:
	"""Open the save/load screen"""
	_submenu_open = true
	var save_screen = SaveScreenClass.new()
	save_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_screen.setup(mode, party)
	save_screen.closed.connect(_on_save_screen_closed)
	save_screen.save_completed.connect(_on_save_completed)
	save_screen.load_completed.connect(_on_load_completed)
	add_child(save_screen)
	_hide_main_ui(save_screen)


func _on_save_screen_closed() -> void:
	"""Save screen closed - show main menu again"""
	_submenu_open = false
	_restore_main_ui()
	_build_ui()


func _on_save_completed(_slot: int) -> void:
	"""Save completed - GameLoop listens to SaveSystem.save_completed and fires the toast globally."""
	pass


func _on_load_completed(_slot: int) -> void:
	"""Load completed from the in-game Save/Load screen.

	Bug fix (2026-06-14): SaveSystem.load_game(slot) (fired by SaveScreen in
	Mode.LOAD) writes into GameState — including GameState.player_party (the
	dict array), gold, story flags and the saved map/position — but it does
	NOT rebuild GameLoop.party, the live Array[Combatant] that battles and
	menus consume. The title-screen Continue, Game-Over Continue and F3
	quick-load paths all call GameLoop._restore_party_from_save_data() after
	load_game; the in-game menu Load path never did, so the player kept their
	pre-load Combatants (post-mistake HP/MP/level/job/equipment) while the
	rest of the world reflected the loaded save — a silent state desync
	(CLAUDE.md: "silent failures are worse than crashes"). We mirror the
	quick-load flow here without touching GameLoop: locate the GameLoop scene
	root and ask it to rehydrate the live party (+ restart exploration so the
	player warps to the saved position) before closing the menu.
	"""
	_rehydrate_party_after_load()
	# Confirm to the player the load actually landed (the in-game menu Load
	# path had no equivalent of the F3 quick-load toast).
	if Toast:
		Toast.show(get_tree().current_scene, "Game Loaded", Toast.SUCCESS_COLOR)
	_close_menu()


func _rehydrate_party_after_load() -> void:
	"""Rebuild GameLoop.party from the just-loaded GameState and re-enter the
	saved map. Mirrors GameLoop._quick_load_with_toast. Safe no-op if the
	GameLoop root can't be reached (e.g. menu opened outside the normal loop).
	Uses the canonical /root/GameLoop lookup (same idiom as OverworldPlayer)."""
	var game_loop = get_node_or_null("/root/GameLoop")
	if game_loop == null or not game_loop.has_method("_restore_party_from_save_data"):
		return
	# Rehydrate the live Array[Combatant] from GameState.player_party.
	game_loop._restore_party_from_save_data()
	# Restart exploration so the player teleports to the saved map/position,
	# exactly as the F3 quick-load path does. Only when actually exploring.
	if game_loop.current_state == game_loop.LoopState.EXPLORATION and game_loop.has_method("_start_exploration"):
		game_loop._start_exploration()


func _open_settings() -> void:
	"""Open the settings submenu"""
	_submenu_open = true
	if SettingsMenuScript:
		var settings = SettingsMenuScript.new()
		settings.set_anchors_preset(Control.PRESET_FULL_RECT)
		settings.closed.connect(_on_settings_closed)
		settings.quit_to_title.connect(_on_quit_to_title)
		settings.start_boss_battle.connect(_on_settings_boss_battle)
		# Forward debug-teleport request from Settings → OverworldMenu →
		# GameLoop. The same teleport_requested signal we already emit
		# directly from our own teleport submenu (and that GameLoop is
		# already wired to listen for) — just relayed through. Without
		# this, the user picking a destination in Settings → Debug
		# Teleport silently does nothing. Fixed 2026-05-03.
		if settings.has_signal("teleport_requested"):
			settings.teleport_requested.connect(_on_settings_teleport_chosen)
		add_child(settings)
		_hide_main_ui(settings)


func _on_settings_teleport_chosen(map_id: String, spawn_point: String) -> void:
	"""Forward teleport request from settings up to GameLoop. SettingsMenu
	already queue_freed itself, so we just need to re-emit on our level."""
	_submenu_open = false
	teleport_requested.emit(map_id, spawn_point)
	queue_free()  # Close OverworldMenu too — GameLoop will transition


func _on_quit_to_title() -> void:
	"""Handle quit to title request from settings"""
	quit_to_title.emit()
	queue_free()


func _on_settings_boss_battle(boss_id: String) -> void:
	"""Handle boss battle request from settings debug menu"""
	start_boss_battle.emit(boss_id)
	queue_free()


func _on_settings_closed() -> void:
	"""Settings menu closed - show main menu again"""
	_submenu_open = false
	_restore_main_ui()
	_build_ui()  # Refresh UI


func _open_items_menu() -> void:
	"""Open the items submenu"""
	_submenu_open = true
	var items_menu = ItemsMenuClass.new()
	items_menu.set_anchors_preset(Control.PRESET_FULL_RECT)

	# Aggregate inventory from all party members
	var party_inventory: Dictionary = {}
	for member in party:
		if "inventory" in member:
			for item_id in member.inventory:
				if party_inventory.has(item_id):
					party_inventory[item_id] += member.inventory[item_id]
				else:
					party_inventory[item_id] = member.inventory[item_id]

	items_menu.setup(party, party_inventory)
	items_menu.closed.connect(_on_submenu_closed)
	items_menu.item_used.connect(_on_item_used)
	add_child(items_menu)
	_hide_main_ui(items_menu)


func _on_item_used(_item_id: String, _target: Combatant) -> void:
	"""Handle item usage - refresh party display"""
	pass  # UI will refresh when menu closes


func _open_equipment_menu(target: Combatant) -> void:
	"""Open the equipment submenu for a character"""
	if not target:
		return

	_submenu_open = true
	var equip_menu = EquipmentMenuClass.new()
	equip_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Pass the party's owned gear. Omitting it made setup() fall back to the
	# ENTIRE catalog, so every item was equippable without ever being bought.
	var pool: Dictionary = _shared_equipment_pool()
	equip_menu.setup(target, pool["weapons"], pool["armors"], pool["accessories"])
	equip_menu.closed.connect(_on_submenu_closed)
	equip_menu.equipment_changed.connect(_on_equipment_changed)
	add_child(equip_menu)
	_hide_main_ui(equip_menu)


## GameLoop's shared pool. Owning nothing yields empty lists, which is a
## real answer — EquipmentMenu distinguishes that from "no list supplied".
func _shared_equipment_pool() -> Dictionary:
	var out := {"weapons": [], "armors": [], "accessories": []}
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return out
	var gl: Node = tree.root.get_node_or_null("GameLoop")
	if gl == null or not ("equipment_pool" in gl):
		return out
	var pool: Dictionary = gl.equipment_pool
	for slot_key in out.keys():
		var entries: Variant = pool.get(slot_key, [])
		if entries is Array:
			out[slot_key] = (entries as Array).duplicate()
	return out


func _on_equipment_changed(_slot: String, _item_id: String) -> void:
	"""Handle equipment change"""
	pass  # UI will refresh when menu closes


func _open_jobs_menu(target: Combatant) -> void:
	"""Open the jobs submenu for a character"""
	if not target:
		return

	_submenu_open = true
	var job_menu = JobMenuClass.new()
	job_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	job_menu.setup(target, party)
	job_menu.closed.connect(_on_submenu_closed)
	job_menu.job_changed.connect(_on_job_changed)
	add_child(job_menu)
	_hide_main_ui(job_menu)


func _on_job_changed(combatant: Combatant, _job_id: String, is_secondary: bool) -> void:
	# Map avatar updates on leader swaps and area entry. A primary-job change of that same person never went through either.
	if is_secondary or combatant == null or GameState == null:
		return
	var idx := party.find(combatant)
	if idx < 0 or idx != int(GameState.party_leader_index):
		return
	party_leader_changed.emit(idx)


func _open_party_status() -> void:
	"""Open the full-party status screen."""
	_submenu_open = true
	var screen = PartyStatusScreenClass.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.setup(party, int(GameState.party_leader_index))
	screen.leader_chosen.connect(_set_leader)
	screen.closed.connect(_on_submenu_closed)
	add_child(screen)
	_hide_main_ui(screen)


func _open_status_menu(target: Combatant) -> void:
	"""Open the status screen for a character"""
	if not target:
		return

	_submenu_open = true
	var status_menu = StatusMenuClass.new()
	status_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	status_menu.setup(target, party)
	status_menu.closed.connect(_on_submenu_closed)
	add_child(status_menu)
	_hide_main_ui(status_menu)


func _open_abilities_menu(target: Combatant) -> void:
	"""Open the abilities/passives menu for a character"""
	if not target:
		return

	_submenu_open = true
	var abilities_menu = AbilitiesMenuClass.new()
	abilities_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	abilities_menu.setup(target, party)
	abilities_menu.closed.connect(_on_submenu_closed)
	abilities_menu.passive_changed.connect(_on_passive_changed)
	add_child(abilities_menu)
	_hide_main_ui(abilities_menu)


func _on_passive_changed(_passive_id: String, _equipped: bool) -> void:
	"""Handle passive equip/unequip"""
	pass  # UI will refresh when menu closes


func _hide_main_ui(except: Control) -> void:
	"""Hide main menu UI while submenu is open, then slide-in the submenu"""
	_hidden_by_submenu.clear()
	for child in get_children():
		if child != except and child is Control and (child as Control).visible:
			_hidden_by_submenu.append(child as Control)
			(child as Control).visible = false
	_play_submenu_slide_in(except)


## Restore exactly what _hide_main_ui hid. Restoring EVERY child to true instead un-hides
## anything that was already hidden — the shape that reopened a closed cutscene panel.
func _restore_main_ui() -> void:
	for child in _hidden_by_submenu:
		if is_instance_valid(child):
			child.visible = true
	_hidden_by_submenu.clear()


func _play_submenu_slide_in(submenu_ctrl: Control) -> void:
	"""Slide the submenu in from a slight right offset"""
	var start_x = submenu_ctrl.position.x + 30.0
	var target_x = submenu_ctrl.position.x
	submenu_ctrl.position.x = start_x
	submenu_ctrl.modulate.a = 0.0
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(submenu_ctrl, "position:x", target_x, 0.15).set_ease(Tween.EASE_OUT)
	tween.tween_property(submenu_ctrl, "modulate:a", 1.0, 0.12)


func _on_submenu_closed() -> void:
	"""Generic handler for submenu close - show main menu again"""
	_submenu_open = false
	_restore_main_ui()
	_build_ui()  # Refresh UI to show updated stats


## Teleport Menu (debug only) — delegates to the standalone TeleportMenu
## (src/ui/TeleportMenu.gd) so SettingsMenu and OverworldMenu share a
## single, fully-mouse/kb/gamepad-accessible destination picker. The
## prior inline implementation was gamepad-only and listed a stale 12
## destinations vs the shared menu's 28 (every world, village, dungeon,
## masterite chamber, dragon cave). Refactored 2026-05-03.

func _open_teleport_menu() -> void:
	"""Open the teleport destination picker (standalone TeleportMenu)."""
	_submenu_open = true
	var TeleportMenuScript = load("res://src/ui/TeleportMenu.gd")
	if not TeleportMenuScript:
		_submenu_open = false
		return
	var tp = TeleportMenuScript.new()
	tp.name = "TeleportMenu"
	tp.set_anchors_preset(Control.PRESET_FULL_RECT)
	tp.teleport_requested.connect(_on_teleport_chosen)
	tp.closed.connect(_on_teleport_closed)
	add_child(tp)
	_hide_main_ui(tp)


func _on_teleport_chosen(map_id: String, spawn_point: String) -> void:
	"""Forward the teleport request up to GameLoop. The TeleportMenu
	already queue_freed itself on pick."""
	_submenu_open = false
	teleport_requested.emit(map_id, spawn_point)


func _on_teleport_closed() -> void:
	"""Teleport menu cancelled — restore main menu visibility."""
	_submenu_open = false
	_restore_main_ui()
	_build_ui()


func _on_menu_click(index: int) -> void:
	"""Handle mouse click on a menu item"""
	if _submenu_open:
		return
	selected_index = index
	_update_selection()
	var option = _menu_options[selected_index]
	if str(option.get("id", "")) == "auto_heal":
		_handle_menu_action("auto_heal")
	elif option["enabled"]:
		_handle_menu_action(option["id"])
		SoundManager.play_ui("menu_select")
	else:
		SoundManager.play_ui("menu_error")


func _on_menu_hover(index: int) -> void:
	"""Handle mouse hover on a menu item"""
	if _submenu_open:
		return
	if index != selected_index:
		selected_index = index
		_update_selection()
		SoundManager.play_ui("menu_move")


func _close_menu() -> void:
	"""Close the menu"""
	SoundManager.play_ui("menu_close")
	_release_companion_popup(true)
	closed.emit()
	queue_free()
