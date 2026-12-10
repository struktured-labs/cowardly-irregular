extends GutTest

## A spaced " ? " between words is a lost glyph (W6's "The Question ? one spot of color", 884d92957); comments not judged.

const LITERAL := "\"((?:[^\"\\\\]|\\\\.)*)\""
const LOST := "\\w \\? \\w"


func _files(dir: String, ext: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir + f)
	for d in DirAccess.get_directories_at(dir):
		_files(dir + d + "/", ext, out)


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


func _offenders(strings: Array) -> Array:
	var re := RegEx.create_from_string(LOST)
	return strings.filter(func(s): return re.search(s) != null)


func test_no_player_string_has_a_lost_glyph() -> void:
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
	assert_true(strings.has("The Vertex — what remains"), "CONTROL: the scan reads W6's signs")

	assert_eq(_offenders(strings), [], "a spaced ' ? ' between words is a lost glyph")


func test_the_rule_sees_a_lost_glyph() -> void:
	assert_eq(_offenders(["The Question ? one spot of color"]).size(), 1, "the lost dash is caught")
	assert_eq(_offenders(["The Question — one spot of color"]).size(), 0, "the dash passes")
	assert_eq(_offenders(["Who goes there? Friend.", "Ready?", "? ? ?"]).size(), 0, "real question marks pass")
	var lits: Array = []
	_gd_strings("\t# \"a ? b\" in a note\n\tsay(\"a ? b\")", lits)
	assert_eq(lits, ["a ? b"], "a commented line is not judged; a literal is")
