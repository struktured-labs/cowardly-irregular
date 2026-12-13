extends GutTest

## Party-panel AP at the +4 cap used the same lime as +1/+2/+3, so a full
## bank did not read as a full bank. Gold is the existing full-bank language
## (AdvanceAura rim + the ★ on a discounted Advance). Helper: BattleUIManager._ap_bbcode.

const UIM := preload("res://src/battle/BattleUIManager.gd")


func _ui():
	var ui = UIM.new(null)
	autofree(ui)
	return ui


func test_ap_color_helper_exists() -> void:
	var ui = _ui()
	assert_true(ui.has_method("_ap_bbcode"),
		"AP color must live on one helper — party and enemy panels cannot keep their own lime/red ternary")


func test_maxed_ap_is_not_ordinary_positive() -> void:
	var ui = _ui()
	assert_true(ui.has_method("_ap_bbcode"), "floor: helper must exist or the next line aborts")
	var maxed: String = str(ui._ap_bbcode(BattleManager.FULL_BANK_AP))
	var ordinary: String = str(ui._ap_bbcode(1))
	assert_ne(maxed, ordinary,
		"+%d AP must not share the +1 color — that is the whole tell" % BattleManager.FULL_BANK_AP)
	assert_eq(str(ui._ap_bbcode(BattleManager.FULL_BANK_AP - 1)), ordinary,
		"+%d is still ordinary positive, not the cap color" % (BattleManager.FULL_BANK_AP - 1))


func test_maxed_ap_is_gold_not_a_named_lane() -> void:
	var ui = _ui()
	assert_true(ui.has_method("_ap_bbcode"), "floor: helper must exist or the next line aborts")
	var maxed: String = str(ui._ap_bbcode(BattleManager.FULL_BANK_AP))
	assert_false(maxed in ["lime", "red", "white", "cyan", "magenta"],
		"cap color must not collide with the +/0/− lanes (or their colorblind swaps)")
	assert_ne(maxed, AccessibilityPalette.bonus_bbcode(),
		"cap color must stay distinct from bonus (lime/cyan) so colorblind mode still shows the tell")


func test_zero_and_debt_keep_their_lanes() -> void:
	var ui = _ui()
	assert_true(ui.has_method("_ap_bbcode"), "floor: helper must exist or the next line aborts")
	assert_eq(str(ui._ap_bbcode(0)), "white")
	assert_eq(str(ui._ap_bbcode(-1)), "red")
	assert_eq(str(ui._ap_bbcode(1)), "lime")


func test_both_panels_use_the_helper() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleUIManager.gd")
	assert_gt(src.length(), 1000, "CONTROL: read BattleUIManager")
	# The enemy panel still asks _ap_bbcode directly. The party panel paints a lime-to-gold
	# climb through party_ap_value_bbcode, which defers to _ap_bbcode at 0, debt, and the cap.
	assert_true(src.contains("var ap_color = party_ap_value_bbcode("),
		"party AP must go through the intensity helper, not a private ternary")
	assert_true(src.contains("var ap_color = _ap_bbcode("),
		"enemy AP must still ask _ap_bbcode, not keep a private ternary")
	var party_n: int = 0
	var enemy_n: int = 0
	var idx: int = 0
	while true:
		var next: int = src.find("var ap_color = party_ap_value_bbcode(", idx)
		if next < 0:
			break
		party_n += 1
		idx = next + 1
	idx = 0
	while true:
		var next: int = src.find("var ap_color = _ap_bbcode(", idx)
		if next < 0:
			break
		enemy_n += 1
		idx = next + 1
	assert_eq(party_n, 1, "exactly one party AP block uses party_ap_value_bbcode (got %d)" % party_n)
	assert_eq(enemy_n, 1, "exactly one enemy AP block uses _ap_bbcode (got %d)" % enemy_n)
	assert_true(src.contains("return _ap_bbcode(ap)"),
		"party_ap_value_bbcode must still defer to _ap_bbcode at the lanes and the cap")
