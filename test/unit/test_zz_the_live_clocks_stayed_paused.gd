extends GutTest
## tools/run_tests.sh pauses GameState's real-time clocks before the first file (test/hooks/pause_the_live_clocks.gd).
## A fixture that un-pauses them and does not restore puts every later file back on the wall clock.


func test_the_live_clocks_are_still_paused() -> void:
	if not GameState.has_meta("suite_paused_live_clocks"):
		pending("this run did not go through tools/run_tests.sh, so the clocks ran live and there is nothing to judge")
		return
	assert_true(bool(GameState.playtime_paused),
		"a fixture set GameState.playtime_paused false and left it: the day and weather clocks are live again, so every later file's band and weather depend on the hour; restore what you found")
