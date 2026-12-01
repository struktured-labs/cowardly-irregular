extends GutTest

## struktured 2026-11-30: "I dont see the exp meters go up when autobattle is enabled?" His log: battle speed 8x (engine 2.0),
## so the victory overlay was built complete and every bar snapped to its end. A fast win now fills each bar in real time.

const OverlayScript = preload("res://src/battle/VictoryOverlay.gd")
const DT := 1.0 / 60.0

## Lv16 at 703/1600, +80 -> 783/1600: his Fighter's card from that log.
const PLAIN := {"name": "Fighter", "is_alive": true, "job_name": "fighter", "job_level": 16, "job_level_before": 16,
	"exp_gained": 80, "job_exp_before": 703, "exp_to_next": 1600, "leveled_up": false, "job_exp": 783,
	"stat_gains": {}, "learned_abilities": []}
## One level: Lv3 at 240/300, +100 -> Lv4 at 40/400.
const ONE := {"name": "Rogue", "is_alive": true, "job_name": "rogue", "job_level": 4, "job_level_before": 3,
	"exp_gained": 100, "job_exp_before": 240, "exp_to_next": 300, "leveled_up": true, "job_exp": 40,
	"stat_gains": {"HP": 30}, "learned_abilities": []}


## A battle scene as the overlay asks it: only its presentation tier.
class FastScene extends Node:
	var tier: int = BattleJuice.Tier.MINIMAL
	var party_sprite_nodes: Array = []
	func _tier() -> int:
		return tier


var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = Engine.time_scale
	Engine.time_scale = 2.0  # his 8x


func after_each() -> void:
	Engine.time_scale = _saved_scale


func _build(crs: Array, tier: int = BattleJuice.Tier.MINIMAL) -> VictoryOverlay:
	var scene := FastScene.new()
	scene.tier = tier
	autofree(scene)
	var o: VictoryOverlay = OverlayScript.new()
	add_child_autofree(o)
	o.set_process(false)
	o.build({"char_results": crs, "total_gold": 0, "item_drops": [], "injuries": [], "bonuses": []}, scene)
	return o


func _meter(o: Node, idx: int) -> ColorRect:
	var n := 0
	for c in o.get_children():
		if c is PanelContainer and c.find_child("TopLine", true, false) != null:
			if n == idx:
				return c.find_child("BarFill", true, false) as ColorRect
			n += 1
	return null


## The bar's ratio after each DT of real time, stepping only the quick fills.
func _trace(o: VictoryOverlay, idx: int, seconds: float) -> Array:
	var out: Array = []
	var m := _meter(o, idx)
	var w: float = o._cw() - 76.0
	out.append(m.size.x / w)
	var t := 0.0
	while t < seconds:
		for tw in o._quick_tweens:
			if tw and tw.is_valid():
				tw.pause()
				tw.custom_step(DT)
		out.append(m.size.x / w)
		t += DT
	return out


func test_floor_the_symbols_this_file_reaches() -> void:
	var o: VictoryOverlay = OverlayScript.new()
	autofree(o)
	assert_true("_quick_tweens" in o, "FLOOR: VictoryOverlay._quick_tweens")
	assert_true(o.has_method("_quick_fill"), "FLOOR: VictoryOverlay._quick_fill")


func test_control_his_speed_is_a_win_built_complete() -> void:
	var scene := FastScene.new()
	autofree(scene)
	assert_false(VictoryOverlay.wants_flourish(scene), "CONTROL: at 8x the win skips its cascade")
	var o := _build([PLAIN])
	assert_true(o.is_complete(), "CONTROL: and is built complete, so a press leaves at once")


func test_at_his_speed_the_bar_climbs_from_old_to_new() -> void:
	var o := _build([PLAIN])
	var plan := {"start": 703.0 / 1600.0, "end": 783.0 / 1600.0}
	var tr := _trace(o, 0, 1.0)
	assert_almost_eq(float(tr[0]), float(plan["start"]), 0.001, "the bar opens at his old EXP (703/1600)")
	assert_almost_eq(float(tr[-1]), float(plan["end"]), 0.001, "and ends at his new EXP (783/1600)")
	var between := 0
	for r in tr:
		if float(r) > float(plan["start"]) + 0.001 and float(r) < float(plan["end"]) - 0.001:
			between += 1
	assert_gt(between, 5, "it was seen in between, not snapped: %d frames mid-climb" % between)


func test_a_level_wraps_through_full_and_empty_at_his_speed() -> void:
	var o := _build([ONE])
	var tr := _trace(o, 0, 1.0)
	var hit_full := false
	var then_low := false
	for r in tr:
		if float(r) >= 0.9:
			hit_full = true
		elif hit_full and float(r) <= 0.15:
			then_low = true
	assert_true(hit_full and then_low, "a level fills to full, then starts again from empty")
	assert_almost_eq(float(tr[-1]), 40.0 / 400.0, 0.001, "and ends at the new level's EXP")


func test_the_fill_is_quick_in_real_time() -> void:
	var o := _build([PLAIN])
	var tr := _trace(o, 0, 2.0)
	var done_at := -1
	for i in tr.size():
		if is_equal_approx(float(tr[i]), float(tr[-1])):
			done_at = i
			break
	assert_between(done_at * DT, 0.2, VictoryOverlay.QUICK_FILL_SEC + 0.1, "it fills in under a second of real time")


func test_the_full_cascade_still_owns_its_own_fill() -> void:
	Engine.time_scale = 0.625
	var o := _build([PLAIN], BattleJuice.Tier.REDUCED)
	assert_false(o.is_complete(), "CONTROL: at 2.5x the cascade plays")
	assert_eq(o._quick_tweens.size(), 0, "and no second, quick fill runs beside it")
