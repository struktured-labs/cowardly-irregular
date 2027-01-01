extends Control
class_name StatusMenu

## Status Menu - Detailed character information display
## Shows full stats, equipment, status effects, injuries

signal closed()

## Character reference
var character: Combatant = null
## The party L/R cycle through (setup's second argument); [] = no cycling.
var party: Array = []
## Release-edge gate for L/R, EquipmentMenu's shape: an L2/R2 ramp is a burst of pressed events.
var _shoulder_held: bool = false

## Style
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
const STAT_COLOR = Color(0.8, 0.9, 1.0)
const HP_COLOR = Color(0.4, 0.9, 0.4)
const MP_COLOR = Color(0.4, 0.8, 1.0)
const BONUS_COLOR = Color(0.5, 1.0, 0.5)
const PENALTY_COLOR = Color(1.0, 0.5, 0.5)
const WEAPON_COLOR = Color(1.0, 0.6, 0.3)
const ARMOR_COLOR = Color(0.5, 0.7, 1.0)
const ACCESSORY_COLOR = Color(0.9, 0.5, 0.9)
const STATUS_BAD_COLOR = Color(0.8, 0.3, 0.8)
const INJURY_COLOR = Color(0.8, 0.2, 0.2)


func _ready() -> void:
	call_deferred("_build_ui")


func setup(target: Combatant, game_party: Array = []) -> void:
	"""Initialize with character data"""
	character = target
	party = game_party
	call_deferred("_build_ui")


func _build_ui() -> void:
	"""Build the menu UI"""
	PadCaptionRefresh.watch(self, _build_ui)  # footer names the pad; rebuild when it comes, goes or is rebound
	for child in get_children():
		remove_child(child)
		child.queue_free()

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Mouse: right-click to close
	MenuMouseHelper.add_right_click_cancel(bg, _close_menu)

	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x == 0:
		viewport_size = Vector2(640, 480)

	var footer = Label.new()
	footer.name = "ScreenFooter"
	footer.text = "%s/RClick: Back" % InputProfileManager.hint_for_action("ui_cancel") + ("  %s/%s: Member" % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")] if party.size() > 1 else "")
	footer.text = KeyLabel.on_tv(footer.text)
	if KeyLabel.remote_only() and party.size() > 1:
		footer.text += "  ←→: Member"
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	add_child(footer)
	var footer_rect := MenuChrome.place_footer(footer, viewport_size, 16.0)

	# Header is parented before its labels exist so TextScale measures the live font.
	var header_panel = _create_header_panel(Vector2(viewport_size.x - 32, 80), Vector2(16, 16))

	var body_top: float = header_panel.position.y + header_panel.size.y + 8.0
	var body_h := maxf(40.0, footer_rect.position.y - 8.0 - body_top)
	var body_w: float = viewport_size.x * 0.5 - 24.0

	# Stats panel (left)
	var stats_panel = _create_stats_panel(Vector2(body_w, body_h))
	stats_panel.position = Vector2(16, body_top)
	add_child(stats_panel)

	# Equipment & Status panel (right)
	var equip_panel = _create_equipment_status_panel(Vector2(body_w, body_h))
	equip_panel.position = Vector2(viewport_size.x * 0.5 + 8, body_top)
	add_child(equip_panel)
	move_child(footer, get_child_count() - 1)


func _create_header_panel(panel_size: Vector2, at: Vector2) -> Control:
	"""Create the character header panel"""
	var panel = Control.new()
	panel.size = panel_size
	panel.position = at
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	if not character:
		_create_border(panel, panel.size)
		return panel

	# Character name
	var name_label = Label.new()
	name_label.name = "ScreenTitle"
	name_label.text = character.combatant_name
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(20))
	name_label.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(name_label)

	# EXP sits on the name row. A fixed x used to land it on the enlarged name.
	var exp_label = Label.new()
	exp_label.name = "ScreenCounter"
	exp_label.text = _exp_display(character.job_level, character.job_exp)
	exp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	exp_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	exp_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(exp_label)
	var row_bottom := MenuChrome.place_header(name_label, exp_label, panel.size.x, 8.0, false, 16.0)

	# Job and level
	var job_name = character.job_display_name("Fighter") if character.job else "Fighter"
	var job_label = Label.new()
	job_label.text = "%s  Lv %d" % [job_name, character.job_level]
	job_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	job_label.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(job_label)
	var job_sz := MenuChrome.lock(job_label)
	job_label.position = Vector2(16, row_bottom + 4.0)

	var bars_y: float = job_label.position.y + job_sz.y + 8.0

	# HP Bar
	var hp_bar_bg = ColorRect.new()
	hp_bar_bg.color = Color(0.2, 0.2, 0.2)
	hp_bar_bg.position = Vector2(16, bars_y)
	hp_bar_bg.size = Vector2(200, 12)
	panel.add_child(hp_bar_bg)

	var hp_pct = float(character.current_hp) / max(1, character.max_hp)
	var hp_bar = ColorRect.new()
	# Tick 229: HP bar fill color via AccessibilityPalette — color-blind mode swaps green/red to cyan/magenta.
	hp_bar.color = AccessibilityPalette.hp_high() if hp_pct > 0.3 else AccessibilityPalette.hp_low()
	hp_bar.position = Vector2(16, bars_y)
	hp_bar.size = Vector2(200 * hp_pct, 12)
	panel.add_child(hp_bar)

	var hp_text = Label.new()
	hp_text.text = "HP: %d / %d" % [character.current_hp, character.max_hp]
	hp_text.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hp_text.add_theme_color_override("font_color", HP_COLOR)
	panel.add_child(hp_text)
	var hp_sz := MenuChrome.lock(hp_text)
	hp_text.position = Vector2(224, bars_y)

	# MP Bar
	var mp_bar_bg = ColorRect.new()
	mp_bar_bg.color = Color(0.2, 0.2, 0.2)
	mp_bar_bg.position = Vector2(224 + hp_sz.x + 16, bars_y)
	mp_bar_bg.size = Vector2(150, 12)
	panel.add_child(mp_bar_bg)

	var mp_pct = float(character.current_mp) / max(1, character.max_mp)
	var mp_bar = ColorRect.new()
	mp_bar.color = MP_COLOR
	mp_bar.position = mp_bar_bg.position
	mp_bar.size = Vector2(150 * mp_pct, 12)
	panel.add_child(mp_bar)

	var mp_text = Label.new()
	mp_text.text = "MP: %d / %d" % [character.current_mp, character.max_mp]
	mp_text.add_theme_font_size_override("font_size", TextScale.scaled(14))
	mp_text.add_theme_color_override("font_color", MP_COLOR)
	panel.add_child(mp_text)
	var mp_sz := MenuChrome.lock(mp_text)
	mp_text.position = Vector2(mp_bar_bg.position.x + 158, bars_y)

	panel.size.y = maxf(panel_size.y, bars_y + maxf(12.0, maxf(hp_sz.y, mp_sz.y)) + 12.0)
	_create_border(panel, panel.size)

	return panel


func _create_stats_panel(panel_size: Vector2) -> Control:
	"""Create the detailed stats panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	_create_border(panel, panel_size)

	# Title
	var title = Label.new()
	title.text = "STATS"
	title.position = Vector2(8, 4)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)

	if not character:
		return panel

	var y_offset = 4 + row_pitch(28)
	var row_height = row_pitch(28)

	# Core stats with breakdown. Magic Defense is the magical-hit divisor; equipment and job screens already print it.
	# The breakdown is (without gear +gear). base_* are placeholder defaults that recalculate_stats replaces with the job's
	# own values, so "(10 +404)" put the whole job into the bonus and "(50 -16)" invented an MP penalty.
	var gear: Dictionary = EquipmentSystem.get_applied_equipment_mods(character) if EquipmentSystem else {}
	var stats = []
	for row_spec in [["Attack", "attack"], ["Defense", "defense"], ["Magic", "magic"], ["Magic Defense", "magic_defense"],
			["Speed", "speed"], ["Max HP", "max_hp"], ["Max MP", "max_mp"]]:
		var current: int = int(character.get(row_spec[1]))
		stats.append({"name": row_spec[0], "current": current, "base": current - int(gear.get(row_spec[1], 0))})

	# "Magic Defense" is wider than Attack/Defense. The number used to sit at x=100, which is where that label ends.
	var name_size := TextScale.scaled(14)
	var font := ThemeDB.fallback_font
	var widest_name := 0.0
	for stat in stats:
		widest_name = maxf(widest_name, font.get_string_size(str(stat["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x)
	var value_x := maxf(100.0, 16.0 + widest_name + 12.0)
	var widest_value := 0.0
	for stat in stats:
		widest_value = maxf(widest_value, font.get_string_size(str(stat["current"]), HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x)
	var breakdown_x := value_x + maxf(48.0, widest_value + 12.0)

	for stat in stats:
		var stat_row = _create_stat_row(stat, y_offset, value_x, breakdown_x)
		panel.add_child(stat_row)
		y_offset += row_height

	# Divider
	y_offset += 8
	var divider = ColorRect.new()
	divider.color = BORDER_SHADOW
	divider.position = Vector2(8, y_offset)
	divider.size = Vector2(panel_size.x - 16, 1)
	panel.add_child(divider)
	y_offset += 12

	# Secondary stats
	var secondary_title = Label.new()
	secondary_title.text = "Combat Stats"
	secondary_title.position = Vector2(8, y_offset)
	secondary_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	secondary_title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(secondary_title)
	y_offset += row_pitch(18)

	# Combat reads the full chance. These lines used to print only the passive bonus, and "%.0f" rounded 1.25 and 0.6 both to 1.
	var passive_mods = PassiveSystem.get_passive_mods(character)

	var secondary_stats = [
		{"name": "Crit Chance", "value": format_percent(_standing_crit_chance())},
		{"name": "Evasion", "value": format_percent(_standing_evasion_chance(passive_mods))},
		{"name": "Attack Mult", "value": format_multiplier(float(passive_mods.get("attack_multiplier", 1.0)))},
		{"name": "Magic Mult", "value": format_multiplier(float(passive_mods.get("magic_multiplier", 1.0)))},
		{"name": "Defense Mult", "value": format_multiplier(float(passive_mods.get("defense_multiplier", 1.0)))},
	]

	# Large text runs five rows into the footer: they share the width in pairs then.
	var paired: bool = y_offset + row_pitch(16) * secondary_stats.size() > panel_size.y
	for i in secondary_stats.size():
		var sec_stat: Dictionary = secondary_stats[i]
		var second_of_pair: bool = paired and i % 2 == 1
		var sec_label = Label.new()
		sec_label.text = "%s: %s" % [sec_stat["name"], sec_stat["value"]]
		sec_label.position = Vector2(panel_size.x * 0.5 if second_of_pair else 16.0, y_offset)
		sec_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		sec_label.add_theme_color_override("font_color", STAT_COLOR)
		panel.add_child(sec_label)
		if not paired or second_of_pair:
			y_offset += row_pitch(16)

	return panel


func _create_stat_row(stat: Dictionary, y_pos: int, value_x: float = 100.0, breakdown_x: float = 140.0) -> Control:
	"""Create a stat row with base + bonus breakdown"""
	var row = Control.new()

	# Stat name
	var name_label = Label.new()
	name_label.text = stat["name"]
	name_label.position = Vector2(16, y_pos)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	name_label.add_theme_color_override("font_color", STAT_COLOR)
	row.add_child(name_label)

	# Current value
	var value_label = Label.new()
	value_label.text = str(stat["current"])
	value_label.position = Vector2(value_x, y_pos)
	value_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	value_label.add_theme_color_override("font_color", TEXT_COLOR)
	row.add_child(value_label)

	# Breakdown (without gear + gear)
	var diff = stat["current"] - stat["base"]
	if diff != 0:
		var breakdown_label = Label.new()
		breakdown_label.text = "(%d %s%d)" % [stat["base"], "+" if diff > 0 else "", diff]
		breakdown_label.position = Vector2(breakdown_x, y_pos)
		breakdown_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		# Tick 236: AccessibilityPalette so bonus/penalty colors swap to cyan/magenta in color-blind mode.
		breakdown_label.add_theme_color_override("font_color", AccessibilityPalette.bonus() if diff > 0 else AccessibilityPalette.penalty())
		row.add_child(breakdown_label)

	return row


func _create_equipment_status_panel(panel_size: Vector2) -> Control:
	"""Create the equipment and status effects panel"""
	var panel = Control.new()
	panel.size = panel_size

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	_create_border(panel, panel_size)

	if not character:
		return panel

	var y_offset = 8

	# Equipment section
	var equip_title = Label.new()
	equip_title.text = "EQUIPMENT"
	equip_title.position = Vector2(8, y_offset)
	equip_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	equip_title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(equip_title)
	y_offset += row_pitch(24)

	# Weapon
	var weapon_name = "(none)"
	if not character.equipped_weapon.is_empty():
		var weapon_data = EquipmentSystem.get_weapon(character.equipped_weapon)
		weapon_name = weapon_data.get("name", character.equipped_weapon)

	var weapon_row = _create_equip_row("Weapon", weapon_name, WEAPON_COLOR, y_offset)
	panel.add_child(weapon_row)
	y_offset += row_pitch(20)

	# Armor
	var armor_name = "(none)"
	if not character.equipped_armor.is_empty():
		var armor_data = EquipmentSystem.get_armor(character.equipped_armor)
		armor_name = armor_data.get("name", character.equipped_armor)

	var armor_row = _create_equip_row("Armor", armor_name, ARMOR_COLOR, y_offset)
	panel.add_child(armor_row)
	y_offset += row_pitch(20)

	# Accessory
	var acc_name = "(none)"
	if not character.equipped_accessory.is_empty():
		var acc_data = EquipmentSystem.get_accessory(character.equipped_accessory)
		acc_name = acc_data.get("name", character.equipped_accessory)

	var acc_row = _create_equip_row("Accessory", acc_name, ACCESSORY_COLOR, y_offset)
	panel.add_child(acc_row)
	y_offset += row_pitch(20) + 12

	# Divider
	var divider = ColorRect.new()
	divider.color = BORDER_SHADOW
	divider.position = Vector2(8, y_offset)
	divider.size = Vector2(panel_size.x - 16, 1)
	panel.add_child(divider)
	y_offset += 12

	# Passives section
	var passive_title = Label.new()
	passive_title.text = "PASSIVES (%d/%d)" % [character.equipped_passives.size(), character.max_passive_slots]
	passive_title.position = Vector2(8, y_offset)
	passive_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	passive_title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(passive_title)
	y_offset += row_pitch(18)

	if character.equipped_passives.is_empty():
		var none_label = Label.new()
		none_label.text = "(none equipped)"
		none_label.position = Vector2(16, y_offset)
		none_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		none_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(none_label)
		y_offset += row_pitch(16)
	else:
		for passive_id in character.equipped_passives:
			var passive_data = PassiveSystem.get_passive(passive_id)
			var passive_label = Label.new()
			## Tick 185: prettify raw-id fallback (snake_case → Title
			## Case). Same treatment as the MenuScene passive
			## display sites and tick 141's JobMenu.
			passive_label.text = "- %s" % passive_data.get("name", passive_id.replace("_", " ").capitalize())
			passive_label.position = Vector2(16, y_offset)
			passive_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			# Tick 236: AccessibilityPalette.
			passive_label.add_theme_color_override("font_color", AccessibilityPalette.bonus())
			panel.add_child(passive_label)
			y_offset += row_pitch(14)

	y_offset += 8

	# Status Effects section
	var status_title = Label.new()
	status_title.text = "STATUS EFFECTS"
	status_title.position = Vector2(8, y_offset)
	status_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	status_title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(status_title)
	y_offset += row_pitch(18)

	# KO is is_alive, not a status id, so a corpse with an empty list used to read "(none)".
	var showed_status := false
	if not character.is_alive:
		var ko_label := Label.new()
		ko_label.text = "- KO"
		ko_label.position = Vector2(16, y_offset)
		ko_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		ko_label.add_theme_color_override("font_color", STATUS_BAD_COLOR)
		panel.add_child(ko_label)
		y_offset += row_pitch(14)
		showed_status = true
	for status in character.status_effects:
		var status_label = Label.new()
		# Tick 215: shared StatusNames util — single source of truth across 4 sites + override hook for future custom phrasing.
		status_label.text = "- %s" % StatusNames.display(status)
		status_label.position = Vector2(16, y_offset)
		status_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		status_label.add_theme_color_override("font_color", STATUS_BAD_COLOR)
		panel.add_child(status_label)
		y_offset += row_pitch(14)
		showed_status = true
	if not showed_status:
		var none_label = Label.new()
		none_label.text = "(none)"
		none_label.position = Vector2(16, y_offset)
		none_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
		none_label.add_theme_color_override("font_color", DISABLED_COLOR)
		panel.add_child(none_label)
		y_offset += row_pitch(16)

	y_offset += 8

	# Permanent Injuries section
	if not character.permanent_injuries.is_empty():
		var injury_title = Label.new()
		injury_title.text = "PERMANENT INJURIES"
		injury_title.position = Vector2(8, y_offset)
		injury_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
		# Tick 236: AccessibilityPalette injury color.
		injury_title.add_theme_color_override("font_color", AccessibilityPalette.injury())
		panel.add_child(injury_title)
		y_offset += row_pitch(18)

		for injury in character.permanent_injuries:
			var injury_label = Label.new()
			injury_label.text = _format_injury(injury)
			injury_label.position = Vector2(16, y_offset)
			injury_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			injury_label.add_theme_color_override("font_color", AccessibilityPalette.injury())
			panel.add_child(injury_label)
			y_offset += row_pitch(14)

	return panel


## "- Fractured ribs (Max HP -8)" — injuries carry authored flavor
## (BattleManager.INJURY_TYPES descriptions); rendering the raw stat
## key ("Max_hp: -8") threw that away and read like debug output.
static func _format_injury(injury: Dictionary) -> String:
	var stat_names := {"max_hp": "Max HP", "max_mp": "Max MP"}
	var stat_key: String = str(injury.get("stat", "unknown"))
	var stat_pretty: String = stat_names.get(stat_key, stat_key.capitalize())
	var penalty: int = int(injury.get("penalty", 0))
	var desc: String = str(injury.get("description", ""))
	if desc == "":
		return "- %s -%d" % [stat_pretty, penalty]
	return "- %s (%s -%d)" % [desc, stat_pretty, penalty]


## EXP readout showing progress to the next level. The gain_job_exp threshold is
## job_level*100 and job_exp resets each level, so "150 / 300" reads as progress,
## not a bare running total. Level 99 is the cap — show MAX instead of a target.
static func _exp_display(job_level: int, job_exp: int) -> String:
	if job_level >= 99:
		return "EXP: MAX"
	return "EXP: %d / %d" % [job_exp, job_level * 100]


## 1.0 stays "1x". 1.2 stays "1.2x". 1.25 stays "1.25x". "%.0f" turned every one of those into a different number.
static func format_multiplier(value: float) -> String:
	var hundredths := snappedf(value, 0.01)
	if is_equal_approx(hundredths, roundf(hundredths)):
		return "%dx" % int(roundf(hundredths))
	if is_equal_approx(hundredths * 10.0, roundf(hundredths * 10.0)):
		return "%.1fx" % hundredths
	return "%.2fx" % hundredths


static func format_percent(chance: float) -> String:
	return "%d%%" % int(roundf(clampf(chance, 0.0, 1.0) * 100.0))


## BattleManager._calculate_crit_chance: 5% base + 1% per speed + passive + gear critical_bonus, capped.
func _standing_crit_chance() -> float:
	if character == null or BattleManager == null or not BattleManager.has_method("_calculate_crit_chance"):
		return 0.0
	return float(BattleManager._calculate_crit_chance(character))


## Passive dodge, then equipment dodge — two rolls in _target_dodges_physical, so the chance of either is p + (1-p)*e.
func _standing_evasion_chance(passive_mods: Dictionary) -> float:
	var passive := clampf(float(passive_mods.get("evasion", 0.0)), 0.0, 0.50)
	var equip := 0.0
	if character != null and BattleManager != null and BattleManager.has_method("_sum_equipment_special_effect"):
		equip = clampf(float(BattleManager._sum_equipment_special_effect(character, "evasion_bonus")), 0.0, 0.50)
	return passive + (1.0 - passive) * equip


## A row steps by at least the line the font draws; the authored 14 and 16 px rows sat on each other at the default size.
static func row_pitch(authored: float) -> float:
	return maxf(authored, ceilf(UiFont.display().get_height(TextScale.scaled(14))))


## Item names start past the widest slot name; the authored x=80 is inside "Accessory:".
static func equip_name_x() -> float:
	var widest := UiFont.display().get_string_size("Accessory:", HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(14)).x
	return maxf(80.0, 16.0 + widest + 8.0)


func _create_equip_row(slot_name: String, item_name: String, color: Color, y_pos: int) -> Control:
	"""Create an equipment display row"""
	var row = Control.new()

	var slot_label = Label.new()
	slot_label.text = "%s:" % slot_name
	slot_label.position = Vector2(16, y_pos)
	slot_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	slot_label.add_theme_color_override("font_color", DISABLED_COLOR)
	row.add_child(slot_label)

	var item_label = Label.new()
	item_label.text = item_name
	item_label.position = Vector2(equip_name_x(), y_pos)
	item_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	item_label.add_theme_color_override("font_color", color if item_name != "(none)" else DISABLED_COLOR)
	row.add_child(item_label)

	return row


func _create_border(parent: Control, panel_size: Vector2) -> void:
	"""Add beveled retro border"""
	RetroPanel.add_border(parent, panel_size, BORDER_LIGHT, BORDER_SHADOW)


func _input(event: InputEvent) -> void:
	"""Handle menu input"""
	if not visible:
		return

	if event.is_action_pressed("ui_cancel"):
		_close_menu()
		get_viewport().set_input_as_handled()
	elif KeyLabel.remote_step(event) != 0:
		_cycle_character(KeyLabel.remote_step(event))
		get_viewport().set_input_as_handled()
	# L/R = previous/next member, as on every overworld-menu screen.
	elif event.is_action_pressed("battle_defer") and not event.is_echo():
		if not _shoulder_held:
			_shoulder_held = true
			_cycle_character(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("battle_advance") and not event.is_echo():
		if not _shoulder_held:
			_shoulder_held = true
			_cycle_character(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_released("battle_defer") or event.is_action_released("battle_advance"):
		_shoulder_held = false


func _process(_delta: float) -> void:
	if _shoulder_held and not Input.is_action_pressed("battle_defer") and not Input.is_action_pressed("battle_advance"):
		_shoulder_held = false


func _cycle_character(dir: int) -> void:
	if party.size() < 2:
		return
	var idx: int = party.find(character)
	if idx == -1:
		return
	character = party[wrapi(idx + dir, 0, party.size())]
	_build_ui()
	SoundManager.play_ui("menu_move")


func _close_menu() -> void:
	"""Close the status menu"""
	SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()
