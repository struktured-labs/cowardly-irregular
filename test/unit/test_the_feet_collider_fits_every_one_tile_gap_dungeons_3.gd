extends "res://test/unit/helpers/feet_collider_passages.gd"

## Shared physics probe: test/unit/helpers/feet_collider_passages.gd. Split so the sharded runner can run these in parallel.


func test_every_dungeon_floor_passage_admits_the_body() -> void:
	## Every DragonCave dungeon (dragon caves, Castle Harmonia, the W2-W6 dungeons), every floor, triggers off as above.
	var paths: Array = []
	for f in DirAccess.get_files_at(DUNGEONS):
		if f.ends_with(".gd") and f != "DragonCave.gd" and (load(DUNGEONS + "/" + f) as Script).get_base_script() == load(DUNGEONS + "/DragonCave.gd"):
			paths.append(DUNGEONS + "/" + f)
	paths.sort()
	assert_gt(paths.size(), 10, "CONTROL: the dungeon list is derived, not empty (%d)" % paths.size())
	## Every dungeon belongs to exactly one of the three files, including dungeons added later.
	var mine: Array = []
	for i in range(paths.size()):
		if i % 3 == 2:
			mine.append(paths[i])
	paths = mine
	var stuck: Array = []
	var walked := 0
	var floors_seen := 0
	for path in paths:
		var total := 1
		var f := 1
		while f <= total:
			var r: Dictionary = await _run([path], func(sc): sc.set("current_floor", f); sc.set_meta("restoring_floor", true))
			assert_eq(r["floors"], [f], "CONTROL: %s built floor %d" % [path.get_file(), f])
			assert_eq(r["floors_after"], [f], "CONTROL: %s floor %d alone was walked" % [path.get_file(), f])
			total = int(r["totals"][0])
			floors_seen += 1
			walked += int(r["walked"])
			for line in r["stuck"]:
				stuck.append("%s floor %d %s" % [path.get_file(), f, line])
			f += 1
	gut.p("  dungeons %d  floors %d  passages walked %d" % [paths.size(), floors_seen, walked])
	assert_gt(walked, 0, "CONTROL: some dungeon had a 1-tile passage to walk")
	assert_eq(stuck, [], "the feet collider jams in a 1-tile dungeon passage: %s" % ", ".join(stuck))
