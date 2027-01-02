extends GutTest

## The Theater listed two "Maple Heights", two "The Question" and three more pairs under one name in one world tab.


func _titles_by_world() -> Dictionary:
	var gallery := CutsceneGallery.new()
	add_child_autofree(gallery)
	var out := {}
	for world in gallery._items_by_world:
		var seen := {}
		for e in gallery._items_by_world[world]:
			var key := str(e.get("title", "")).strip_edges().to_lower()
			if not seen.has(key):
				seen[key] = []
			seen[key].append(str(e.get("id", "")))
		out[world] = seen
	return out


func test_no_two_scenes_in_one_world_share_a_title() -> void:
	var by_world := _titles_by_world()
	var entries := 0
	var shared: Array = []
	for world in by_world:
		for key in by_world[world]:
			var ids: Array = by_world[world][key]
			entries += ids.size()
			if ids.size() > 1:
				shared.append("W%d '%s': %s" % [world, key, ", ".join(ids)])
	assert_gt(entries, 150, "FLOOR: the Theater lists its scenes (read %d)" % entries)
	assert_eq(shared, [], "a Theater tab must not list two scenes under one title")


func test_the_renamed_scenes_are_told_apart() -> void:
	var by_world := _titles_by_world()
	var pairs := [
		[1, "the forest that remembered", "tempo's chase"],
		[2, "maple heights", "maple heights village"],
		[2, "nobody at the crosswalk", "the garage sale"],
		[6, "the question", "the final question"],
	]
	for p in pairs:
		var tab: Dictionary = by_world.get(p[0], {})
		assert_eq((tab.get(p[1], []) as Array).size(), 1, "CONTROL: W%d lists '%s' once" % [p[0], p[1]])
		assert_eq((tab.get(p[2], []) as Array).size(), 1, "W%d lists '%s' once" % [p[0], p[2]])
