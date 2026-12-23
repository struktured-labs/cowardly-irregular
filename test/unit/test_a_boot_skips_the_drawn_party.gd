extends GutTest
## The sprite loader preloaded the drawn-party fallback, so every boot parsed 68 KB of code that no job uses: each has a sheet.

const Loader := preload("res://src/battle/sprites/HybridSpriteLoader.gd")


func test_the_loader_does_not_pull_the_drawn_party_in() -> void:
	var held: Array[String] = []
	var consts: Dictionary = Loader.get_script_constant_map()
	assert_true(consts.has("DRAWN_PARTY"), "CONTROL: the constants are readable")
	for name in consts:
		if consts[name] is Script:
			held.append((consts[name] as Script).resource_path)
	assert_false(held.has(Loader.DRAWN_PARTY), "preloaded again: %s" % [held])


func test_a_job_without_a_sheet_is_still_drawn() -> void:
	var frames: SpriteFrames = Loader.load_sprite_frames(null, "no_such_job")
	assert_not_null(frames)
	assert_gt(frames.get_frame_count(&"idle"), 0, "the fallback still draws an idle")


func test_every_job_has_a_sheet_so_the_fallback_is_not_a_players_first_wait() -> void:
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["sheets"]
	var missing: Array = JobSystem.jobs.keys().filter(func(id): return not sheets.has(id))
	assert_gt(JobSystem.jobs.size(), 10, "CONTROL: the jobs loaded")
	assert_eq(missing, [], "this job would load the fallback in the middle of a fight")
