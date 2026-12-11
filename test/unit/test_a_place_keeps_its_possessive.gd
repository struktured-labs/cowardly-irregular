extends GutTest

## A place whose name is a possessive ("Scriptweaver's Guild") is never spoken without it.
## 2026-12-06 cowir-story: Script Dealer Shifty in Sandrift said "don't tell the Scriptweaver Guild" while
## every sign, door, teleport label, item and cutscene calls it the Scriptweaver's Guild (locations.json).
## Judges player-facing strings only: string values in data/**.json and string literals in src/**.gd.
## Comments are not judged (FrostholdVillage notes "the Warden Hut door's own tile" in a # line).

const LITERAL := "\"((?:[^\"\\\\]|\\\\.)*)\""


func _files(dir: String, ext: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir + f)
	for d in DirAccess.get_directories_at(dir):
		_files(dir + d + "/", ext, out)


func _names(node: Variant, out: Array) -> void:
	if node is Dictionary:
		var d: Dictionary = node
		if d.get("name") is String and (d["name"] as String).contains("'s ") and not out.has(d["name"]):
			out.append(d["name"])
		for v in d.values():
			_names(v, out)
	elif node is Array:
		for v in node:
			_names(v, out)


func _json_strings(node: Variant, out: Array) -> void:
	if node is String:
		out.append(node)
	elif node is Dictionary:
		for v in (node as Dictionary).values():
			_json_strings(v, out)
	elif node is Array:
		for v in node:
			_json_strings(v, out)


func _gd_strings(src: String, out: Array) -> void:
	var re := RegEx.create_from_string(LITERAL)
	for line in src.split("\n"):
		if line.strip_edges().begins_with("#"):
			continue
		for m in re.search_all(line):
			out.append(m.get_string(1))


## "Scriptweaver's Guild" -> a word-bounded "Scriptweaver Guild" in any of the strings.
func _offenders(names: Array, strings: Array) -> Array:
	var out: Array = []
	for n in names:
		var bare: String = (n as String).replace("'s ", " ")
		var re := RegEx.create_from_string("\\b" + bare + "\\b")
		for s in strings:
			if re.search(s) != null:
				out.append("%s said as '%s': \"%s\"" % [n, bare, s])
	return out


func test_no_possessive_place_name_loses_its_apostrophe() -> void:
	var names: Array = []
	_names(JSON.parse_string(FileAccess.get_file_as_string("res://data/locations.json")), names)
	assert_gt(names.size(), 3, "FLOOR: possessive place names were read from locations.json (%s)" % [names])
	assert_true(names.has("Scriptweaver's Guild"), "CONTROL: the place this guard was written for is a possessive")

	var strings: Array = []
	var jsons: Array = []
	_files("res://data/", ".json", jsons)
	for f in jsons:
		_json_strings(JSON.parse_string(FileAccess.get_file_as_string(f)), strings)
	var gds: Array = []
	_files("res://src/", ".gd", gds)
	for f in gds:
		_gd_strings(FileAccess.get_file_as_string(f), strings)
	assert_gt(jsons.size(), 50, "FLOOR: data json files were read (%d)" % jsons.size())
	assert_gt(gds.size(), 200, "FLOOR: src scripts were read (%d)" % gds.size())
	assert_true(strings.any(func(s): return (s as String).contains("Scriptweaver's Guild")),
		"CONTROL: the scan sees the correct spelling where it is spoken")

	assert_eq(_offenders(names, strings), [], "a place's name keeps its possessive wherever the player reads it")


func test_the_rule_sees_a_dropped_possessive() -> void:
	var names := ["Scriptweaver's Guild"]
	assert_eq(_offenders(names, ["And definitely don't tell the Scriptweaver Guild."]).size(), 1, "a dropped 's is caught")
	assert_eq(_offenders(names, ["Ask the Scriptweaver's Guild."]).size(), 0, "the sign's spelling passes")
	var lits: Array = []
	_gd_strings("\t# (6,13) the \"Scriptweaver Guild\" door\n\tsay(\"Scriptweaver Guild\")", lits)
	assert_eq(lits, ["Scriptweaver Guild"], "a commented line is not judged; a literal is")
