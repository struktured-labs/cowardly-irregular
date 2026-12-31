extends GutTest

## #1371: the save slot, the area banner and the field menu called Glacial Sanctum "Ice Dragon Cave", and seven more caves
## by a title-cased map id ("Steampunk Mechanism" for The Grand Mechanism, "Vertex Apex" without its "The"), while each
## cave's own floor sign says its cave_name. Eight cave map ids had no data/locations.json entry, so
## SaveSystem.location_display_name fell back to capitalizing the id. This pins the relationship, not the eight names.

const DIR := "res://src/maps/dungeons"


func _caves() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gd") and FileAccess.get_file_as_string(DIR + "/" + f).begins_with("extends DragonCave"):
			out.append(DIR + "/" + f)
	out.sort()
	return out


func test_every_cave_is_named_where_you_save_as_its_sign_names_it() -> void:
	var wrong: Array = []
	var renamed := 0
	var caves := _caves()
	assert_gt(caves.size(), 10, "CONTROL: only %d caves found" % caves.size())
	for path in caves:
		var cave = load(path).new()
		var id := str(cave.cave_id)
		var own := str(cave.cave_name)
		cave.free()
		if id == "" or own == "":
			continue
		if own != id.replace("_", " ").capitalize():
			renamed += 1
		var shown: String = SaveSystem.location_display_name(id)
		if shown != own:
			wrong.append("%s: the sign says '%s', the save slot and banner say '%s'" % [id, own, shown])
	assert_gt(renamed, 5, "CONTROL: only %d caves have a name their id does not spell; the arm needs those to bite" % renamed)
	assert_eq(wrong, [], "a cave is named differently where you save than on its own sign: %s" % "; ".join(wrong))


func test_the_reported_two_read_their_sign_names() -> void:
	assert_eq(SaveSystem.location_display_name("ice_dragon_cave"), "Glacial Sanctum")
	assert_eq(SaveSystem.location_display_name("steampunk_mechanism"), "The Grand Mechanism")


func test_a_map_with_no_entry_still_falls_back_to_its_id() -> void:
	assert_eq(SaveSystem.location_display_name("a_map_nobody_registered"), "A Map Nobody Registered", "CONTROL: the fallback is unchanged")
