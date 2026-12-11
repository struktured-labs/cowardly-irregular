extends GutTest

## At 100% the Dashboard's battle log box shows about one line from the top, and the list was oldest-first, so the
## player saw the oldest of the last ten battles and never the latest (rendered at .874). Above 100% the same panel is
## the one-line LAST BATTLE readout, which always showed the latest. Arms: 100% shows the latest whole at the top ·
## every preset leads with the latest · a new battle takes the top line.

const DASHBOARD := "res://src/ui/autogrind/AutogrindDashboard.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const BATTLES := [[true, 3, 120], [false, 4, 135], [true, 8, 195]]
const NEWEST := "WIN  8 turns  +195 EXP"

var _ag: Dictionary
var _scale_was: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_scale_was = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _scale_was
	AutogrindState.restore(_ag)


func _presets() -> Array:
	var consts: Dictionary = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map()
	var p: Array = consts.get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, got %s" % [p])
	return p


func _dashboard_at(scale: float) -> Control:
	GameState.text_size_scale = scale
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var d: Control = load(DASHBOARD).new()
	d.size = Vector2(1280, 720)
	vp.add_child(d)
	await wait_frames(3)
	for b in BATTLES:
		d.add_battle_result(b[0], b[1], b[2])
	await wait_frames(2)
	return d


## The list's lines in draw order, top first; queued frees from the last refresh are not on screen.
func _list_lines(d: Control) -> Array:
	var out: Array = []
	var box = d.get("_battle_log_container")
	if box == null or not is_instance_valid(box):
		return out
	for c in (box as Node).get_children():
		if c is Label and not c.is_queued_for_deletion():
			out.append(c)
	out.sort_custom(func(a, b): return a.position.y < b.position.y)
	return out


## What the battle log leads with at this scale: the one-liner above 100%, else the list's top line.
func _lead_text(d: Control) -> String:
	var one = d.get("_battle_log_line")
	if one != null and is_instance_valid(one):
		return (one as Label).text
	var lines := _list_lines(d)
	return (lines[0] as Label).text if lines.size() > 0 else ""


func test_at_100_percent_the_latest_battle_sits_whole_at_the_top() -> void:
	var d: Control = await _dashboard_at(1.0)
	assert_false(bool(d.call("is_compact_bottom")), "FLOOR: 100% builds the scrolling log list, not the one-liner")
	var lines := _list_lines(d)
	assert_eq(lines.size(), BATTLES.size(), "FLOOR: one line per battle")
	if lines.is_empty():
		return
	var top: Label = lines[0]
	assert_eq(top.text, NEWEST, "the top line, the one the box shows, must be the latest battle")
	var view: Rect2 = Rect2(Vector2.ZERO, (d.get("_battle_log_scroll") as Control).size)
	var r := Rect2(top.position, top.get_combined_minimum_size())
	assert_true(view.encloses(r), "the latest line must be whole inside the log view: %s in %s" % [r, view])


func test_every_preset_leads_with_the_latest_battle() -> void:
	var judged := 0
	for scale in _presets():
		var d: Control = await _dashboard_at(float(scale))
		assert_eq(_lead_text(d), NEWEST, "at %sx the battle log must lead with the latest battle" % scale)
		judged += 1
	assert_eq(judged, _presets().size(), "FLOOR: judged at every preset")


func test_a_new_battle_takes_the_top_line() -> void:
	var d: Control = await _dashboard_at(1.0)
	d.add_battle_result(false, 11, 7)
	await wait_frames(2)
	assert_eq(_lead_text(d), "LOSS  11 turns  +7 EXP", "the battle that just ended must replace the top line")
