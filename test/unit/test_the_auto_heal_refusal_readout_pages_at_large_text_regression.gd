extends GutTest

## #525: a refusal is ONE long sentence, so the readout's whole-line fit has nothing to drop. At 200% Text Size the
## field menu's box holds 2 lines and a long refusal wraps to 5: the player read 2 of 5 and the reason was cut off.
## Now what still overflows pages through the box, a box-height page at a time, and every line comes round.

const OverworldMenuScript = preload("res://src/ui/OverworldMenu.gd")
const CombatantScript = preload("res://src/battle/Combatant.gd")

## As long as run()'s refusals get: silenced healers, spells nobody knows, and someone beyond reviving.
const REFUSAL := "Cleric, Mage are silenced, and there's nothing to cure it with; nobody knows a revival spell for Rogue, Bard or a cleansing spell for Fighter (poison, blind). Bard can't be brought back."


func after_each() -> void:
	if GameState:
		GameState.text_size_scale = 1.0


func _menu_at(scale: float, lines: Array, ok: bool) -> Control:
	if GameState:
		GameState.text_size_scale = scale
	var party: Array = []
	for nm in ["Fighter", "Cleric", "Mage", "Rogue", "Bard"]:
		var pc = CombatantScript.new()
		pc.combatant_name = nm
		add_child_autofree(pc)
		party.append(pc)
	var m = OverworldMenuScript.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(m)
	m.setup(party)
	await get_tree().process_frame
	await get_tree().process_frame
	m.show_readout(lines, ok)
	await get_tree().process_frame
	return m


func _label(m) -> Label:
	var box = m.find_child("AutoHealReadout", true, false)
	return box.get_node_or_null("Lines") if box != null else null


func _pager(m) -> Timer:
	var box = m.find_child("AutoHealReadout", true, false)
	return box.get_node_or_null("Pager") as Timer if box != null else null


## Every wrapped line index the player is shown, page by page, as the pager turns (fired directly: no clock wait).
func _seen(m, lbl: Label) -> Dictionary:
	var seen := {}
	var pager := _pager(m)
	for _turn in range(12):
		var from := lbl.lines_skipped
		for i in range(from, from + lbl.get_visible_line_count()):
			seen[i] = true
		if pager == null:
			break
		pager.timeout.emit()
	return seen


func test_a_long_refusal_at_200_percent_shows_every_line_in_turn() -> void:
	var m = await _menu_at(2.0, [REFUSAL], false)
	var lbl := _label(m)
	assert_not_null(lbl, "PRECONDITION: the readout is built")
	if lbl == null:
		return
	lbl.lines_skipped = 0
	var total := lbl.get_line_count()
	assert_gt(total, lbl.max_lines_visible, "PRECONDITION: at 200% the refusal wraps past what the box holds")
	var seen := _seen(m, lbl)
	var missed: Array = []
	for i in range(total):
		if not seen.has(i):
			missed.append(i)
	assert_eq(missed, [], "wrapped lines of the refusal the player never sees (of %d): %s" % [total, str(missed)])
	var pager := _pager(m)
	assert_true(pager != null and not pager.is_stopped(), "the pages turn on their own")


func test_the_pages_come_back_round_to_the_first() -> void:
	var m = await _menu_at(2.0, [REFUSAL], false)
	var lbl := _label(m)
	var pager := _pager(m)
	assert_not_null(pager, "an overflowing refusal gets a pager")
	if lbl == null or pager == null:
		return
	var pages := ceili(float(lbl.get_line_count()) / float(lbl.max_lines_visible))
	for _i in range(pages):
		pager.timeout.emit()
	assert_eq(lbl.lines_skipped, 0, "after the last page the first comes back")


## CONTROL: at 100% the same refusal fits; nothing pages and nothing is skipped.
func test_at_normal_text_size_the_refusal_does_not_page() -> void:
	var m = await _menu_at(1.0, [REFUSAL], false)
	var lbl := _label(m)
	assert_not_null(lbl)
	if lbl == null:
		return
	assert_lte(lbl.get_line_count(), lbl.max_lines_visible, "PRECONDITION: it fits at 100%")
	var pager := _pager(m)
	assert_true(pager == null or pager.is_stopped(), "a readout that fits does not page")
	assert_eq(lbl.lines_skipped, 0)


## A new readout that fits starts from its first line and stops the pages turning.
func test_a_short_readout_after_a_long_one_stops_paging() -> void:
	var m = await _menu_at(2.0, [REFUSAL], false)
	var lbl := _label(m)
	var pager := _pager(m)
	if pager != null:
		pager.timeout.emit()
	m.show_readout(["Everyone is already at full HP."], false)
	assert_eq(lbl.lines_skipped, 0, "the new readout shows from its first line")
	assert_true(pager == null or pager.is_stopped(), "and nothing pages")
	assert_string_contains(lbl.text, "Everyone is already at full HP.")
