extends GutHookScript
## GameState's day and weather clocks advance on real time; over a ~45 min suite a file's outcome depended on the hour it ran (.905 red).


func run() -> void:
	var gs: Node = Engine.get_main_loop().root.get_node_or_null("GameState")
	if gs == null or not ("playtime_paused" in gs):
		push_warning("[SUITE] no GameState.playtime_paused: the day and weather clocks run live this run")
		return
	gs.playtime_paused = true
	gs.set_meta("suite_paused_live_clocks", true)
	print("[SUITE] GameState's day and weather clocks are paused for this run; a test drives them with set_day_phase / _advance_day_phase / _advance_weather")
