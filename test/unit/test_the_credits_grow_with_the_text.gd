extends GutTest

## The credits roll had two raw font sites and no TextScale: the skip hint's 12, and each row's
## font taken from `row.size.x`. The row table carries (font_size, row_h) in ONE Vector2 and the
## scroll y ACCUMULATES from row_h, so scaling the font alone draws each line through the next.
##
## ⛔ RETRACTED, BY THIS FILE'S OWN ARM: this header used to read "wrapping is NOT the exposure
## — ~915 px of 1280 even at 200%, so AUTOWRAP_WORD_SMART never engages". Both instruments were
## wrong (a regex over the row table that never saw the widest line, and an ESTIMATED width in
## place of a font query), and `test_the_wrapping_path_is_actually_reached_at_the_large_presets`
## red immediately. Measured widest unwrapped line, font query, 1280 px label:
##   80% 740 · 100% 889 · 125% 1109 · 150% 1332 · 200% 1774   -> rows DO wrap above 125%.
## So the exposure is BOTH halves: row height (a 26 px line in a 24 px band) and, past 125%, the
## wrapped line count. A fix budgeting one line scales the fonts and still draws row through row,
## which is worse than shipping nothing — hence `maxf(authored, drawn)` and the arm that proves
## the multiline branch is reached rather than dead.
##
## Heights come from the FONT (ascent + descent), never a node rect: a Label's content minimum can
## be stale in the frame it is set, depending on the order the properties were assigned.

const CreditsScript = preload("res://src/ui/CreditsSequence.gd")
## DERIVED from the ladder the player actually drives, never copied (@cowir-controller): a copy
## goes stale the day a preset is added, and an arm written to catch "it broke at 125%" then never
## visits the new rung. No fallback default — `SettingsMenu` carries a `class_name`, so this const
## resolves at PARSE time and a rename gives EC=3 (nothing ran), which is louder than any floor.
const PRESETS: Array = SettingsMenu.TEXT_SIZE_PRESETS
## @cowir-adhoc's alternative is to PIN a local copy against SettingsMenu, which reds when a
## preset is added instead of sweeping it silently. Deriving is chosen here because coverage then
## follows the player's ladder with no human step; the cost is the floor arm below, which an
## empty derived list would otherwise walk zero times and pass.
## ⛔ THE ROW SET DEPENDS ON THE WORLD, so world 0 alone is "real data but not ALL real data".
## `_credits_content` gates "— End of World %d —" on world > 0 (:150) and "— Continue Journey —"
## on 0 < world < 6 (:188), and CutsceneDirector._step_roll_credits is documented with world 1.
## 0 = neither row · 1 = both · 6 = only the first.
const WORLDS: Array = [0, 1, 6]

var _c: Node = null
var _orig_scale: float = 1.0


func before_each() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		_orig_scale = float(gs.text_size_scale)


func after_each() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		gs.text_size_scale = _orig_scale
	_c = null


func _build_at(scale: float, world: int = 0) -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		gs.text_size_scale = scale
	## A CanvasLayer, not a Control — it has no anchors, position or size of its own, and its
	## _ready() is `pass`, so the build is explicit. Built directly rather than through play(),
	## which starts a bed and a multi-second tween.
	_c = CreditsScript.new()
	_c._world = world
	add_child_autofree(_c)
	await wait_frames(2)
	_c._build_ui()
	await wait_frames(2)


## The rung's player-facing name, formatted from the derived preset rather than a parallel list.
func _label(i: int) -> String:
	return "%d%%" % int(round(float(PRESETS[i]) * 100.0))


func _rows() -> Array:
	var out: Array = []
	## Rows live under _scroll_root; the skip hint is a DIRECT child and is deliberately excluded.
	for c in _c.get_children():
		for g in c.get_children():
			## Same predicate as _authored_rows(): strip_edges, so a whitespace-only row cannot
			## make the two filters disagree and break the index pairing.
			if g is Label and str((g as Label).text).strip_edges() != "":
				out.append(g)
	return out


## WORD_SMART's own break flags, the same three the src measures with. Measuring with
## GRAPHEME_BOUND instead counts fewer lines than the Label draws (@cowir-autogrind).
const WRAP_FLAGS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE


## The width a line may use: the screen less the margin kept at each side.
func _text_width() -> float:
	var w: float = float(_c._viewport_size().x)
	return w - 2.0 * roundf(w * CreditsScript.SIDE_MARGIN)


## The DRAWN height: multiline, at the label's real width, with the node's own flags. Rows wrap
## above 125%, so a single-line extent understates this and a fit arm using it is blind.
func _drawn_h(l: Label) -> float:
	var f: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	if f == null or fs <= 0:
		return 0.0
	return f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER,
		_text_width(), fs, -1, WRAP_FLAGS).y


## Glyph extent from the font that draws it — ascent plus descent, not a Control rect.
func _extent(l: Label) -> float:
	var f: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	if f == null or fs <= 0:
		return 0.0
	return f.get_ascent(fs) + f.get_descent(fs)


## The non-empty authored rows, IN BUILD ORDER. The builder makes one Label per row in that
## order, so pairing by INDEX removes the exact-text match my first version used — a trim, a
## prefix or a duplicated string silently dropped a row there and the small floor still passed
## (@cowir-adhoc's hollow-arm shape: 4 silent continues behind a control at 45% of the true
## denominator; mine was a floor of 2 against ~20 rows, so 10%).
func _authored_rows() -> Array:
	var out: Array = []
	for row in _c._credits_content(_c._world):
		if str(row.text).strip_edges() == "":
			continue
		out.append(row)
	return out


## Rows as built, sorted top to bottom — the same order _authored_rows() returns.
func _rows_in_order() -> Array:
	var r: Array = _rows()
	r.sort_custom(func(a, b): return (a as Label).position.y < (b as Label).position.y)
	return r


## Pairs each built label with its authored row, and REFUSES a partial pairing rather than
## skipping. A derived denominator: adding a row cannot leave a round-number control behind.
func _paired(label_for: String) -> Array:
	var authored: Array = _authored_rows()
	var built: Array = _rows_in_order()
	assert_eq(built.size(), authored.size(),
		"%s: built %d non-empty rows, authored %d — a silent skip would hide here" % [
			label_for, built.size(), authored.size()])
	assert_gt(authored.size(), 10,
		"%s: only %d authored rows derived; the corpus is not the real one" % [label_for, authored.size()])
	var out: Array = []
	for i in mini(built.size(), authored.size()):
		out.append({"label": built[i], "row": authored[i]})
	return out


func test_control_the_ladder_itself_is_the_players() -> void:
	## A DERIVED ladder can arrive empty or wrong, and then every preset loop in this file iterates
	## zero times and passes. This arm judges the ladder before anything measures through it.
	assert_gt(PRESETS.size(), 2, "the preset ladder derived %d rungs" % PRESETS.size())
	assert_true(PRESETS.has(1.0), "the ladder has no 100%% rung: %s" % [PRESETS])
	assert_gt(float(PRESETS.max()), 1.0, "the ladder tops out at %s, so nothing scales up" % [PRESETS.max()])
	## ⛔ ASCENDING IS LOAD-BEARING, not cosmetic (@cowir-overworld pinned the same thing):
	## test_the_roll_scrolls_far_enough asserts the extent NEVER SHRINKS between rungs, and bounds
	## the LAST rung's extent by `base * PRESETS.max()`. Both are only meaningful on a sorted
	## ladder -- reorder it and a CORRECT tree reds, which is the coincidental-value ratchet one
	## layer out from the assertion. Pinned here so the reorder reds THIS arm by name instead.
	var ascending: Array = PRESETS.duplicate()
	ascending.sort()
	assert_eq(ascending, PRESETS as Array,
		"the ladder is not ascending (%s); the extent arms below assume it is" % [PRESETS])
	## ⛔ NOT `_label(0) == "%d%%" % PRESETS[0] * 100` — that restates _label's own body and is a
	## clause that cannot fail. These two can: a label that collapses across rungs would make every
	## failure message below name the wrong size, and the 100% rung is the one with a known name.
	var seen: Dictionary = {}
	for i in PRESETS.size():
		seen[_label(i)] = true
	assert_eq(seen.size(), PRESETS.size(),
		"%d rungs collapse to %d labels, so a failure message cannot name its own size" % [
			PRESETS.size(), seen.size()])
	assert_eq(_label(PRESETS.find(1.0)), "100%", "the 1.0 rung is labelled %s" % _label(PRESETS.find(1.0)))


func test_control_the_roll_builds_rows_at_every_size() -> void:
	## Without this, every arm below could walk an empty list and pass having measured nothing.
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		assert_gt(_rows().size(), 2,
			"PRECONDITION: Text Size %s built %d credit rows" % [_label(i), _rows().size()])


func test_one_hundred_percent_and_below_are_unchanged() -> void:
	## The layout factor is floored at 1.0, so every rung at or below 100% must place rows exactly
	## as before — derived from the ladder, so a new sub-unity preset is covered without an edit.
	## FLOOR first: without _ui_scale this arm aborts before asserting and scores Risky rather
	## than naming the missing symbol.
	await _build_at(1.0)
	assert_true(_c.has_method("_ui_scale"),
		"CreditsSequence._ui_scale() is MISSING — this arm cannot measure the layout factor")
	var at_or_below: Array = PRESETS.filter(func(p): return float(p) <= 1.0)
	assert_gt(at_or_below.size(), 1,
		"DERIVATION FLOOR: only %d presets at or below 100%% — the ladder is not the real one" % at_or_below.size())
	for scale in at_or_below:
		await _build_at(float(scale))
		assert_almost_eq(_c._ui_scale(), 1.0, 0.001,
			"at %.0f%% the layout factor must still be 1.0" % [scale * 100.0])


func test_the_font_actually_grows_with_the_setting() -> void:
	## ⛔ THE LOAD-BEARING HALF, and the fit arms CANNOT substitute for it: on the unfixed tree
	## nothing scales, so nothing overflows and a fit-only guard is GREEN THROUGH THE DEFECT.
	## Measured — reverting the fix left this file at Passing 3 with no [Failed] at all.
	##
	## Baselines are an ORDERED array, not a dict keyed by text: a duplicated or reformatted
	## string silently dropped a row from the old dict and the floor still passed.
	await _build_at(1.0, 1)
	var base: Array = []
	for l in _rows_in_order():
		base.append(int((l as Label).get_theme_font_size("font_size")))
	assert_gt(base.size(), 10,
		"PRECONDITION: only %d baseline rows captured; the corpus is not the real one" % base.size())

	await _build_at(2.0, 1)
	var now_rows: Array = _rows_in_order()
	assert_eq(now_rows.size(), base.size(),
		"the row count moved between 100%% and 200%% (%d vs %d), so index pairing is invalid here" % [
			now_rows.size(), base.size()])
	var same: Array[String] = []
	for n in now_rows.size():
		var lab := now_rows[n] as Label
		var now_px: int = int(lab.get_theme_font_size("font_size"))
		if now_px <= int(base[n]):
			same.append("%s %d->%d" % [lab.text.substr(0, 16), int(base[n]), now_px])
	assert_eq(same, [], "rows whose font did NOT grow from 100%% to 200%%: %s" % [same])

	## And the skip hint, a direct child and so outside _rows().
	assert_gt(int((_c._skip_hint as Label).get_theme_font_size("font_size")), 12,
		"the skip hint's font must grow past its authored 12 at 200%%")


func test_the_gap_the_layout_leaves_each_row_is_max_authored_drawn_plus_pad() -> void:
	## THE MECHANISM, read off POSITIONS rather than rects. A Label with autowrap and no clip_text
	## computes its minimum at the FREED width, so `size = Vector2(1280, 36)` clamps up to ~1023 —
	## two earlier versions of this arm read `size.y` and were wrong in opposite directions. The
	## budget is only observable in the GAP, which `y += band + pad` produces.
	##
	## Paired by INDEX via _paired(), so there is no text match to fail silently and no `continue`:
	## a row that cannot be paired fails the denominator assert instead of vanishing.
	for w in WORLDS:
		for i in PRESETS.size():
			await _build_at(PRESETS[i], int(w))
			var us: float = _c._ui_scale()
			var pairs: Array = _paired("w%d %s" % [int(w), _label(i)])
			for n in range(pairs.size() - 1):
				var a := pairs[n]["label"] as Label
				var b := pairs[n + 1]["label"] as Label
				var row: Dictionary = pairs[n]["row"]
				var authored: float = float(row.size.y) * us
				var pad: float = float(row.get("pad", 10)) * us
				var want: float = maxf(authored, _drawn_h(a)) + pad
				assert_almost_eq(b.position.y - a.position.y, want, 1.5,
					"w%d %s: the gap after '%s' is %.0f, must be max(authored %.0f, drawn %.0f) + pad %.0f" % [
						int(w), _label(i), a.text.substr(0, 18), b.position.y - a.position.y,
						authored, _drawn_h(a), pad])


func test_the_wrapping_path_is_actually_reached_at_the_large_presets() -> void:
	## ⛔ MY FIRST VERSION OF THIS ARM ASSERTED THAT NOTHING WRAPS, AND IT RED: measured 889 px of
	## 1280 at 100% but 1332 at 150% and 1774 at 200%. That falsified the premise my earlier
	## single-line fit arm rested on, and the fix now measures multiline because of it.
	##
	## So the claim is inverted: the multiline branch must be REACHED, or `maxf` is dead code and
	## every arm above passes on the authored literal alone.
	var wrapped_at_200: int = 0
	for i in PRESETS.size():
		await _build_at(PRESETS[i], 1)
		var budget: float = _text_width()
		assert_gt(budget, 100.0, "SCOPE control: viewport width read back %.0f" % budget)
		var widest: float = 0.0
		var widest_text: String = ""
		for l in _rows():
			var lab := l as Label
			var f: Font = lab.get_theme_font("font")
			var fs: int = lab.get_theme_font_size("font_size")
			if f == null or fs <= 0:
				continue
			var one_line: float = f.get_string_size(lab.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if one_line > widest:
				widest = one_line
				widest_text = lab.text
			if PRESETS[i] == 2.0 and one_line > budget:
				wrapped_at_200 += 1
		print("[CREDITS-WRAP] %s widest unwrapped line %.0f px of %.0f (margin %.0f) '%s'" % [
			_label(i), widest, budget, budget - widest, widest_text.substr(0, 34)])
	assert_gt(wrapped_at_200, 0,
		"no row exceeds the label width at 200%%, so the multiline branch is never exercised and the maxf is dead")


func test_every_line_keeps_clear_of_the_screen_edges() -> void:
	## At 200% the Godot line was drawn from x=2 to x=1273 of 1280; a TV that crops its edges cuts that. The words are
	## centred in their label, so a label inside the margins, no narrower than its widest wrapped line, keeps them in.
	for i in PRESETS.size():
		await _build_at(PRESETS[i], 1)
		var screen: float = float(_c._viewport_size().x)
		assert_gt(_rows().size(), 10, "%s: the real roll was built" % _label(i))
		for l in _rows():
			var lab := l as Label
			var drawn: float = lab.get_theme_font("font").get_multiline_string_size(lab.text, HORIZONTAL_ALIGNMENT_CENTER,
				lab.size.x, lab.get_theme_font_size("font_size"), -1, WRAP_FLAGS).x
			var left: float = lab.position.x + (lab.size.x - drawn) / 2.0
			assert_gte(left, screen * 0.04, "%s: '%s' starts %.0f px from the left edge" % [_label(i), lab.text.substr(0, 24), left])
			assert_lte(left + drawn, screen * 0.96, "%s: '%s' ends at %.0f of %.0f" % [_label(i), lab.text.substr(0, 24), left + drawn, screen])


func test_the_skip_hint_keeps_clear_of_the_screen_edges() -> void:
	## It ended 42 px from the right edge at 200%. Measured on the drawn words, not the box: right-aligned, so the words
	## end where the box ends, and a box too narrow for its words would spill past it.
	for i in PRESETS.size():
		await _build_at(PRESETS[i], 1)
		var vp: Vector2 = _c._viewport_size()
		var hint := _c._skip_hint as Label
		var f: Font = hint.get_theme_font("font")
		var w: float = f.get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
		var right: float = hint.position.x + hint.size.x
		assert_lte(right, vp.x * 0.96, "%s: 'Skip' ends at %.0f of %.0f" % [_label(i), right, vp.x])
		assert_lte(hint.position.y + hint.size.y, vp.y * 0.96, "%s: the hint's foot is at %.0f of %.0f" % [_label(i), hint.position.y + hint.size.y, vp.y])
		assert_gte(right - w, vp.x * 0.04, "%s: the words ('%s', %.0f px) start inside the screen" % [_label(i), hint.text, w])


func test_no_credit_line_is_drawn_through_the_next() -> void:
	## The consequence arm: consecutive rows must not overlap once the fonts scale.
	for w in WORLDS:
		for i in PRESETS.size():
			await _build_at(PRESETS[i], int(w))
			var rows: Array = _rows()
			rows.sort_custom(func(a, b): return (a as Label).position.y < (b as Label).position.y)
			var pairs: int = 0
			for n in range(rows.size() - 1):
				var a := rows[n] as Label
				var b := rows[n + 1] as Label
				pairs += 1
				assert_lte(a.position.y + _drawn_h(a), b.position.y + 0.5,
					"Text Size %s: '%s' ends %.0f and '%s' starts %.0f" % [
						_label(i), a.text.substr(0, 18), a.position.y + _drawn_h(a),
						b.text.substr(0, 18), b.position.y])
			assert_gt(pairs, 1, "PRECONDITION: only %d row pairs at %s" % [pairs, _label(i)])


func test_the_roll_scrolls_far_enough_to_show_its_last_line() -> void:
	## THE CONSEQUENCE THE PLAYER FEELS, and it was unguarded: `_scroll_and_wait` takes BOTH its
	## distance and its tween target from `custom_minimum_size.y`, so if that extent stops tracking
	## the rows the roll ends with lines still below the screen — fonts correct, content cut.
	##
	## `_scroll_root.size`'s 2000 literal is NOT that extent (1356 px of content at 100%, 2712 at
	## 200%, and nothing clips), which is why this arm reads custom_minimum_size and not the rect.
	var prev: float = 0.0
	for i in PRESETS.size():
		await _build_at(PRESETS[i], 1)
		var extent: float = float(_c._scroll_root.custom_minimum_size.y)
		var rows: Array = _rows_in_order()
		assert_gt(rows.size(), 10, "%s: only %d rows to measure" % [_label(i), rows.size()])
		var last := rows[rows.size() - 1] as Label
		assert_lte(last.position.y + _drawn_h(last), extent + 0.5,
			"%s: the last line ends at %.0f but the roll only scrolls %.0f — it would be cut off" % [
				_label(i), last.position.y + _drawn_h(last), extent])
		assert_gte(extent, prev,
			"%s: the scroll extent SHRANK to %.0f from %.0f at the rung below" % [_label(i), extent, prev])
		prev = extent
	## And it must actually have GROWN across the ladder, or the monotonic assert above is pinning a
	## constant. ⛔ NOT `prev > base * 1.5` — 1.5 is a fact about today's ladder topping out at 2.0,
	## and a ladder topping at 1.25 would red this on a correct tree (the coincidental-value ratchet).
	## Derived from the ladder's own top instead, and `>=` rather than `==` because wrapped rows add
	## height beyond the linear factor.
	await _build_at(1.0, 1)
	var base: float = float(_c._scroll_root.custom_minimum_size.y)
	var top: float = maxf(1.0, float(PRESETS.max()))
	assert_gt(base, 0.0, "the 100%% extent read back %.0f" % base)
	assert_gte(prev, base * top - 1.0,
		"the extent is %.0f at the top rung; scaling %.0f by the ladder's own top (%.2f) needs %.0f" % [
			prev, base, top, base * top])


func test_every_line_a_player_reads_draws_at_the_large_step_at_one_hundred_percent() -> void:
	## The pixel face snaps: a size draws round(size / 9) x its glyphs (UiFont.scale_for). The row table built the
	## licence lines, the pipelines and the artist's credit at 12 and 13, which drew at 1x, about 7 px tall, at 100%.
	## CONTROL first, so this arm judges the face the game really draws with and not a constant.
	## Derived from the face, not 13/14 (codex-sq-review 2026-12-30: at COWIR_UIFONT_NOMINAL=10 the 2x step starts at 15).
	var step: int = UiFont.body_px()
	assert_eq(UiFont.scale_for(step - 1), 1, "CONTROL: %d draws at the small step on this face (else this arm proves nothing)" % (step - 1))
	assert_eq(UiFont.scale_for(step), 2, "CONTROL: %d draws at the large step on this face" % step)
	await _build_at(1.0, 1)
	var read := 0
	for l in _rows():
		var lab := l as Label
		if lab.text.strip_edges() == "":
			continue
		read += 1
		var fs: int = lab.get_theme_font_size("font_size")
		assert_gte(fs, step, "'%s' is built at %d, under this face's readable %d" % [lab.text.substr(0, 32), fs, step])
		assert_gte(UiFont.scale_for(fs), 2, "'%s' draws at %dx at 100%%" % [lab.text.substr(0, 32), UiFont.scale_for(fs)])
	assert_gt(read, 10, "the real roll was built (%d read lines)" % read)
