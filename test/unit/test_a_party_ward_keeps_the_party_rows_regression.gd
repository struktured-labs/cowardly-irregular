extends GutTest

## struktured 2026-11-30, Guardian Wall on all five: the status list after each AP wrapped, every PARTY row grew, the panel
## compacted and stayed cramped after the barrier wore off. A party-wide status changes no row; a compacted panel relaxes once it fits.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const UIM := preload("res://src/battle/BattleUIManager.gd")
const WARD := ["barrier", "protect", "regen"]

var _guard
var _saved_scale = null


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_scale = GameState.text_size_scale
	GameState.text_size_scale = 1.0


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	_guard.restore()


func _party() -> Array[Combatant]:
	var out: Array[Combatant] = []
	for nm in ["Fighter", "Cleric", "Rogue", "Mage", "Bard"]:
		var c := Combatant.new()
		c.initialize({"name": nm, "max_hp": 855, "max_mp": 47, "attack": 25, "defense": 15, "magic": 12, "speed": 12})
		autofree(c)
		out.append(c)
	return out


func _settle(n: int = 16) -> void:
	for f in n:
		await get_tree().process_frame


## A settled five-member battle at 100%, as his was.
func _battle() -> Node:
	var scene = SCENE.instantiate()
	var party := _party()
	BattleManager.player_party.assign(party)
	scene.set_party(party)
	add_child_autofree(scene)
	await _settle()
	return scene


func _row_heights(scene: Node) -> Array:
	var out: Array = []
	for box in scene.get("_ui_manager").get("_party_status_boxes"):
		out.append(int(round((box as Control).size.y)))
	return out


func _ward(scene: Node, on: bool) -> void:
	for m in BattleManager.player_party:
		for s in WARD:
			if on:
				m.add_status(s, 2)
			else:
				m.remove_status(s)
	scene.get("_ui_manager").update_ui()
	await _settle()


## Rows that leave the panel or the panel past its floor, as text; empty when everything stays inside.
func _escapes(scene: Node) -> Array:
	var bad: Array = []
	var panel := scene.get_node("UI/PartyStatusPanel") as Control
	var floor_y: float = scene.party_panel_floor_y()
	if panel.get_global_rect().end.y > floor_y + 0.5:
		bad.append("panel ends at %d, floor %d" % [int(panel.get_global_rect().end.y), int(floor_y)])
	for box in scene.get("_ui_manager").get("_party_status_boxes"):
		var r: Rect2 = (box as Control).get_global_rect()
		if r.end.y > panel.get_global_rect().end.y + 0.5:
			bad.append("%s ends at %d, below its panel" % [box.name, int(r.end.y)])
	return bad


func test_floor_the_symbols_this_file_reaches() -> void:
	assert_true(UIM.new(null).has_method("party_ap_line_height"), "FLOOR: BattleUIManager.party_ap_line_height")
	assert_true(UIM.new(null).has_method("update_ui"), "FLOOR: BattleUIManager.update_ui")
	assert_true("party_compact_tier" in UIM.new(null), "FLOOR: BattleUIManager.party_compact_tier")


func test_control_the_ward_reaches_the_row_it_must_not_grow() -> void:
	var scene = await _battle()
	await _ward(scene, true)
	var box: Node = scene.get("_ui_manager").get("_party_status_boxes")[0]
	var ap = UIM.party_ap_label(box)
	assert_not_null(ap, "CONTROL: the box has its AP row")
	assert_true(str(ap.get_parsed_text()).to_lower().contains("barrier"), "CONTROL: the status is written on the AP row: '%s'" % str(ap.get_parsed_text()))


func test_a_party_wide_status_changes_no_row_and_no_tier() -> void:
	var scene = await _battle()
	var ui = scene.get("_ui_manager")
	var tier_before: int = ui.party_compact_tier
	var before := _row_heights(scene)
	await _ward(scene, true)
	assert_eq(_row_heights(scene), before, "a ward on all five changed the PARTY rows' heights")
	assert_eq(ui.party_compact_tier, tier_before, "a ward on all five compacted the panel (tier %d -> %d)" % [tier_before, ui.party_compact_tier])
	assert_eq(_escapes(scene), [], "while the ward lasts, nothing leaves the panel")


func test_after_the_ward_ends_the_rows_are_as_they_were() -> void:
	var scene = await _battle()
	var ui = scene.get("_ui_manager")
	var tier_before: int = ui.party_compact_tier
	var before := _row_heights(scene)
	await _ward(scene, true)
	await _ward(scene, false)
	assert_eq(_row_heights(scene), before, "after the ward wore off the rows did not come back to their height")
	assert_eq(ui.party_compact_tier, tier_before, "after the ward wore off the panel stayed compacted")
	assert_eq(_escapes(scene), [], "after the ward, nothing leaves the panel")


## With AP on the name row (tier 2), the statuses stay on that one line.
func test_with_ap_on_the_name_row_a_ward_keeps_each_row_one_line() -> void:
	var scene = await _battle()
	var ui = scene.get("_ui_manager")
	while ui.party_compact_tier < 2:
		ui.compact_party_panel_step(INF, 0.0)
	await _settle()
	var box: Node = ui.get("_party_status_boxes")[0]
	assert_not_null(box.get_node_or_null("Header/AP"), "CONTROL: at tier 2 AP sits on the name row")
	var before := _row_heights(scene)
	await _ward(scene, true)
	assert_eq(_row_heights(scene), before, "with AP on the name row, the ward's statuses grew the rows")
	assert_eq(_escapes(scene), [], "and nothing leaves the panel")


## The other half of 29720: a tier dropped for an overrun comes back once the room it saved is free (here the hint bar leaves).
func test_a_compacted_panel_relaxes_once_it_fits_and_compacts_again_when_not() -> void:
	var scene = await _battle()
	var ui = scene.get("_ui_manager")
	assert_gt(ui.party_compact_tier, 0, "CONTROL: five at 100% overrun the hint bar, so a tier was dropped")
	var tier_shipped: int = ui.party_compact_tier
	var hint := scene.get_node("UI/InputHintBar") as Control
	hint.visible = false
	scene._compact_party_panel()
	await _settle(24)
	assert_eq(ui.party_compact_tier, 0, "with the floor at the screen's edge the panel fits, so every tier is given back")
	assert_eq(ui.get("_party_status_boxes").size(), 5, "and every member still has a box")
	assert_eq(_escapes(scene), [], "nothing leaves the relaxed panel")
	hint.visible = true
	scene._compact_party_panel()
	await _settle(24)
	assert_eq(ui.party_compact_tier, tier_shipped, "the hint bar back, the panel compacts to where it was")
	assert_eq(_escapes(scene), [], "and nothing leaves the panel")
