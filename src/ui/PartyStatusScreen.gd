extends Control
class_name PartyStatusScreen

## FF-style full-party status screen showing all members with
## portrait, job, level, HP/MP, equipment, abilities, passives.
## Arrow keys / D-pad move across the member cards; L/R cycle the member (wrapping), as on every
## overworld-menu screen. Confirm makes the focused member the overworld leader. B/Esc closes.

signal closed()
## Confirm on a card: OverworldMenu makes that index the overworld leader (L/R used to, from its main screen).
signal leader_chosen(index: int)

const BG_COLOR := Color(0.04, 0.05, 0.08, 0.96)
const CARD_COLOR := Color(0.10, 0.10, 0.14)
const CARD_FOCUS := Color(0.16, 0.18, 0.26)
const BORDER_LIGHT := RetroPanel.BORDER_LIGHT
const BORDER_SHADOW := RetroPanel.BORDER_SHADOW
const TEXT := Color(1.0, 1.0, 1.0)
const MUTED := Color(0.55, 0.6, 0.7)
const LABEL := Color(0.7, 0.85, 1.0)
const HP_COLOR := Color(0.4, 0.9, 0.4)
const MP_COLOR := Color(0.4, 0.8, 1.0)
const EXP_COLOR := Color(0.95, 0.85, 0.45)
const WEAPON_COLOR := Color(1.0, 0.75, 0.35)
const ARMOR_COLOR := Color(0.55, 0.75, 1.0)
const ACCESSORY_COLOR := Color(0.9, 0.6, 0.95)
const AUTO_BADGE_BG := Color(0.20, 0.22, 0.28, 0.95)
const AUTO_BADGE_TEXT := Color(0.78, 0.80, 0.86)

var party: Array = []
var focused_index: int = 0
var _cards: Array = []
var _detail_panel: Control = null
## Index of the overworld leader, for the card star; -1 = unknown (standalone/tests).
var leader_index: int = -1
## The leader star at the body size (the overworld card's 14): 10 drew the 1x step, a 7 px speck at 100%.
static func leader_star_px() -> int:
	return maxi(14, UiFont.body_px())


## The screen's text size: 14 or the face's body step, so a row never draws the 1x step (at nominal 10, 14 drew 1x).
static func row_px() -> int:
	return maxi(14, UiFont.body_px())


## The 100% layout stretched by the drawn line height: at 200% the rows draw a step taller and overlapped.
static func line_stretch() -> float:
	var f: Font = UiFont.body()
	if f == null or f.get_height(row_px()) <= 0.0:
		return 1.0
	return maxf(1.0, f.get_height(TextScale.scaled(row_px())) / f.get_height(row_px()))


## Release-edge gate for L/R, EquipmentMenu's shape: an L2/R2 ramp is a burst of pressed events.
var _shoulder_held: bool = false


func setup(game_party: Array, leader: int = -1) -> void:
	party = game_party
	leader_index = leader
	focused_index = clampi(focused_index, 0, max(0, party.size() - 1))
	call_deferred("_build_ui")


func _ready() -> void:
	call_deferred("_build_ui")
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.15).set_ease(Tween.EASE_OUT)


func _build_ui() -> void:
	PadCaptionRefresh.watch(self, _build_ui)  # footer names the pad; rebuild when it comes, goes or is rebound
	for child in get_children():
		child.queue_free()
	_cards.clear()
	_detail_panel = null

	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)
	MenuMouseHelper.add_right_click_cancel(bg, _close)

	var vp := get_viewport_rect().size
	if vp.x <= 0:
		vp = Vector2(1280, 720)

	var title := Label.new()
	title.name = "ScreenTitle"
	title.text = "PARTY STATUS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", TextScale.scaled(20))
	title.add_theme_color_override("font_color", TEXT)
	add_child(title)

	# Gold counter, right-justified next to the title bar. Pulled live from
	# GameState.party_gold so it always reflects current state — useful when
	# the player is checking before a shop trip or after a battle. JRPG-
	# standard placement (FF-style). Guards GameState presence so unit tests
	# that boot without the autoload graph still render the rest of the
	# screen cleanly.
	var gold_amount: int = 0
	if GameState and "party_gold" in GameState:
		gold_amount = int(GameState.party_gold)
	var gold_label := Label.new()
	gold_label.name = "GoldLabel"
	gold_label.text = "Gold: %d G" % gold_amount
	gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	gold_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	add_child(gold_label)
	var header_bottom := MenuChrome.place_header(title, gold_label, vp.x, 14.0, true, 24.0)

	var footer := Label.new()
	footer.name = "ScreenFooter"
	# "B" named index 1, which on an Xbox pad is ui_accept — Back was telling players to Confirm.
	footer.text = "←→/%s/%s: Switch member  %s: Make Leader  %s: Back" % [
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"),
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel")]
	if KeyLabel.remote_only():
		footer.text = "←→: Switch member  %s: Make Leader  %s: Back" % [KeyLabel.first_key("ui_accept", "OK"), KeyLabel.first_key("ui_cancel", "Back")]
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	footer.add_theme_color_override("font_color", MUTED)
	add_child(footer)
	var footer_rect := MenuChrome.place_footer(footer, vp, 16.0)

	# Layout: party cards on top (one per member), detail panel below.
	# Width divides evenly across party.size() with an 8px gutter between
	# each card. Was hardcoded to /4.0 — 5-PC builds overflowed the right
	# edge of the viewport and Bard's card was clipped off-screen.
	var card_count: int = max(1, party.size())
	var total_gutter: float = float(card_count - 1) * 8.0
	var card_w := (vp.x - 48.0 - total_gutter) / float(card_count)
	var card_h := 184.0 * line_stretch()  # 184 at 100% fits the EXP bar between MP and stats.
	var card_y := header_bottom + 12.0

	for i in party.size():
		var member = party[i]
		var card := _build_card(member, card_w, card_h, i)
		card.position = Vector2(24 + i * (card_w + 8), card_y)
		add_child(card)
		_cards.append(card)

	# Detail panel below
	_detail_panel = Control.new()
	var detail_y := card_y + card_h + 12.0
	_detail_panel.position = Vector2(24, detail_y)
	_detail_panel.size = Vector2(vp.x - 48, maxf(40.0, footer_rect.position.y - 8.0 - detail_y))
	add_child(_detail_panel)
	_rebuild_detail()
	move_child(footer, get_child_count() - 1)

	_update_focus()


func _build_card(member, w: float, h: float, index: int) -> Control:
	var k := line_stretch()
	var card := Control.new()
	card.size = Vector2(w, h)
	card.mouse_filter = MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card_click.bind(index))
	card.mouse_entered.connect(_on_card_hover.bind(index))

	var bg := ColorRect.new()
	bg.color = CARD_COLOR
	bg.name = "CardBG"
	bg.set_anchors_preset(PRESET_FULL_RECT)
	card.add_child(bg)
	RetroPanel.add_border(card, card.size, BORDER_LIGHT, BORDER_SHADOW)

	# Name
	var name_label := Label.new()
	name_label.text = str(member.combatant_name if "combatant_name" in member else "???")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.position = Vector2(0, 6 * k)
	name_label.size = Vector2(w, 18 * k)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	name_label.add_theme_color_override("font_color", TEXT)
	card.add_child(name_label)

	# Job + Level
	var job_name := _job_label(member)
	var lvl := _get_level(member)
	var sub := Label.new()
	sub.text = "%s  Lv %d" % [job_name, lvl]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 26 * k)
	sub.size = Vector2(w, 16 * k)
	sub.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	sub.add_theme_color_override("font_color", LABEL)
	card.add_child(sub)

	# HP bar
	var hp_cur: int = int(member.current_hp) if "current_hp" in member else 0
	var hp_max: int = int(member.max_hp) if "max_hp" in member else 1
	var mp_cur: int = int(member.current_mp) if "current_mp" in member else 0
	var mp_max: int = int(member.max_mp) if "max_mp" in member else 0
	var hp_caption := "— KO —" if ("is_alive" in member and not bool(member.is_alive)) else ""
	_add_bar(card, 12, 54 * k, w - 24, 10, hp_cur, hp_max, HP_COLOR, "HP", hp_caption)
	_add_bar(card, 12, 78 * k, w - 24, 10, mp_cur, mp_max, MP_COLOR, "MP")

	# EXP bar — Combatant.gain_job_exp formula tops out at `job_level * 100`
	# per level, so that's our denominator. Cap level at 99 (same ceiling
	# Combatant enforces) before rendering to avoid a divide-by-zero edge
	# if anything ever sets level=0.
	var exp_cur: int = int(member.job_exp) if "job_exp" in member else 0
	var exp_lvl: int = lvl if lvl > 0 else 1
	var exp_max: int = exp_lvl * 100
	_add_bar(card, 12, 102 * k, w - 24, 10, exp_cur, exp_max, EXP_COLOR, "EXP")

	# Stats (compact). MDF shares the second line so a 5-member card stays inside 184px.
	var stats := Label.new()
	stats.text = "ATK %d  DEF %d\nMAG %d  MDF %d  SPD %d" % [
		int(member.attack) if "attack" in member else 0,
		int(member.defense) if "defense" in member else 0,
		int(member.magic) if "magic" in member else 0,
		int(member.magic_defense) if "magic_defense" in member else 0,
		int(member.speed) if "speed" in member else 0,
	]
	stats.position = Vector2(12, 124 * k)
	stats.size = Vector2(w - 24, 40 * k)
	stats.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	stats.add_theme_color_override("font_color", TEXT)
	card.add_child(stats)

	# Leader star, top-left — the same glyph the overworld menu's card uses.
	var star := Label.new()
	star.name = "LeaderStar"
	star.text = "★" if index == leader_index else ""
	star.position = Vector2(6, 4)
	star.add_theme_font_size_override("font_size", TextScale.scaled(leader_star_px()))
	star.add_theme_color_override("font_color", Color.YELLOW)
	card.add_child(star)

	# AUTO badge in card top-right — reflects spotlight engine's autobattle_locked.
	# Debug override (GameState.debug_all_pcs_unlocked) is honored at the UI gate
	# (mirroring BattleManager/BattleCommandMenu) so toggling debug at runtime
	# updates display without round-tripping through _reconcile_spotlight_locks.
	if _is_member_auto_locked(member):
		var badge_bg := ColorRect.new()
		badge_bg.name = "AutoBadgeBG"
		badge_bg.color = AUTO_BADGE_BG
		badge_bg.position = Vector2(w - 50, 4)
		badge_bg.size = Vector2(46, 14)
		card.add_child(badge_bg)
		var badge := Label.new()
		badge.name = "AutoBadge"
		badge.text = "AUTO"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.position = Vector2(w - 50, 4)
		badge.size = Vector2(46, 14)
		badge.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
		badge.add_theme_color_override("font_color", AUTO_BADGE_TEXT)
		card.add_child(badge)

	return card


func _is_member_auto_locked(member) -> bool:
	if member == null or not "autobattle_locked" in member:
		return false
	if not bool(member.autobattle_locked):
		return false
	if GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked:
		return false
	return true


func _add_bar(parent: Control, x: float, y: float, w: float, h: float, cur: int, max_v: int, color: Color, label: String, caption: String = "") -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.1)
	bg.position = Vector2(x, y)
	bg.size = Vector2(w, h)
	parent.add_child(bg)
	var fill := ColorRect.new()
	fill.color = color
	fill.position = Vector2(x, y)
	var pct: float = 0.0
	if max_v > 0:
		pct = clampf(float(cur) / float(max_v), 0.0, 1.0)
	fill.size = Vector2(w * pct, h)
	parent.add_child(fill)
	var txt := Label.new()
	txt.text = caption if caption != "" else "%s %d/%d" % [label, cur, max_v]
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	## Centred on its bar, as tall as the drawn line once the layout stretches; at 100% the old y-2 / h+4 box.
	var line_h: float = h + 4.0
	if line_stretch() > 1.0 and UiFont.body() != null:
		line_h = maxf(line_h, UiFont.body().get_height(TextScale.scaled(row_px())))
	txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt.position = Vector2(x, y + h * 0.5 - line_h * 0.5)
	txt.size = Vector2(w, line_h)
	txt.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	txt.add_theme_color_override("font_color", Color(0.85, 0.35, 0.35) if caption != "" else TEXT)
	parent.add_child(txt)


func _rebuild_detail() -> void:
	if _detail_panel == null:
		return
	for child in _detail_panel.get_children():
		child.queue_free()
	# Defense in depth — the _input nav guards already keep focused_index in
	# [0, party.size()), but a future input path or a setup() race could
	# leave it negative. Guard both directions so party[focused_index]
	# below can't blow up on `party[-1]`.
	if focused_index < 0 or focused_index >= party.size():
		return
	var member = party[focused_index]

	var bg := ColorRect.new()
	bg.color = CARD_COLOR
	bg.set_anchors_preset(PRESET_FULL_RECT)
	_detail_panel.add_child(bg)
	RetroPanel.add_border(_detail_panel, _detail_panel.size, BORDER_LIGHT, BORDER_SHADOW)

	var ailment := Label.new()
	ailment.name = "AilmentLine"
	var effects: Array = member.status_effects if "status_effects" in member else []
	ailment.text = StatusNames.list_line(effects)
	ailment.visible = ailment.text != ""
	var k := line_stretch()
	ailment.position = Vector2(16, maxf(8.0, _detail_panel.size.y - 22.0 * k))
	ailment.size = Vector2(maxf(32.0, _detail_panel.size.x - 32.0), 16 * k)
	ailment.clip_text = true
	ailment.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	ailment.add_theme_color_override("font_color", Color(0.85, 0.45, 0.9))
	_detail_panel.add_child(ailment)

	# Two columns: Equipment (left) | Abilities + Passives (right)
	var col_w := (_detail_panel.size.x - 48.0) / 2.0

	_build_equipment_column(member, 16, 12, col_w, _detail_panel.size.y - 24)
	_build_abilities_column(member, 32 + col_w, 12, col_w, _detail_panel.size.y - 24)


func _build_equipment_column(member, x: float, y: float, w: float, h: float) -> void:
	var section_title := Label.new()
	section_title.text = "EQUIPMENT"
	section_title.position = Vector2(x, y)
	section_title.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	section_title.add_theme_color_override("font_color", LABEL)
	_detail_panel.add_child(section_title)

	## ⛔ THE STRIDE IS WHAT THE ROW ACTUALLY USED, NOT A FIXED 44. A row draws its slot label
	## at y, the item name at y+18 and the description at y+36 (times line_stretch) — so a description that wraps to
	## two lines reaches y+56 and lands ON TOP of the next slot's label at y+44. Rendered with
	## The Returned Sword equipped, "Armor" and the description's second line are overprinted
	## into unreadable mush. 44 was only ever enough for a one-line description.
	var cy := y + 28.0 * line_stretch()
	cy += _add_equipment_row("Weapon", member.equipped_weapon if "equipped_weapon" in member else "", WEAPON_COLOR, x, cy, w)
	cy += _add_equipment_row("Armor", member.equipped_armor if "equipped_armor" in member else "", ARMOR_COLOR, x, cy, w)
	_add_equipment_row("Accessory", member.equipped_accessory if "equipped_accessory" in member else "", ACCESSORY_COLOR, x, cy, w)


## Returns the vertical space this row consumed, so the caller can place the next one below it.
func _add_equipment_row(slot_label: String, item_id: String, color: Color, x: float, y: float, w: float) -> float:
	var k := line_stretch()
	var slot := Label.new()
	slot.text = slot_label
	slot.position = Vector2(x, y)
	slot.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	slot.add_theme_color_override("font_color", MUTED)
	_detail_panel.add_child(slot)

	var item_name := "— None —"
	var item_desc := ""
	if item_id != "":
		var info := _resolve_equipment(item_id)
		# Tick 141/204: prettify fallback through _format_id so multi-word ids ("iron_sword" → "Iron Sword") proper-case correctly.
		item_name = info.get("name", _format_id(item_id))
		item_desc = info.get("description", "")

	var name_label := Label.new()
	name_label.text = item_name
	## 18: the slot line's glyphs (with the p of "Weapon") reach 9 face rows down; at 14 the item line touched them.
	name_label.position = Vector2(x, y + 18 * k)
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	name_label.add_theme_color_override("font_color", color)
	_detail_panel.add_child(name_label)

	if item_desc == "":
		return 44.0 * k

	var desc := Label.new()
	desc.text = item_desc
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.position = Vector2(x, y + 36 * k)
	desc.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	desc.add_theme_color_override("font_color", MUTED)
	_detail_panel.add_child(desc)
	## Measured AFTER add_child so the theme font resolves, and the row's height comes from the
	## wrapped text rather than from a guess. 30 was the band; 44 was the stride; neither moved
	## when the text needed a second line.
	var fnt: Font = desc.get_theme_font("font")
	var fsz: int = desc.get_theme_font_size("font_size")
	var wrapped: Vector2 = Vector2(w, 14.0)
	if fnt != null:
		wrapped = fnt.get_multiline_string_size(item_desc, HORIZONTAL_ALIGNMENT_LEFT, w, fsz)
	var desc_h: float = maxf(wrapped.y, 14.0)
	desc.size = Vector2(w, desc_h)
	return maxf(44.0 * k, 36.0 * k + desc_h + 6.0)


func _build_abilities_column(member, x: float, y: float, w: float, h: float) -> void:
	var abilities: Array = []
	if member is Object and (member as Object).has_method("get_known_abilities"):
		abilities = (member as Object).get_known_abilities()
	elif member != null and "learned_abilities" in member:
		abilities = member.learned_abilities
	var passives: Array = []
	if "equipped_passives" in member:
		passives = member.equipped_passives

	var header := Label.new()
	header.text = "ABILITIES"
	header.position = Vector2(x, y)
	header.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	header.add_theme_color_override("font_color", LABEL)
	_detail_panel.add_child(header)

	var k := line_stretch()
	var cy: float = y + 24.0 * k
	if abilities.is_empty():
		var none := Label.new()
		none.text = "— None learned —"
		none.position = Vector2(x, cy)
		none.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
		none.add_theme_color_override("font_color", MUTED)
		_detail_panel.add_child(none)
		cy += 20 * k
	else:
		for ability_id in abilities:
			var row := Label.new()
			var icon := AbilityIcons.make_rect(str(ability_id), 16)
			icon.name = "AbilityIcon_%s" % ability_id
			icon.position = Vector2(x, cy)
			_detail_panel.add_child(icon)
			row.text = "• " + _resolve_ability_name(str(ability_id))
			row.position = Vector2(x + 20, cy)
			row.size = Vector2(w - 20, 16 * k)
			row.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
			row.add_theme_color_override("font_color", TEXT)
			_detail_panel.add_child(row)
			cy += 18 * k
			if cy > y + h * 0.5:
				break

	# Passives
	var passives_header := Label.new()
	passives_header.text = "PASSIVES"
	passives_header.position = Vector2(x, y + h * 0.5)
	passives_header.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	passives_header.add_theme_color_override("font_color", LABEL)
	_detail_panel.add_child(passives_header)

	cy = y + h * 0.5 + 24.0 * k
	if passives.is_empty():
		var none_p := Label.new()
		none_p.text = "— None equipped —"
		none_p.position = Vector2(x, cy)
		none_p.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
		none_p.add_theme_color_override("font_color", MUTED)
		_detail_panel.add_child(none_p)
	else:
		for passive_id in passives:
			var row := Label.new()
			row.text = "◦ " + _resolve_passive_name(str(passive_id))
			row.position = Vector2(x, cy)
			row.size = Vector2(w, 16 * k)
			row.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
			row.add_theme_color_override("font_color", TEXT)
			_detail_panel.add_child(row)
			cy += 18 * k
			if cy > y + h:
				break


func _job_label(member) -> String:
	# Tick 207 cascade, world-first since 2026-11-05 (cowir-story canon): a job the game KNOWS reads as THIS world names it,
	# else its stored name, else its id title-cased (tick 204's _format_id), else the explicit "(no job)".
	if "job" in member and member.job != null:
		var jid := ""
		var stored := ""
		if member.job is Dictionary:
			jid = str(member.job.get("id", ""))
			stored = str(member.job.get("name", ""))
		elif member.job is Object:
			jid = str(member.job.id) if "id" in member.job else ""
			stored = str(member.job.name) if "name" in member.job else ""
		if jid != "" and not JobSystem.get_job(jid).is_empty():
			return Combatant.job_display_name_for_id(jid)
		if stored != "":
			return stored
		if jid != "":
			return _format_id(jid)
	return "(no job)"

func _get_level(member) -> int:
	if "job_level" in member:
		return int(member.job_level)
	if "level" in member:
		return int(member.level)
	return 1


func _format_id(id: String) -> String:
	# Tick 204: proper multi-word title-case — String.capitalize() only uppercases the first letter (tick 186 finding). "power_strike" → "Power Strike" not "Power strike".
	if id == "":
		return ""
	var parts: PackedStringArray = id.split("_")
	for i in parts.size():
		if parts[i].length() == 0:
			continue
		parts[i] = parts[i][0].to_upper() + parts[i].substr(1).to_lower()
	return " ".join(parts)


## Tick 136: prefer canonical names from JobSystem/PassiveSystem
## over the raw prettifier for the abilities + passives lists.
## Pre-fix the party status menu rendered "Power strike" instead
## of "Power Strike" (data/abilities.json), and every passive id
## got prettified instead of resolving its designer-set name.
## High-visibility: party menu opens multiple times per session.
func _resolve_ability_name(ability_id: String) -> String:
	if ability_id == "":
		return ""
	var js: Node = get_node_or_null("/root/JobSystem") if is_inside_tree() else null
	if js != null and js.has_method("get_ability"):
		var data: Dictionary = js.get_ability(ability_id)
		if not data.is_empty() and data.has("name"):
			return str(data["name"])
	return _format_id(ability_id)


func _resolve_passive_name(passive_id: String) -> String:
	if passive_id == "":
		return ""
	var ps: Node = get_node_or_null("/root/PassiveSystem") if is_inside_tree() else null
	if ps != null and ps.has_method("get_passive"):
		var data: Dictionary = ps.get_passive(passive_id)
		if not data.is_empty() and data.has("name"):
			return str(data["name"])
	return _format_id(passive_id)


func _resolve_equipment(item_id: String) -> Dictionary:
	## Best-effort lookup: try EquipmentSystem, then item data files.
	# Engine.has_singleton("EquipmentSystem") is ALWAYS FALSE for autoloads in
	# Godot 4 — fetch the autoload via the scene tree root.
	var eq: Node = get_node_or_null("/root/EquipmentSystem") if is_inside_tree() else null
	if eq != null:
		for method in ["get_item", "get_weapon", "get_armor", "get_accessory"]:
			if eq.has_method(method):
				var data = eq.call(method, item_id)
				if data is Dictionary and not data.is_empty():
					return data
	return {"name": _format_id(item_id), "description": ""}


func _update_focus() -> void:
	for i in _cards.size():
		var card: Control = _cards[i]
		var bg := card.get_node_or_null("CardBG") as ColorRect
		if bg:
			bg.color = CARD_FOCUS if i == focused_index else CARD_COLOR


func _on_card_click(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		focused_index = index
		_update_focus()
		_rebuild_detail()


func _on_card_hover(index: int) -> void:
	if index != focused_index:
		focused_index = index
		_update_focus()
		_rebuild_detail()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Nav guards: party.size() can be 0 if the screen opens against a freshly
	# wiped state (test path, mid-load race). max(0, focused_index - 1) is
	# safe on its own, but `min(party.size() - 1, …)` is NOT — empty party
	# means min(-1, focused_index + 1) → -1 → _rebuild_detail's
	# `if focused_index >= party.size()` guard misses (-1 < 0) and
	# `party[-1]` crashes. Gate both nav paths on a non-empty party.
	# MenuNav, not a raw read: the stick's X axis carries no echo flag, so one push moved the focus
	# across the whole party. Measured on a 4-member party: dpad 1, stick 3 (clamped at the end).
	var nav: String = MenuNav.step(event)
	if nav == "ui_left":
		if party.size() == 0:
			get_viewport().set_input_as_handled()
			return
		focused_index = max(0, focused_index - 1)
		_update_focus()
		_rebuild_detail()
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
	elif nav == "ui_right":
		if party.size() == 0:
			get_viewport().set_input_as_handled()
			return
		focused_index = min(party.size() - 1, focused_index + 1)
		_update_focus()
		_rebuild_detail()
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
	# L/R cycle the member and WRAP (the d-pad clamps at the row's ends: it is moving across cards).
	elif event.is_action_pressed("battle_defer") and not event.is_echo():
		if not _shoulder_held:
			_shoulder_held = true
			_cycle_member(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("battle_advance") and not event.is_echo():
		if not _shoulder_held:
			_shoulder_held = true
			_cycle_member(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_released("battle_defer") or event.is_action_released("battle_advance"):
		_shoulder_held = false
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_choose_leader()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# Self-heal: a release swallowed by a rebuild must not stick the gate.
	if _shoulder_held and not Input.is_action_pressed("battle_defer") and not Input.is_action_pressed("battle_advance"):
		_shoulder_held = false


func _cycle_member(dir: int) -> void:
	if party.size() < 2:
		return
	focused_index = wrapi(focused_index + dir, 0, party.size())
	_update_focus()
	_rebuild_detail()
	if SoundManager:
		SoundManager.play_ui("menu_move")


## Confirm: the focused member leads on the overworld. Already leading = refusal cue.
func _choose_leader() -> void:
	if party.is_empty() or focused_index < 0 or focused_index >= party.size() or focused_index == leader_index:
		if SoundManager:
			SoundManager.play_ui("menu_error")
		return
	leader_index = focused_index
	for i in _cards.size():
		var star := (_cards[i] as Control).get_node_or_null("LeaderStar") as Label
		if star:
			star.text = "★" if i == leader_index else ""
	leader_chosen.emit(leader_index)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _close() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()
