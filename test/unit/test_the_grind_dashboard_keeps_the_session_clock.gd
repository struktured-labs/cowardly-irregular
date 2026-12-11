extends GutTest

## The Dashboard timed itself from its own _ready. GameLoop builds it on a tier toggle (and frees it on the way back), so
## it opens mid-grind: the header read 00:00:00 two hours in, and the first rates divided the session's battles by about
## one second (148 battles -> "Battles/min 8880.0", rendered on .874). The stats it is handed carry the session's
## elapsed_seconds. Arms: opened mid-session it shows the session clock · its rate uses the session window · it counts on
## between battles · a stats dict without the field still falls back to its own clock.

const DASHBOARD := "res://src/ui/autogrind/AutogrindDashboard.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
## Two hours, three minutes, two seconds into a session of 148 battles.
const MID_SESSION := {"battles_won": 148, "total_exp": 184320, "total_gold": 97450, "consecutive_wins": 41, "elapsed_seconds": 7382.0}

var _ag: Dictionary
var _scale_was: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_scale_was = float(GameState.text_size_scale)
	GameState.text_size_scale = 1.0


func after_each() -> void:
	GameState.text_size_scale = _scale_was
	AutogrindState.restore(_ag)


## A Dashboard opened just now, as a tier toggle opens it, then handed the session's stats once.
func _opened_mid_session(stats: Dictionary) -> Control:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var d: Control = load(DASHBOARD).new()
	d.size = Vector2(1280, 720)
	vp.add_child(d)
	await wait_frames(3)
	d.refresh(stats, "")
	await wait_frames(1)
	return d


func _clock(d: Control) -> String:
	var l = d.get("_elapsed_label")
	return (l as Label).text if l != null and is_instance_valid(l) else "<no clock>"


func _battles_per_min(d: Control) -> String:
	var labels = d.get("_projection_labels")
	if labels is Dictionary and (labels as Dictionary).has("battles_per_min"):
		return ((labels as Dictionary)["battles_per_min"] as Label).text
	return "<no row>"


func test_opened_mid_session_it_shows_the_session_clock() -> void:
	var d: Control = await _opened_mid_session(MID_SESSION)
	assert_eq(_clock(d), "02:03:02", "the header must show how long the SESSION has run, not how long this panel has been open")


func test_its_rate_uses_the_session_window() -> void:
	var d: Control = await _opened_mid_session(MID_SESSION)
	assert_false(bool(d.call("is_compact_bottom")), "FLOOR: 100% builds the projection rows this arm reads")
	var want := "%.1f" % (148.0 / (7382.0 / 60.0))
	assert_eq(_battles_per_min(d), want, "148 battles over 2h03m is %s a minute, not the count over the panel's first second" % want)


## CONTROL: the field is the only thing the fix reads, so without it the panel must still run on its own clock.
func test_without_the_field_it_falls_back_to_its_own_clock() -> void:
	var stats := MID_SESSION.duplicate()
	stats.erase("elapsed_seconds")
	var d: Control = await _opened_mid_session(stats)
	assert_eq(_clock(d), "00:00:00", "with no session time handed in, the panel's own just-started clock is all it has")
	assert_ne(_battles_per_min(d), "--", "and it still reports a rate rather than going blank")


## refresh() runs only when a battle ends, so the header sat frozen through a whole normal-speed battle. Five seconds on
## from the last refresh, with no battle ending, it must read five seconds later.
func test_the_clock_counts_on_between_battles() -> void:
	var d: Control = await _opened_mid_session(MID_SESSION)
	assert_eq(_clock(d), "02:03:02", "FLOOR: the session clock was handed in")
	## Fails exactly where the next line would abort: with no tick base there is nothing for the header to count on from.
	assert_true("_clock_base_tick" in d, "the Dashboard must keep the tick its last session time was handed at")
	if not ("_clock_base_tick" in d):
		return
	d.set("_clock_base_tick", float(d.get("_clock_base_tick")) - 5.0)
	await wait_frames(2)
	assert_eq(_clock(d), "02:03:07", "five seconds after the last battle ended, the header must have counted on")
