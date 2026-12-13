extends GutTest
## The end-of-grind Summary carried 8 hardcoded font sizes and ZERO TextScale, so the screen that
## always runs -- the one a player reads when a grind stops -- ignored Text Size entirely.
##
## ⛔ AND THIS FILE HAS A HAZARD THE CONSOLE DID NOT: the stat VALUES are `clip_text`. A clipped
## Label's rect does NOT move with its text (measured: clip_text frees the WIDTH minimum), so a value
## that outgrows its box is CUT rather than overflowing. Every containment arm passes that, because
## the rect stays inside its box -- the player simply loses characters. A fit arm cannot see a cut,
## so this file carries an arm that measures the text's own width against the box it is given.
##
## ⛔ THE FIXTURE DRIVES THE REAL FORMATTERS, not strings I invented. Five lanes were corrected today
## for arms driven by a hand-picked sample the game never produces (@cowir-battle's 32-char turn line
## against a real 57; @cowir-controller's 3 of 74 candidates). Every value below comes out of
## _build_ui's own stats_data via plausible session numbers.
const SummaryScript := preload("res://src/ui/autogrind/AutogrindSummary.gd")
const SettingsMenuScript = preload("res://src/ui/SettingsMenu.gd")
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

var _ag: Dictionary
var _scale_was: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	_scale_was = float(GameState.text_size_scale) if "text_size_scale" in GameState else 1.0


func after_each() -> void:
	if "text_size_scale" in GameState:
		GameState.text_size_scale = _scale_was
	AutogrindState.restore(_ag)


## A long but ordinary session: every row the builder can emit, with values at the widths a real
## grind produces (five-figure EXP, a full party's per-character breakdown, meta-bosses, collapses).
func _fixture_stats() -> Dictionary:
	return {
		"battles_won": 148, "total_exp": 184320, "total_gold": 97450,
		"elapsed_seconds": 7382.0, "consecutive_wins": 41, "efficiency": 3.75,
		"corruption": 4.5, "corruption_threshold": 5.0, "adaptation": 2.75,
		"collapse_count": 3, "meta_bosses_defeated": 12, "meta_bosses_spawned": 15,
		## The two widest forms the real formatters can emit, reached rather than assumed:
		## _format_save_corruption -> "%.3f (+%.3f this session)" needs a positive delta;
		## _rules_summary -> "%d of %d fired (%d checks)" needs authored AND checks above zero.
		"save_corruption": 12.75, "save_corruption_delta": 3.25,
		"rules_authored": 14, "rules_that_fired": 12, "rule_checks": 9999,
		"per_character_exp": {"Bram": 41230, "Marta": 38110, "Phil": 36500, "Theron": 35980, "Milo": 32500},
		"achievements_earned_this_session": [],
		## The "did nothing" rows at their CAP: as many as the Summary shows, each exactly as long as it keeps, in its widest glyph.
		"rule_noops": _widest_noops(),
	}


func _widest_noops() -> Dictionary:
	var out := {}
	for i in SummaryScript.RULE_NOOP_ROWS_MAX:
		out["W%d" % i + "W".repeat(SummaryScript.RULE_NOOP_REASON_CHARS - 2)] = 9 - i
	return out


func _screen(scale: float, rule: String = "hp_threshold", reason: String = "Party HP dropped below your 30% stop") -> Node:
	if "text_size_scale" in GameState:
		GameState.text_size_scale = scale
	if "last_interrupt_rule" in AutogrindSystem:
		AutogrindSystem.last_interrupt_rule = rule
	var s: Node = SummaryScript.new()
	add_child_autofree(s)
	s.setup(_fixture_stats(), reason)
	await wait_frames(3)
	return s


func _labels(n: Node, acc: Array) -> Array:
	if n is Label and n.visible and str(n.text).strip_edges() != "":
		acc.append(n)
	for c in n.get_children():
		_labels(c, acc)
	return acc


## The DRAWN rect: a wrapping Label's size is a minimum, so height comes from the lines it draws.
func _rect(l: Label) -> Rect2:
	return Rect2(l.global_position, Vector2(l.size.x, float(l.get_line_count() * l.get_line_height())))


func _short(l: Label) -> String:
	return str(l.text).replace("\n", " ").substr(0, 30)


func test_the_summary_text_grows_with_the_setting() -> void:
	var ladder: Array = SettingsMenuScript.TEXT_SIZE_PRESETS
	var small: Node = await _screen(float(ladder[0]))
	var a: Array = _labels(small, [])
	assert_gt(a.size(), 8, "FLOOR: the summary must render its rows (%d)" % a.size())
	## ⛔ PAIRED BY TEXT, NOT BY INDEX. The two builds legitimately render DIFFERENT label counts --
	## at 2.0x the achievements that do not fit are counted in the header instead of drawn, so an
	## index pairing compares a chip against a prompt and reds on correct behaviour (49 vs 53,
	## measured). Keyed by text, every label present in both is compared and the rest are ignored.
	var was: Dictionary = {}
	for l in a:
		var k: String = str(l.text)
		var px: int = int(l.get_theme_font_size("font_size"))
		was[k] = mini(int(was.get(k, px)), px)
	var big: Node = await _screen(float(ladder[ladder.size() - 1]))
	var b: Array = _labels(big, [])
	var compared: int = 0
	for l in b:
		var k: String = str(l.text)
		if not was.has(k):
			continue
		compared += 1
		assert_gt(int(l.get_theme_font_size("font_size")), int(was[k]),
			"'%s' kept font %d at %sx and %sx" % [_short(l), int(was[k]), ladder[0], ladder[ladder.size() - 1]])
	assert_gt(compared, 8, "FLOOR: only %d labels appeared in both builds, so little was compared" % compared)


## ⛔ THE ARM A FIT CHECK CANNOT REPLACE. `clip_text` frees the width minimum, so the rect stays put
## while the glyphs grow: the box never overflows and the characters are simply gone. Measured
## against the font, because the node cannot report what it did not draw.
func test_no_clipped_value_loses_characters() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var s: Node = await _screen(float(scale))
		var clipped: int = 0
		var cut: Array = []
		for l in _labels(s, []):
			if not l.clip_text:
				continue
			clipped += 1
			var f: Font = l.get_theme_font("font")
			if f == null:
				continue
			var w: float = f.get_string_size(str(l.text), l.horizontal_alignment, -1,
				int(l.get_theme_font_size("font_size"))).x
			if w > l.size.x + 0.5:
				cut.append("%s: %dpx of text in a %dpx clipped box" % [_short(l), int(w), int(l.size.x)])
		assert_gt(clipped, 0, "FLOOR: at %sx no clipped label was found, so nothing was judged" % scale)
		assert_eq(cut, [], "at %sx Text Size, %d value(s) are CUT, not overflowing: %s" % [scale, cut.size(), str(cut.slice(0, 4))])


## CONTROL for the arms below: the cap-width "did nothing" rows really render at every size, or a collision there is never judged.
func test_the_widest_skip_reasons_are_on_the_summary() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var s: Node = await _screen(float(scale))
		var found := 0
		for l in _labels(s, []):
			if (l as Label).text.contains("W0W"):
				found += 1
		assert_eq(found, 1, "at %sx the widest skip reason must be on the Summary exactly once" % scale)


func test_no_two_labels_collide_at_any_text_size() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var s: Node = await _screen(float(scale))
		var by_parent: Dictionary = {}
		for l in _labels(s, []):
			var k: int = l.get_parent().get_instance_id()
			if not by_parent.has(k):
				by_parent[k] = []
			by_parent[k].append(l)
		var pairs: int = 0
		for k in by_parent:
			var g: Array = by_parent[k]
			for i in range(g.size()):
				for j in range(i + 1, g.size()):
					pairs += 1
					assert_false(_rect(g[i]).intersects(_rect(g[j])),
						"at %sx '%s' is drawn ON TOP of '%s'" % [scale, _short(g[i]), _short(g[j])])
		assert_gt(pairs, 0, "FLOOR: at %sx nothing was compared" % scale)


## The panel is the box every row lives in, and it is derived -- so this is the arm that catches a
## row count or a badge wrap outgrowing the panel the header reserved for it.
func test_nothing_is_drawn_outside_the_panel() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var s: Node = await _screen(float(scale))
		var panel: Control = null
		for c in s.get_children():
			if c is Control and (c as Control).size.x > 0.0:
				panel = c as Control
				break
		assert_true(panel != null, "FLOOR: the summary must build a panel at %sx" % scale)
		if panel == null:
			return
		var box: Rect2 = Rect2(panel.global_position, panel.size)
		for l in _labels(s, []):
			assert_true(box.grow(0.5).encloses(_rect(l)),
				"at %sx '%s' %s is drawn outside the %s panel" % [scale, _short(l), str(_rect(l)), str(box)])



## A long session fell to one column and its rows shrank to 9 px, half the authored row, at 1.0x and 2.0x; measured as drawn, since the face snaps.
func test_no_text_size_draws_a_stats_row_below_the_authored_size() -> void:
	var judged := 0
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		if float(scale) < 1.0:
			continue
		var s: Node = await _screen(float(scale))
		for l in _labels(s, []):
			if str(l.text) != "Battles Won":
				continue
			var f: Font = l.get_theme_font("font")
			assert_eq(f, UiFont.display(), "at %sx the row draws in a face the Summary does not measure its columns with" % scale)
			var drawn: float = f.get_string_size("Battles Won", HORIZONTAL_ALIGNMENT_LEFT, -1, int(l.get_theme_font_size("font_size"))).x
			var authored: float = f.get_string_size("Battles Won", HORIZONTAL_ALIGNMENT_LEFT, -1, SummaryScript.ROW_FONT_SIZE).x
			judged += 1
			assert_gte(drawn, authored, "at %sx 'Battles Won' is drawn %.0f px wide, below the %.0f px of the authored row" % [scale, drawn, authored])
	assert_eq(judged, 4, "FLOOR: 'Battles Won' judged at each preset from 1.0x up")


## The longest reason the controller stops a grind with, read from its source rather than invented.
func _longest_stop_reason() -> String:
	var src := FileAccess.get_file_as_string("res://src/autogrind/AutogrindController.gd")
	var re := RegEx.new()
	re.compile('stop_grind\\("([^"]+)"\\)')
	var best := ""
	for m in re.search_all(src):
		if m.get_string(1).length() > best.length():
			best = m.get_string(1)
	return best


## "Stopped: Nothing left to grind -- every species here has been unwritten." drew 710 px on the 520 px panel at 1.0x, past its right edge.
func test_the_stop_reason_stays_on_the_panel_and_clear_of_the_next_line() -> void:
	var reason := _longest_stop_reason()
	assert_gte(reason.length(), 60, "FLOOR: the longest stop_grind literal is read from AutogrindController (got '%s')" % reason)
	var judged := 0
	var wrapped_narrow := 0
	## "" has no advice line, so the panel stays 520 and the reason really draws on two lines; hp_threshold's advice widens it.
	for rule in ["", "hp_threshold"]:
		for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
			## A SHORT session: the long fixture widens the panel to the viewport, where the line always fit.
			if "text_size_scale" in GameState:
				GameState.text_size_scale = float(scale)
			if "last_interrupt_rule" in AutogrindSystem:
				AutogrindSystem.last_interrupt_rule = rule
			var s: Node = SummaryScript.new()
			add_child_autofree(s)
			s.setup({"battles_won": 3, "total_exp": 120, "total_gold": 40, "elapsed_seconds": 95.0}, reason)
			await wait_frames(3)
			var all: Array = _labels(s, [])
			var lbl: Label = null
			for l in all:
				if str(l.text).begins_with("Stopped:"):
					lbl = l
			assert_not_null(lbl, "at %sx the Summary shows no 'Stopped:' line" % scale)
			if lbl == null:
				continue
			judged += 1
			var panel: Control = lbl.get_parent()
			var r: Rect2 = _rect(lbl)
			var pr := Rect2(panel.global_position, panel.size)
			if float(scale) == 1.0 and rule == "" and panel.size.x <= 520.0 and lbl.get_line_count() > 1:
				wrapped_narrow += 1
			assert_true(pr.encloses(r), "at %sx the stop reason %s runs off its %s panel" % [scale, str(r), str(pr)])
			for o in all:
				if o != lbl and o.get_parent() == panel and _rect(o).intersects(r):
					assert_true(false, "at %sx the stop reason %s overlaps '%s' %s" % [scale, str(r), _short(o), str(_rect(o))])
	assert_eq(judged, 2 * SettingsMenuScript.TEXT_SIZE_PRESETS.size(), "FLOOR: the stop reason judged at every preset, with and without advice")
	assert_eq(wrapped_narrow, 1, "CONTROL: at 1.0x with no advice the panel stays 520 px and the reason draws on more than one line")
