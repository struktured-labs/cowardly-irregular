extends GutTest

## Node Prime's innkeeper said "Press A to continue": A is Confirm on a Nintendo pad, Back on an Xbox pad, and X on the keyboard.
## Authored data cannot follow the pad, so no string in data/ may tell the player to press a fixed face, shoulder or menu button by name.

const DATA_DIR := "res://data/"
const PATTERN := "\\b(?:[Pp]ress|[Hh]old|[Tt]ap|[Hh]it|[Pp]ush)\\s+(?:the\\s+)?\\[?(?:[ABXYLRZ]|L1|R1|LB|RB|Start|Select)\\]?(?:\\s+button)?\\b"


func _json_files(dir: String, out: Array) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_json_files(dir + sub + "/", out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(dir + f)


func _strings(node: Variant, path: String, out: Array) -> void:
	if node is Dictionary:
		for k in node:
			_strings(node[k], "%s/%s" % [path, k], out)
	elif node is Array:
		for i in node.size():
			_strings(node[i], "%s[%d]" % [path, i], out)
	elif node is String:
		out.append([path, node])


func test_no_data_string_names_a_fixed_button() -> void:
	var re := RegEx.create_from_string(PATTERN)
	assert_not_null(re.search("$ innd --greet\nINFO: guest allocation available. Press A to continue."), "CONTROL: the pattern catches the line that shipped")
	assert_null(re.search("Press {confirm} to save. Hit points restored."), "CONTROL: a token and ordinary prose do not match")
	var files: Array = []
	_json_files(DATA_DIR, files)
	assert_gt(files.size(), 200, "CONTROL: the data corpus is read (%d files)" % files.size())
	var strings: Array = []
	var offenders: Array = []
	for f in files:
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(f))
		if parsed == null:
			continue
		var found: Array = []
		_strings(parsed, "", found)
		strings.append_array(found)
		for pair in found:
			if re.search(str(pair[1])) != null:
				offenders.append("%s%s: %s" % [f, pair[0], str(pair[1]).substr(0, 80)])
	assert_gt(strings.size(), 5000, "CONTROL: string values were walked (%d)" % strings.size())
	assert_eq(offenders, [], "a data line names a fixed button, which is a different button on another pad family and on the keyboard; say it without a button or use a {confirm}-style token where the consumer resolves one")
