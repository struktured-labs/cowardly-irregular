extends GutTest

## "Return to Trude." Three evenings later nobody remembers who Trude is, let alone where. A World 1 step that sends the party to a person
## names the town, and it is the town that person stands in.

## Who gives or takes a World 1 step -> the script that places them, and the town a player knows it by.
const LIVES := {
	"elder_vesper": ["villages/EldertreeVillage", "Eldertree"],
	"clockkeeper_yara": ["villages/FrostholdVillage", "Frosthold"],
	"miner_trude": ["villages/GrimhollowVillage", "Grimhollow"],
	"temple_keeper_sella": ["villages/IronhavenVillage", "Ironhaven"],
	"caravan_master_kes": ["villages/SandriftVillage", "Sandrift"],
	"scholar_milo": ["villages/HarmoniaVillage", "Harmonia"],
	"phil_the_lost": ["villages/HarmoniaVillage", "Harmonia"],
	"farmer_aldwick": ["villages/HarmoniaVillage", "Harmonia"],
	"bram_smith": ["villages/HarmoniaVillage", "Harmonia"],
	"rowan_harmonia": ["villages/HarmoniaVillage", "Harmonia"],
	"guild_scholar_scriptura": ["interiors/ScripturaGuildInterior", "Scriptura"],
	"aldrin_scriptura": ["interiors/ScripturaBookshopInterior", "Scriptura"],
	"madame_orrery_w1": ["", "Harmonia"],  # her wagon stands on the overworld
}

## World 2 has two places a step can send you: the houses, and the strip mall up the road.
const LIVES_W2 := {
	"mrs_pemberton_w2": ["villages/MapleHeightsVillage", "Maple Heights"],
	"gerald_w2": ["villages/MapleHeightsVillage", "Maple Heights"],
	"retired_surveyor_w2": ["villages/MapleHeightsVillage", "Maple Heights"],
	"mail_carrier_w2": ["villages/MapleHeightsVillage", "Maple Heights"],
	"basement_developer_w2": ["villages/MapleHeightsVillage", "Maple Heights"],
	"surplus_teen_w2": ["villages/MapleStripMall", "Birchwood Commons"],
	"madame_orrery_w2": ["villages/MapleStripMall", "Birchwood Commons"],
}


func test_every_step_that_sends_you_to_somebody_names_their_town() -> void:
	var judged := 0
	for f in DirAccess.get_files_at("res://data/quests"):
		if not (f.begins_with("w1_") or f.begins_with("world1_")):
			continue
		var quest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/" + f))
		for i in quest["objectives"].size():
			var step: Dictionary = quest["objectives"][i]
			if i == 0 or str(step.get("type", "")) != "talk":
				continue  # the first step is said by the giver, standing there
			var who := str(step["target_npc"])
			assert_true(LIVES.has(who), "%s step %s: say here where %s lives" % [f, step["step"], who])
			if LIVES.has(who):
				judged += 1
				assert_string_contains(str(step["description"]), LIVES[who][1], "%s step %s" % [f, step["step"]])
	assert_gt(judged, 12, "CONTROL: steps were read (%d)" % judged)


func test_a_world2_step_says_houses_or_strip_mall() -> void:
	var judged := 0
	for f in DirAccess.get_files_at("res://data/quests"):
		if not f.begins_with("world2_"):
			continue
		var quest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/" + f))
		for i in quest["objectives"].size():
			var step: Dictionary = quest["objectives"][i]
			if i == 0 or str(step.get("type", "")) != "talk":
				continue
			var who := str(step["target_npc"])
			assert_true(LIVES_W2.has(who), "%s step %s: say here where %s lives" % [f, step["step"], who])
			if LIVES_W2.has(who):
				judged += 1
				assert_string_contains(str(step["description"]), LIVES_W2[who][1], "%s step %s" % [f, step["step"]])
	assert_gt(judged, 8, "CONTROL: steps were read (%d)" % judged)


func test_the_strip_mall_is_called_what_the_step_calls_it() -> void:
	var src := FileAccess.get_file_as_string("res://src/maps/villages/MapleStripMall.gd")
	assert_string_contains(src, 'return "Birchwood Commons"', "the banner a player sees on arrival")


func test_they_do_live_there() -> void:
	var all := LIVES.duplicate()
	all.merge(LIVES_W2)
	for who in all:
		if all[who][0] == "":
			continue
		var src := FileAccess.get_file_as_string("res://src/maps/%s.gd" % all[who][0])
		var by_name := false  # an NPC without an id answers to its name ("Phil the Lost" -> phil_the_lost)
		for m in RegEx.create_from_string("_create_npc\\(\"([^\"]+)\"").search_all(src):
			by_name = by_name or m.get_string(1).to_snake_case() == who
		assert_true(by_name or src.contains('"%s"' % who), "%s is placed by %s" % [who, all[who][0]])
