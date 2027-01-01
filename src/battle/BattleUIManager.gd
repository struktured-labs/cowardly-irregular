extends RefCounted
class_name BattleUIManager

## BattleUIManager - Handles battle UI status display (party/enemy status boxes, action buttons, log)
## Extracted from BattleScene to reduce god class complexity

## True when the job IS the name (W1 calls the party by class title), so a label says it once; every surface asks this.
static func job_is_name(member_name: String, job_name: String) -> bool:
	return member_name.strip_edges().to_lower() == job_name.strip_edges().to_lower()


## "Name (Job Lv.N)", with the job said once when it IS the name: "Fighter (Lv.14)".
static func name_with_job(member_name: String, job_name: String, level_text: String = "") -> String:
	var inner: String = level_text.strip_edges() if job_is_name(member_name, job_name) else job_name + level_text
	return member_name if inner == "" else "%s (%s)" % [member_name, inner]

## struktured 2026-11-29: mid-battle summons leave this panel when they die so
## Cheese It! recasts cannot stack defeated rows over the battle log. Living
## enemies always show; original encounter KOs may keep a DEFEATED row.
static func lists_enemy_in_status_panel(enemy: Combatant) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if enemy.is_alive:
		return true
	return not DamageRules.is_mid_battle_summon(enemy)


const CharacterPortraitClass = preload("res://src/ui/CharacterPortrait.gd")

var _scene  # Reference to parent BattleScene (untyped to avoid circular dependency)

## Dynamic party status UI elements
var _party_status_boxes: Array = []
## What the PARTY panel gives up, in order, while it overruns its floor: the StatMods row, AP's own row, then the title and gaps.
const PARTY_COMPACT_TIERS := ["StatMods", "ap_inline", "tight"]
## Letters of a member's name that always show beside an inlined AP.
const PARTY_NAME_MIN_CHARS := 6
## How many PARTY_COMPACT_TIERS this battle has applied; it only climbs, so the panel never flickers between layouts.
var party_compact_tier: int = 0

## Dynamic enemy status UI elements
var _enemy_status_boxes: Array = []

## Track which enemies have been "scanned" to reveal HP/MP
var _revealed_enemies: Dictionary = {}


var _panels_themed: bool = false  # one-shot guard for transparency theming
var _auto_toggle_button: Button = null  # Clickable global autobattle toggle (mouse path)


## The AUTO badge's top-right anchor offsets. BattleScene hangs the speed readout under it from these.
const AUTO_BADGE_LEFT := -340.0
const AUTO_BADGE_RIGHT := -210.0
const AUTO_BADGE_BOTTOM := 36.0

func _init(scene) -> void:
	_scene = scene


func update_ui() -> void:
	"""Update all UI elements"""
	if not _panels_themed:
		_apply_panel_transparency()
		_panels_themed = true
	if not _auto_toggle_button:
		_create_auto_toggle_button()
	update_character_status()
	update_enemy_status()
	update_action_buttons()
	_update_auto_toggle_button()
	_scene._update_danger_music()


## The party and enemy boxes and the turn order are built once and kept, so a new text size builds them again.
func rebuild_for_text_size() -> void:
	for box in _party_status_boxes + _enemy_status_boxes + [_ctb_panel]:
		if box != null and is_instance_valid(box):
			if box.get_parent():
				box.get_parent().remove_child(box)
			box.queue_free()
	_party_status_boxes.clear()
	_enemy_status_boxes.clear()
	_ctb_panel = null
	party_compact_tier = 0
	if _auto_toggle_button != null and is_instance_valid(_auto_toggle_button):
		_auto_toggle_button.add_theme_font_size_override("font_size", TextScale.scaled(14))
	update_ui()
	update_turn_info()


func _apply_panel_transparency() -> void:
	"""Apply semi-transparent backgrounds to EnemyStatusPanel + PartyStatusPanel.
	Without this the opaque default PanelContainer styling overlapped enemy
	sprites awkwardly (panels live in the same screen zone as the BattleField
	enemy markers, which can't easily move without rebalancing combat
	choreography). Transparency lets the sprite show through.
	(User feedback 2026-05-02: 'monster stat screen overlays awkwardly on
	the monster sprites'.)"""
	for panel_path in ["UI/EnemyStatusPanel", "UI/PartyStatusPanel"]:
		var panel = _scene.get_node_or_null(panel_path)
		if not panel:
			continue
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.04, 0.10, 0.72)  # deep purple, ~72% alpha
		sb.border_color = Color(0.4, 0.35, 0.6, 0.5)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		panel.add_theme_stylebox_override("panel", sb)


## "Minus" is Nintendo's name for this button; Xbox prints Back and PlayStation Share, so it is derived.
static func auto_toggle_tooltip() -> String:
	return "Toggle global autobattle (sticky). Same as %s / F6." % InputProfileManager.hint_for_action("battle_toggle_auto")


func _create_auto_toggle_button() -> void:
	"""Mouse-clickable global autobattle toggle. Pure mouse-path access
	to the same sticky toggle Minus/F6 trigger from the keyboard/gamepad.
	Positioned at top-center of the viewport so it's always visible
	regardless of which battle UI panels are showing. Click to toggle."""
	var ui = _scene.get_node_or_null("UI")
	if not ui:
		return
	_auto_toggle_button = Button.new()
	_auto_toggle_button.name = "AutoToggleButton"
	_auto_toggle_button.text = "AUTO: …"  # Filled in by _update_auto_toggle_button
	_auto_toggle_button.flat = false
	_auto_toggle_button.focus_mode = Control.FOCUS_NONE  # Don't steal kb focus
	_auto_toggle_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	# Sit above the PartyStatusPanel (which starts at y=40, offset_left=-200).
	# Slightly bigger now (was 100×24) for discoverability — wide enough
	# for "AUTO: OFF" without text clipping at 14pt.
	_auto_toggle_button.offset_left = AUTO_BADGE_LEFT
	_auto_toggle_button.offset_top = 6
	_auto_toggle_button.offset_right = AUTO_BADGE_RIGHT
	_auto_toggle_button.offset_bottom = AUTO_BADGE_BOTTOM
	_auto_toggle_button.add_theme_font_size_override("font_size", TextScale.scaled(14))
	# Themed background so it doesn't fade into the battlefield. Two
	# styleboxes — one for normal/hover, one for pressed.
	var sb_normal := StyleBoxFlat.new()
	sb_normal.bg_color = Color(0.10, 0.10, 0.18, 0.85)
	sb_normal.border_color = Color(0.5, 0.55, 0.75, 0.9)
	sb_normal.border_width_left = 1
	sb_normal.border_width_top = 1
	sb_normal.border_width_right = 1
	sb_normal.border_width_bottom = 1
	sb_normal.corner_radius_top_left = 4
	sb_normal.corner_radius_top_right = 4
	sb_normal.corner_radius_bottom_left = 4
	sb_normal.corner_radius_bottom_right = 4
	var sb_hover := sb_normal.duplicate()
	sb_hover.bg_color = Color(0.18, 0.22, 0.32, 0.95)
	sb_hover.border_color = Color(0.7, 0.78, 1.0, 1.0)
	var sb_pressed := sb_normal.duplicate()
	sb_pressed.bg_color = Color(0.22, 0.28, 0.42, 1.0)
	_auto_toggle_button.add_theme_stylebox_override("normal", sb_normal)
	_auto_toggle_button.add_theme_stylebox_override("hover", sb_hover)
	_auto_toggle_button.add_theme_stylebox_override("pressed", sb_pressed)
	_auto_toggle_button.tooltip_text = auto_toggle_tooltip()
	var btn := _auto_toggle_button
	PadCaptionRefresh.watch(btn, func() -> void:  # a battle runs for minutes: a pad can sleep or wake under it
		if is_instance_valid(btn):
			btn.tooltip_text = auto_toggle_tooltip())
	_auto_toggle_button.pressed.connect(_on_auto_toggle_pressed)
	var row := party_header_row()
	if row:
		_auto_toggle_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
		row.add_child(_auto_toggle_button)
	else:
		ui.add_child(_auto_toggle_button)


## The PARTY panel's title row, made wrapping once so the AUTO and speed badges ride beside the title (struktured 2026-11-01).
func party_header_row() -> HFlowContainer:
	var box := _scene.get_node_or_null("UI/PartyStatusPanel/VBoxContainer") as VBoxContainer
	if box == null:
		return null
	var row := box.get_node_or_null("HeaderRow") as HFlowContainer
	if row:
		return row
	row = HFlowContainer.new()
	row.name = "HeaderRow"
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := box.get_node_or_null("Label") as Label
	box.add_child(row)
	box.move_child(row, title.get_index() if title else 0)
	if title:
		title.reparent(row)
	return row


func _update_auto_toggle_button() -> void:
	"""Refresh the AUTO toggle button label + colors based on current state."""
	if not _auto_toggle_button:
		return
	var any_on := false
	var members = BattleManager.live_party_or(_scene.party_members)
	for member in members:
		var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(char_id):
			any_on = true
			break
	if any_on:
		_auto_toggle_button.text = "AUTO: ON"
		_auto_toggle_button.add_theme_color_override("font_color", Color(0.4, 1.0, 0.4))
	else:
		_auto_toggle_button.text = "AUTO: OFF"
		_auto_toggle_button.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
	## A fight that starts on Auto opens no menu, so nothing else told a remote that Back stops it. An open menu writes its own line.
	if KeyLabel.remote_only() and _scene.has_method("_refresh_input_hint_bar") and not is_instance_valid(_scene.active_win98_menu):
		_scene._refresh_input_hint_bar()


func _on_auto_toggle_pressed() -> void:
	"""Mouse click on AUTO toggle — same effect as Minus/F6/Plus-when-on.
	Reuses GameLoop._toggle_all_autobattle so the path is identical to
	gamepad/keyboard: clears pending player actions on disable, plays
	the autobattle_on/off SFX, and shows a Toast in non-battle states."""
	if not _auto_toggle_button or not is_instance_valid(_auto_toggle_button):
		return
	var gl = _scene.get_tree().root.get_node_or_null("GameLoop")
	if gl and gl.has_method("_toggle_all_autobattle"):
		gl._toggle_all_autobattle()
	else:
		# Fallback path — should never fire since GameLoop is the main scene.
		var any_on: bool = false
		for member in _scene.party_members:
			var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
			if AutobattleSystem.is_autobattle_enabled(char_id):
				any_on = true
				break
		for member in _scene.party_members:
			var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
			AutobattleSystem.set_autobattle_enabled(char_id, not any_on)
		if SoundManager:
			SoundManager.play_ui("autobattle_off" if any_on else "autobattle_on")
	# Full UI refresh — updates the [A] indicators in PartyStatusPanel
	# AND the AUTO button label. Without this, the [A] indicators were
	# stale until the next battle event triggered _update_ui.
	update_ui()


func update_character_status() -> void:
	"""Update character status display for all party members"""
	# Use BattleManager's player_party for accurate current state
	var members = BattleManager.live_party_or(_scene.party_members)
	if members.size() == 0:
		return

	# Create status boxes if needed
	_ensure_party_status_boxes()

	# Update each party member's status
	for i in range(members.size()):
		if i >= _party_status_boxes.size():
			break
		_update_member_status(i, members[i])


func _ensure_party_status_boxes() -> void:
	"""Ensure we have status boxes for all party members (only creates once)"""
	var members = BattleManager.live_party_or(_scene.party_members)

	# Skip if already created for this party
	if _party_status_boxes.size() == members.size():
		var all_valid = true
		for box in _party_status_boxes:
			if not is_instance_valid(box):
				all_valid = false
				break
		if all_valid:
			return

	var container = _scene.get_node("UI/PartyStatusPanel/VBoxContainer")

	# Clear existing dynamic boxes
	for box in _party_status_boxes:
		if is_instance_valid(box):
			box.queue_free()
	_party_status_boxes.clear()

	# Hide the static Character1 node if it exists
	var char1_node = container.get_node_or_null("Character1")
	if char1_node:
		char1_node.visible = false

	# Create status boxes for each party member
	for i in range(members.size()):
		var member = members[i]
		var box = _create_character_status_box(i, member)
		container.add_child(box)
		_party_status_boxes.append(box)


## Who the target cursor is on. Their panels light up (struktured 2026-12-25): a pale fill, two rules and an arrowhead, so it does not rest on colour.
var _aimed_at: Array = []
const AIM_FILL := Color(1.0, 1.0, 1.0, 0.16)
const AIM_LINE := Color(1.0, 0.95, 0.55)
## The party panel's own padding is 5 px, so this clears its edge.
const AIM_GAP := 7.0


func mark_targets(who: Array) -> void:
	_aimed_at = who
	for box in _party_status_boxes + _enemy_status_boxes:
		if is_instance_valid(box):
			box.queue_redraw()
	var scroll := _enemy_scroll()
	for box in _enemy_status_boxes:
		if scroll != null and is_instance_valid(box) and box.has_meta("panel_enemy") and box.get_meta("panel_enemy") in who:
			_ensure_enemy_box_visible.call_deferred(scroll, box)
			return


## Low on the right edge, at the ends of the bars: in the top corner it stood on the AP number at 200%.
## A hero's stands just outside the panel and points in: the HP and MP bars are drawn over their own box and hid it.
static func _aim_arrow(box: Vector2, h: float, hero: bool = false, view_height: float = INF) -> PackedVector2Array:
	if hero:
		var y := box.y / 2.0
		return PackedVector2Array([Vector2(-AIM_GAP - h, y - h), Vector2(-AIM_GAP - h, y + h), Vector2(-AIM_GAP, y)])
	## A long Scan report can be taller than the list at 200%. The list scrolls
	## to the name, so keep the pointer in that first screen of the report.
	var shown := minf(box.y, view_height) if view_height > 0.0 else box.y
	h = minf(h, shown / 3.0)
	var mid := shown * 0.6
	return PackedVector2Array([Vector2(box.x, mid - h), Vector2(box.x, mid + h), Vector2(box.x - h, mid)])


## True when it drew.
func _draw_aim(box: Control, who: Combatant) -> bool:
	if not (who in _aimed_at):
		return false
	box.draw_rect(Rect2(Vector2.ZERO, box.size), AIM_FILL)
	box.draw_rect(Rect2(0, 0, box.size.x, 2), AIM_LINE)
	box.draw_rect(Rect2(0, box.size.y - 2, box.size.x, 2), AIM_LINE)
	var h: float = minf(TextScale.scaled(8), box.size.y / 3.0)
	var hero := box in _party_status_boxes
	var scroll := _enemy_scroll() if not hero else null
	box.draw_colored_polygon(_aim_arrow(box.size, h, hero, scroll.size.y if scroll else INF), AIM_LINE)
	return true


func _create_character_status_box(idx: int, member: Combatant) -> VBoxContainer:
	"""Create a status box for a party member.

	HP/MP bar heights shrink slightly when the party has 5+ members so all
	status boxes fit inside the PartyStatusPanel's fixed 420px tall slot.
	Pre-fix: 4-shaped heights at 5-PC overflowed the panel and clipped the
	Bard box (or pushed it over the CTB timeline). The PartyStatusPanel
	offset_bottom=460 is pinned by test_battle_4bug_22bd71e_regression to
	prevent CTB overlap, so the fix has to be on the per-box side."""
	var party_size: int = BattleManager.player_party.size() if BattleManager.player_party.size() > 0 else _scene.party_members.size()
	## Live playtest 2026-07-01: with 5 boxes + portrait header rows the
	## content exceeded the panel's 420px slot; grow_vertical=BOTH then
	## expanded the panel ABOVE the screen top, decapitating the Fighter
	## (first box) header. Scene now grows downward only (grow_vertical=1)
	## and the 5-party heights below are tightened further so the stack
	## actually fits the slot instead of relying on overflow.
	var hp_bar_h: int = 22 if party_size <= 4 else 16
	var mp_bar_h: int = 18 if party_size <= 4 else 12
	hp_bar_h = bar_height_for_text(hp_bar_h, HP_NUMBER_PX)
	mp_bar_h = bar_height_for_text(mp_bar_h, MP_NUMBER_PX)
	var box = VBoxContainer.new()
	box.name = "Character%d" % (idx + 1)
	box.draw.connect(_draw_aim.bind(box, member))

	# Header row with portrait and name
	var header = HBoxContainer.new()
	header.name = "Header"

	# Portrait
	var job_id = member.job.get("id", "fighter") if member.job else "fighter"
	var portrait = CharacterPortraitClass.new(member.customization, job_id, CharacterPortraitClass.PortraitSize.SMALL)
	portrait.name = "Portrait"
	header.add_child(portrait)

	# Spacer
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(4, 0)
	header.add_child(spacer)

	# Name label with autobattle indicator
	var name_label = Label.new()
	name_label.name = "Name"
	var job_name = member.job_display_name("None")
	var char_id = member.combatant_name.to_lower().replace(" ", "_")
	var auto_indicator = " [A]" if AutobattleSystem.is_autobattle_enabled(char_id) else ""
	var tag_color: Color = Color(0.4, 1.0, 0.4)
	if auto_indicator == "" and "player_trust" in member and member.player_trust:
		auto_indicator = " [T]"
		tag_color = Color(0.4, 0.85, 1.0)
	name_label.text = name_with_job(member.combatant_name, job_name) + auto_indicator
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(15))
	if auto_indicator != "":
		name_label.add_theme_color_override("font_color", tag_color)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(name_label)

	box.add_child(header)

	# HP bar
	var hp_bar = ProgressBar.new()
	hp_bar.name = "HP"
	hp_bar.custom_minimum_size = Vector2(0, hp_bar_h)
	hp_bar.max_value = member.max_hp
	hp_bar.value = member.current_hp
	hp_bar.show_percentage = false
	_style_party_bar(hp_bar, Color(0.16, 0.52, 0.24))
	box.add_child(hp_bar)

	# HP label inside bar
	var hp_label = Label.new()
	hp_label.name = "HPLabel"
	hp_label.text = "HP: %d/%d" % [member.current_hp, member.max_hp]
	hp_label.add_theme_font_size_override("font_size", TextScale.scaled(HP_NUMBER_PX))
	_outline_bar_label(hp_label)
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_bar.add_child(hp_label)

	# MP bar
	var mp_bar = ProgressBar.new()
	mp_bar.name = "MP"
	mp_bar.custom_minimum_size = Vector2(0, mp_bar_h)
	mp_bar.max_value = member.max_mp
	mp_bar.value = member.current_mp
	mp_bar.show_percentage = false
	_style_party_bar(mp_bar, Color(0.18, 0.34, 0.68))
	box.add_child(mp_bar)

	# MP label inside bar
	var mp_label = Label.new()
	mp_label.name = "MPLabel"
	mp_label.text = "MP: %d/%d" % [member.current_mp, member.max_mp]
	mp_label.add_theme_font_size_override("font_size", TextScale.scaled(MP_NUMBER_PX))
	_outline_bar_label(mp_label)
	mp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mp_bar.add_child(mp_label)

	# AP/Status row: the value span is its own label so a full-bank pulse (and the
	# climb-toward-gold outline) cannot also animate the gray cost / queue suffix.
	var ap_row = HBoxContainer.new()
	ap_row.name = "AP"
	ap_row.add_theme_constant_override("separation", 0)
	var ap_label = RichTextLabel.new()
	ap_label.name = "Value"
	ap_label.bbcode_enabled = true
	ap_label.fit_content = true
	ap_label.scroll_active = false
	ap_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	ap_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ap_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ap_label.custom_minimum_size = Vector2(0, 20)
	ap_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(15))
	ap_label.add_theme_font_size_override("bold_font_size", TextScale.scaled(15))
	ap_label.text = "AP: 0"
	ap_row.add_child(ap_label)
	var ap_suffix = RichTextLabel.new()
	ap_suffix.name = "Suffix"
	ap_suffix.bbcode_enabled = true
	## One clipped line: a status list that wrapped grew every row at once (Guardian Wall, 2026-11-30), and beside the name it wrapped a letter per line.
	ap_suffix.fit_content = false
	ap_suffix.autowrap_mode = TextServer.AUTOWRAP_OFF
	ap_suffix.clip_contents = true
	ap_suffix.scroll_active = false
	ap_suffix.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ap_suffix.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ap_suffix.add_theme_font_size_override("normal_font_size", TextScale.scaled(15))
	ap_suffix.add_theme_font_size_override("bold_font_size", TextScale.scaled(15))
	ap_suffix.custom_minimum_size = Vector2(0, party_suffix_line_height(ap_suffix))
	ap_suffix.text = ""
	ap_row.add_child(ap_suffix)
	box.add_child(ap_row)

	# Equipment/Buff stat modifiers line
	var stat_label = RichTextLabel.new()
	stat_label.name = "StatMods"
	stat_label.bbcode_enabled = true
	stat_label.fit_content = true
	stat_label.custom_minimum_size = Vector2(0, 16)
	stat_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(14))
	stat_label.text = ""
	box.add_child(stat_label)
	_update_stat_mods_label(stat_label, member)
	_apply_party_compaction(box)

	return box


func _apply_party_compaction(box: Node) -> void:
	var tier: int = mini(party_compact_tier, PARTY_COMPACT_TIERS.size())
	if tier >= 1:
		var mods := box.get_node_or_null("StatMods") as CanvasItem
		if mods:
			mods.visible = false
	if tier >= 2:
		_inline_party_ap(box)
	if tier >= 3:
		_tighten_party_list(box)


## Tier 2 (cowir-main 26471): AP rides on the name row, and the name gives way with an ellipsis; the face never shrinks.
func _inline_party_ap(box: Node) -> void:
	var header := box.get_node_or_null("Header") as HBoxContainer
	var ap := box.get_node_or_null("AP") as Control
	if header == null or ap == null:
		return
	ap.reparent(header, false)
	ap.size_flags_horizontal = Control.SIZE_SHRINK_END
	ap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value := party_ap_label(box)
	if value is RichTextLabel:
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.size_flags_horizontal = Control.SIZE_SHRINK_END
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var name_label := header.get_node_or_null("Name") as Label
	if name_label:
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.text = compact_party_name(name_label.text)
		## cowir-main 26507: the row widens before the name is cut below PARTY_NAME_MIN_CHARS letters.
		var keep: String = party_name_floor_text(name_label.text)
		var px: int = name_label.get_theme_font_size("font_size")
		name_label.custom_minimum_size.x = ceilf(name_label.get_theme_font("font").get_string_size(keep, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 2.0


## The narrowest the name may draw: its first PARTY_NAME_MIN_CHARS letters plus the "…" a trim adds, or the whole name if shorter.
static func party_name_floor_text(full: String) -> String:
	return full if full.length() <= PARTY_NAME_MIN_CHARS else full.left(PARTY_NAME_MIN_CHARS) + "…"


## The name as it rides beside AP: the job and level in brackets go first, so "Hero" stays whole before any letter is cut.
static func compact_party_name(full: String) -> String:
	var at := full.find(" (")
	if at <= 0:
		return full
	var close := full.find(")", at)
	return full.substr(0, at) + (full.substr(close + 1) if close > at else "")


## Tier 3: the PARTY title word goes and the boxes and their rows close up; every member's own rows stay.
func _tighten_party_list(box: Node) -> void:
	if box is VBoxContainer:
		(box as VBoxContainer).add_theme_constant_override("separation", 2)
	var list := box.get_parent() as VBoxContainer
	if list == null:
		return
	list.add_theme_constant_override("separation", 0)
	var title := list.get_node_or_null("HeaderRow/Label") as CanvasItem
	if title:
		title.visible = false


## The AP *value* label (the "AP: +N" span) wherever the compaction tier has seated the row:
## its own row, or the name row. The row itself may be an HBox with a Value child.
static func party_ap_label(box: Node) -> Node:
	if box == null:
		return null
	var ap := box.get_node_or_null("AP")
	if ap == null:
		ap = box.get_node_or_null("Header/AP")
	if ap == null:
		return null
	var value := ap.get_node_or_null("Value")
	return value if value else ap


## One line of the suffix's own font at its Text Size, never below the ruled 20 px.
static func party_suffix_line_height(label: RichTextLabel) -> float:
	var px: int = label.get_theme_font_size("normal_font_size")
	return maxf(20.0, ceilf(label.get_theme_font("normal_font").get_height(px)))


## The cost / queue / status suffix that rides beside the value, or null on a legacy single label.
static func party_ap_suffix_label(box: Node) -> Node:
	if box == null:
		return null
	var ap := box.get_node_or_null("AP")
	if ap == null:
		ap = box.get_node_or_null("Header/AP")
	return ap.get_node_or_null("Suffix") if ap else null


## One compaction step when the panel's bottom passes `limit_y`; true when a row was dropped (the caller re-measures next frame).
func compact_party_panel_step(panel_bottom: float, limit_y: float) -> bool:
	if panel_bottom <= limit_y or party_compact_tier >= PARTY_COMPACT_TIERS.size():
		return false
	party_compact_tier += 1
	for box in _party_status_boxes:
		if is_instance_valid(box):
			_apply_party_compaction(box)
	return true


## The party bars' numbers, in requested px; the bar heights are derived from these.
const HP_NUMBER_PX := 15
const MP_NUMBER_PX := 14
## Pixels kept clear above and below a bar's drawn digits.
const BAR_INK_MARGIN := 1


## A party bar's ruled height grown with its number's Text Size (controller 26234), and never shorter than the digits the pixel face draws (.862: 14 px of MP digits in a 12 px bar).
static func bar_height_for_text(ruled: int, base_px: int) -> int:
	var px: int = TextScale.scaled(base_px)
	var grown := int(ceil(float(ruled) * maxf(1.0, float(px) / float(base_px))))
	return maxi(grown, digits_ink_height(px) + 2 * BAR_INK_MARGIN)


## How tall the pixel face draws a line of digits at a requested size: its rows times the whole-multiple scale it snaps to.
static func digits_ink_height(px: int) -> int:
	return UiFont.ROWS * UiFont.scale_for(px)


## BBCode color for an AP readout. +4 (full bank) is gold so a maxed bar is not more lime.
## Lane meanings stay here: any ordinary positive is lime, zero white, debt red, cap gold.
func _ap_bbcode(ap: int) -> String:
	if ap >= BattleManager.FULL_BANK_AP:
		return "#ffd94d"
	if ap > 0:
		return "lime"
	if ap < 0:
		return "red"
	return "white"


## Gold used at full bank (same hex as _ap_bbcode) and as the target of the +1..+3 climb.
const PARTY_AP_GOLD := Color("ffd94d")
## Godot's named "lime", which _ap_bbcode returns for ordinary positive AP.
const PARTY_AP_LIME := Color(0.0, 1.0, 0.0)
## Same frequency as the battlefield full-bank aura (AdvanceAura.FULL_BANK_PULSE_HZ).
const PARTY_AP_PULSE_HZ := 3.6
const _AP_PULSE_META := "ap_max_pulse"
const _AP_FLASH_META := "ap_flash_tween"


## Party-panel color for the "AP: +N" span. _ap_bbcode's lanes are unchanged: +1/+2/+3 stay
## lime there, and +4 stays gold. This only paints the climb toward gold as current_ap rises.
func party_ap_value_bbcode(ap: int) -> String:
	if ap <= 0 or ap >= BattleManager.FULL_BANK_AP:
		return _ap_bbcode(ap)
	var t: float = float(ap) / float(BattleManager.FULL_BANK_AP)
	return _color_to_bbcode(PARTY_AP_LIME.lerp(PARTY_AP_GOLD, t))


static func _color_to_bbcode(c: Color) -> String:
	return "#%02x%02x%02x" % [roundi(c.r * 255.0), roundi(c.g * 255.0), roundi(c.b * 255.0)]


## True when this party AP value label currently has a live full-bank pulse tween.
static func party_ap_pulse_active(ap_label: Node) -> bool:
	if ap_label == null or not ap_label.has_meta(_AP_PULSE_META):
		return false
	var tween = ap_label.get_meta(_AP_PULSE_META)
	return tween is Tween and tween.is_valid() and tween.is_running()


func _update_member_status(idx: int, member: Combatant) -> void:
	"""Update a single party member's status display"""
	if idx >= _party_status_boxes.size():
		return

	var box = _party_status_boxes[idx]
	if not is_instance_valid(box):
		return

	# Update name with autobattle indicator
	var name_label = box.get_node_or_null("Header/Name")
	if name_label:
		var job_name = member.job_display_name("None")
		var level_text = " Lv.%d" % member.job_level if member.job_level > 1 else ""
		var char_id = member.combatant_name.to_lower().replace(" ", "_")
		var is_auto_enabled = AutobattleSystem.is_autobattle_enabled(char_id)
		var auto_indicator = ""
		var name_color: Color = Color.WHITE

		if is_auto_enabled:
			if AutobattleSystem.cancel_all_next_turn:
				# Autobattle is on but pending cancel - show orange [A]
				auto_indicator = " [A]"
				name_color = Color(1.0, 0.6, 0.2)  # Orange for pending cancel
			else:
				# Autobattle is on - show green [A]
				auto_indicator = " [A]"
				name_color = Color(0.4, 1.0, 0.4)  # Green for auto
		elif "player_trust" in member and member.player_trust:
			# trusted PCs auto-play too — invisible Trust was how the user got stuck asking "how do I disable it?"
			auto_indicator = " [T]"
			name_color = Color(0.4, 0.85, 1.0)

		name_label.text = name_with_job(member.combatant_name, job_name, level_text) + auto_indicator
		if party_compact_tier >= 2:
			name_label.text = compact_party_name(name_label.text)
		# Color the name based on autobattle state
		if auto_indicator != "":
			name_label.add_theme_color_override("font_color", name_color)
		else:
			name_label.remove_theme_color_override("font_color")

	# Update HP (with KO indicator)
	var hp_bar = box.get_node_or_null("HP")
	if hp_bar:
		hp_bar.max_value = member.max_hp
		# Tweened fill (killing the prior tween so rapid ticks don't fight); instant at OFF tier
		if _scene._tier() == BattleJuice.Tier.OFF or not BattleJuice.flag("chip_hp_bars") or absf(hp_bar.value - member.current_hp) < 0.5:
			hp_bar.value = member.current_hp
		else:
			## get_meta(key, null) still logs an engine error on a miss — the shipped build logged one per bar.
			var prev = hp_bar.get_meta("hp_tween") if hp_bar.has_meta("hp_tween") else null
			if prev is Tween and prev.is_valid():
				prev.kill()
			var hp_tween = _scene.create_tween()
			hp_tween.tween_property(hp_bar, "value", float(member.current_hp), 0.2)
			hp_bar.set_meta("hp_tween", hp_tween)
		var hp_label = hp_bar.get_node_or_null("HPLabel")
		if hp_label:
			if not member.is_alive:
				hp_label.text = "-- KO --"
				hp_label.add_theme_color_override("font_color", AccessibilityPalette.hp_low())
			else:
				hp_label.text = "HP: %d/%d" % [member.current_hp, member.max_hp]
				# 2026-07-13: color-per-tier on the RHS party panel so a struggling ally reads at a glance without squinting at the number. Uses AccessibilityPalette so colorblind mode works.
				var _hp_pct: float = float(member.current_hp) / float(maxi(1, member.max_hp))
				var _hp_color: Color = AccessibilityPalette.hp_high()
				if _hp_pct <= 0.25:
					_hp_color = AccessibilityPalette.hp_low()
				elif _hp_pct <= 0.5:
					_hp_color = AccessibilityPalette.hp_mid()
				hp_label.add_theme_color_override("font_color", _hp_color)

	# Gray out the name label if KO'd
	if name_label:
		if not member.is_alive:
			name_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))

	# Gray out the sprite if KO'd; otherwise apply status tint (or reset to white)
	if idx < _scene.party_sprite_nodes.size():
		var sprite = _scene.party_sprite_nodes[idx]
		if is_instance_valid(sprite):
			## The scene owns the rest colour (KO grey, the status tint, the inactive-party dim). This refresh
			## used to write its own, from a shorter status table, and wiped the dim and four tints.
			if _scene.has_method("rest_modulate"):
				sprite.modulate = _scene.rest_modulate(sprite)

	# Update MP
	var mp_bar = box.get_node_or_null("MP")
	if mp_bar:
		mp_bar.max_value = member.max_mp
		mp_bar.value = member.current_mp
		var mp_label = mp_bar.get_node_or_null("MPLabel")
		if mp_label:
			if not member.is_alive:
				# KO'd party can't cast — surfacing MP+AP invited misreading them as "still can act"
				mp_label.text = "MP: --"
				mp_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
			else:
				mp_label.text = "MP: %d/%d" % [member.current_mp, member.max_mp]
				mp_label.remove_theme_color_override("font_color")
			mp_bar.modulate = Color(1, 1, 1, 0.35) if not member.is_alive else Color(1, 1, 1, 1)

	# Update AP and status - try both RichTextLabel and regular Label
	var ap_label = party_ap_label(box)
	if ap_label:
		var ap_value = member.current_ap
		var ap_color = party_ap_value_bbcode(ap_value)
		var suffix_label = party_ap_suffix_label(box)

		# Check if this member is currently selecting and has queued actions in menu
		var queued_count = 0
		var committed_count = 0
		## A defer is queueable and free, so the bill is not the count (BattleManager owns which).
		var queued_billable: int = 0
		var committed_billable: int = 0
		var is_current_selecting = (member == BattleManager.current_combatant and
			BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING and
			_scene.active_win98_menu and is_instance_valid(_scene.active_win98_menu))
		if is_current_selecting:
			queued_count = _scene.active_win98_menu.get_queue_count()
			queued_billable = _scene.active_win98_menu.get_queue_billable_count()

		# Check for committed actions in BattleManager.pending_actions
		var is_deferring = false
		for action in BattleManager.pending_actions:
			if action.get("combatant") == member:
				if action.get("type") == "advance":
					# Advance has multiple sub-actions
					var sub_actions = action.get("actions", [])
					committed_count = sub_actions.size()
					committed_billable = BattleManager.billable_actions(sub_actions)
				elif action.get("type") in ["attack", "ability", "item"]:
					committed_count = 1
					committed_billable = 1
				elif action.get("type") == "defer":
					# Defer keeps the +1 natural gain
					is_deferring = true
				break

		# KO'd party can't act — surfacing AP/status invited misreading "still can act"
		if not member.is_alive:
			if ap_label is RichTextLabel:
				ap_label.bbcode_enabled = true
				ap_label.text = "[color=gray]--[/color]"
			else:
				ap_label.text = "--"
				ap_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
			if suffix_label is RichTextLabel:
				suffix_label.text = ""
				suffix_label.custom_minimum_size.x = 0.0
			_sync_party_ap_fx(ap_label, ap_value, false)
			return

		var suffix_text := _party_ap_suffix_bbcode(member, ap_value, queued_count, queued_billable, committed_count, committed_billable, is_deferring)
		if suffix_label is RichTextLabel:
			var cost_text := _party_ap_suffix_bbcode(member, ap_value, queued_count, queued_billable, committed_count, committed_billable, is_deferring, false)
			suffix_text = _party_marks_line(suffix_label, member, cost_text)

		if ap_label is RichTextLabel:
			# Ensure BBCode is enabled
			ap_label.bbcode_enabled = true
			var value_text: String = "[color=%s]AP: %+d[/color]" % [ap_color, ap_value]
			if suffix_label is RichTextLabel:
				ap_label.text = value_text
				suffix_label.bbcode_enabled = true
				suffix_label.text = suffix_text
			else:
				# Legacy single label: keep the combined line.
				ap_label.text = value_text + suffix_text
		else:
			# Fallback for regular Label
			if queued_count > 0:
				## Third copy of the same subtraction, in the plain-Label fallback. My test caught it
				## only because it asserted the ABSENCE of the pattern rather than the presence of
				## the fix — I had already "fixed" this branch by rewriting the line below it.
				ap_label.text = "AP: %+d→%+d [%d]" % [ap_value, ap_value - BattleManager.billed_ap(ap_value, queued_count, queued_billable), queued_count]
			elif is_deferring:
				ap_label.text = "AP: %+d (+1)" % ap_value
			elif committed_count > 0:
				ap_label.text = "AP: %+d (-%d)" % [ap_value, BattleManager.billed_ap(ap_value, committed_count, committed_billable)]
			else:
				ap_label.text = "AP: %+d" % ap_value

		_sync_party_ap_fx(ap_label, ap_value, true)

	# Update equipment/buff stat modifiers
	var stat_label = box.get_node_or_null("StatMods")
	if stat_label:
		_update_stat_mods_label(stat_label, member)


## What the AP suffix says, ailments before buffs (cowir-main 2026-12-27: "a poisoned Mage needs an action"): the richest line that fits, and never a cut ailment.
## With no room for that, bare marks lead and the AP cost takes the clipped end: "!4" is all that ails the hero, lowered stats too, "▲3" what helps.
func _party_marks_line(label: RichTextLabel, member: Combatant, cost: String) -> String:
	var ills: Array = member.status_effects.filter(func(st): return status_ails(str(st)))
	var boons: Array = member.status_effects.filter(func(st): return not status_ails(str(st)))
	var buffs: Array[String] = []
	if party_compact_tier >= 1:
		buffs = party_buff_forms(member)
	var room: float = label.size.x
	var marks: String = "" if buffs.is_empty() else buffs[-1]
	if not ills.is_empty():
		var ups: int = 0
		var downs: int = 0
		for mod in (member.active_buffs + member.active_debuffs) if party_compact_tier >= 1 else []:
			ups += 1 if float(mod.get("modifier", 1.0)) > 1.0 else 0
			downs += 1 if float(mod.get("modifier", 1.0)) < 1.0 else 0
		var helps: String = " [color=aqua]▲%d[/color]" % ups if ups > 0 else ""
		marks = " [color=yellow]!%d[/color]%s" % [ills.size() + downs, helps]
		## One thing wrong is named ("PSN") wherever that is no wider than the two marks a row already gives its buffs.
		var named: String = _status_code(member, str(ills[0]), false) + helps
		if ills.size() + downs == 1 and suffix_text_width(label, named) <= suffix_text_width(label, " ▲0 ▼0"):
			marks = named
	label.custom_minimum_size.x = suffix_text_width(label, marks) if party_compact_tier >= 2 and marks != "" else 0.0
	var line: String = ""
	var found := false
	for ill in _status_forms(member, ills):
		for buff in (buffs if not buffs.is_empty() else [""] as Array[String]):
			if not found and suffix_text_width(label, cost + ill + buff) <= room:
				line = cost + ill + buff
				found = true
	if not found:
		return marks + cost
	## What helps: all by name, else all by code, else as many names as there is room for.
	var extras: Array = [] if boons.is_empty() else _status_forms(member, boons).slice(0, 2)
	for n in range(boons.size() - 1, 0, -1):
		extras.append(_status_forms(member, boons.slice(0, n))[0])
	for extra in extras:
		if suffix_text_width(label, line + extra) <= room:
			return line + extra
	return line


## Statuses, widest first: by name with turns, by badge code with turns, then a bare count.
func _status_forms(member: Combatant, ills: Array) -> Array[String]:
	var out: Array[String] = []
	if ills.is_empty():
		out.append("")
		return out
	out.append(" [" + ", ".join(PackedStringArray(ills.map(func(st): return _status_label(member, str(st))))) + "]")
	out.append("".join(PackedStringArray(ills.map(func(st): return _status_code(member, str(st))))))
	out.append(" [color=yellow]!%d[/color]" % ills.size())
	return out


## A status as its badge over the hero reads: " PSN3", in the badge's colour.
func _status_code(member: Combatant, status: String, with_turns: bool = true) -> String:
	var badges: Dictionary = (load("res://src/battle/BattleScene.gd") as GDScript).get_script_constant_map().get("STATUS_ICON_CONFIG", {})
	var badge: Dictionary = badges.get(status, {"label": status.substr(0, 3).to_upper(), "color": Color(0.8, 0.8, 0.8)})
	var turns: int = int(member.status_durations.get(status, -1))
	return " [color=#%s]%s%s[/color]" % [(badge["color"] as Color).to_html(false), badge["label"], str(turns) if turns > 0 and with_turns else ""]


## False for the statuses that help their bearer.
static func status_ails(status: String) -> bool:
	return not (status in Combatant.DISPELLABLE_POSITIVE_STATUSES or status.ends_with("_up") or status in ["haste", "protect", "shell", "shadow_step", "damage_absorb", "armor_thorns", "storm_charging"])


## A member's buffs for the AP row once StatMods is dropped, widest first: each with its size and turns, each by name, then a bare count.
static func party_buff_forms(member: Combatant) -> Array[String]:
	var full: String = ""
	var named: String = ""
	var ups: int = 0
	var downs: int = 0
	for mod in member.active_buffs + member.active_debuffs:
		var stat: String = str(mod.get("stat", ""))
		var modifier: float = float(mod.get("modifier", 1.0))
		if stat == "" or modifier == 1.0:
			continue
		var up: bool = modifier > 1.0
		var color: String = "aqua" if up else AccessibilityPalette.penalty_bbcode()
		var code: String = StatNames.short_code(stat)
		full += " [color=%s]%s%+d%%(%d)[/color]" % [color, code, roundi((modifier - 1.0) * 100.0), int(mod.get("remaining_turns", 0))]
		named += " [color=%s]%s%s[/color]" % [color, code, "▲" if up else "▼"]
		ups += 1 if up else 0
		downs += 0 if up else 1
	var out: Array[String] = []
	if ups + downs == 0:
		return out
	var count: String = " [color=aqua]▲%d[/color]" % ups if ups > 0 else ""
	if downs > 0:
		count += " [color=%s]▼%d[/color]" % [AccessibilityPalette.penalty_bbcode(), downs]
	out.assign([full, named, count])
	return out


## How wide a line of the suffix draws, its colour tags left out.
static func suffix_text_width(label: RichTextLabel, bbcode: String) -> float:
	var plain: String = RegEx.create_from_string("\\[/?color[^\\]]*\\]").sub(bbcode, "", true)
	return ceilf(label.get_theme_font("normal_font").get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("normal_font_size")).x)


func _update_stat_mods_label(label: RichTextLabel, member: Combatant) -> void:
	"""Build compact equipment + buff stat modifier display"""
	var parts: Array[String] = []

	# Equipment bonuses (flat numbers)
	if EquipmentSystem:
		var equip_mods = EquipmentSystem.get_applied_equipment_mods(member)
		var equip_parts: Array[String] = []
		for stat in ["attack", "defense", "magic", "magic_defense", "speed"]:
			var val = equip_mods.get(stat, 0)
			if val != 0:
				# Tick 211: shared StatNames map.
				var abbrev: String = StatNames.short_code(stat)
				var color = "lime" if val > 0 else "red"
				equip_parts.append("[color=%s]%s%+d[/color]" % [color, abbrev, val])
		if equip_parts.size() > 0:
			parts.append(" ".join(equip_parts))

	# Active buff/debuff indicators (multipliers with turn counters)
	if "active_buffs" in member and member.active_buffs.size() > 0:
		for buff in member.active_buffs:
			var stat_name: String = buff.get("stat", "")
			var modifier: float = buff.get("modifier", 1.0)
			var turns: int = buff.get("remaining_turns", 0)
			if stat_name == "" or modifier == 1.0:
				continue
			# Tick 211: shared StatNames map adds HP/MP coverage the inline dict missed.
			var abbrev: String = StatNames.short_code(stat_name)
			var pct = int((modifier - 1.0) * 100)
			var color = "aqua" if pct > 0 else "orange"
			parts.append("[color=%s]%s%+d%%(%d)[/color]" % [color, abbrev, pct, turns])

	if "active_debuffs" in member and member.active_debuffs.size() > 0:
		for debuff in member.active_debuffs:
			var stat_name: String = debuff.get("stat", "")
			var modifier: float = debuff.get("modifier", 1.0)
			var turns: int = debuff.get("remaining_turns", 0)
			if stat_name == "" or modifier == 1.0:
				continue
			# Tick 211: shared StatNames map adds HP/MP coverage the inline dict missed.
			var abbrev: String = StatNames.short_code(stat_name)
			var pct = int((modifier - 1.0) * 100)
			parts.append("[color=%s]%s%+d%%(%d)[/color]" % [AccessibilityPalette.penalty_bbcode(), abbrev, pct, turns])

	label.text = " ".join(parts) if parts.size() > 0 else ""


## Compact buff/debuff readout for the ENEMY panel (" · ATK-30%(2)"), so the
## player can confirm a debuff landed and how long it lasts. Buffs aqua, debuffs
## the penalty color; equipment mods omitted (enemies rarely carry them and the
## panel is cramped). Empty when the enemy has no active stat multipliers.
func _enemy_stat_mods_hint(enemy: Combatant) -> String:
	var parts: Array[String] = []
	if "active_buffs" in enemy:
		for buff in enemy.active_buffs:
			var s: String = buff.get("stat", "")
			var m: float = buff.get("modifier", 1.0)
			if s == "" or m == 1.0:
				continue
			parts.append("[color=aqua]%s%+d%%(%d)[/color]" % [StatNames.short_code(s), int((m - 1.0) * 100), int(buff.get("remaining_turns", 0))])
	if "active_debuffs" in enemy:
		for debuff in enemy.active_debuffs:
			var s: String = debuff.get("stat", "")
			var m: float = debuff.get("modifier", 1.0)
			if s == "" or m == 1.0:
				continue
			parts.append("[color=%s]%s%+d%%(%d)[/color]" % [AccessibilityPalette.penalty_bbcode(), StatNames.short_code(s), int((m - 1.0) * 100), int(debuff.get("remaining_turns", 0))])
	return (" · " + " ".join(parts)) if parts.size() > 0 else ""


## Status name plus its remaining turns ("Poison 3"). Permanent (-1) or absent
## durations show just the name. Turn count dimmed so the yellow name stays lead.
func _status_label(combatant, status: String) -> String:
	var out: String = "[color=yellow]%s[/color]" % status.capitalize()
	if combatant != null and "status_durations" in combatant:
		var turns: int = int(combatant.status_durations.get(status, -1))
		if turns > 0:
			out += "[color=#bbbb77] %d[/color]" % turns
	return out


func _panel_enemies() -> Array:
	var out: Array = []
	if _scene == null:
		return out
	for e in _scene.test_enemies:
		if lists_enemy_in_status_panel(e):
			out.append(e)
	return out


func update_enemy_status() -> void:
	"""Update enemy status display for all visible enemies"""
	if _scene.test_enemies.size() == 0:
		return

	# Create status boxes if needed (rebuilds when dead summons leave)
	_ensure_enemy_status_boxes()

	var roster: Array = _panel_enemies()
	for i in range(roster.size()):
		if i >= _enemy_status_boxes.size():
			break
		_update_enemy_member_status(i, roster[i])
	_fit_enemy_scroll()
	_follow_acting_enemy()


func _ensure_enemy_status_boxes() -> void:
	"""Ensure we have status boxes for enemies that belong on the panel."""
	var container := _enemy_list()
	if not container:
		return

	var roster: Array = _panel_enemies()
	var same := _enemy_status_boxes.size() == roster.size()
	if same:
		for i in roster.size():
			var box = _enemy_status_boxes[i]
			if not is_instance_valid(box) or (box.get_meta("panel_enemy") if box.has_meta("panel_enemy") else null) != roster[i]:
				same = false
				break
		if same:
			return

	# Clear existing dynamic boxes
	for box in _enemy_status_boxes:
		if is_instance_valid(box):
			## Out of the list now: a queued box still counts toward the list's height until it is freed.
			if box.get_parent():
				box.get_parent().remove_child(box)
			box.queue_free()
	_enemy_status_boxes.clear()

	# Create status boxes for the visible roster only
	for i in range(roster.size()):
		var enemy = roster[i]
		var box = _create_enemy_status_box(i, enemy)
		box.set_meta("panel_enemy", enemy)
		container.add_child(box)
		_enemy_status_boxes.append(box)


## The enemy boxes live in a list that scrolls once it reaches the turn-order card, keeping room for one log line (struktured: text grows, wraps or scrolls, never shrinks).
func _enemy_list() -> VBoxContainer:
	var column: Node = _scene.get_node_or_null("UI/EnemyStatusPanel/VBoxContainer")
	if column == null:
		return null
	var scroll := column.get_node_or_null("EnemyScroll") as ScrollContainer
	if scroll == null:
		scroll = ScrollContainer.new()
		scroll.name = "EnemyScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(scroll)
		var list := VBoxContainer.new()
		list.name = "EnemyList"
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		list.minimum_size_changed.connect(_fit_enemy_scroll)
	return scroll.get_node("EnemyList") as VBoxContainer


func _enemy_scroll() -> ScrollContainer:
	return _scene.get_node_or_null("UI/EnemyStatusPanel/VBoxContainer/EnemyScroll") as ScrollContainer


## Tallest the list may stand: down to the turn-order card's resting top, less the gaps and one line of battle log.
func enemy_list_cap() -> float:
	var scroll := _enemy_scroll()
	var panel := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	if scroll == null or panel == null:
		return INF
	var chrome: float = panel.get_combined_minimum_size().y - scroll.custom_minimum_size.y
	var log_need: float = 0.0
	var log_panel := _scene.get_node_or_null("UI/BattleLogPanel") as Control
	if log_panel != null and _scene.has_method("_log_panel_chrome") and _scene.autogrind_console_mode:
		log_need = _scene._log_panel_chrome(log_panel) + _scene.LOG_PANEL_MIN_TEXT_HEIGHT + _scene.LOG_PANEL_GAP
	var card_top: float = _scene.get_viewport_rect().size.y - ctb_rest_top()
	## Never below the first enemy's name; a box grown taller than the room scrolls inside the list like the rest.
	var first_name: float = 0.0
	if not _enemy_status_boxes.is_empty() and is_instance_valid(_enemy_status_boxes[0]):
		var name_line := _enemy_status_boxes[0].get_node_or_null("Name") as Control
		if name_line != null:
			first_name = name_line.get_combined_minimum_size().y
	return maxf(first_name, card_top - _scene.LOG_PANEL_GAP - log_need - panel.offset_top - chrome)


## The list ends under the last whole line that fits: at 200% it stopped halfway through the second foe's "Healthy".
func _whole_lines_within(room: float) -> float:
	var best := 0.0
	for box in _enemy_status_boxes:
		if not is_instance_valid(box):
			continue
		for part in ["Name", "AP"]:
			var label := box.get_node_or_null(part) as RichTextLabel
			if label == null or label.get_line_count() < 1:
				continue
			var line: float = label.size.y / label.get_line_count()
			for i in label.get_line_count():
				var end: float = box.position.y + label.position.y + line * (i + 1)
				if end <= room + 0.5:
					best = maxf(best, end)
	return best if best > 0.0 else room


func _fit_enemy_scroll() -> void:
	var scroll := _enemy_scroll()
	if scroll == null:
		return
	var list := scroll.get_node_or_null("EnemyList") as Control
	if list == null:
		return
	var tall: float = list.get_combined_minimum_size().y
	var want: float = minf(tall, enemy_list_cap())
	if want < tall:
		want = _whole_lines_within(want)
	if not is_equal_approx(scroll.custom_minimum_size.y, want):
		scroll.custom_minimum_size.y = want


## A scrolled list keeps the enemy whose turn it is in view.
func _follow_acting_enemy() -> void:
	var scroll := _enemy_scroll()
	var acting = BattleManager.current_combatant if BattleManager else null
	if scroll == null or acting == null:
		return
	## Boxes are indexed by the visible roster, not raw test_enemies (dead Cheese It!
	## minions leave the panel). A deferred follow must re-check the box: four mid-ability
	## summons rebuild the list and queue_free the previous boxes, and ensure_control_visible
	## on a queued box SIGSEGVs in dynamic_cast (test_an_open_boss_line_never_holds_an_autobattle_fight).
	var roster: Array = _panel_enemies()
	var i: int = roster.find(acting)
	if i >= 0 and i < _enemy_status_boxes.size() and is_instance_valid(_enemy_status_boxes[i]):
		# Untyped args: this manager is a RefCounted, and a typed Control argument
		# on call_deferred fails with "Cannot convert argument 2 from Object to Object".
		_ensure_enemy_box_visible.call_deferred(scroll, _enemy_status_boxes[i])


func _ensure_enemy_box_visible(scroll, box) -> void:
	if not is_instance_valid(scroll) or not is_instance_valid(box):
		return
	if not (scroll is ScrollContainer) or not (box is Control):
		return
	if scroll.is_inside_tree() and box.is_inside_tree():
		scroll.scroll_vertical = enemy_scroll_for(box, scroll.scroll_vertical, scroll.size.y)


## Where the list scrolls to show `box`: unmoved when it is all in view, else with its name as the top line. ensure_control_visible scrolled the least it could, so the foe above showed only its Scan lines, nameless.
static func enemy_scroll_for(box: Control, at: int, view: float) -> int:
	var top := box.position.y
	if top >= at and top + box.size.y <= at + view + 0.5:
		return at
	return int(top)


func _create_enemy_status_box(idx: int, enemy: Combatant) -> VBoxContainer:
	"""Create a status box for an enemy"""
	var box = VBoxContainer.new()
	box.name = "Enemy%d" % (idx + 1)
	box.draw.connect(_draw_aim.bind(box, enemy))

	# Name label
	var name_label = RichTextLabel.new()
	name_label.name = "Name"
	name_label.bbcode_enabled = true
	name_label.fit_content = true
	name_label.custom_minimum_size = Vector2(0, 18)
	name_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(16))
	name_label.add_theme_font_size_override("bold_font_size", TextScale.scaled(16))
	name_label.text = enemy.combatant_name
	box.add_child(name_label)

	# AP/Status label (always visible)
	var ap_label = RichTextLabel.new()
	ap_label.name = "AP"
	ap_label.bbcode_enabled = true
	ap_label.fit_content = true
	ap_label.custom_minimum_size = Vector2(0, 16)
	ap_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(16))
	ap_label.add_theme_font_size_override("bold_font_size", TextScale.scaled(16))
	ap_label.text = "AP: 0"
	box.add_child(ap_label)

	# HP label (hidden until revealed)
	var hp_label = RichTextLabel.new()
	hp_label.name = "HP"
	hp_label.bbcode_enabled = true
	hp_label.fit_content = true
	hp_label.custom_minimum_size = Vector2(0, 14)
	hp_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(16))
	hp_label.add_theme_font_size_override("bold_font_size", TextScale.scaled(16))
	hp_label.text = "[color=gray]HP: ???[/color]"
	box.add_child(hp_label)

	# Add separator after each enemy except last (caller passes the visible-roster index)
	if idx < _panel_enemies().size() - 1:
		var sep = HSeparator.new()
		sep.custom_minimum_size = Vector2(0, 4)
		box.add_child(sep)

	return box


func _update_enemy_member_status(idx: int, enemy: Combatant) -> void:
	"""Update a single enemy's status display"""
	if idx >= _enemy_status_boxes.size():
		return

	var box = _enemy_status_boxes[idx]
	if not is_instance_valid(box):
		return

	var is_revealed = _enemy_hp_revealed(enemy)
	var is_dead = not enemy.is_alive

	# Update name with status indicator
	var name_label = box.get_node_or_null("Name")
	if name_label and name_label is RichTextLabel:
		var name_color = "red" if is_dead else "white"
		var status_indicator = " [color=gray]✗[/color]" if is_dead else ""
		name_label.text = "[color=%s]%s[/color]%s" % [name_color, _name_in_whole_words(name_label, enemy.combatant_name), status_indicator]

	# Update AP and status effects
	var ap_label = box.get_node_or_null("AP")
	if ap_label and ap_label is RichTextLabel:
		var ap_color = _ap_bbcode(enemy.current_ap)

		if is_dead:
			ap_label.text = "[color=gray]---[/color]"
		else:
			var ap_text = "[color=%s]AP: %+d[/color]" % [ap_color, enemy.current_ap]
			if enemy.status_effects.size() > 0:
				ap_text += " ["
				for si in range(enemy.status_effects.size()):
					if si > 0:
						ap_text += ", "
					ap_text += _status_label(enemy, enemy.status_effects[si])
				ap_text += "]"
			ap_text += _enemy_stat_mods_hint(enemy)
			ap_label.text = ap_text

	# Update HP (hidden unless revealed or dead)
	var hp_label = box.get_node_or_null("HP")
	if hp_label and hp_label is RichTextLabel:
		var goal: String = "" if is_dead else BattleManager.duel_goal(enemy)
		if is_dead:
			hp_label.text = "[color=%s]DEFEATED[/color]" % AccessibilityPalette.penalty_bbcode()
		elif goal != "":
			hp_label.text = "[color=aqua]%s[/color]" % goal  # "Healthy" on a wound that cannot be hurt read as failing
		elif is_revealed:
			var hp_percent = float(enemy.current_hp) / float(enemy.max_hp)
			# Tick 230: BBCode color via AccessibilityPalette so the enemy HP tooltip matches the colorblind-aware visual HP bar palette (cyan/yellow/magenta in accessibility mode).
			var hp_color = AccessibilityPalette.hp_bbcode_for_pct(hp_percent)
			hp_label.text = "[color=%s]HP: %d/%d[/color]" % [hp_color, enemy.current_hp, enemy.max_hp]
		else:
			# Show vague HP indicator based on percentage
			var hp_percent = float(enemy.current_hp) / float(enemy.max_hp)
			var hp_hint = "Healthy" if hp_percent > 0.75 else ("Wounded" if hp_percent > 0.5 else ("Hurt" if hp_percent > 0.25 else "Critical"))
			# Tick 230: BBCode color via AccessibilityPalette (matches the revealed-HP branch above).
			var hp_color = AccessibilityPalette.hp_bbcode_for_pct(hp_percent)
			hp_label.text = "[color=%s]%s[/color]" % [hp_color, hp_hint]

		# Elemental weakness intel — surfaced once you've DEFEATED this monster
		# before (it's in the bestiary). Rewards fighting + aids autobattle
		# planning ("you've beaten this, you know it's weak to fire").
		var state: String = hp_label.text
		var intel: String = "" if is_dead else _enemy_intel_hint(enemy)
		hp_label.text += intel
		# One line per enemy, not two: a five-enemy roster ran the panel into the TURN ORDER card. The HP node keeps its text.
		hp_label.visible = false
		if ap_label and ap_label is RichTextLabel:
			var sep := "\n" if goal != "" else " · "
			var health: String = hp_label.get_parsed_text().get_slice(" · ", 0)
			if not is_dead and goal == "" and _enemy_line_is_tight(ap_label, enemy.current_ap, health):
				ap_label.text = ap_label.text.replace("]AP: ", "]")
				sep = " "
			elif not is_dead and goal == "" and _enemy_line_overflows(ap_label, enemy.current_ap, health):
				sep = "\n"  # a wrapped " · " left "· AP: +0" at 200%; a line that cannot fit breaks where the dot was
			## Health leads: at 200% a long name and a status ran "HP:" off the panel's foot with its number cut (playtest 40647).
			ap_label.text = state if is_dead else state + sep + ap_label.text + intel  # a goal gets its own line: "Hold out" and "0/7" were split


## A name wraps between words: a word wider than the column ends in "…" rather than breaking mid-word ("Volthario / n,", 40865).
func _name_in_whole_words(label: RichTextLabel, name: String) -> String:
	var font := label.get_theme_font("normal_font")
	var px := label.get_theme_font_size("normal_font_size")
	var panel := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	var room: float = label.size.x if label.size.x >= 40.0 else (panel.size.x - 20.0 if panel != null else 0.0)
	if font == null or room <= 0.0:
		return name
	var words: PackedStringArray = name.split(" ")
	for i in words.size():
		var w: String = words[i]
		if font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
			continue
		while w.length() > 1 and font.get_string_size(w + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			w = w.left(-1)
		words[i] = w + "…"
	return " ".join(words)


## At 150% "AP: +0 · Healthy" took two lines, so a second foe's "Healthy" was cut in half under the panel's edge. True when
## that line does not fit but "+0 Healthy" does; the number keeps its AP colour.
func _enemy_line_is_tight(label: RichTextLabel, ap: int, state: String) -> bool:
	var font := label.get_theme_font("normal_font")
	var px := label.get_theme_font_size("normal_font_size")
	## Before its first layout the label has no width; the panel does, less its padding.
	var panel := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	var room: float = label.size.x if label.size.x >= 40.0 else (panel.size.x - 20.0 if panel != null else 0.0)
	if font == null or room <= 0.0:
		return false
	var wide := func(t: String) -> float: return font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return wide.call("AP: %+d · %s" % [ap, state]) > room and wide.call("%+d %s" % [ap, state]) <= room


## True when "Healthy · AP: +0" is wider than the column, so it would wrap.
func _enemy_line_overflows(label: RichTextLabel, ap: int, state: String) -> bool:
	var font := label.get_theme_font("normal_font")
	var px := label.get_theme_font_size("normal_font_size")
	var panel := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	var room: float = label.size.x if label.size.x >= 40.0 else (panel.size.x - 20.0 if panel != null else 0.0)
	if font == null or room <= 0.0:
		return false
	return font.get_string_size("%s · AP: %+d" % [state, ap], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room


## Bestiary intel for a monster you've DEFEATED before: " · Weak: Fire ·
## Immune: Ice · Resist: Dark". Empty for unfought monsters (unearned).
## Immunity is the higher-value half — attacking an immune element wastes
## the whole turn, so surfacing it proactively beats the reactive
## in-battle "IMMUNE!" popup that only fires AFTER the wasted swing.
func _enemy_intel_hint(enemy: Combatant) -> String:
	if enemy == null or not enemy.has_meta("monster_type"):
		return ""
	# Catalog immunities (null_entity: physical) are never copied onto the combatant.
	var immunities: Array = _displayed_immunities(enemy)
	if enemy.elemental_weaknesses.is_empty() and immunities.is_empty() \
			and enemy.elemental_resistances.is_empty():
		return ""
	# Revealed by a prior defeat (bestiary) OR a Scan cast this battle.
	var revealed: bool = enemy.get_meta("intel_revealed", false) \
			or BestiarySystem.is_defeated(str(enemy.get_meta("monster_type")))
	if not revealed:
		return ""
	var out: String = ""
	if not enemy.elemental_weaknesses.is_empty():
		out += " · [color=orange]Weak: %s[/color]" % ", ".join(_capitalized(enemy.elemental_weaknesses))
	if not immunities.is_empty():
		out += " · [color=#88aaff]Immune: %s[/color]" % ", ".join(_capitalized(immunities))
	if not enemy.elemental_resistances.is_empty():
		out += " · [color=#bbbb77]Resist: %s[/color]" % ", ".join(_capitalized(enemy.elemental_resistances))
	return out


## Union the combatant's elemental_immunities with monsters.json immunities, once each.
func _displayed_immunities(enemy: Combatant) -> Array:
	var out: Array = []
	var seen_keys: Dictionary = {}
	var catalog: Array = []
	if BestiarySystem:
		var raw: Variant = BestiarySystem.get_monster_data(str(enemy.get_meta("monster_type", ""))).get("immunities", [])
		if raw is Array:
			catalog = raw
	for source in [enemy.elemental_immunities, catalog]:
		for element in source:
			var key := str(element)
			if key == "" or seen_keys.has(key):
				continue
			seen_keys[key] = true
			out.append(key)
	return out


func _capitalized(elements: Array) -> Array:
	var names: Array = []
	for e in elements:
		names.append(str(e).capitalize())
	return names


## Exact enemy HP shows once the enemy has been attacked (_revealed_enemies) OR
## Scanned this battle — a Scan reveals the full profile (HP + elemental intel),
## not just weaknesses. (v3.33.11 Scan set intel_revealed but left HP vague.)
func _enemy_hp_revealed(enemy: Combatant) -> bool:
	return _revealed_enemies.get(enemy, false) or (enemy != null and enemy.get_meta("intel_revealed", false))


func reveal_enemy_stats(enemy: Combatant) -> void:
	"""Reveal an enemy's HP/MP (called by scan abilities)"""
	_revealed_enemies[enemy] = true
	update_enemy_status()


func update_action_buttons() -> void:
	"""Enable/disable action buttons based on battle state"""
	if _scene.btn_attack == null:
		return  # a scene built without its .tscn has no buttons, as _ready already allows
	var is_player_selecting = BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING
	var current = BattleManager.current_combatant

	_scene.btn_attack.disabled = not is_player_selecting
	_scene.btn_ability.disabled = not is_player_selecting
	_scene.btn_item.disabled = not is_player_selecting
	_scene.btn_default.disabled = not is_player_selecting

	# Bide requires non-negative AP
	if current and is_player_selecting:
		_scene.btn_bide.disabled = current.current_ap < 0
	else:
		_scene.btn_bide.disabled = true


## Scale to the player's setting and never give it back: a line wider than the strip WIDENS the strip into the room
## the side panels leave, and only a line wider than that room wraps. The pixel face draws whole steps, so a shrink
## to fit fell back to the 100% step at 200% and the setting did nothing (adhoc r6: 100%=22 200%=22); main 25819.
## Reads the CAPTURED base, never the current override (re-reading compounds: 16px reached 512 in five calls).
func _fit_turn_info() -> void:
	if _scene == null or not is_instance_valid(_scene):
		return
	var label: Label = _scene.turn_info
	if label == null or not is_instance_valid(label):
		return
	var font := label.get_theme_font(&"font")
	if font == null:
		return
	var base: int = int(label.get_meta(&"base_font_px", label.get_theme_font_size(&"font_size")))
	var px: int = TextScale.scaled(base)
	label.add_theme_font_size_override(&"font_size", px)
	var strip := label.get_parent() as Control
	if strip == null:
		return
	if not strip.has_meta(&"base_strip"):
		strip.set_meta(&"base_strip", Vector2(strip.offset_right - strip.offset_left, strip.offset_bottom - strip.offset_top))
	var base_strip: Vector2 = strip.get_meta(&"base_strip")
	var sb := strip.get_theme_stylebox(&"panel")
	var inset: float = (sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)) if sb != null else 0.0
	var room: float = turn_strip_room()
	var need: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x + inset
	var cap: float = room if room > 0.0 else base_strip.x
	var w: float = clampf(need, minf(base_strip.x, cap), cap)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF if need <= w + 0.5 else TextServer.AUTOWRAP_WORD_SMART
	label.update_minimum_size()
	strip.offset_left = -w * 0.5
	strip.offset_right = w * 0.5
	strip.offset_bottom = strip.offset_top + base_strip.y
	strip.notification(Container.NOTIFICATION_SORT_CHILDREN)  ## the line breaks at the new width now, not on the next frame
	strip.offset_bottom = strip.offset_top + base_strip.y


## The widest centred strip that stays clear of the enemy column and the party panel (8 px each side).
func turn_strip_room() -> float:
	var vp_w: float = _scene.get_viewport_rect().size.x
	var half: float = vp_w * 0.5
	var left := _scene.get_node_or_null("UI/EnemyStatusPanel") as Control
	var right := _scene.get_node_or_null("UI/PartyStatusPanel") as Control
	var room_half: float = half
	if left != null:
		room_half = minf(room_half, half - left.get_global_rect().end.x - 8.0)
	if right != null:
		room_half = minf(room_half, right.get_global_rect().position.x - half - 8.0)
	return maxf(0.0, room_half * 2.0)


func update_turn_info() -> void:
	"""Update turn information display for CTB system"""
	var state = BattleManager.current_state
	var current = BattleManager.current_combatant

	if state == BattleManager.BattleState.SELECTION_PHASE or state == BattleManager.BattleState.PLAYER_SELECTING or state == BattleManager.BattleState.ENEMY_SELECTING:
		if current:
			_scene.turn_info.text = "Round %d - SELECT: %s (AP: %+d)" % [
				BattleManager.current_round,
				current.combatant_name,
				current.current_ap
			]
		else:
			_scene.turn_info.text = "Round %d - Selection Phase" % BattleManager.current_round
	elif state == BattleManager.BattleState.EXECUTION_PHASE or state == BattleManager.BattleState.PROCESSING_ACTION:
		if current:
			_scene.turn_info.text = "Round %d - EXECUTE: %s" % [
				BattleManager.current_round,
				current.combatant_name
			]
		else:
			_scene.turn_info.text = "Round %d - Execution Phase" % BattleManager.current_round
	else:
		_scene.turn_info.text = "Round %d" % BattleManager.current_round

	## A 57-char line ("Round 99 - SELECT: Glacius, the Frozen Sovereign (AP: +4)") outgrows the 400px strip; the fit widens it, then wraps.
	_fit_turn_info()

	# Update turn order strip
	_update_turn_order_strip()


## CTB Timeline — vertical turn order display (FFX-style) on right side
var _ctb_last_head_id: int = 0
var _ctb_timeline: VBoxContainer = null
## One right edge for the whole left column (Enemies, Log, Turn Order). struktured 2026-10-05: "a bit too wide ... some are different widths than others".
## BattleScene.tscn's EnemyStatusPanel and BattleLogPanel use the same 205.
const LEFT_COLUMN_RIGHT := 205.0
## The turn-order card rests this far above the bottom edge; the enemy list cap and the log budget both read it.
const CTB_REST_TOP := 230.0
var _ctb_panel: PanelContainer = null


## How far above the bottom edge the turn-order card's top really sits: its resting 230, or higher when five rows (or a bigger Text Size) make it grow upward past that. Capped at half the screen so a first-layout wrap cannot steal the whole column.
func ctb_rest_top() -> float:
	var rest: float = CTB_REST_TOP
	if _ctb_panel != null and is_instance_valid(_ctb_panel):
		rest = maxf(rest, _ctb_panel.get_combined_minimum_size().y + 10.0)
	return minf(rest, _scene.get_viewport_rect().size.y * 0.5) if _scene != null else rest


## The card grew or shrank upward: the enemy list and the log both budget against its top, so refit them.
func _on_ctb_card_resized() -> void:
	_fit_enemy_scroll()
	if _scene != null and is_instance_valid(_scene) and _scene.has_method("_reposition_battle_log_panel"):
		_scene._reposition_battle_log_panel()

func _update_turn_order_strip() -> void:
	"""Show upcoming turn order as a vertical CTB timeline on the right"""
	# Create timeline panel on first call
	if not _ctb_panel:
		_ctb_panel = PanelContainer.new()
		_ctb_panel.name = "CTBTimeline"
		_ctb_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var panel_style = StyleBoxFlat.new()
		panel_style.bg_color = Color(0.05, 0.03, 0.1, 0.75)
		panel_style.border_color = Color(0.4, 0.35, 0.6, 0.6)
		panel_style.border_width_right = 1
		panel_style.corner_radius_top_right = 4
		panel_style.corner_radius_bottom_right = 4
		panel_style.content_margin_left = 6
		panel_style.content_margin_right = 6
		panel_style.content_margin_top = 4
		panel_style.content_margin_bottom = 4
		_ctb_panel.add_theme_stylebox_override("panel", panel_style)
		# Bottom-LEFT — moved 2026-06-17 to clear the right-side party panel.
		# Widened + heightened 2026-10-03 (room-to-breathe pass) so each row can carry a
		## portrait/icon, AP pips and an HP bar — the old 105x170 strip only fit a name+number.
		_ctb_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_ctb_panel.offset_left = 5
		_ctb_panel.offset_right = LEFT_COLUMN_RIGHT
		_ctb_panel.offset_bottom = -10
		_ctb_panel.offset_top = -230
		_ctb_panel.custom_minimum_size = Vector2(LEFT_COLUMN_RIGHT - 5.0, 0)
		_ctb_panel.grow_horizontal = Control.GROW_DIRECTION_END
		_ctb_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_scene.get_node("UI").add_child(_ctb_panel)
		_ctb_panel.minimum_size_changed.connect(_on_ctb_card_resized)

		# Header
		var header = Label.new()
		header.text = "TURN ORDER"
		header.add_theme_font_size_override("font_size", TextScale.scaled(14))
		header.add_theme_color_override("font_color", Color(0.6, 0.55, 0.8))
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE

		_ctb_timeline = VBoxContainer.new()
		_ctb_timeline.name = "Timeline"
		_ctb_timeline.add_theme_constant_override("separation", 2)
		_ctb_timeline.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var vbox = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 4)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(header)
		vbox.add_child(_ctb_timeline)
		_ctb_panel.add_child(vbox)

	# Clear existing entries
	for child in _ctb_timeline.get_children():
		_ctb_timeline.remove_child(child)  # out now, so the card never holds two sets of rows and the new ones keep their names
		child.queue_free()

	var queue: Array = _compute_ctb_queue()
	if queue.is_empty():
		return

	var shown = 0
	for combatant in queue:
		if shown >= 5:
			break
		if not is_instance_valid(combatant) or not combatant.is_alive:
			continue
		var is_current = (shown == 0)  # head of the queue = current selector / next to act
		var is_player = combatant in BattleManager.player_party
		var entry = _create_ctb_entry(combatant, is_current, is_player, shown)
		_ctb_timeline.add_child(entry)
		shown += 1
	if shown > 0:
		_animate_ctb_rows(queue[0])


## Pure queue build, extracted so the ordering is unit-testable without a scene. During SELECTION it's who selects next; during EXECUTION it's execution_order (speed-sorted pending actions) so "who acts next" stays visible while actions resolve.
func _compute_ctb_queue() -> Array:
	var queue: Array = []
	var st = BattleManager.current_state
	var in_execution: bool = st == BattleManager.BattleState.EXECUTION_PHASE or st == BattleManager.BattleState.PROCESSING_ACTION
	if in_execution and "execution_order" in BattleManager and not BattleManager.execution_order.is_empty():
		for action in BattleManager.execution_order:
			var c = action.get("combatant")
			if c is Combatant:
				queue.append(c)
	else:
		var order = BattleManager.selection_order
		var current_idx = BattleManager.selection_index
		for i in range(order.size()):
			if i >= current_idx:
				queue.append(order[i])
	return queue


## Rows are rebuilt wholesale (cheap, and only on turn changes) — the pop is what reads badly, so new rows fade in and a head CHANGE pulses. Tracked by instance id so the pulse fires on arrival, not on every repaint.
func _animate_ctb_rows(head: Combatant) -> void:
	if BattleJuice.battle_tier() >= BattleJuice.Tier.MINIMAL or not BattleJuice.flag("ctb_motion"):
		return
	for row in _ctb_timeline.get_children():
		if row is Control:
			row.modulate.a = 0.0
			row.create_tween().tween_property(row, "modulate:a", 1.0, 0.14)
	var head_id: int = head.get_instance_id() if is_instance_valid(head) else 0
	if head_id != _ctb_last_head_id:
		_ctb_last_head_id = head_id
		var first = _ctb_timeline.get_child(0) if _ctb_timeline.get_child_count() > 0 else null
		if first is Control:
			first.pivot_offset = first.size * 0.5
			var t := first.create_tween()
			t.tween_property(first, "scale", Vector2(1.15, 1.15), 0.10).set_trans(Tween.TRANS_BACK)
			t.tween_property(first, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A turn-order name's size: the face's first 2x step, never under 14.
static func ctb_name_px() -> int:
	return maxi(14, UiFont.body_px())


## Room-to-breathe pass (struktured 2026-10-03): a forecast card, not a name+number row — portrait,
## queued-action icon (when known), AP pips and a thin HP bar, with the current actor highlighted.
func _create_ctb_entry(combatant: Combatant, is_current: bool, is_player: bool, position_idx: int) -> PanelContainer:
	var card := PanelContainer.new()
	## Suffixed by slot: identical sibling names get silently replaced with an auto-generated
	## "@PanelContainer@id" by every card after the first, which made find_child("CTBEntryCard")
	## only ever see the head of the queue.
	card.name = "CTBEntryCard%d" % position_idx
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.12, 0.1, 0.22, 0.55) if not is_current else Color(0.22, 0.18, 0.08, 0.75)
	card_style.border_color = Color(1.0, 0.85, 0.2) if is_current else Color(0.35, 0.3, 0.5, 0.6)
	card_style.set_border_width_all(2 if is_current else 1)
	card_style.set_corner_radius_all(3)
	card_style.content_margin_left = 3
	card_style.content_margin_right = 3
	card_style.content_margin_top = 2
	card_style.content_margin_bottom = 2
	card.add_theme_stylebox_override("panel", card_style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)

	# Position indicator (arrow for current, dot for others)
	var indicator = Label.new()
	if is_current:
		indicator.text = "▶"
		indicator.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	elif position_idx == 1:
		indicator.text = "·"
		indicator.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	else:
		indicator.text = "·"
		indicator.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
	indicator.add_theme_font_size_override("font_size", TextScale.scaled(14))
	indicator.custom_minimum_size = Vector2(10, 0)
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(indicator)

	row.add_child(_ctb_portrait(combatant, is_player))

	var v := VBoxContainer.new()
	v.name = "CTBEntryBody"
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)

	# Name
	var name_label = Label.new()
	name_label.name = "NameLabel"
	# The full name, trimmed to the row's REAL width: a fixed 9-char cut showed "Chancell." with a third of the row empty.
	name_label.text = combatant.combatant_name
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	## 10/11 drew the pixel face's ~7 px step at 100%; the current actor is told apart by its gold border and colour.
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(ctb_name_px()))

	if is_current:
		name_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	elif is_player:
		name_label.add_theme_color_override("font_color", Color(0.5, 0.7, 1.0))
	else:
		name_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
	top.add_child(name_label)

	var queued_icon := _ctb_queued_action_icon(combatant)
	if queued_icon:
		top.add_child(queued_icon)

	# Speed value (smaller, right-aligned)
	var spd_label = Label.new()
	spd_label.name = "SpeedLabel"
	spd_label.text = "%d" % combatant.get_buffed_stat("speed", combatant.speed)
	spd_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	spd_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.6))
	spd_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spd_label)

	v.add_child(_ctb_ap_pips(combatant))
	v.add_child(_ctb_hp_bar(combatant, is_player))
	return card


## A small face: party members get their job portrait, enemies get their battle sheet's idle frame
## (or a blank-coloured swatch when no sheet is registered — never a guess at an unseen sprite).
func _ctb_portrait(combatant: Combatant, is_player: bool) -> Control:
	var chip := TextureRect.new()
	chip.name = "Portrait"
	chip.custom_minimum_size = Vector2(22, 22)
	chip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = null
	if is_player:
		var job_id: String = combatant.job.get("id", "fighter") if combatant.job else "fighter"
		var path: String = HybridSpriteLoader.portrait_path(job_id)
		if path != "" and ResourceLoader.exists(path):
			tex = load(path) as Texture2D
	else:
		var monster_id: String = str(combatant.get_meta("monster_type", ""))
		if monster_id != "":
			tex = HybridSpriteLoader.monster_frame_texture(monster_id)
	if tex:
		chip.texture = tex
	else:
		chip.self_modulate = Color(0.5, 0.7, 1.0) if is_player else Color(1.0, 0.5, 0.5)
	return chip


## Defensive: BattleScene.queued_action_display() lands on origin/lane/advance-queue-cards, not
## main yet. Skip the icon entirely rather than guessing at an API that may not exist here.
func _ctb_queued_action_icon(combatant: Combatant) -> Control:
	if not (_scene and _scene.has_method("queued_action_display")):
		return null
	var queued: Array = _scene.queued_action_display()
	for q in queued:
		if typeof(q) == TYPE_DICTIONARY and q.get("target", null) == combatant:
			var icon_id: String = str(q.get("icon", q.get("name", "")))
			if icon_id == "":
				continue
			var rect := AbilityIcons.make_rect(icon_id, 16)
			rect.name = "QueuedActionIcon"
			return rect
	return null


## AP pips: -4..+4 shown as a row of small squares, lit from the centre out so the sign reads at a glance.
func _ctb_ap_pips(combatant: Combatant) -> HBoxContainer:
	var pips := HBoxContainer.new()
	pips.name = "APPips"
	pips.add_theme_constant_override("separation", 1)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ap: int = combatant.current_ap if "current_ap" in combatant else 0
	for i in range(-4, 5):
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(5, 5)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lit: bool = (ap >= 0 and i >= 0 and i <= ap) or (ap < 0 and i <= 0 and i >= ap)
		if i == 0:
			pip.color = Color(0.6, 0.6, 0.7) if not lit else Color(0.9, 0.9, 1.0)
		elif lit:
			pip.color = Color(1.0, 0.85, 0.2) if ap > 0 else Color(1.0, 0.4, 0.4)
		else:
			pip.color = Color(0.25, 0.22, 0.3)
		pips.add_child(pip)
	return pips


## Thin HP bar — enemies respect the existing fog-of-war rule (BattleUIManager._enemy_hp_revealed):
## an un-scanned enemy shows a flat "unknown" bar, never its real fraction.
func _ctb_hp_bar(combatant: Combatant, is_player: bool) -> Control:
	var bg := ColorRect.new()
	bg.name = "HPBarBg"
	bg.color = Color(0.15, 0.12, 0.2)
	bg.custom_minimum_size = Vector2(0, 4)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.name = "HPBarFill"
	var known: bool = is_player or _enemy_hp_revealed(combatant)
	if known and combatant.max_hp > 0:
		var ratio: float = clampf(float(combatant.current_hp) / float(combatant.max_hp), 0.0, 1.0)
		fill.color = Color(0.2, 0.8, 0.5) if ratio > 0.3 else Color(0.85, 0.25, 0.25)
		fill.anchor_right = ratio
	else:
		fill.color = Color(0.4, 0.4, 0.45)
		fill.anchor_right = 1.0
	fill.anchor_bottom = 1.0
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(fill)
	return bg


func _party_ap_suffix_bbcode(member: Combatant, ap_value: int, queued_count: int, queued_billable: int, committed_count: int, committed_billable: int, is_deferring: bool, with_statuses: bool = true) -> String:
	var suffix_text := ""
	if queued_count > 0:
		# Currently selecting with queue: "AP: +1→-2 [3]" — the arrow sits in the suffix so it does not pulse.
		## Full Bank: the fifth action is free, so the preview has to ASK what the turn costs
		## rather than subtract the count. This panel had the same arithmetic as the menu and
		## therefore told the same lie, for every party member rather than just the acting one.
		var billed = BattleManager.billed_ap(ap_value, queued_count, queued_billable)
		var new_ap = ap_value - billed
		var new_color = "yellow" if new_ap >= 0 else "orange"
		var bank_tag = (" [color=%s]★[/color]" % _ap_bbcode(BattleManager.FULL_BANK_AP)) if BattleManager.is_full_bank(ap_value, queued_count) else ""
		suffix_text = "[color=%s]→%+d[/color] [color=aqua][%d][/color]%s" % [new_color, new_ap, queued_count, bank_tag]
	elif is_deferring:
		# Deferring keeps +1 natural gain: "AP: +1 (+1)"
		suffix_text = " [color=cyan](+1)[/color]"
	elif committed_count > 0:
		# Already committed actions: "AP: +1 (-4)"
		suffix_text = " [color=gray](-%d)[/color]" % BattleManager.billed_ap(ap_value, committed_count, committed_billable)
	if with_statuses and member.status_effects.size() > 0:
		suffix_text += " ["
		for si in range(member.status_effects.size()):
			if si > 0:
				suffix_text += ", "
			suffix_text += _status_label(member, member.status_effects[si])
		suffix_text += "]"
	return suffix_text


func _reduce_party_ap_flashes() -> bool:
	return GameState != null and ("reduce_flashes" in GameState) and bool(GameState.reduce_flashes)


## Integer outline width on the AP value, ramping toward the cap. 0 / debt stay unoutlined.
func _party_ap_outline_size(ap: int) -> int:
	if ap <= 0:
		return 0
	if ap >= BattleManager.FULL_BANK_AP:
		return 2
	return 1 if ap <= 2 else 2


func _apply_party_ap_intensity(ap_label: Control, ap: int, alive: bool) -> void:
	if not alive or ap <= 0:
		ap_label.remove_theme_constant_override("outline_size")
		ap_label.remove_theme_color_override("font_outline_color")
		return
	var t: float = minf(1.0, float(ap) / float(BattleManager.FULL_BANK_AP))
	var outline: Color = PARTY_AP_LIME.lerp(PARTY_AP_GOLD, t)
	outline.a = 0.30 + 0.55 * t
	if ap >= BattleManager.FULL_BANK_AP:
		outline = PARTY_AP_GOLD
		outline.a = 0.90
	ap_label.add_theme_constant_override("outline_size", _party_ap_outline_size(ap))
	ap_label.add_theme_color_override("font_outline_color", outline)


func _sync_party_ap_fx(ap_label: Node, ap: int, alive: bool) -> void:
	if ap_label == null or not (ap_label is Control):
		return
	var label := ap_label as Control
	_apply_party_ap_intensity(label, ap, alive)
	var should_pulse: bool = alive and ap >= BattleManager.FULL_BANK_AP and not _reduce_party_ap_flashes()
	if should_pulse:
		if not party_ap_pulse_active(label) and not _party_ap_flash_active(label):
			_start_party_ap_pulse(label)
	else:
		_stop_party_ap_pulse(label, true)


func _party_ap_flash_active(ap_label: Node) -> bool:
	if ap_label == null or not ap_label.has_meta(_AP_FLASH_META):
		return false
	var tween = ap_label.get_meta(_AP_FLASH_META)
	return tween is Tween and tween.is_valid() and tween.is_running()


func _start_party_ap_pulse(ap_label: Control) -> void:
	_stop_party_ap_pulse(ap_label, false)
	# Brightness only — a looping non-integer scale would blur Cowir Pixel 5x7.
	var half: float = 0.5 / PARTY_AP_PULSE_HZ
	var hot := Color(1.45, 1.28, 0.70)
	var tween: Tween
	if ap_label.is_inside_tree():
		tween = ap_label.create_tween()
	elif _scene and is_instance_valid(_scene) and _scene.is_inside_tree():
		tween = _scene.create_tween()
	else:
		return
	tween.set_loops()
	tween.tween_property(ap_label, "modulate", hot, half).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(ap_label, "modulate", Color.WHITE, half).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ap_label.set_meta(_AP_PULSE_META, tween)


func _stop_party_ap_pulse(ap_label: Control, reset_modulate: bool) -> void:
	if ap_label.has_meta(_AP_PULSE_META):
		var tween = ap_label.get_meta(_AP_PULSE_META)
		if tween is Tween and tween.is_valid():
			tween.kill()
		ap_label.remove_meta(_AP_PULSE_META)
	if reset_modulate and not _party_ap_flash_active(ap_label):
		ap_label.modulate = Color.WHITE


## Round-boundary AP emphasis (struktured 2026-07-16, Bravely Default ref): flash every living member's AP label gold so the +1 grant registers.
## v2 same day: "the player AP bars should flash too" — the 0.6s tint read as invisible in play; scale pop + hot gold, unmissable at 1x.
func flash_ap_labels() -> void:
	for box in _party_status_boxes:
		if not is_instance_valid(box):
			continue
		var ap_label = party_ap_label(box)
		if ap_label == null:
			continue
		_stop_party_ap_pulse(ap_label, false)
		ap_label.pivot_offset = ap_label.size / 2.0
		ap_label.modulate = Color(2.2, 1.9, 0.45)
		ap_label.scale = Vector2(1.3, 1.3)
		var t = _scene.create_tween()
		t.tween_property(ap_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(ap_label, "modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ap_label.set_meta(_AP_FLASH_META, t)
		# A member already at full bank should resume pulsing once the grant flash settles.
		var label_ref = ap_label
		t.finished.connect(func() -> void:
			if not is_instance_valid(label_ref):
				return
			if label_ref.has_meta(_AP_FLASH_META):
				label_ref.remove_meta(_AP_FLASH_META)
			if party_ap_pulse_active(label_ref):
				return
			# Resume only when the label is still a maxed, living readout (gold cap color is the tell).
			# The next update_character_status will also sync; this covers the gap until then.
			if label_ref is Control and _label_wants_full_bank_pulse(label_ref):
				_start_party_ap_pulse(label_ref)
		)


func _label_wants_full_bank_pulse(ap_label: Control) -> bool:
	if _reduce_party_ap_flashes():
		return false
	# The value text itself carries the current AP; parse the cap rather than store a shadow copy.
	var raw: String = str(ap_label.get("text"))
	return raw.contains("AP: +%d" % BattleManager.FULL_BANK_AP) or raw.contains("AP: +%d" % Combatant.AP_CEILING)


## A party bar that reads as a bar: a dark track and a coloured fill (the default theme drew both grey,
## so a full bar looked empty), clipped so its number can never spill onto the next bar.
func _style_party_bar(bar: ProgressBar, fill_color: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.06, 0.1, 0.85)
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.clip_contents = true


func _outline_bar_label(label: Label) -> void:
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	label.add_theme_constant_override("outline_size", 4)
	## Centred on the bar, growing both ways. Anchored full-rect, the fallback chain's ~2x line box
	## grew DOWN from the bar's top, so the HP number sat on the seam with the MP bar and the MP number
	## below its own; the digits themselves fit the ruled 16/12 bars (15/13 px, the readability ruling).
	label.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
