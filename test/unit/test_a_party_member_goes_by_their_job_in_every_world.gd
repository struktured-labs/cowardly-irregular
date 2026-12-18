extends GutTest

## A party-portrait line names its job or that job's name in the scene's own world; speaker_label renames only job tags.

const JOBS := ["fighter", "cleric", "mage", "rogue", "bard"]


func _world_names() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/job_world_names.json"))
	return d if d is Dictionary else {}


func _fault(names: Dictionary, world, portrait: String, speaker: String) -> String:
	if not portrait in JOBS:
		return ""
	if speaker == portrait or speaker == portrait.capitalize():
		return ""
	var wkey := str(int(world)) if (world is int or world is float) else str(world)  # JSON parses 3 as 3.0
	var theme := str(names.get("worlds", {}).get(wkey, ""))
	var own := str(names.get("jobs", {}).get(portrait, {}).get(theme, ""))
	if own != "" and speaker == own:
		return ""
	return "%s portrait as \"%s\" in world %s (allowed: %s / %s)" % [portrait, speaker, wkey, portrait.capitalize(), own]


func _collect(o, out: Array) -> void:
	if o is Dictionary:
		if o.has("speaker") and o.has("portrait"):
			out.append(o)
		for v in o.values():
			_collect(v, out)
	elif o is Array:
		for v in o:
			_collect(v, out)


func test_every_party_portrait_line_names_its_job() -> void:
	var names := _world_names()
	assert_eq(names.get("worlds", {}).size(), 6, "job_world_names.json must map six worlds")
	var faults: Array = []
	var checked := 0
	for f in DirAccess.get_files_at("res://data/cutscenes"):
		if not f.ends_with(".json"):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/" + f))
		if not (data is Dictionary):
			continue
		var lines: Array = []
		_collect(data, lines)
		for l in lines:
			if str(l["portrait"]) in JOBS:
				checked += 1
			var why := _fault(names, data.get("world", 0), str(l["portrait"]), str(l["speaker"]))
			if why != "":
				faults.append("%s: %s" % [f, why])
	assert_gt(checked, 500, "the scan must reach the party's lines")
	assert_eq(faults.size(), 0, "party lines under a title that is not their job:\n" + "\n".join(faults))


func test_the_rule_refuses_a_title_and_another_worlds_name() -> void:
	var names := _world_names()
	assert_eq(_fault(names, 4, "rogue", "Rogue"), "")
	assert_eq(_fault(names, 4, "rogue", "Whistleblower"), "")
	assert_eq(_fault(names, 3, "rogue", "Saboteur"), "", "W3's Rogue IS the Saboteur")
	assert_ne(_fault(names, 4, "rogue", "Saboteur"), "", "a W3 name in W4")
	assert_ne(_fault(names, 4, "rogue", "Union Agitator"), "", "a title no table names")
	assert_eq(_fault(names, 4, "herta", "Herta"), "", "only the five party portraits are judged")
