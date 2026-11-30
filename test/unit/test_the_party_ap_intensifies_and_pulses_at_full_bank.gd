extends GutTest

## Party-panel AP readout: lime climbs toward full-bank gold as current_ap
## approaches +4, and only a living member at the cap pulses. The cap is
## BattleManager.FULL_BANK_AP / Combatant.AP_CEILING (+4), not +3.
## _ap_bbcode's lane meanings stay: ordinary positive is lime, cap is gold.

const UIM := preload("res://src/battle/BattleUIManager.gd")
const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _guard
var _saved_reduce_flashes: bool = false


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_reduce_flashes = bool(GameState.reduce_flashes) if GameState and ("reduce_flashes" in GameState) else false
	if GameState and ("reduce_flashes" in GameState):
		GameState.reduce_flashes = false


func after_each() -> void:
	if GameState and ("reduce_flashes" in GameState):
		GameState.reduce_flashes = _saved_reduce_flashes
	_guard.restore()


func _ui():
	var ui = UIM.new(null)
	autofree(ui)
	return ui


func _color(bb: String) -> Color:
	if bb == "lime":
		return Color(0.0, 1.0, 0.0)
	if bb == "red":
		return Color.RED
	if bb == "white":
		return Color.WHITE
	return Color(bb)


func _rgb_distance(a: Color, b: Color) -> float:
	return Vector3(a.r, a.g, a.b).distance_to(Vector3(b.r, b.g, b.b))


func test_the_cap_is_plus_four_not_plus_three() -> void:
	assert_eq(Combatant.AP_CEILING, 4, "Combatant.AP_CEILING is the engine cap")
	assert_eq(BattleManager.FULL_BANK_AP, 4, "BattleManager.FULL_BANK_AP is the panel's full-bank tell")
	assert_eq(Combatant.AP_CEILING, BattleManager.FULL_BANK_AP)


func test_ap_bbcode_lanes_are_unchanged() -> void:
	var ui = _ui()
	assert_eq(str(ui._ap_bbcode(1)), "lime")
	assert_eq(str(ui._ap_bbcode(2)), "lime")
	assert_eq(str(ui._ap_bbcode(3)), "lime", "+3 is still ordinary positive, not the cap color")
	assert_eq(str(ui._ap_bbcode(BattleManager.FULL_BANK_AP)), "#ffd94d")
	assert_eq(str(ui._ap_bbcode(0)), "white")
	assert_eq(str(ui._ap_bbcode(-1)), "red")


func test_value_color_climbs_toward_gold_and_lands_on_it_at_the_cap() -> void:
	var ui = _ui()
	var c1: Color = _color(ui.party_ap_value_bbcode(1))
	var c2: Color = _color(ui.party_ap_value_bbcode(2))
	var c3: Color = _color(ui.party_ap_value_bbcode(3))
	var gold_bb: String = str(ui.party_ap_value_bbcode(BattleManager.FULL_BANK_AP))
	var gold: Color = _color(gold_bb)
	assert_eq(gold_bb, str(ui._ap_bbcode(BattleManager.FULL_BANK_AP)),
		"the cap color must still be _ap_bbcode's gold")
	assert_eq(gold_bb, "#ffd94d")
	assert_lt(_rgb_distance(c2, gold), _rgb_distance(c1, gold),
		"+2 must sit closer to gold than +1")
	assert_lt(_rgb_distance(c3, gold), _rgb_distance(c2, gold),
		"+3 must sit closer to gold than +2")
	assert_ne(str(ui.party_ap_value_bbcode(3)), gold_bb,
		"+3 must not already be the cap gold — the last step is the pulse tell")
	assert_eq(str(ui.party_ap_value_bbcode(0)), "white")
	assert_eq(str(ui.party_ap_value_bbcode(-2)), "red")


func test_outline_widens_toward_the_cap_in_whole_pixels() -> void:
	var ui = _ui()
	assert_eq(ui._party_ap_outline_size(0), 0)
	assert_eq(ui._party_ap_outline_size(-3), 0)
	assert_eq(ui._party_ap_outline_size(1), 1)
	assert_eq(ui._party_ap_outline_size(2), 1)
	assert_eq(ui._party_ap_outline_size(3), 2)
	assert_eq(ui._party_ap_outline_size(BattleManager.FULL_BANK_AP), 2)


func _member(nm: String, ap: int, alive: bool = true) -> Combatant:
	var c := Combatant.new()
	c.initialize({
		"name": nm,
		"max_hp": 150,
		"max_mp": 50,
		"attack": 20,
		"defense": 10,
		"magic": 10,
		"speed": 10,
	})
	c.current_ap = ap
	c.is_alive = alive
	if not alive:
		c.current_hp = 0
	autofree(c)
	return c


func _panel(aps: Array, alives: Array = []) -> Array:
	var party: Array[Combatant] = []
	var names := ["Hero", "Mira", "Zack", "Vex"]
	for i in aps.size():
		var alive: bool = true if alives.is_empty() else bool(alives[i])
		party.append(_member(names[i], int(aps[i]), alive))
	BattleManager.player_party.assign(party)
	var scene: Node = Fixture.build()
	scene.set_party(party)
	add_child_autofree(scene)
	# Quiet start: no auto-battle, so the panel must be painted by hand.
	scene._ui_manager.update_character_status()
	return [scene, party, scene._ui_manager]


func _ap_label(ui, idx: int) -> Node:
	assert_gt(ui._party_status_boxes.size(), idx, "party box %d must exist" % idx)
	return UIM.party_ap_label(ui._party_status_boxes[idx])


func test_pulses_at_max_and_not_below() -> void:
	var pack: Array = _panel([1, 2, 3, 4])
	var ui = pack[2]
	await get_tree().process_frame
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "+1 must not pulse")
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 1)), "+2 must not pulse")
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 2)), "+3 must not pulse — the cap is +4")
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 3)), "+4 (full bank) must pulse")
	var cap_text: String = str(_ap_label(ui, 3).text)
	assert_true("AP: +4" in cap_text, "the value span names the cap AP, got %s" % cap_text)
	assert_true("#ffd94d" in cap_text, "the value span stays cap gold, got %s" % cap_text)
	assert_false("(-" in cap_text, "the pulsing value label must not also carry the cost suffix")


func test_pulse_stops_when_ap_drops() -> void:
	var pack: Array = _panel([4])
	var party: Array = pack[1]
	var ui = pack[2]
	await get_tree().process_frame
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "CONTROL: starts pulsing at +4")
	party[0].current_ap = 2
	ui.update_character_status()
	await get_tree().process_frame
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "pulse must stop when AP leaves the cap")
	assert_eq((_ap_label(ui, 0) as Control).modulate, Color.WHITE,
		"leaving the cap must clear the pulse modulate")


func test_pulse_starts_when_ap_reaches_the_cap() -> void:
	var pack: Array = _panel([3])
	var party: Array = pack[1]
	var ui = pack[2]
	await get_tree().process_frame
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "CONTROL: +3 is not pulsing")
	party[0].current_ap = BattleManager.FULL_BANK_AP
	ui.update_character_status()
	await get_tree().process_frame
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "reaching +4 must start the pulse")


func test_each_member_pulses_independently() -> void:
	var pack: Array = _panel([4, 1])
	var party: Array = pack[1]
	var ui = pack[2]
	await get_tree().process_frame
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "Hero at +4 pulses")
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 1)), "Mira at +1 does not")
	party[1].current_ap = BattleManager.FULL_BANK_AP
	ui.update_character_status()
	await get_tree().process_frame
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "Hero still pulses")
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 1)), "Mira now at +4 pulses too")
	party[0].current_ap = 3
	ui.update_character_status()
	await get_tree().process_frame
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "Hero dropping off the cap does not take Mira's pulse with it")
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 1)), "Mira keeps pulsing")


func test_a_ko_at_max_ap_does_not_pulse() -> void:
	var pack: Array = _panel([4, 4], [false, true])
	var ui = pack[2]
	await get_tree().process_frame
	var ko_text: String = str(_ap_label(ui, 0).text)
	assert_true("--" in ko_text, "KO readout stays '--', got %s" % ko_text)
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 0)), "a KO'd member must not pulse, even at +4")
	assert_true(UIM.party_ap_pulse_active(_ap_label(ui, 1)), "the living ally at +4 still pulses")


func test_reduce_flashes_keeps_gold_and_drops_the_pulse() -> void:
	if GameState and ("reduce_flashes" in GameState):
		GameState.reduce_flashes = true
	var pack: Array = _panel([4])
	var ui = pack[2]
	await get_tree().process_frame
	var text: String = str(_ap_label(ui, 0).text)
	assert_true("AP: +4" in text)
	assert_true("#ffd94d" in text, "reduce_flashes still shows cap gold, got %s" % text)
	assert_false(UIM.party_ap_pulse_active(_ap_label(ui, 0)),
		"reduce_flashes keeps the tint and drops the pulse, like StatusAura")


func test_pulse_is_brightness_not_scale() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleUIManager.gd")
	var i: int = src.find("func _start_party_ap_pulse")
	assert_gt(i, -1, "the pulse starter must exist")
	var nxt: int = src.find("\nfunc ", i + 1)
	var body: String = src.substr(i, (nxt - i) if nxt > -1 else 900)
	assert_true("modulate" in body, "the cap pulse is a brightness breathe")
	assert_false('tween_property(ap_label, "scale"' in body,
		"a looping scale would blur Cowir Pixel 5x7 — flash_ap_labels may pop scale, the pulse may not")
	assert_true("PARTY_AP_PULSE_HZ" in body, "the pulse shares AdvanceAura's full-bank frequency")
