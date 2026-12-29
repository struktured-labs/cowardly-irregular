extends GutTest

## When a full party fills its panel, the panel drops its StatMods row, and a hero's third buff then showed nowhere: the arrows over a hero stop at two.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const UIM := preload("res://src/battle/BattleUIManager.gd")
const NAMES := ["Hero", "Mira", "Zack", "Vex", "Lyra"]
var _guard
var _saved_scale = null


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	_guard.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


## A settled battle; `give` runs on the first member before the panel is repainted. [scene, first member, its box]
func _battle(scale: float, n: int, give: Callable) -> Array:
	GameState.text_size_scale = scale
	var party: Array[Combatant] = []
	for nm in NAMES.slice(0, n):
		var c := Combatant.new()
		c.initialize({"name": nm, "max_hp": 1948, "max_mp": 132, "attack": 25, "defense": 15, "magic": 12, "speed": 12})
		autofree(c)
		party.append(c)
	var scene = SCENE.instantiate()
	BattleManager.player_party.assign(party)
	scene.set_party(party)
	add_child_autofree(scene)
	for f in 16:
		await get_tree().process_frame
	give.call(party[0])
	for f in 3:
		scene._update_ui()
		await get_tree().process_frame
	return [scene, party[0], scene.get("_ui_manager").get("_party_status_boxes")[0]]


func _three(c: Combatant) -> void:
	c.add_buff("War Cry", "attack", 1.25, 3)
	c.add_buff("Protect", "defense", 1.5, 3)
	c.add_buff("Haste", "speed", 1.3, 3)


func _three_and_ill(c: Combatant) -> void:
	_three(c)
	for s in ["poison", "blind", "silence"]:
		c.add_status(s, 3)
	c.add_debuff("Curse", "magic", 0.7, 2)


## Every buff and debuff is told inside the part of the line that is drawn: by name, or as a count.
func _told(box: Node, ups: int, downs: int) -> String:
	var suffix := UIM.party_ap_suffix_label(box) as RichTextLabel
	if suffix == null or not suffix.is_visible_in_tree():
		return "no suffix shows"
	var text: String = suffix.get_parsed_text()
	var seen: String = ""
	var font: Font = suffix.get_theme_font("normal_font")
	var px: int = suffix.get_theme_font_size("normal_font_size")
	for i in text.length():
		if font.get_string_size(text.left(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > suffix.size.x + 0.5:
			break
		seen = text.left(i + 1)
	## An ill hero's lowered stats join the count of what ails them: three ailments and one lowered stat read "!4".
	var counted: bool = ("▲%d" % ups) in seen and (downs == 0 or ("▼%d" % downs) in seen or ("!%d" % (3 + downs)) in seen)
	var named: bool = seen.count("▲") == ups and seen.count("▼") == downs and "ATK" in seen
	var full: bool = seen.count("%") == ups + downs
	return "" if counted or named or full else "'%s' draws as '%s' in %d px" % [text, seen, int(suffix.size.x)]


## The panel still has room for the StatMods row: it shows, and lists every one with its size.
func _row_tells(box: Node, mods: int) -> String:
	var row := box.get_node_or_null("StatMods") as RichTextLabel
	if row == null or not row.is_visible_in_tree():
		return "neither the row nor the AP line tells them"
	return "" if row.get_parsed_text().count("%") == mods else "the row reads '%s'" % row.get_parsed_text()


func test_a_full_partys_buffs_are_told_at_every_text_size() -> void:
	var bad: Array = []
	var tiers := {}
	for s in _presets():
		for ill in [false, true]:
			var b: Array = await _battle(float(s), 5, _three_and_ill if ill else _three)
			assert_eq(b[1].active_buffs.size(), 3, "CONTROL: the hero carries three buffs")
			var tier: int = b[0].get("_ui_manager").party_compact_tier
			tiers[tier] = true
			if float(s) >= 1.0:
				assert_gt(tier, 0, "CONTROL @%s: five heroes drop the StatMods row" % s)
			var why: String = _told(b[2], 3, 1 if ill else 0) if tier > 0 else _row_tells(b[2], 4 if ill else 3)
			if why != "":
				bad.append("@%s tier %d ill=%s: %s" % [s, tier, ill, why])
			## cowir-main 39562: the count gives way before the AP number does.
			var ap := UIM.party_ap_label(b[2]) as RichTextLabel
			var suffix := UIM.party_ap_suffix_label(b[2]) as RichTextLabel
			var edge: float = (b[0].get_node("UI/PartyStatusPanel") as Control).get_global_rect().end.x
			if ap.get_content_width() < 1 or ap.get_content_width() > ap.size.x + 0.5 or ap.get_global_rect().end.x > edge + 0.5:
				bad.append("@%s tier %d ill=%s: AP needs %d px, has %d" % [s, tier, ill, ap.get_content_width(), int(ap.size.x)])
			if suffix.get_global_rect().position.x < ap.get_global_rect().end.x - 0.5:
				bad.append("@%s tier %d ill=%s: the buffs run over the AP number" % [s, tier, ill])
			var end_y: float = (b[0].get_node("UI/PartyStatusPanel") as Control).get_global_rect().end.y
			if end_y > b[0].party_panel_floor_y() + 0.5:
				bad.append("@%s ill=%s: the panel ends under its floor" % [s, ill])
			b[0].queue_free()
			await get_tree().process_frame
	gut.p("    layouts judged: %s" % [tiers.keys()])
	assert_gt(tiers.size(), 1, "CONTROL: more than one layout was judged")
	assert_eq(bad, [], "each buff is told:\n%s" % "\n".join(PackedStringArray(bad)))


## Three heroes keep the row that lists the buffs, so the AP line does not repeat them.
func test_a_party_that_keeps_the_row_is_not_told_twice() -> void:
	var b: Array = await _battle(1.0, 3, _three)
	assert_eq(b[0].get("_ui_manager").party_compact_tier, 0, "CONTROL: three heroes drop nothing")
	assert_eq((b[2].get_node("StatMods") as RichTextLabel).get_parsed_text().count("%"), 3, "the row lists all three")
	assert_false("▲" in (UIM.party_ap_suffix_label(b[2]) as RichTextLabel).get_parsed_text(), "and the AP line does not")


func test_a_hero_without_buffs_or_down_shows_none() -> void:
	var b: Array = await _battle(1.0, 5, func(_c): pass)
	var suffix := UIM.party_ap_suffix_label(b[2]) as RichTextLabel
	assert_eq(suffix.get_parsed_text(), "", "no buffs, nothing said")
	_three(b[1])
	b[0]._update_ui()
	assert_ne(suffix.get_parsed_text(), "", "CONTROL: buffs are said")
	b[1].is_alive = false
	b[0]._update_ui()
	assert_eq(suffix.get_parsed_text(), "", "a fallen hero's line is empty")
