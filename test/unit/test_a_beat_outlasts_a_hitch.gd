extends GutTest

## cowir-main 28523 / adhoc 28522 (2026-11-27): a staged pause or a say bubble counted a load hitch whole, so one long frame ended it unread.
## A beat now counts at most CutsceneDirector.MAX_BEAT_STEP_SEC of any one frame.


func test_a_beat_step_is_capped_and_a_normal_frame_is_not() -> void:
	var cap: float = CutsceneDirector.MAX_BEAT_STEP_SEC
	assert_gt(cap, 1.0 / 30.0, "CONTROL: the cap is above a slow but normal frame, so pacing at 30 fps is unchanged")
	assert_almost_eq(CutsceneDirector.beat_step(1.0 / 60.0), 1.0 / 60.0, 1e-6, "a 60 fps frame counts whole")
	assert_almost_eq(CutsceneDirector.beat_step(3.0), cap, 1e-6, "a three-second hitch counts as one capped step")


func _actor() -> CutsceneActor:
	var a := CutsceneActor.new()
	add_child_autofree(a)
	a.set_process(false)
	return a


func test_a_bubble_survives_a_hitch_longer_than_its_line() -> void:
	var a := _actor()
	a.say("Cheese it!", 1.5)
	assert_not_null(a.get("_bubble"), "CONTROL: the bubble is up")
	a._process(5.0)
	assert_not_null(a.get("_bubble"), "a 5 s hitch on the first frame does not end a 1.5 s line")
	for _i in 8:
		a._process(1.0 / 60.0)
	assert_not_null(a.get("_bubble"), "a few normal frames later it is still up")


func test_a_bubble_still_ends_on_time_at_a_normal_frame_rate() -> void:
	var a := _actor()
	a.say("Cheese it!", 0.5)
	for _i in 29:
		a._process(1.0 / 60.0)
	assert_not_null(a.get("_bubble"), "CONTROL: up just before its 0.5 s")
	for _i in 3:
		a._process(1.0 / 60.0)
	assert_null(a.get("_bubble"), "down once its 0.5 s has been counted")


func test_a_zero_duration_bubble_stays_until_cleared() -> void:
	var a := _actor()
	a.say("...", 0.0)
	a._process(10.0)
	assert_not_null(a.get("_bubble"), "a held bubble ignores time")
	a.clear_bubble()
	assert_null(a.get("_bubble"), "and clears on request")
