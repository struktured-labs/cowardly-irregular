extends GutTest

## cowir-main 2026-12-27, on the .941 pictures: "ailments matter more than buffs, because a poisoned Mage needs an action". At 100% the panel read "[Pois", and at 150/200% a buffed hero's ailments were pushed off it.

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


## [scene, party, the first hero's AP value label, their suffix] once `ills`, `buffs` raised and `downs` lowered stats are on them.
func _battle(scale: float, n: int, ills: Array, buffs: int, downs: int) -> Array:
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
	for s in ills:
		party[0].add_status(s, 3)
	for i in buffs:
		party[0].add_buff("up%d" % i, ["attack", "defense", "speed"][i], 1.5, 3)
	for i in downs:
		party[0].add_debuff("down%d" % i, "magic", 0.7, 3)
	## Their order is already given, so "(-1)" wants the same line: the cost gives way, never the ailment.
	BattleManager.pending_actions.append({"type": "attack", "combatant": party[0], "target": null})
	for f in 4:
		scene._update_ui()
		await get_tree().process_frame
	var box: Node = scene.get("_ui_manager").get("_party_status_boxes")[0]
	return [scene, party, UIM.party_ap_label(box), UIM.party_ap_suffix_label(box)]


func _drawn(suffix: RichTextLabel) -> String:
	var text: String = suffix.get_parsed_text()
	var font: Font = suffix.get_theme_font("normal_font")
	var px: int = suffix.get_theme_font_size("normal_font_size")
	var seen: String = ""
	for i in text.length():
		if font.get_string_size(text.left(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > suffix.size.x + 0.5:
			break
		seen = text.left(i + 1)
	return seen


## Every ailment by its whole name, by its badge code, or one count of them all.
func _tells(seen: String, ills: Array, downs: int) -> bool:
	var badges: Dictionary = (load("res://src/battle/BattleScene.gd") as GDScript).get_script_constant_map()["STATUS_ICON_CONFIG"]
	if ("!%d" % ills.size()) in seen or ("!%d" % (ills.size() + downs)) in seen:
		return true
	if ills.size() + downs == 1 and (" %s" % badges[ills[0]]["label"]) in seen:
		return true
	if ills.all(func(s): return ("%s 3" % str(s).capitalize()) in seen) and "]" in seen:
		return true
	return ills.all(func(s): return ("%s3" % badges[s]["label"]) in seen)


func test_every_ailment_is_told_whole_at_every_text_size() -> void:
	var bad: Array = []
	var tiers := {}
	var costs := 0
	for s in _presets():
		for n in [3, 4, 5]:
			for ills in [["poison"], ["poison", "blind", "silence"]]:
				for mods in [[0, 0], [3, 1]]:
					var b: Array = await _battle(float(s), n, ills, mods[0], mods[1])
					assert_eq(b[1][0].status_effects.size(), ills.size(), "CONTROL: the hero carries them")
					var suffix := b[3] as RichTextLabel
					var ap := b[2] as RichTextLabel
					var at: String = "@%s, %d heroes, %d ailments, %s buffs" % [s, n, ills.size(), mods]
					tiers[b[0].get("_ui_manager").party_compact_tier] = true
					var seen: String = _drawn(suffix)
					costs += 1 if "(-1)" in suffix.get_parsed_text() else 0
					if not _tells(seen, ills, mods[1]):
						bad.append("%s: '%s' draws as '%s' in %d px" % [at, suffix.get_parsed_text(), seen, int(suffix.size.x)])
					if ap.get_content_width() < 1 or ap.get_content_width() > ap.size.x + 0.5:
						bad.append("%s: AP needs %d px, has %d" % [at, ap.get_content_width(), int(ap.size.x)])
					b[0].queue_free()
					await get_tree().process_frame
	assert_gt(costs, 0, "CONTROL: the order's cost was on some lines")
	assert_gt(tiers.size(), 2, "CONTROL: several layouts were judged: %s" % [tiers.keys()])
	assert_eq(bad, [], "\n".join(PackedStringArray(bad)))


## cowir-main 39913: "!1" says something is wrong but not what.
func test_a_single_ailment_is_named_at_every_text_size() -> void:
	for s in _presets():
		for ill in [["poison", "PSN"], ["blind", "BLND"]]:
			var b: Array = await _battle(float(s), 5, [ill[0]], 0, 0)
			var seen: String = _drawn(b[3])
			assert_true(ill[1] in seen or str(ill[0]).capitalize() in seen, "@%s %s is named: '%s'" % [s, ill[0], seen])
			b[0].queue_free()
			await get_tree().process_frame


func test_what_helps_a_hero_is_not_counted_as_an_ailment() -> void:
	for s in ["regen", "barrier", "reflect", "evasion", "haste", "damage_absorb", "protect", "shell", "fire_ward"]:
		assert_false(UIM.status_ails(s), "%s helps" % s)
	for s in BattleManager.ESUNA_AILMENTS + ["cannot_act", "exposed", "speed_down"]:
		assert_true(UIM.status_ails(s), "%s ails" % s)
	var b: Array = await _battle(2.0, 5, ["poison", "regen"], 0, 0)
	var seen: String = _drawn(b[3])
	assert_true("!1" in seen or "PSN3" in seen, "one ailment, not two: '%s'" % seen)
	assert_false("!2" in seen, "regen is not counted: '%s'" % seen)
