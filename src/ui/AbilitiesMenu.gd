extends Control
class_name AbilitiesMenu

## Abilities Menu - View abilities and manage passives
## Shows active abilities on left, passive management on right

signal closed()
signal passive_changed(passive_id: String, equipped: bool)

## Character reference
var character: Combatant = null
## The whole party, so a field Cast can pick who it lands on (setup's second argument).
var party: Array = []
## True while a single-target field Cast is choosing its target; _pick_index walks `party`.
var _picking: bool = false
var _pick_index: int = 0

## UI state
enum Tab { ABILITIES, PASSIVES }
var current_tab: int = Tab.ABILITIES
var selected_index: int = 0
## Sticky window starts, one per list; MenuScroll moves them only when the selection leaves them.
var _ability_scroll: int = 0
var _passive_scroll: int = 0
var _ability_labels: Array = []
var _passive_labels: Array = []

## Ability data cache
var _abilities_list: Array = []
var _passives_list: Array = []

## Style
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
## In-row information on a row that can be HIGHLIGHTED. DISABLED_COLOR measures 1.46:1 against
## SELECTED_COLOR, so the detail on the row you are standing on is the one that disappears;
## this reads 4.61:1 there and 9.47:1 off it. Same constant and same reason as JobMenu's.
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)
const MAGIC_COLOR = Color(0.6, 0.4, 1.0)
const PHYSICAL_COLOR = Color(1.0, 0.5, 0.3)
const SUPPORT_COLOR = Color(0.4, 0.9, 0.4)
## Tick 137: distinct color for Scriptweaver/Time Mage/Necromancer
## meta abilities — they manipulate save/code/reality and shouldn't
## share the physical color. Magenta sits visually between magic
## and support.
const META_COLOR = Color(0.95, 0.4, 0.95)
const PASSIVE_EQUIPPED = Color(1.0, 0.8, 0.3)
const PASSIVE_AVAILABLE = Color(0.7, 0.7, 0.8)
const TAB_ACTIVE = Color(0.3, 0.4, 0.6)
const TAB_INACTIVE = Color(0.15, 0.15, 0.2)


func _ready() -> void:
	call_deferred("_build_ui")


func setup(target: Combatant, game_party: Array = []) -> void:
	"""Initialize menu with character data"""
	character = target
	party = game_party if not game_party.is_empty() else [target]
	_build_abilities_list()
	_build_passives_list()
	call_deferred("_build_ui")


## The pad's trigger names, or the keyboard's member keys with no pad.
func _member_hint() -> String:
	var t: String = InputProfileManager.trigger_pair_hint()
	if t != "":
		return t
	return "%s/%s" % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")]


## The pad's shoulder buttons, or PgUp/PgDn with no pad (the keyboard's Q/W step the member here).
func _page_hint() -> String:
	if InputProfileManager.trigger_pair_hint() != "":
		return "%s/%s" % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")]
	return "PgUp/PgDn"


func _cycle_character(dir: int) -> void:
	if party.size() < 2:
		return
	var idx: int = party.find(character)
	if idx == -1:
		return
	character = party[wrapi(idx + dir, 0, party.size())]
	selected_index = 0
	_build_abilities_list()
	_build_passives_list()
	_build_ui()
	SoundManager.play_ui("menu_move")


func _build_abilities_list() -> void:
	"""Same list battle shows: kit, level unlocks, learned, purchased, secondary kit."""
	_abilities_list.clear()

	if not character:
		return

	var ids: Array = character.get_known_abilities()
	for ability_id in ids:
		var ability_data = _get_ability_data(str(ability_id))
		if not ability_data.is_empty():
			_abilities_list.append({
				"id": str(ability_id),
				"data": ability_data
			})

	# Sort by type then name
	_abilities_list.sort_custom(_sort_abilities)


func _sort_abilities(a: Dictionary, b: Dictionary) -> bool:
	var type_a = a["data"].get("type", "physical")
	var type_b = b["data"].get("type", "physical")
	if type_a != type_b:
		return type_a < type_b
	return a["data"].get("name", "") < b["data"].get("name", "")


func _get_ability_data(ability_id: String) -> Dictionary:
	## Tick 132: prefer JobSystem.get_ability (data/abilities.json) over
	## the synthesized stub. Pre-fix this menu showed every learned
	## ability as generic "physical" type / "A combat ability" desc —
	## type-coloring + descriptions silently wrong for all magic/support
	## abilities. Stub remains as fallback for unknown ids.
	if JobSystem and JobSystem.has_method("get_ability"):
		var data: Dictionary = JobSystem.get_ability(ability_id)
		if not data.is_empty():
			return data
	return {
		"id": ability_id,
		"name": ability_id.replace("_", " ").capitalize(),
		"type": "physical",
		"description": "A combat ability",
		"mp_cost": 0
	}


func _build_passives_list() -> void:
	"""Build list of available passives"""
	_passives_list.clear()

	if not character:
		return

	# Get all passives from PassiveSystem
	for passive_id in PassiveSystem.passives:
		var passive_data = PassiveSystem.get_passive(passive_id)
		var is_equipped = passive_id in character.equipped_passives
		var is_learned = passive_id in character.learned_passives

		_passives_list.append({
			"id": passive_id,
			"data": passive_data,
			"equipped": is_equipped,
			"learned": is_learned
		})

	# Sort: equipped first, then by category
	_passives_list.sort_custom(_sort_passives)


func _sort_passives(a: Dictionary, b: Dictionary) -> bool:
	# Equipped first
	if a["equipped"] != b["equipped"]:
		return a["equipped"]
	# Then by category
	var cat_a = a["data"].get("category", 0)
	var cat_b = b["data"].get("category", 0)
	if cat_a != cat_b:
		return cat_a < cat_b
	return a["data"].get("name", "") < b["data"].get("name", "")


## This menu's Text Size factor for its GEOMETRY (fonts go through TextScale): rows, strips and columns sit at authored
## positions, so they grow with the text. Panel WIDTHS stay viewport-relative. Exactly 1.0 at 100%.
var _k: float = 1.0


func _s(v: float) -> float:
	return v * _k


## The pixel line at this menu's 14px body, never shorter than the authored 16px pitch.
func _detail_line_h() -> float:
	var f: Font = UiFont.display()
	var px: int = TextScale.scaled(14)
	return maxf(_s(16), f.get_height(px) if f else float(px))


## ZOOM (struktured 2026-11-07, v2 per cowir-main 23219): one button turns the highlighted entry into a reading view
## under the tabs: its name and icon, the description at the LARGEST size that fills its box (never below
## AbilityZoom.MIN_FACTOR x the unzoomed text, unless the text is too long to fit even then), and the entry's mechanics as
## fact rows (AbilityFacts for abilities, the passive's own data for passives). Every size is measured off the font.
var _zoomed := false
## Share of the zoomed panel (under its header) the description gets; the fact rows take the rest.
const ZOOM_DESC_SHARE := 0.34


## A non-multiplier stat mod as a player reads it: a fraction (crit_chance 0.25, evasion 0.15) is a percent, "+25%",
## matching the description beside it; a whole-number mod stays a number.
static func flat_mod_text(v: float) -> String:
	var sign := "+" if v > 0 else ""
	if absf(v) < 1.0 and not is_zero_approx(v):
		return "%s%d%%" % [sign, roundi(v * 100.0)]
	return "%s%s" % [sign, str(int(v)) if is_equal_approx(v, roundf(v)) else "%.2f" % v]


## The fact rows for the highlighted entry: AbilityFacts for an ability, the passive's own status/category/mods for a passive.
func _zoom_facts() -> Array:
	if current_tab != Tab.PASSIVES:
		var a := _selected_ability()
		return [] if a.is_empty() else AbilityFacts.rows(str(a["id"]), character)
	if selected_index < 0 or selected_index >= _passives_list.size():
		return []
	var passive: Dictionary = _passives_list[selected_index]
	var data: Dictionary = passive["data"]
	var category_names = ["Offensive", "Defensive", "Utility", "Trade-off", "Meta"]
	var cat_idx: int = int(data.get("category", 0))
	var out: Array = [
		{"icon": null, "label": "Status", "value": "Equipped" if passive["equipped"] else ("Available" if passive.get("learned", false) else "Not learned")},
		{"icon": null, "label": "Category", "value": category_names[cat_idx] if cat_idx < category_names.size() else "Unknown"},
	]
	for mod_name in data.get("stat_mods", {}):
		var v = data["stat_mods"][mod_name]
		if str(mod_name).ends_with("_multiplier"):
			var pct := int((float(v) - 1.0) * 100)
			out.append({"icon": null, "label": StatNames.display_name(str(mod_name).replace("_multiplier", "")), "value": "%s%d%%" % ["+" if pct > 0 else "", pct]})
		else:
			out.append({"icon": null, "label": StatNames.display_name(str(mod_name)), "value": flat_mod_text(float(v))})
	return out


func _create_zoomed_panel(panel_size: Vector2) -> Control:
	var panel := Control.new()
	panel.size = panel_size
	var panel_bg := ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)
	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)
	var font: Font = ThemeDB.fallback_font
	var passive := current_tab == Tab.PASSIVES
	var list: Array = _passives_list if passive else _abilities_list
	if selected_index < 0 or selected_index >= list.size():
		return panel
	var entry: Dictionary = list[selected_index]
	var data: Dictionary = entry["data"]
	var pad: float = _s(16)
	var inner_w: float = panel_size.x - 2.0 * pad

	# Header: the icon and the name, twice the details panel's name size.
	var head_px: int = TextScale.scaled(28)
	var head_h: float = font.get_height(head_px)
	var x: float = pad
	if not passive:
		var icon := AbilityIcons.make_rect(str(entry["id"]), int(head_h))
		icon.name = "ZoomIcon"
		panel.add_child(icon)
		icon.position = Vector2(pad, pad)
		x += head_h + _s(8)
	var name_label := Label.new()
	name_label.name = "ZoomName"
	name_label.add_theme_font_size_override("font_size", head_px)
	name_label.add_theme_color_override("font_color", PASSIVE_EQUIPPED if passive and entry["equipped"] else (TEXT_COLOR if passive else _get_ability_color(data)))
	name_label.text = data.get("name", str(entry["id"]).replace("_", " ").capitalize())
	panel.add_child(name_label)
	name_label.position = Vector2(x, pad)

	# Description: the largest size that fills its box.
	var top: float = pad + head_h + _s(10)
	var body_h: float = panel_size.y - top - pad
	var desc_box := Vector2(inner_w, floorf(body_h * ZOOM_DESC_SHARE))
	var desc_text := str(data.get("description", "No description available"))
	var desc := Label.new()
	desc.name = "Description"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc.add_theme_font_size_override("font_size", AbilityZoom.fit_px(font, desc_text, desc_box))
	desc.add_theme_color_override("font_color", TEXT_COLOR)
	desc.text = desc_text
	panel.add_child(desc)
	desc.position = Vector2(pad, top)
	desc.size = desc_box

	# Fact rows: one per mechanic, label column then value, shrunk only as far as they must to fit what is left.
	var facts := _zoom_facts()
	var rows_top: float = top + desc_box.y + _s(12)
	var rows_h: float = panel_size.y - rows_top - pad
	var row_px: int = TextScale.scaled(40)   # as large as the rows' share allows (main 23237: rows read small beside the description)
	var label_w := 0.0
	while row_px > 1:
		label_w = 0.0
		for f in facts:
			label_w = maxf(label_w, font.get_string_size(str(f.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, row_px).x)
		var widest := 0.0
		for f in facts:
			widest = maxf(widest, font.get_string_size(str(f.get("value", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, row_px).x)
		var row_h: float = font.get_height(row_px) * 1.15
		if facts.size() * row_h <= rows_h and font.get_height(row_px) + _s(8) + label_w + _s(16) + widest <= inner_w:
			break
		row_px -= 1
	var rh: float = font.get_height(row_px) * 1.15
	for i in facts.size():
		var f: Dictionary = facts[i]
		var y: float = rows_top + i * rh
		var fx: float = pad
		var tex = f.get("icon", null)
		if tex is Texture2D:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			panel.add_child(ic)
			ic.position = Vector2(fx, y)
			ic.size = Vector2.ONE * font.get_height(row_px)
		fx += font.get_height(row_px) + _s(8)
		var l := Label.new()
		l.name = "FactLabel%d" % i
		l.add_theme_font_size_override("font_size", row_px)
		l.add_theme_color_override("font_color", SUBTITLE_COLOR)
		l.text = str(f.get("label", ""))
		panel.add_child(l)
		l.position = Vector2(fx, y)
		var v := Label.new()
		v.name = "FactValue%d" % i
		v.add_theme_font_size_override("font_size", row_px)
		v.add_theme_color_override("font_color", TEXT_COLOR)
		v.text = str(f.get("value", ""))
		panel.add_child(v)
		v.position = Vector2(fx + label_w + _s(16), y)
	return panel


func _set_zoom(on: bool) -> void:
	_zoomed = on
	_build_ui()
	SoundManager.play_ui("menu_expand" if on else "menu_close")


## Back from the menu's background: un-zooms first, closes only when not zoomed.
func _back() -> void:
	if _zoomed:
		_set_zoom(false)
	else:
		_close_menu()


## (The description floors stay at their AUTHORED px: they reproduce 100% exactly, and a scaled floor would push the
## line after it below a 2.0x panel. Past 100% the next line follows the measured text.)
## A wrapped label's height measured off its FONT at the width it wraps to (a Label's own minimum lags a pass).
static func wrapped_height(lbl: Label, width: float) -> float:
	var f: Font = lbl.get_theme_font("font")
	if f == null:
		return 0.0
	return f.get_multiline_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, width, lbl.get_theme_font_size("font_size")).y


func _build_ui() -> void:
	"""Build the menu UI"""
	PadCaptionRefresh.watch(self, _build_ui)  # footer names the pad; rebuild when it comes, goes or is rebound
	_k = float(TextScale.scaled(100)) / 100.0
	for child in get_children():
		child.name = "Freed%d" % child.get_instance_id()   # so this build's named nodes (Footer, ZoomedDetails) keep their names
		child.queue_free()
	_ability_labels.clear()
	_passive_labels.clear()

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var viewport_size = get_viewport().get_visible_rect().size
	if viewport_size.x == 0:
		viewport_size = Vector2(640, 480)

	# Tab buttons (top)
	var tabs_panel = _create_tabs_panel(Vector2(viewport_size.x - 32, _s(40)))
	tabs_panel.position = Vector2(16, 16) * _k
	add_child(tabs_panel)

	if _zoomed and not _picking:
		# Zoomed: the list and the character panel step aside; the description takes everything under the tabs.
		var ztop: float = 16 + _s(48)
		var zsize := Vector2(viewport_size.x - 32, viewport_size.y - ztop - _s(48))
		var zpanel: Control = _create_zoomed_panel(zsize)
		zpanel.name = "ZoomedDetails"
		zpanel.position = Vector2(16, ztop)
		add_child(zpanel)
	else:
		_build_content(viewport_size)

	# Right-click cancel
	MenuMouseHelper.add_right_click_cancel(bg, _back)

	# Footer
	var accept_hint := InputProfileManager.hint_for_action("ui_accept")
	var cancel_hint := InputProfileManager.hint_for_action("ui_cancel")
	var zoom_hint := AbilityZoom.hint()
	var footer_text = "←→/Click: Tab  ↑↓: Select  %s/RClick: Back" % cancel_hint
	if _zoomed and not _picking:
		footer_text = "↑↓: Next  %s/%s: Back" % [zoom_hint, cancel_hint] if zoom_hint != "" else "↑↓: Next  %s: Back" % cancel_hint
	elif current_tab == Tab.ABILITIES and _picking:
		footer_text = "↑↓: Target  %s: Cast  %s: Back" % [accept_hint, cancel_hint]
	elif current_tab == Tab.ABILITIES and _selected_castable():
		footer_text = "←→/Click: Tab  ↑↓: Select  %s: Cast  %s/RClick: Back" % [accept_hint, cancel_hint]
	elif current_tab == Tab.PASSIVES:
		footer_text = "←→/Click: Tab  ↑↓: Select  %s/Click: Equip/Unequip  %s/RClick: Back" % [accept_hint, cancel_hint]
	if not _zoomed and not _picking and zoom_hint != "" and _has_selection():
		footer_text += "  %s: Zoom" % zoom_hint
	# The triggers step the member and L1/R1 page (Q/W and PgUp/PgDn on keys); named only where they do.
	if not _zoomed and not _picking and party.size() > 1:
		footer_text += "  %s: Page  %s: Member" % [_page_hint(), _member_hint()]
	var footer = Label.new()
	footer.name = "Footer"
	footer.text = footer_text
	footer.position = Vector2(16, viewport_size.y - _s(32))
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	add_child(footer)


func _has_selection() -> bool:
	var list: Array = _passives_list if current_tab == Tab.PASSIVES else _abilities_list
	return selected_index >= 0 and selected_index < list.size()


## The unzoomed layout: character panel, then the list beside its details (or the target picker).
func _build_content(viewport_size: Vector2) -> void:
	# Character info (below tabs)
	var char_panel = _create_character_panel(Vector2(viewport_size.x - 32, _s(60)))
	char_panel.position = Vector2(16, 16 + _s(48))   # _s already scales; a second * _k pushed it down the screen at 2.0x
	add_child(char_panel)

	# Main content (below character info)
	var content_top: float = 16 + _s(48) + _s(68)
	var content_height = viewport_size.y - content_top - _s(48)
	if current_tab == Tab.ABILITIES and _picking:
		var abilities_panel = _create_abilities_panel(Vector2(viewport_size.x * 0.5 - 24, content_height))
		abilities_panel.position = Vector2(16, content_top)
		add_child(abilities_panel)

		var target_panel = _create_target_panel(Vector2(viewport_size.x * 0.5 - 24, content_height))
		target_panel.position = Vector2(viewport_size.x * 0.5 + 8, content_top)
		add_child(target_panel)
	elif current_tab == Tab.ABILITIES:
		var abilities_panel = _create_abilities_panel(Vector2(viewport_size.x * 0.5 - 24, content_height))
		abilities_panel.position = Vector2(16, content_top)
		add_child(abilities_panel)

		var details_panel = _create_ability_details_panel(Vector2(viewport_size.x * 0.5 - 24, content_height))
		details_panel.position = Vector2(viewport_size.x * 0.5 + 8, content_top)
		add_child(details_panel)
	else:
		var passives_panel = _create_passives_panel(Vector2(viewport_size.x * 0.5 - 24, content_height))
		passives_panel.position = Vector2(16, content_top)
		add_child(passives_panel)

		var details_panel = _create_passive_details_panel(Vector2(viewport_size.x * 0.5 - 24, content_height))
		details_panel.position = Vector2(viewport_size.x * 0.5 + 8, content_top)
		add_child(details_panel)


func _create_tabs_panel(panel_size: Vector2) -> Control:
	"""Create the tab selection panel"""
	var panel = Control.new()
	panel.size = panel_size

	var tab_width = _s(120)
	var tabs = ["Abilities", "Passives"]

	for i in range(tabs.size()):
		var tab = ColorRect.new()
		tab.color = TAB_ACTIVE if i == current_tab else TAB_INACTIVE
		tab.position = Vector2(i * (tab_width + _s(4)), 0)
		tab.size = Vector2(tab_width, _s(32))
		panel.add_child(tab)

		var tab_label = Label.new()
		tab_label.text = tabs[i]
		tab_label.position = Vector2(i * (tab_width + _s(4)) + _s(10), _s(8))
		tab_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		tab_label.add_theme_color_override("font_color", Color.YELLOW if i == current_tab else DISABLED_COLOR)
		panel.add_child(tab_label)

		# Tab click overlay
		MenuMouseHelper.make_clickable(tab, i, tab_width, _s(32),
			_on_tab_click.bind(i), func() -> void: pass)

	return panel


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

	# Name and job
	var name_label = Label.new()
	name_label.text = character.combatant_name
	name_label.position = Vector2(12, 8) * _k
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(name_label)

	var job_name = character.job_display_name()
	var job_label = Label.new()
	job_label.text = ("Lv %d" % character.job_level) if BattleUIManager.job_is_name(character.combatant_name, job_name) else ("Lv %d %s" % [character.job_level, job_name])
	job_label.position = Vector2(12, 26) * _k
	job_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	job_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(job_label)

	# Passive slots indicator
	var slots_label = Label.new()
	slots_label.text = "Passive Slots: %d/%d" % [character.equipped_passives.size(), character.max_passive_slots]
	slots_label.position = Vector2(panel_size.x - _s(140), _s(16))
	slots_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	slots_label.add_theme_color_override("font_color", PASSIVE_EQUIPPED)
	# The authored x is kept while it fits; a wider drawn line moves left so its right edge stays inside the panel.
	var sf: Font = UiFont.display()
	if sf:
		slots_label.position.x = minf(slots_label.position.x, panel_size.x - sf.get_string_size(slots_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(14)).x - _s(8))
	panel.add_child(slots_label)

	return panel


func _create_abilities_panel(panel_size: Vector2) -> Control:
	"""Create the abilities list panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "LEARNED ABILITIES"
	title.position = Vector2(8, 4) * _k
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if _abilities_list.is_empty():
		var empty_label = Label.new()
		empty_label.text = "No abilities learned"
		empty_label.position = Vector2(16, 32) * _k
		empty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty_label)
		return panel

	var y_offset = _s(28)
	var item_height = _s(24)
	var max_visible = int((panel_size.y - _s(40)) / item_height)

	# Handle scroll offset so the selected row stays visible
	_ability_scroll = MenuScroll.window_offset(selected_index, max_visible, _abilities_list.size(), _ability_scroll)
	var scroll_offset = _ability_scroll

	for i in range(min(_abilities_list.size() - scroll_offset, max_visible)):
		var idx = i + scroll_offset
		var ability = _abilities_list[idx]
		var row = _create_ability_row(ability, idx)
		row.position = Vector2(_s(4), y_offset + i * item_height)
		row.size = Vector2(panel_size.x - _s(8), item_height)
		panel.add_child(row)
		_ability_labels.append(row)

	return panel


func _create_ability_row(ability: Dictionary, index: int) -> Control:
	"""Create an ability list row"""
	var row = Control.new()
	var data = ability["data"]

	# Highlight
	var is_selected = index == selected_index and current_tab == Tab.ABILITIES
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if is_selected else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	row.add_child(highlight)

	# Cursor
	var cursor = Label.new()
	cursor.text = ">" if is_selected else " "
	cursor.position = Vector2(4, 2) * _k
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(14))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	cursor.name = "Cursor"
	row.add_child(cursor)

	# The ability's icon at 1x — the 24px row is too short for the 2x the battle menu uses
	var icon := AbilityIcons.make_rect(str(ability["id"]), int(_s(16)))
	icon.position = Vector2(18, 4) * _k
	row.add_child(icon)

	# Ability name
	## Tick 141: prettify the fallback id when JobSystem doesn't
	## know the ability. Pre-fix unknown ability ids leaked as raw
	## snake_case ("power_strike" not "Power Strike").
	var name_label = Label.new()
	name_label.text = data.get("name", str(ability["id"]).replace("_", " ").capitalize())
	name_label.position = Vector2(38, 2) * _k
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", _get_ability_color(data))
	row.add_child(name_label)

	# MP cost: what the engine will CHARGE this character, passives included
	var mp_cost = _charged_mp(ability, data)
	if mp_cost > 0:
		var mp_label = Label.new()
		mp_label.text = "%d MP" % mp_cost
		var name_fs: int = TextScale.scaled(14)
		var name_font: Font = UiFont.display()
		var name_end: float = name_label.position.x
		if name_font != null:
			name_end += name_font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
		# 184 was measured on the old face; Cowir Pixel draws longer names past that column.
		mp_label.position = Vector2(maxf(184.0 * _k, name_end + 8.0), 2.0 * _k)
		mp_label.add_theme_font_size_override("font_size", name_fs)
		mp_label.add_theme_color_override("font_color", SUBTITLE_COLOR)
		row.add_child(mp_label)

	# Mouse click overlay, anchored to the row: a scaled 220 left the MP cost on the right edge deaf to the mouse.
	MenuMouseHelper.make_clickable(row, index, _s(220), _s(24),
		_on_ability_click.bind(index), _on_ability_hover.bind(index)).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	return row


func _get_ability_color(data: Dictionary) -> Color:
	## Tick 137: previous match only covered 4 explicit types; the
	## other 6 in abilities.json (escape, meta, mp_restore, revival,
	## song, summon) all silently rendered as PHYSICAL_COLOR. Now
	## every type from data/abilities.json has an explicit branch,
	## chosen by semantic role:
	##   - MAGIC for caster-style (magic/healing/mp_restore/revival/summon)
	##   - SUPPORT for ally-aid (support/buff/song/escape)
	##   - META for reality manipulation (meta — Scriptweaver/etc)
	##   - PHYSICAL as the safe default for physical or unknown
	var ability_type = data.get("type", "physical")
	match ability_type:
		"magic", "offensive_magic", "healing", "mp_restore", "revival", "summon":
			return MAGIC_COLOR
		"support", "buff", "song", "escape":
			return SUPPORT_COLOR
		"meta":
			return META_COLOR
		_:
			return PHYSICAL_COLOR


func _create_ability_details_panel(panel_size: Vector2) -> Control:
	"""Create the ability details panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "DETAILS"
	title.position = Vector2(8, 4) * _k
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if _abilities_list.is_empty() or selected_index >= _abilities_list.size():
		var empty_label = Label.new()
		empty_label.text = "Select an ability"
		empty_label.position = Vector2(16, 32) * _k
		empty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty_label)
		return panel

	var ability = _abilities_list[selected_index]
	var data = ability["data"]

	# Ability name
	var name_label = Label.new()
	name_label.text = data.get("name", str(ability["id"]).replace("_", " ").capitalize())
	name_label.position = Vector2(12, 28) * _k
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", _get_ability_color(data))
	panel.add_child(name_label)

	# Type / MP / description step by the pixel line (24px at 14), not a 16px pitch the face outgrows.
	var detail_fs: int = TextScale.scaled(14)
	var detail_font: Font = UiFont.display()
	var detail_line: float = float(detail_font.get_height(detail_fs)) if detail_font else 24.0 * _k
	var detail_y: float = name_label.position.y + detail_line + 2.0

	# Type
	var type_label = Label.new()
	type_label.text = "Type: %s" % data.get("type", "physical").capitalize()
	type_label.position = Vector2(12 * _k, detail_y)
	type_label.add_theme_font_size_override("font_size", detail_fs)
	type_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(type_label)
	detail_y += detail_line + 2.0

	# MP Cost
	var mp_label = Label.new()
	mp_label.text = "MP Cost: %d" % _charged_mp(ability, data)
	mp_label.position = Vector2(12 * _k, detail_y)
	mp_label.add_theme_font_size_override("font_size", detail_fs)
	mp_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(mp_label)
	detail_y += detail_line + 4.0

	# Description
	var desc_label = Label.new()
	# Wrap BEFORE text: a Label given its text unwrapped caches the whole line as its minimum width, and a later size
	# cannot shrink it (measured: a 586 px description box held at 777 px, running past its panel's edge).
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc_label.name = "Description"
	desc_label.text = data.get("description", "No description available")
	desc_label.position = Vector2(12 * _k, detail_y)
	desc_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	desc_label.add_theme_color_override("font_color", TEXT_COLOR)
	var desc_w: float = panel_size.x - _s(24)
	desc_label.size = Vector2(desc_w, maxf(100.0, wrapped_height(desc_label, desc_w)))
	panel.add_child(desc_label)

	var field_label = Label.new()
	field_label.name = "FieldUse"
	## A castable spell this member can't cast right now (silenced, fallen, short of MP) says why instead of "Usable here".
	var who_cant := _why_cant_cast_now(str(ability["id"])) if FieldCast.castable(data) else ""
	field_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	field_label.text = ("Usable here" if who_cant == "" else who_cant) if FieldCast.castable(data) else "Battle only"
	field_label.position = Vector2(_s(12), maxf(196.0, desc_label.position.y + desc_label.size.y + _s(8)))
	field_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	field_label.add_theme_color_override("font_color", SUPPORT_COLOR if FieldCast.castable(data) and who_cant == "" else DISABLED_COLOR)
	field_label.size = Vector2(desc_w, wrapped_height(field_label, desc_w))
	panel.add_child(field_label)

	return panel


## The party, for a single-target field Cast: name, HP and MP, the cursor on _pick_index.
func _create_target_panel(panel_size: Vector2) -> Control:
	var panel = Control.new()
	panel.size = panel_size
	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)
	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)
	var title = Label.new()
	title.text = "CAST ON"
	title.position = Vector2(8, 4) * _k
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)
	for i in range(party.size()):
		var m = party[i]
		if not (m is Combatant) or not is_instance_valid(m):
			continue
		var row = Label.new()
		row.name = "Target%d" % i
		var state := "KO" if not m.is_alive else "HP %d/%d  MP %d/%d" % [m.current_hp, m.max_hp, m.current_mp, m.max_mp]
		row.text = "%s %s  %s" % [">" if i == _pick_index else " ", m.combatant_name, state]
		row.position = Vector2(12, 28 + i * 22) * _k
		row.add_theme_font_size_override("font_size", TextScale.scaled(14))
		row.add_theme_color_override("font_color", Color.YELLOW if i == _pick_index else (DISABLED_COLOR if not m.is_alive else TEXT_COLOR))
		panel.add_child(row)
	return panel


func _create_passives_panel(panel_size: Vector2) -> Control:
	"""Create the passives list panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "PASSIVES"
	title.position = Vector2(8, 4) * _k
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if _passives_list.is_empty():
		var empty_label = Label.new()
		empty_label.text = "No passives available"
		empty_label.position = Vector2(16, 32) * _k
		empty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty_label)
		return panel

	var y_offset = _s(28)
	var item_height = _s(28)
	var max_visible = int((panel_size.y - _s(40)) / item_height)

	# Handle scroll offset so the selected row stays visible
	_passive_scroll = MenuScroll.window_offset(selected_index, max_visible, _passives_list.size(), _passive_scroll)
	var scroll_offset = _passive_scroll

	for i in range(min(_passives_list.size() - scroll_offset, max_visible)):
		var idx = i + scroll_offset
		var passive = _passives_list[idx]
		var row = _create_passive_row(passive, idx)
		row.position = Vector2(_s(4), y_offset + i * item_height)
		row.size = Vector2(panel_size.x - _s(8), item_height - _s(2))
		panel.add_child(row)
		_passive_labels.append(row)

	return panel


func _create_passive_row(passive: Dictionary, index: int) -> Control:
	"""Create a passive list row"""
	var row = Control.new()
	var data = passive["data"]

	# Highlight
	var is_selected = index == selected_index and current_tab == Tab.PASSIVES
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if is_selected else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	row.add_child(highlight)

	# Cursor
	var cursor = Label.new()
	cursor.text = ">" if is_selected else " "
	cursor.position = Vector2(4, 4) * _k
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(14))
	cursor.add_theme_color_override("font_color", Color.YELLOW)
	cursor.name = "Cursor"
	row.add_child(cursor)

	# Equipped indicator
	var equipped_indicator = Label.new()
	equipped_indicator.text = "[E]" if passive["equipped"] else "   "
	equipped_indicator.position = Vector2(20, 4) * _k
	equipped_indicator.add_theme_font_size_override("font_size", TextScale.scaled(14))
	equipped_indicator.add_theme_color_override("font_color", PASSIVE_EQUIPPED)
	row.add_child(equipped_indicator)

	# Passive name
	var name_label = Label.new()
	name_label.text = data.get("name", str(passive["id"]).replace("_", " ").capitalize())
	name_label.position = Vector2(44, 4) * _k
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	var name_color = PASSIVE_EQUIPPED
	if not passive["equipped"]:
		name_color = PASSIVE_AVAILABLE if passive.get("learned", false) else DISABLED_COLOR
	name_label.add_theme_color_override("font_color", name_color)
	row.add_child(name_label)

	# Mouse click overlay, anchored to the row: a scaled 220 left the rest of the row deaf to the mouse.
	MenuMouseHelper.make_clickable(row, index, _s(220), _s(26),
		_on_passive_click.bind(index), _on_passive_hover.bind(index)).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	return row


func _create_passive_details_panel(panel_size: Vector2) -> Control:
	"""Create the passive details panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	RetroPanel.add_border(panel, panel_size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.text = "PASSIVE DETAILS"
	title.position = Vector2(8, 4) * _k
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if _passives_list.is_empty() or selected_index >= _passives_list.size():
		var empty_label = Label.new()
		empty_label.text = "Select a passive"
		empty_label.position = Vector2(16, 32) * _k
		empty_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(empty_label)
		return panel

	var passive = _passives_list[selected_index]
	var data = passive["data"]

	var lh: float = _detail_line_h()
	# Passive name
	var name_label = Label.new()
	name_label.text = data.get("name", str(passive["id"]).replace("_", " ").capitalize())
	name_label.position = Vector2(12, title.position.y + lh + 4.0)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", PASSIVE_EQUIPPED if passive["equipped"] else TEXT_COLOR)
	panel.add_child(name_label)

	# Status
	var status_label = Label.new()
	if passive["equipped"]:
		status_label.text = "EQUIPPED"
	elif passive.get("learned", false):
		status_label.text = "Available"
	else:
		status_label.text = "Not learned"
	status_label.position = Vector2(12, name_label.position.y + lh)
	status_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	status_label.add_theme_color_override("font_color", PASSIVE_EQUIPPED if passive["equipped"] else DISABLED_COLOR)
	panel.add_child(status_label)

	# Category
	var category_names = ["Offensive", "Defensive", "Utility", "Trade-off", "Meta"]
	var cat_idx = data.get("category", 0)
	var category_label = Label.new()
	category_label.text = "Category: %s" % (category_names[cat_idx] if cat_idx < category_names.size() else "Unknown")
	category_label.position = Vector2(12, status_label.position.y + lh)
	category_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	category_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(category_label)

	# Description
	var desc_label = Label.new()
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD   # before text, as the ability description above
	desc_label.name = "Description"
	desc_label.text = data.get("description", "No description available")
	desc_label.position = Vector2(12, category_label.position.y + lh + 4.0)
	desc_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	desc_label.add_theme_color_override("font_color", TEXT_COLOR)
	var pdesc_w: float = panel_size.x - _s(24)
	desc_label.size = Vector2(pdesc_w, maxf(60.0, wrapped_height(desc_label, pdesc_w)))
	panel.add_child(desc_label)

	# Stat mods breakdown, below the description however far it wrapped
	var y_offset = desc_label.position.y + desc_label.size.y + 4.0
	if data.has("stat_mods"):
		var mods_title = Label.new()
		mods_title.text = "Effects:"
		mods_title.position = Vector2(_s(12), y_offset)
		mods_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
		mods_title.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(mods_title)
		y_offset += lh

		for mod_name in data["stat_mods"]:
			var mod_value = data["stat_mods"][mod_name]
			var mod_text = ""

			if mod_name.ends_with("_multiplier"):
				var stat = mod_name.replace("_multiplier", "")
				var pct = int((mod_value - 1.0) * 100)
				# Tick 211: shared StatNames preserves HP/MP acronyms.
				mod_text = "%s%d%% %s" % ["+" if pct > 0 else "", pct, StatNames.display_name(stat)]
			else:
				mod_text = "%s %s" % [flat_mod_text(float(mod_value)), StatNames.display_name(mod_name)]

			var mod_label = Label.new()
			mod_label.text = mod_text
			mod_label.position = Vector2(_s(20), y_offset)
			mod_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			mod_label.add_theme_color_override("font_color", SUPPORT_COLOR if mod_value > 1.0 or (not mod_name.ends_with("_multiplier") and mod_value > 0) else PHYSICAL_COLOR)
			panel.add_child(mod_label)
			y_offset += lh

	return panel


## One owner for a row step, shared by both directions.
## Where the pointer stood when a key, pad or wheel step last rebuilt the rows: the fresh row under a STILL pointer fires
## mouse_entered, and that hover must not snap the selection back. Null until such a step; cleared once the pointer moves.
var _hover_hold = null


func _nav_step(step: int, list_size: int) -> void:
	if list_size <= 0:
		return
	selected_index = (selected_index + step + list_size) % list_size
	_hover_hold = get_global_mouse_position()
	_build_ui()
	SoundManager.play_ui("menu_move")


## Hold-to-repeat. MenuRepeat POLLS Input and inherits none of _input's early returns, so the
## visibility guard below mirrors the press path's rather than relying on it.
var _nav_repeat := MenuRepeat.new(PackedStringArray(["ui_up", "ui_down"]))


func _process(delta: float) -> void:
	if not visible or is_queued_for_deletion():
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action == "":
		return
	var list_size = _abilities_list.size() if current_tab == Tab.ABILITIES else _passives_list.size()
	_nav_step(-1 if action == "ui_up" else 1, list_size)


func _input(event: InputEvent) -> void:
	"""Handle menu input"""
	if not visible:
		return

	# MenuNav, not a raw read. ALL FOUR directions: ui_up/ui_down bind the left stick's Y axis and
	# ui_left/ui_right its X, and an axis carries no echo flag.
	var nav := MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event)
	## struktured 2026-11-30: the triggers switch the member on every member screen, and a screen that pages keeps L1/R1 for
	## the page. So L2/R2 (and the keyboard's Q/W) step the member here; L1/R1 and PageUp/PageDown page the list.
	var member_step := 0
	if page != 0 and not (event is InputEventJoypadButton) \
			and not (event is InputEventKey and (event as InputEventKey).keycode in [KEY_PAGEUP, KEY_PAGEDOWN]):
		member_step = page
		page = 0

	if _picking:
		_picking_input(event, nav)
		return

	if AbilityZoom.pressed(event):
		if _zoomed or _has_selection():
			_set_zoom(not _zoomed)
		else:
			SoundManager.play_ui("menu_error")
		get_viewport().set_input_as_handled()
		return

	# Zoomed is a READING view: Back un-zooms (never closes), Confirm is refused out loud, the tabs hold still.
	if _zoomed:
		if event.is_action_pressed("ui_cancel") and not event.is_echo():
			_set_zoom(false)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_accept") and not event.is_echo():
			SoundManager.play_ui("menu_error")
			get_viewport().set_input_as_handled()
			return
		if nav == "ui_left" or nav == "ui_right" or member_step != 0:
			get_viewport().set_input_as_handled()
			return

	if member_step != 0:
		_cycle_character(member_step)
		get_viewport().set_input_as_handled()
		return

	# Tab switching. The 2026-04-30 fix echo-guarded this because holding Left/Right rebuilt the
	# whole UI per echo and spammed menu_move — and a stick ramp did exactly that anyway, because
	# an echo guard cannot see an axis. Same defect, fixed for the keyboard half only.
	if nav == "ui_left":
		if current_tab > 0:
			current_tab -= 1
			selected_index = 0
			_build_ui()
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return

	elif nav == "ui_right":
		if current_tab < Tab.PASSIVES:
			current_tab += 1
			selected_index = 0
			_build_ui()
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return

	# List navigation
	var list_size = _abilities_list.size() if current_tab == Tab.ABILITIES else _passives_list.size()

	## The wheel steps one row through the same owner as Up/Down (wrapping, as they do); the rows took clicks but ignored it.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_nav_step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1, list_size)
		get_viewport().set_input_as_handled()
		return

	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1, list_size)
		get_viewport().set_input_as_handled()

	elif page != 0:
		# Ability lists run long on a developed character; clamped rather than wrapped
		# because a page jump that wraps past the end is disorienting.
		if list_size > 0:
			var page_from: int = selected_index
			selected_index = clampi(selected_index + page * MenuPaging.PAGE_ROWS, 0, list_size - 1)
			_hover_hold = get_global_mouse_position()
			_build_ui()
			MenuPaging.play_step_cue(page_from, selected_index)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		if current_tab == Tab.PASSIVES:
			_toggle_passive()
		else:
			_begin_cast()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_menu()
		get_viewport().set_input_as_handled()


func _selected_ability() -> Dictionary:
	if current_tab != Tab.ABILITIES or selected_index < 0 or selected_index >= _abilities_list.size():
		return {}
	return _abilities_list[selected_index]


func _selected_castable() -> bool:
	var a := _selected_ability()
	return not a.is_empty() and FieldCast.castable(a["data"]) and _why_cant_cast_now(str(a["id"])) == ""


## Why this member can't cast that spell right now, in FieldCast.cast's own words; "" when they can.
func _why_cant_cast_now(ability_id: String) -> String:
	var who_cant := FieldCast.caster_refusal(character)
	if who_cant != "":
		return who_cant
	var cost := int(JobSystem.get_ability_mp_cost(character, ability_id))
	return "Not enough MP (%d needed)." % cost if int(character.current_mp) < cost else ""


## Accept on an ability: battle-only says so; self and party casts land now; one target opens the picker.
func _begin_cast() -> void:
	var a := _selected_ability()
	if a.is_empty():
		return
	if not FieldCast.castable(a["data"]):
		SoundManager.play_ui("menu_error")
		Toast.show_warning(self, "%s only works in battle." % a["data"].get("name", a["id"]))
		return
	var who_cant := _why_cant_cast_now(str(a["id"]))
	if who_cant != "":
		SoundManager.play_ui("menu_error")
		Toast.show_warning(self, who_cant)
		return
	match FieldCast.target_mode(a["data"]):
		"self":
			_finish_cast([character])
		"all":
			_finish_cast(party)
		_:
			_picking = true
			_pick_index = _first_useful_target(a["data"])
			SoundManager.play_ui("menu_select")
			_build_ui()


func _can_cast_again(a: Dictionary) -> bool:
	if character.current_mp < int(JobSystem.get_ability_mp_cost(character, str(a["id"]))):
		return false
	for m in party:
		if m is Combatant and FieldCast.refusal(a["data"], m) == "":
			return true
	return false


## Open the picker on someone the cast would help, so Raise starts on the fallen member.
func _first_useful_target(data: Dictionary) -> int:
	for i in range(party.size()):
		if party[i] is Combatant and FieldCast.refusal(data, party[i]) == "":
			return i
	return 0


func _picking_input(event: InputEvent, nav: String) -> void:
	if nav == "ui_up" or nav == "ui_down":
		if not party.is_empty():
			_pick_index = (_pick_index + (-1 if nav == "ui_up" else 1) + party.size()) % party.size()
			SoundManager.play_ui("menu_move")
			_build_ui()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		if _pick_index < party.size():
			_finish_cast([party[_pick_index]])
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_picking = false
		SoundManager.play_ui("menu_close")
		_build_ui()
	else:
		return
	get_viewport().set_input_as_handled()


func _finish_cast(targets: Array) -> void:
	var a := _selected_ability()
	var result: Dictionary = FieldCast.cast(character, str(a.get("id", "")), targets)
	if result.get("ok", false):
		## Items' rule (struktured 2026-07-16): stay in the picker while another cast can still help someone.
		_picking = _picking and _can_cast_again(a)
		if _picking and FieldCast.refusal(a["data"], party[_pick_index]) != "":
			_pick_index = _first_useful_target(a["data"])
		SoundManager.play_ui("heal")
		Toast.show_success(self, str(result["text"]))
	else:
		SoundManager.play_ui("menu_error")
		Toast.show_warning(self, str(result["text"]))
	_build_ui()


func _toggle_passive() -> void:
	"""Toggle equipped state of selected passive"""
	if _passives_list.is_empty() or selected_index >= _passives_list.size():
		return

	var passive = _passives_list[selected_index]
	var passive_id = passive["id"]

	if passive["equipped"]:
		# Unequip
		if PassiveSystem.unequip_passive(character, passive_id):
			passive_changed.emit(passive_id, false)
			SoundManager.play_ui("menu_select")
			_build_passives_list()
			_build_ui()
		else:
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, "Unequip failed")
	else:
		# Equip (check slot availability)
		if not (passive_id in character.learned_passives):
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, "Passive not learned")
			return

		if character.equipped_passives.size() >= character.max_passive_slots:
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, "All passive slots full (%d/%d)" % [character.equipped_passives.size(), character.max_passive_slots])
			return

		if PassiveSystem.equip_passive(character, passive_id):
			passive_changed.emit(passive_id, true)
			SoundManager.play_ui("menu_select")
			_build_passives_list()
			_build_ui()
		else:
			SoundManager.play_ui("menu_error")
			Toast.show_warning(self, "Equip failed (passive requirements not met)")


func _on_tab_click(tab_index: int) -> void:
	"""Handle mouse click on a tab"""
	if tab_index != current_tab:
		current_tab = tab_index
		selected_index = 0
		_build_ui()
		SoundManager.play_ui("menu_move")


func _on_ability_click(index: int) -> void:
	"""Handle mouse click on an ability"""
	if current_tab != Tab.ABILITIES:
		return
	selected_index = index
	_build_ui()


func _on_ability_hover(index: int) -> void:
	"""Handle mouse hover on an ability"""
	if current_tab != Tab.ABILITIES or _hover_is_a_still_pointer():
		return
	if index != selected_index:
		selected_index = index
		_build_ui()
		SoundManager.play_ui("menu_move")


func _on_passive_click(index: int) -> void:
	"""Handle mouse click on a passive"""
	if current_tab != Tab.PASSIVES:
		return
	selected_index = index
	_build_ui()
	_toggle_passive()


func _on_passive_hover(index: int) -> void:
	"""Handle mouse hover on a passive"""
	if current_tab != Tab.PASSIVES or _hover_is_a_still_pointer():
		return
	if index != selected_index:
		selected_index = index
		_build_ui()
		SoundManager.play_ui("menu_move")


## True while the pointer has not moved since a non-mouse step rebuilt the rows; a real move clears the hold.
func _hover_is_a_still_pointer() -> bool:
	if _hover_hold != null and get_global_mouse_position() == _hover_hold:
		return true
	_hover_hold = null
	return false


func _close_menu() -> void:
	"""Close the abilities menu"""
	SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()


## The price JobSystem.get_ability_mp_cost will charge (an mp_efficiency passive at 0.75x, magic_amplifier
## at 2.5x): the battle menu was routed through it in tick 374 and this screen still read the authored cost.
func _charged_mp(ability: Dictionary, data: Dictionary) -> int:
	if character != null and is_instance_valid(character) and JobSystem:
		return int(JobSystem.get_ability_mp_cost(character, str(ability.get("id", ""))))
	return int(data.get("mp_cost", 0))
