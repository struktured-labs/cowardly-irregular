extends GutTest

## A level-up victory card's top line overflowed its card at large Text Sizes, and only AFTER the
## EXP counter finished counting up — the card is built with "Name  +0 EXP" (which fits at every
## preset) and tweened to "Name  +99999 EXP  ★ Lv.11". Measured overflow past the card, before:
##
##                                 100%   125%   150%   200%
##   Fighter  +99  (no level-up)   -176   -152   -122    -77
##   Fighter  +999   ★ Lv.11       -113    -76    -26    +49
##   Scriptweaver +999  ★ Lv.11     -76    -29    +32   +124
##   Scriptweaver +99999 ★ Lv.11    -61    -11    +55   +154
##
## The driver is the `★ Lv.N` suffix, not the EXP digits: with no level-up nothing overflows at any
## preset. `Scriptweaver` is the longest job name in jobs.json and a level-up is the common case
## after a boss.
##
## CARD_W/CARD_H now scale with Text Size, CAPPED against the room left UNDER the loot strip, so
## the column reads title -> strip -> cards at every size. Measured cap: 1.159 at 200%.
##
## The strip's rect is reserved BEFORE `_build_loot_strip` awaits its layout frame. Reordering the
## two build calls was not enough on its own: that function returns at its `await`, so `_strip_rect`
## was still set a frame after the cards had been placed.
##
## ⚠️ `_title_rest` IS NOT IN THESE ARMS and that is deliberate — it is where the title sits BEFORE
## it docks, mid-screen, and every card passes through it during the slam. The settled layout is
## what a player reads, so the arms pin the DOCKED title and the strip.
##
## WIDTH AND HEIGHT ARE BOUNDED BY DIFFERENT THINGS, so they scale separately. The stack is
## height-constrained — five cards must fit between the loot strip and the bottom bar, which is the
## 1.159 cap at 200% — while the width had most of the screen spare: the column ends at x=560 of
## 1280 at 100%. Scaling width by the FULL text scale makes the worst authored line fit UNTRIMMED
## at every preset (-186px of slack at 200%), so the ★ Lv.N badge survives. The word-ellipsis stays
## as a backstop for a string longer than anything authored today.
##
## The card's RIGHT edge is anchored to the party sprite minus a fixed gap, so growing a card moves
## its LEFT edge toward the battle log rather than its right edge off the screen.

const OverlayScript = preload("res://src/battle/VictoryOverlay.gd")
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]
const LABELS: Array = ["80%", "100%", "125%", "150%", "200%"]
## What VictoryOverlay builds once the EXP counter lands, with the corpus worst case in it.
const WORST_TOP := "Scriptweaver  +99999 EXP  ★ Lv.11"
const WORST_HEAD := "Scriptweaver  +99999 EXP"


## The worst line as this overlay finishes it: the star names the level only when no LV chip shows.
func _worst_top(o: Control) -> String:
	return WORST_HEAD + o._star(11) if o.has_method("_star") else WORST_TOP

var _orig_scale: float = 1.0


class FakeScene extends Node2D:
	var party_sprite_nodes: Array = []
	var party_animators: Array = []


func before_each() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		_orig_scale = float(gs.text_size_scale)


func after_each() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		gs.text_size_scale = _orig_scale


func _scene() -> FakeScene:
	var sc := FakeScene.new()
	add_child_autofree(sc)
	var xs := [860.0, 900.0, 840.0, 800.0, 760.0]
	var ys := [150.0, 260.0, 360.0, 450.0, 560.0]
	for i in 5:
		var s := Node2D.new()
		s.position = Vector2(xs[i], ys[i])
		sc.add_child(s)
		sc.party_sprite_nodes.append(s)
	return sc


## Five level-ups with the longest job name and a 5-digit award — the corpus worst case.
func _results() -> Dictionary:
	var cr: Array = []
	for i in 5:
		cr.append({"name": "Scriptweaver", "job_name": "fighter", "is_alive": true,
			"exp_gained": 99999, "job_exp_before": 40, "exp_to_next": 200,
			"leveled_up": true, "job_level": 11, "job_exp": 30, "stat_gains": {"HP": 46}})
	return {"char_results": cr, "total_gold": 999999, "item_drops": [], "bonuses": [], "injuries": []}


func _overlay_at(scale: float) -> Control:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs != null and "text_size_scale" in gs:
		gs.text_size_scale = scale
	var sc := _scene()
	var o = OverlayScript.new()
	sc.add_child(o)
	o.build(_results(), sc)
	await wait_frames(4)
	return o


## Found by STRUCTURE — a card is the Control that owns a "TopLine" — not by a width threshold.
## A `custom_minimum_size.x > 300` finder silently returns nothing once the cards are smaller than
## the threshold, which turned a mutation's real failure into a bare "cards must exist".
func _cards(o: Node, out: Array) -> void:
	for c in o.get_children():
		if c is Control and (c as Control).find_child("TopLine", true, false) != null:
			out.append(c)
		else:
			_cards(c, out)


func test_control_five_cards_are_built_at_every_size() -> void:
	for i in PRESETS.size():
		var o: Control = await _overlay_at(PRESETS[i])
		var cards: Array = []
		_cards(o, cards)
		assert_eq(cards.size(), 5, "Text Size %s must build one card per party member" % [LABELS[i]])


func test_at_and_below_one_hundred_percent_the_card_grows_only_for_its_read_step() -> void:
	## Was "pixel-identical at 100%"; the read step (cowir-main 41230, option A) grows the card, never past CARD_W_READ_MAX and never below the literal.
	for scale in [0.8, 1.0]:
		var o: Control = await _overlay_at(scale)
		assert_almost_eq(o._cscale, 1.0, 0.0001,
			"at Text Size %.0f%% the height scale must not grow; content height comes from the measured card" % [scale * 100.0])
		assert_gte(o._cw(), OverlayScript.CARD_W, "a card never narrows below the literal")
		assert_lte(o._cw(), OverlayScript.CARD_W_READ_MAX + 0.5, "the read step alone stops at CARD_W_READ_MAX; past it the gains line wraps")
		assert_gte(o._ch(), OverlayScript.CARD_H, "a card never shortens below the literal")


func test_the_post_tween_top_line_is_never_drawn_outside_its_card() -> void:
	## THE DEFECT. Measured on the FINAL string, not the "+0 EXP" the card is built with — the
	## initial text fits at every preset, which is why this never showed in a static shot.
	##
	## ⚠️ Drawn width, not content width: where the label clips, its box IS what reaches the screen.
	## Asking the font for the content width unconditionally would report the TRIM as an overflow.
	for i in PRESETS.size():
		var o: Control = await _overlay_at(PRESETS[i])
		var cards: Array = []
		_cards(o, cards)
		assert_gt(cards.size(), 0, "PRECONDITION: cards must exist")
		for c in cards:
			var top: Label = (c as Control).find_child("TopLine", true, false)
			assert_not_null(top, "CONTROL: each card must have a TopLine")
			if top == null:
				continue
			var f: Font = top.get_theme_font("font")
			var fs: int = top.get_theme_font_size("font_size")
			if f == null or fs <= 0:
				continue
			var drawn: float = top.size.x if top.clip_text \
				else f.get_string_size(_worst_top(o), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			assert_lte(drawn, top.size.x,
				"Text Size %s: the finished line draws %.0f px in a %.0f px box" % [
					LABELS[i], drawn, top.size.x])
			assert_lte(top.global_position.x + top.size.x,
				(c as Control).global_position.x + (c as Control).size.x + 0.5,
				"Text Size %s: the top line's box ends outside its card" % [LABELS[i]])


func test_growth_alone_holds_the_whole_line_at_every_size() -> void:
	## What the GROWTH buys, and the reason the badge survives: at EVERY preset the worst authored
	## line fits with nothing cut, so the trim never fires on anything the game can produce today.
	## Before the width was scaled this failed at 200% by 101px and the "★ Lv.11" was the tail that
	## got dropped.
	for i in PRESETS.size():
		var o: Control = await _overlay_at(PRESETS[i])
		var cards: Array = []
		_cards(o, cards)
		for c in cards:
			var top: Label = (c as Control).find_child("TopLine", true, false)
			if top == null:
				continue
			var f: Font = top.get_theme_font("font")
			var fs: int = top.get_theme_font_size("font_size")
			if f == null or fs <= 0:
				continue
			var need: float = f.get_string_size(_worst_top(o), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			assert_lte(need, top.size.x,
				"Text Size %s: the finished line needs %.0f px untrimmed and its box is %.0f" % [
					LABELS[i], need, top.size.x])


func test_the_five_card_stack_stays_on_screen_and_apart() -> void:
	for i in PRESETS.size():
		var o: Control = await _overlay_at(PRESETS[i])
		var cards: Array = []
		_cards(o, cards)
		var rects: Array = []
		for c in cards:
			var cc := c as Control
			rects.append(Rect2(cc.global_position, cc.size))
			assert_lte(cc.global_position.y + cc.size.y, 720.0,
				"Text Size %s: a card ends at %.0f, past the 720px screen" % [
					LABELS[i], cc.global_position.y + cc.size.y])
		for a2 in rects.size():
			for b2 in range(a2 + 1, rects.size()):
				assert_false((rects[a2] as Rect2).intersects(rects[b2] as Rect2),
					"Text Size %s: cards %d and %d overlap" % [LABELS[i], a2, b2])


func test_no_card_touches_the_docked_title_or_the_loot_strip() -> void:
	## The column is title -> loot strip -> cards, each strictly below the last, at EVERY size.
	## Before this, the top card was drawn through the VICTORY title at 200% and the strip sat
	## across the card 1/2 seam covering "LEVEL UP! HP +46".
	for i in PRESETS.size():
		var o: Control = await _overlay_at(PRESETS[i])
		var cards: Array = []
		_cards(o, cards)
		assert_gt(cards.size(), 0, "PRECONDITION: cards must exist")
		var strip := o.find_child("LootStrip", true, false) as Control
		assert_not_null(strip, "CONTROL: this fixture must produce a loot strip to clear")
		for c in cards:
			var cc := c as Control
			var r := Rect2(cc.global_position, cc.size)
			if o._title_docked.has_area():
				assert_false(r.intersects(o._title_docked),
					"Text Size %s: a card overlaps the docked title" % [LABELS[i]])
			if strip != null:
				assert_false(r.intersects(Rect2(strip.global_position, strip.size)),
					"Text Size %s: a card overlaps the loot strip" % [LABELS[i]])


func test_the_card_column_lands_where_it_always_did_at_one_hundred_percent() -> void:
	## cowin-main's first condition, pinned as POSITIONS rather than only as a scale factor: the
	## scale being 1.0 does not by itself prove nothing moved. Measured on unmodified main, and the
	## first version of this change shifted them 3px by raising a clamp that places no card at all.
	var o: Control = await _overlay_at(1.0)
	var cards: Array = []
	_cards(o, cards)
	var ys: Array = []
	for c in cards:
		ys.append(int(round((c as Control).global_position.y)))
	ys.sort()
	## RE-MEASURED 2026-11-29 for the 16-bit card pass (struktured: "larger"): CARD_H 74 -> 82, so the
	## pitch is 90 instead of 82. The column's CENTRE is unchanged (the middle card's centre is still
	## y=356: 319+37 before, 315+41 now), which is the property the old pin was really holding.
	## The read step makes cards taller (cowir-main 41230), so the property kept is the one this pin always held: the column's CENTRE.
	var mid: Control = null
	for c in cards:
		if int(round((c as Control).global_position.y)) == ys[2]:
			mid = c
	assert_not_null(mid, "CONTROL: the middle card was found")
	## Centred on y=356 unless the taller column would reach up into the title; then it sits right under it.
	if mid != null:
		var held_under_title: bool = absf(float(ys[0]) - o._stack_top()) <= 1.0
		var centre: float = mid.global_position.y + o._ch() / 2.0
		assert_true(absf(centre - 356.0) <= 1.0 or (held_under_title and centre > 356.0),
			"the 100%% column is centred on y=356 or held just under the title (top %.0f), got cards at %s, height %.0f" % [o._stack_top(), str(ys), o._ch()])
	assert_gt(o._cw(), OverlayScript.CARD_W, "at 100%% the read step draws 2x, so the card is wider than its 1x CARD_W")


func test_the_cap_actually_binds_at_the_largest_size() -> void:
	## Without this the cap is untested: a scale that simply followed the font would satisfy every
	## arm above EXCEPT the stack one, and a reader could not tell the cap was doing anything.
	var o: Control = await _overlay_at(2.0)
	assert_gt(o._raw_text_scale(), o._cscale,
		"at 200%% the requested scale (%.3f) must be capped below it, got %.3f" % [
			o._raw_text_scale(), o._cscale])
	assert_gt(o._cscale, 1.0, "and the cards must still have grown, got %.3f" % [o._cscale])


func test_the_top_line_trims_on_a_word_when_even_the_grown_card_is_too_small() -> void:
	## The LAST resort, and only after growth. At the capped 200% scale the worst authored line
	## needs ~101px more than the card can give, so the line has to end somewhere — on a word, with
	## an ellipsis, rather than drawn across the card's border.
	var o: Control = await _overlay_at(2.0)
	var cards: Array = []
	_cards(o, cards)
	assert_gt(cards.size(), 0, "PRECONDITION: cards must exist")
	for c in cards:
		var top: Label = (c as Control).find_child("TopLine", true, false)
		if top == null:
			continue
		assert_true(top.clip_text,
			"the top line must clip, or its width is undone by its own minimum size")
		assert_eq(top.text_overrun_behavior, TextServer.OVERRUN_TRIM_WORD_ELLIPSIS,
			"and must trim on a WORD boundary, so a number is not cut in half")


func test_the_cards_stay_on_screen_horizontally() -> void:
	## Width is no longer held down by the height cap, so the horizontal bound needs its own arm.
	for i in PRESETS.size():
		var o: Control = await _overlay_at(PRESETS[i])
		var cards: Array = []
		_cards(o, cards)
		assert_gt(cards.size(), 0, "PRECONDITION: cards must exist")
		for c in cards:
			var cc := c as Control
			assert_gte(cc.global_position.x, 0.0,
				"Text Size %s: a card starts off the left of the screen" % [LABELS[i]])
			assert_lte(cc.global_position.x + cc.size.x, 1280.0,
				"Text Size %s: a card ends at %.0f, past the 1280px screen" % [
					LABELS[i], cc.global_position.x + cc.size.x])


func test_width_follows_the_text_and_height_follows_the_fit_cap() -> void:
	## The split itself. Tying width to the HEIGHT cap is what forced the trim, and a single scale
	## would satisfy every other arm here except the untrimmed one — so this names the mechanism.
	var o: Control = await _overlay_at(2.0)
	assert_gte(o._wscale, o._raw_text_scale() - 0.001,
		"width must follow at least the full text scale (%.3f), got %.3f" % [o._raw_text_scale(), o._wscale])
	assert_lt(o._cscale, o._raw_text_scale(),
		"height must still be held by the fit cap, got %.3f" % [o._cscale])
	assert_gt(o._wscale, o._cscale,
		"and width must be free to exceed the height cap, got w=%.3f h=%.3f" % [o._wscale, o._cscale])
