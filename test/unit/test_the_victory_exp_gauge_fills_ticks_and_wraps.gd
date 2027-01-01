extends GutTest

## struktured 2026-11-29, on the post-victory EXP cards: "it should make a noise as the exp bar goes up
## from the xperience u gained, it should go back to 0 if u level and a satisfying sound or jingle should
## play when the player levels up ... a fun satisfying meter that animates".
##
## DRIVEN, not read: the overlay is built and its tweens are stepped by hand at 60 fps (custom_step, no
## frame is awaited, so nothing else advances them), and the gauge's ratio and the overlay's meter_cues
## are sampled every step. So "the bar reaches full, then 0" is a measured trajectory, and "ticks play
## during the fill" is a timestamp inside a filling window, not a string in the source.

const OverlayScript = preload("res://src/battle/VictoryOverlay.gd")
const DT := 1.0 / 60.0

## A plain fill: Lv2 at 60/200, +80 -> 140/200, no level.
const PLAIN := {"name": "Rogue", "is_alive": true, "job_name": "rogue", "job_level": 2, "job_level_before": 2,
	"exp_gained": 80, "job_exp_before": 60, "exp_to_next": 200, "leveled_up": false, "job_exp": 140,
	"stat_gains": {}, "learned_abilities": []}
## One level: Lv3 at 240/300, +100 -> Lv4 at 40/400.
const ONE := {"name": "Fighter", "is_alive": true, "job_name": "fighter", "job_level": 4, "job_level_before": 3,
	"exp_gained": 100, "job_exp_before": 240, "exp_to_next": 300, "leveled_up": true, "job_exp": 40,
	"stat_gains": {"HP": 30, "ATK": 3}, "learned_abilities": []}
## Two levels: Lv3 at 250/300, +480 -> 50 to Lv4, 400 through Lv4, 30 into Lv5.
const TWO := {"name": "Mage", "is_alive": true, "job_name": "mage", "job_level": 5, "job_level_before": 3,
	"exp_gained": 480, "job_exp_before": 250, "exp_to_next": 300, "leveled_up": true, "job_exp": 30,
	"stat_gains": {"MP": 12, "MAG": 6}, "learned_abilities": []}

var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = Engine.time_scale
	Engine.time_scale = 1.0


func after_each() -> void:
	Engine.time_scale = _saved_scale


func _results(crs: Array) -> Dictionary:
	return {"char_results": crs, "total_gold": 0, "item_drops": [], "injuries": [], "bonuses": []}


func _build(crs: Array, scene = null) -> VictoryOverlay:
	var o: VictoryOverlay = OverlayScript.new()
	add_child_autofree(o)
	o.set_process(false)  # the test is the clock
	o.build(_results(crs), scene)
	return o


func _cards(o: Node) -> Array:
	var out: Array = []
	for c in o.get_children():
		if c is PanelContainer and c.find_child("TopLine", true, false) != null:
			out.append(c)
	return out


func _meter(card: Node) -> PixelExpMeter:
	return card.find_child("BarFill", true, false) as PixelExpMeter


## Steps every live tween and the meter metronome by DT for `seconds`. Returns one sample per step:
## {t, ratios[], lv[], filling (any gauge filling BEFORE this step's tick), cues_before, cues_after}.
func _run(o: VictoryOverlay, seconds: float) -> Array:
	var samples: Array = []
	var cards := _cards(o)
	var t := 0.0
	while t < seconds:
		for tw in o._tweens.duplicate():
			if tw and tw.is_valid() and tw.is_running():
				tw.pause()
			if tw and tw.is_valid():
				tw.custom_step(DT)
		var filling := false
		for g in o._gauges:
			filling = filling or bool(g["filling"])
		var before: int = o.meter_cues.size()
		o._tick_meters(DT)
		var ratios: Array = []
		var lvs: Array = []
		var chip_colors: Array = []
		for c in cards:
			var m := _meter(c)
			ratios.append(m.ratio if m else -1.0)
			var lv: Label = c.find_child("LvChip", true, false)
			lvs.append(lv.text if lv else "")
			chip_colors.append(lv.get_theme_color("font_color") if lv else Color.TRANSPARENT)
		samples.append({"t": t, "ratios": ratios, "lv": lvs, "chip_colors": chip_colors, "filling": filling,
			"cues_before": before, "cues_after": o.meter_cues.size()})
		t += DT
	return samples


func _series(samples: Array, i: int) -> Array:
	var out: Array = []
	for s in samples:
		out.append(float(s["ratios"][i]))
	return out


## How many times the series sits at FULL and later at EMPTY (one wrap each).
func _wraps(series: Array) -> int:
	var n := 0
	var armed := false
	for r in series:
		if r >= 0.999:
			armed = true
		elif armed and r <= 0.001:
			n += 1
			armed = false
	return n


func _keys(o: VictoryOverlay, prefix: String) -> Array:
	var out: Array = []
	for c in o.meter_cues:
		if str(c[0]).begins_with(prefix):
			out.append(c)
	return out


# ---- the plan, pure -------------------------------------------------------------------------

func test_the_plan_reads_the_award_and_changes_none_of_it() -> void:
	var p := OverlayScript.exp_fill_plan(PLAIN)
	assert_almost_eq(float(p["start"]), 0.3, 0.0001, "starts at job_exp_before / exp_to_next")
	assert_eq(int(p["wraps"]), 0)
	assert_almost_eq(float(p["end"]), 0.7, 0.0001)
	assert_eq(p["exp"], [80])
	var one := OverlayScript.exp_fill_plan(ONE)
	assert_almost_eq(float(one["start"]), 0.8, 0.0001)
	assert_eq(int(one["wraps"]), 1)
	assert_eq(one["levels"], [4])
	assert_almost_eq(float(one["end"]), 0.1, 0.0001, "settles on job_exp / (job_level*100)")
	assert_eq(one["exp"], [60, 40])
	var two := OverlayScript.exp_fill_plan(TWO)
	assert_eq(int(two["wraps"]), 2, "two levels gained, two wraps")
	assert_eq(two["levels"], [4, 5])
	assert_eq(two["exp"], [50, 400, 30], "the rest of Lv3, all of Lv4, the remainder")
	assert_almost_eq(float(two["end"]), 0.06, 0.0001)


func test_an_old_result_without_the_level_before_wraps_once() -> void:
	var old := ONE.duplicate()
	old.erase("job_level_before")
	old["job_level"] = 11  # the shot fixture's shape: no before-level, a far level
	var p := OverlayScript.exp_fill_plan(old)
	assert_eq(int(p["wraps"]), 1, "without job_level_before the card shows one level-up, as it did before")
	var sum := 0
	for e in p["exp"]:
		sum += int(e)
	assert_eq(sum, int(old["exp_gained"]), "the roll-up still totals the award")


func test_a_huge_multi_level_award_caps_the_wraps_not_the_level() -> void:
	var big := {"name": "X", "is_alive": true, "job_level": 12, "job_level_before": 2, "exp_gained": 7000,
		"job_exp_before": 0, "exp_to_next": 200, "leveled_up": true, "job_exp": 100}
	var p := OverlayScript.exp_fill_plan(big)
	assert_eq(int(p["wraps"]), OverlayScript.MAX_SHOWN_WRAPS)
	assert_eq(int(p["levels"][p["levels"].size() - 1]), 12, "the last shown wrap names the real level")
	var sum := 0
	for e in p["exp"]:
		sum += int(e)
	assert_eq(sum, 7000)


func _plan_for_span(span: float) -> Dictionary:
	## A no-level fill whose bump is exactly `span` of the bar (start 0, end = span, exp matches).
	var to_next := 200
	var gained: int = int(round(span * float(to_next)))
	return OverlayScript.exp_fill_plan({
		"name": "Rogue", "is_alive": true, "job_level": 2, "job_level_before": 2,
		"exp_gained": gained, "job_exp_before": 0, "exp_to_next": to_next, "leveled_up": false,
		"job_exp": gained, "stat_gains": {}, "learned_abilities": [],
	})


func test_fill_intensity_is_monotonic_in_the_bump() -> void:
	## struktured 2026-12-01: a more drastic EXP bump must be a more intense sound.
	var spans: Array = [0.0, 0.05, 0.15, 0.25, 0.4, 0.6, 0.85, 1.0, 1.4]
	var prev_i := -1.0
	var prev_interval := 99.0
	var prev_gain := -99.0
	var prev_layers := -1
	for span in spans:
		var plan: Dictionary
		if span <= 1.0:
			plan = _plan_for_span(span)
		else:
			## A two-level award is bigger than one bar and must still cap at 1, not drop.
			plan = OverlayScript.exp_fill_plan(TWO)
		var i: float = OverlayScript.fill_intensity(plan)
		if span <= 1.0:
			assert_almost_eq(i, clampf(span, 0.0, 1.0), 0.02, "span %.2f should map to itself, got %.3f" % [span, i])
		else:
			assert_eq(i, 1.0, "a multi-level award is max intensity, got %.3f" % i)
		assert_true(i >= prev_i - 0.0001, "intensity must not fall as the bump grows (%.3f -> %.3f at span %.2f)" % [prev_i, i, span])
		var interval: float = OverlayScript.tick_interval(i)
		var gain: float = OverlayScript.tick_gain_db(i)
		var layers: int = OverlayScript.tick_layers(i).size()
		if prev_i >= 0.0:
			assert_true(interval <= prev_interval + 0.0001, "a bigger bump must not tick slower (%.3f -> %.3f at span %.2f)" % [prev_interval, interval, span])
			assert_true(gain >= prev_gain - 0.0001, "a bigger bump must not be quieter (%.2f -> %.2f dB at span %.2f)" % [prev_gain, gain, span])
			assert_true(layers >= prev_layers, "a bigger bump must not lose its layer ( %d -> %d at span %.2f)" % [prev_layers, layers, span])
		# Pitch at the same ratio: a bigger bump is never lower.
		if prev_i >= 0.0:
			assert_true(OverlayScript.tick_pitch(0.5, i) >= OverlayScript.tick_pitch(0.5, prev_i) - 0.0001,
				"a bigger bump must not sit lower in pitch at the same fill")
		prev_i = i
		prev_interval = interval
		prev_gain = gain
		prev_layers = layers
	assert_eq(OverlayScript.fill_intensity(_plan_for_span(0.0)), 0.0, "a zero bump is intensity 0")
	assert_lt(OverlayScript.tick_interval(1.0), OverlayScript.tick_interval(0.05), "a full bar ticks faster than a sliver")
	assert_gt(OverlayScript.tick_gain_db(1.0), OverlayScript.tick_gain_db(0.05), "a full bar is louder than a sliver")
	assert_eq(OverlayScript.tick_layers(0.1), ["exp_bar_tick_ramp_lo"], "a sliver is the soft lo tick")
	assert_eq(OverlayScript.tick_layers(1.0), ["exp_bar_tick_ramp_mid", "exp_bar_tick_ramp_hi"], "a drastic bump layers mid+hi")
	## Mid-size (0.4) keeps the original 60 ms metronome so a typical award still has a run of ticks.
	assert_almost_eq(OverlayScript.tick_interval(0.4), OverlayScript.TICK_SEC, 0.0001)


func test_a_zero_gain_is_silent() -> void:
	var zero := {"name": "Rogue", "is_alive": true, "job_name": "rogue", "job_level": 2, "job_level_before": 2,
		"exp_gained": 0, "job_exp_before": 60, "exp_to_next": 200, "leveled_up": false, "job_exp": 60,
		"stat_gains": {}, "learned_abilities": []}
	assert_eq(OverlayScript.fill_intensity(OverlayScript.exp_fill_plan(zero)), 0.0)
	var o := _build([zero])
	_run(o, 3.0)
	assert_eq(o.meter_cues.size(), 0, "a 0-EXP grant must not voice the meter (got %s)" % str(o.meter_cues))
	assert_almost_eq(_meter(_cards(o)[0]).ratio, 0.3, 0.0001, "the bar stays where it was")


# ---- driven ---------------------------------------------------------------------------------

func test_a_plain_fill_starts_where_it_was_and_ticks_only_while_it_fills() -> void:
	var o := _build([PLAIN])
	var m := _meter(_cards(o)[0])
	assert_almost_eq(m.ratio, 0.3, 0.0001, "the bar starts at the EXP the member already had")
	assert_eq(o.meter_cues.size(), 0, "nothing sounds before the card arrives (no tick on build or hover)")
	var s := _run(o, 4.0)
	var series := _series(s, 0)
	for i in range(1, series.size()):
		assert_true(series[i] >= series[i - 1] - 0.0001, "a plain fill never goes backwards (step %d)" % i)
		if series[i] < series[i - 1] - 0.0001:
			break
	assert_almost_eq(series[series.size() - 1], 0.7, 0.001, "it settles at before+gained / to_next")
	var ticks := _keys(o, "exp_bar_tick_ramp")
	assert_gte(ticks.size(), 5, "the fill is voiced by repeated ticks, not one pip — got %d" % ticks.size())
	assert_eq(_keys(o, "exp_tick").size(), 1, "one start pip per card")
	assert_eq(_keys(o, "levelup").size(), 0, "no level, no jingle")
	for smp in s:
		if smp["cues_after"] > smp["cues_before"]:
			var cue = o.meter_cues[smp["cues_after"] - 1]
			if str(cue[0]).begins_with("exp_bar_tick_ramp"):
				assert_true(smp["filling"], "a tick at t=%.2f fired while no bar was filling" % smp["t"])
	## The climb: later ticks are never lower than earlier ones within one fill.
	for i in range(1, ticks.size()):
		assert_true(float(ticks[i][1]) >= float(ticks[i - 1][1]), "tick pitch climbs with the fill")


func test_a_level_up_fills_to_full_jingles_drops_to_zero_then_fills_the_rest() -> void:
	var o := _build([ONE])
	var card: Node = _cards(o)[0]
	assert_eq((card.find_child("LvChip", true, false) as Label).text, "LV 3", "the chip starts on the old level")
	var s := _run(o, 5.0)
	var gold: Color = s[0]["chip_colors"][0]
	assert_true(s.any(func(sample): return sample["chip_colors"][0].b > gold.b + 0.2))
	assert_eq(s.back()["chip_colors"][0], gold, "the chip returns to gold")
	var series := _series(s, 0)
	assert_eq(_wraps(series), 1, "one level, one full -> empty")
	var full_at := -1
	var empty_at := -1
	for i in series.size():
		if full_at < 0 and series[i] >= 0.999:
			full_at = i
		if full_at >= 0 and empty_at < 0 and series[i] <= 0.001:
			empty_at = i
	assert_gt(empty_at - full_at, int(0.25 / DT), "the bar visibly SITS at full before the drop (%d steps)" % (empty_at - full_at))
	assert_almost_eq(series[series.size() - 1], 0.1, 0.001, "then it fills to the remainder")
	var jingles := _keys(o, "levelup")
	assert_eq(jingles.size(), 1, "the level-up jingle plays once")
	## The jingle lands while the bar is full.
	for smp in s:
		if smp["cues_after"] > smp["cues_before"] and str(o.meter_cues[smp["cues_after"] - 1][0]) == "levelup":
			assert_gte(float(smp["ratios"][0]), 0.999, "the jingle plays at FULL, got ratio %.3f" % smp["ratios"][0])
	assert_eq((card.find_child("LvChip", true, false) as Label).text, "LV 4")
	var top: Label = card.find_child("TopLine", true, false)
	assert_eq(top.text, "Fighter  +100 EXP  ★", "EXP as awarded; the star marks the level-up and the chip carries the number")


func test_two_levels_wrap_twice_and_the_chip_counts_up() -> void:
	var o := _build([TWO])
	var s := _run(o, 7.0)
	var series := _series(s, 0)
	assert_eq(_wraps(series), 2, "two levels, two full -> empty wraps")
	assert_eq(_keys(o, "levelup").size(), 2, "a jingle per level")
	var seen: Array = []
	for smp in s:
		var lv: String = smp["lv"][0]
		if seen.is_empty() or seen[seen.size() - 1] != lv:
			seen.append(lv)
	assert_eq(seen, ["LV 3", "LV 4", "LV 5"], "the LV chip steps once per wrap")
	assert_almost_eq(series[series.size() - 1], 0.06, 0.001)
	var top: Label = _cards(o)[0].find_child("TopLine", true, false)
	assert_eq(top.text, "Mage  +480 EXP  ★")


func test_one_press_snaps_mid_fill_to_the_end_and_the_ticks_stop() -> void:
	var o := _build([TWO, PLAIN])
	_run(o, 1.2)  # mid-way through the first fill
	o.complete_now()
	var cards := _cards(o)
	assert_almost_eq(_meter(cards[0]).ratio, 0.06, 0.0001, "snapped to the settled fill")
	assert_almost_eq(_meter(cards[1]).ratio, 0.7, 0.0001)
	assert_eq((cards[0].find_child("LvChip", true, false) as Label).text, "LV 5")
	assert_eq((cards[0].find_child("TopLine", true, false) as Label).text, "Mage  +480 EXP  ★")
	assert_true((cards[0].find_child("GainsLine", true, false) as Label).visible)
	assert_eq(_meter(cards[0]).flash, 0.0, "no flash left lit")
	var n: int = o.meter_cues.size()
	for i in 60:
		o._tick_meters(DT)
	assert_eq(o.meter_cues.size(), n, "after the snap the metronome is silent")
	assert_true(o.is_complete(), "first press completes; the next one dismisses (GameLoop's contract)")


func test_flourish_off_builds_pre_completed_and_silent() -> void:
	var scene := _fake_scene(2, false)
	var o := _build([ONE, PLAIN], scene)
	assert_true(o.is_complete(), "flourish off: built complete")
	var cards := _cards(o)
	## struktured 2026-11-30: a fast win still shows each bar climb, so the bars open at the OLD EXP and fill in real time.
	assert_almost_eq(_meter(cards[0]).ratio, float(VictoryOverlay.exp_fill_plan(ONE)["start"]), 0.0001, "opens at his old EXP")
	assert_almost_eq(_meter(cards[1]).ratio, float(VictoryOverlay.exp_fill_plan(PLAIN)["start"]), 0.0001)
	assert_eq(o._quick_tweens.size(), 2, "FLOOR: one quick fill per bar")
	for tw in o._quick_tweens:
		tw.custom_step(5.0)
	assert_almost_eq(_meter(cards[0]).ratio, 0.1, 0.0001, "and ends at the new level's EXP")
	assert_almost_eq(_meter(cards[1]).ratio, 0.7, 0.0001)
	assert_eq((cards[0].find_child("LvChip", true, false) as Label).text, "LV 4")
	assert_eq(o.meter_cues.size(), 0, "no ticks, no jingle when the flourish is off")


func test_a_ko_who_levels_still_wraps_but_gets_no_jingle_or_pose() -> void:
	var ko := ONE.duplicate()
	ko["name"] = "Cleric"
	ko["is_alive"] = false
	var scene := _fake_scene(2, true)
	var o := _build([TWO, ko], scene)
	var s := _run(o, 7.0)
	assert_eq(_wraps(_series(s, 1)), 1, "Posthumous Credit: the grant and the wrap still show")
	assert_true(_meter(_cards(o)[1]).dimmed, "a KO's gauge is muted")
	assert_true("KO" in (_cards(o)[1].find_child("TopLine", true, false) as Label).text)
	var anims: Array = scene.get_meta("animators")
	assert_eq(int(anims[0].get_meta("level_ups", 0)), 1, "the living leveler celebrates once (first wrap only)")
	assert_eq(int(anims[1].get_meta("level_ups", 0)), 0, "no level-up pose on a corpse")
	assert_eq(_keys(o, "levelup").size(), 2, "only the living member's two levels jingle")


## A stand-in battle scene: what build() reads (party sprites/animators, test_enemies, _tier).
func _fake_scene(n: int, flourish: bool) -> Node:
	var scr := GDScript.new()
	scr.source_code = """extends Node2D
var party_sprite_nodes: Array = []
var party_animators: Array = []
var test_enemies: Array = []
var party_members: Array = []
var tier_value: int = 0
func _tier() -> int:
	return tier_value
"""
	scr.reload()
	var anim_scr := GDScript.new()
	anim_scr.source_code = """extends Node
func play_level_up() -> void:
	set_meta("level_ups", int(get_meta("level_ups", 0)) + 1)
func play_victory() -> void:
	set_meta("victories", int(get_meta("victories", 0)) + 1)
"""
	anim_scr.reload()
	var scene: Node2D = Node2D.new()
	scene.set_script(scr)
	add_child_autofree(scene)
	scene.tier_value = BattleJuice.Tier.FULL if flourish else 99
	var anims: Array = []
	for i in n:
		var sp := Node2D.new()
		sp.position = Vector2(900, 200 + 110 * i)
		scene.add_child(sp)
		scene.party_sprite_nodes.append(sp)
		var a := Node.new()
		a.set_script(anim_scr)
		scene.add_child(a)
		scene.party_animators.append(a)
		anims.append(a)
	scene.set_meta("animators", anims)
	return scene


func test_the_thin_compact_gauge_still_has_room_to_draw_its_cells() -> void:
	## Found in the 200% shot: compact mode thinned the gauge to 10px, and the draw needs its frame
	## (3 art px a side) plus a cell, so it drew NOTHING — five cards with no bar at all.
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs == null or not ("text_size_scale" in gs):
		pending("no GameState text_size_scale here")
		return
	var saved: float = float(gs.text_size_scale)
	gs.text_size_scale = 2.0
	var crs: Array = []
	for i in 5:
		var d := ONE.duplicate()
		d["name"] = ["Fighter", "Cleric", "Rogue", "Mage", "Bard"][i]
		crs.append(d)
	var o := _build(crs)
	o.complete_now()
	gs.text_size_scale = saved
	assert_true(o._compact, "PREMISE: five level-up cards at 200% build compact")
	for c in _cards(o):
		var m := _meter(c)
		var h: float = m.custom_minimum_size.y
		assert_gt(h - 2.0 * PixelExpMeter.inset_for(h), PixelExpMeter.PX, "a %.0fpx gauge must leave its cells room to draw" % h)
		assert_true(m.visible)
