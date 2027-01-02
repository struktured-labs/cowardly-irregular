extends GutTest
## lore.json named World 6 "The Void Beyond" while the Quest Log, the zone banner and 50 lines of story call it "The Remainder".

## lore.json world_phases id -> the overworld key ZoneNamePopup names it by. World 1 has regions, not one banner.
const OVERWORLD := {
	"suburban": "suburban_overworld",
	"steampunk": "steampunk_overworld",
	"industrial": "industrial_overworld",
	"digital": "futuristic_overworld",
	"abstract": "abstract_overworld",
}


func _phases() -> Array:
	return (JSON.parse_string(FileAccess.get_file_as_string("res://data/lore.json")) as Dictionary)["world_phases"]


func test_lore_names_each_world_as_the_zone_banner_does() -> void:
	var judged := 0
	for phase in _phases():
		var id := str((phase as Dictionary).get("id", ""))
		if not OVERWORLD.has(id):
			continue
		assert_eq(str(phase["name"]), str(ZoneNamePopup.ZONE_NAMES.get(OVERWORLD[id], "")), "lore's %s world vs its zone banner" % id)
		judged += 1
	assert_eq(judged, OVERWORLD.size(), "CONTROL: every mapped world was found in lore.json")


func test_each_quest_log_chapter_carries_its_worlds_name() -> void:
	var names: Array = []
	for phase in _phases():
		if OVERWORLD.has(str((phase as Dictionary).get("id", ""))):
			names.append(str(phase["name"]))
	var titles: Array = []
	for chapter in QuestLog.CHAPTERS:
		titles.append(str((chapter as Dictionary).get("title", "")))
	for n in names:
		var found := false
		for t in titles:
			if t.ends_with(" — " + n):
				found = true
		assert_true(found, "no Quest Log chapter is titled '… — %s' (titles: %s)" % [n, titles])
	assert_eq(names.size(), 5, "CONTROL: five named later worlds were read")


## The World Map's cards, its "Current:" line and the atlas title said "The Clockwork", "The Assembly", "The Network" (an area) and "The Vertex" (a village).
const WORLD_ID := {"suburban": 2, "steampunk": 3, "industrial": 4, "digital": 5, "abstract": 6}


func test_the_world_map_names_each_world_as_lore_does() -> void:
	var judged := 0
	for phase in _phases():
		var id := str((phase as Dictionary).get("id", ""))
		if not WORLD_ID.has(id):
			continue
		assert_eq(WorldMapMenu.world_name(WORLD_ID[id]), str(phase["name"]), "the World Map's world %d vs lore's %s" % [WORLD_ID[id], id])
		judged += 1
	assert_eq(judged, WORLD_ID.size(), "CONTROL: every later world was found in lore.json")
