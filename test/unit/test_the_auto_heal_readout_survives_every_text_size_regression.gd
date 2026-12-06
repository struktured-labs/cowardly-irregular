extends GutTest

## #525: Auto-Heal writes its result into the field menu's info block (OverworldMenu.show_readout), a box that
## clips and caps its own line count. At 200% Text Size the box is 98px and the worst readout showed 2 of its
## 8 wrapped lines: whatever fell off the bottom was lost, including who is still hurt. Now the headline and
## the last line always show and the detail between fills what room is left. Sweeps the real presets.

const OverworldMenuScript = preload("res://src/ui/OverworldMenu.gd")
const CombatantScript = preload("res://src/battle/Combatant.gd")
const TEXT_SCALES := [0.8, 1.0, 1.25, 1.5, 2.0]

## The longest readout run() builds: headline, then one line per thing that happened, then what is left.
## Five members, every stage firing, item names as long as the shop's.
const WORST := [
	"Auto-Heal: 142 MP spent",
	"Revived Rogue (250/1000 HP), Bard (250/1000 HP)",
	"Fighter +812, Cleric +377, Mage +640",
	"Cured Mage (poison, blind), Fighter (silence)",
	"Used Phoenix Down x2, Hi-Potion x1, Antidote x1",
	"Out of MP and items: 1 still hurt, 1 still ailing",
]


func after_each() -> void:
	if GameState:
		GameState.text_size_scale = 1.0


func _menu_at(scale: float) -> Control:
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
	m.show_readout(WORST, true)
	await get_tree().process_frame
	return m


func _readout(m) -> Label:
	var box = m.find_child("AutoHealReadout", true, false)
	return box.get_node_or_null("Lines") if box != null else null


## "" when every wrapped line of the readout is on screen inside its box, else what is lost.
func _loss(lbl: Label) -> String:
	var box := lbl.get_parent() as Control
	var lines := lbl.get_line_count()
	var shown := lbl.get_visible_line_count()
	if shown < lines:
		return "%d of %d lines shown" % [shown, lines]
	var tall: float = float(shown) * float(lbl.get_line_height())
	if tall > box.size.y + 0.5:
		return "%d lines need %.0fpx, box is %.0fpx" % [shown, tall, box.size.y]
	return ""


func test_the_sweep_matches_the_shipped_presets() -> void:
	var presets: Array = load("res://src/ui/SettingsMenu.gd").TEXT_SIZE_PRESETS
	assert_eq(TEXT_SCALES, presets, "this file sweeps %s but SettingsMenu offers %s" % [str(TEXT_SCALES), str(presets)])


func test_the_readout_font_grows_with_every_text_size() -> void:
	var sizes: Array = []
	for scale in TEXT_SCALES:
		var m = await _menu_at(scale)
		var lbl := _readout(m)
		assert_not_null(lbl, "PRECONDITION: the readout box is built at %.2fx" % scale)
		if lbl == null:
			return
		assert_true(lbl.get_parent().visible, "PRECONDITION: show_readout made the box visible at %.2fx" % scale)
		sizes.append(lbl.get_theme_font_size("font_size"))
	for i in range(1, sizes.size()):
		assert_gt(int(sizes[i]), int(sizes[i - 1]), "readout font at %s: %s" % [str(TEXT_SCALES), str(sizes)])


func test_the_readout_shows_whole_lines_that_fit_at_any_text_size() -> void:
	var bad: Array[String] = []
	for scale in TEXT_SCALES:
		var m = await _menu_at(scale)
		var lbl := _readout(m)
		assert_not_null(lbl, "PRECONDITION: the readout box is built at %.2fx" % scale)
		if lbl == null:
			return
		var why := _loss(lbl)
		if why != "":
			bad.append("%.2fx: %s" % [scale, why])
	assert_eq(bad, [] as Array[String], "the Auto-Heal readout cuts lines off: %s" % [", ".join(bad)])


func test_the_headline_and_who_is_still_hurt_show_at_every_text_size() -> void:
	var bad: Array[String] = []
	for scale in TEXT_SCALES:
		var m = await _menu_at(scale)
		var lbl := _readout(m)
		if lbl == null:
			bad.append("%.2fx: no readout" % scale)
			continue
		for must in [WORST[0], WORST[WORST.size() - 1]]:
			if not lbl.text.contains(str(must)):
				bad.append("%.2fx: missing '%s'" % [scale, must])
	assert_eq(bad, [] as Array[String], "the readout dropped a line it must keep: %s" % [", ".join(bad)])


## CONTROL: at 100% there is room for everything, so nothing is dropped that didn't have to be.
func test_at_normal_text_size_every_readout_line_shows() -> void:
	var m = await _menu_at(1.0)
	var lbl := _readout(m)
	assert_not_null(lbl)
	if lbl == null:
		return
	for line in WORST:
		assert_string_contains(lbl.text, str(line))
	assert_eq(_loss(lbl), "")


## CONTROL: the predicate above must be able to say NO. Shrink the box to one line and it has to report a loss.
func test_a_shrunken_readout_box_is_reported() -> void:
	var m = await _menu_at(1.0)
	var lbl := _readout(m)
	assert_not_null(lbl)
	if lbl == null:
		return
	var box := lbl.get_parent() as Control
	box.size.y = float(lbl.get_line_height())
	lbl.size = box.size
	lbl.max_lines_visible = 1
	await get_tree().process_frame
	assert_ne(_loss(lbl), "", "a one-line box holding a six-line readout must be reported as cutting lines")
