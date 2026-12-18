extends GutTest

## A map lane can place a point before its words are written, marking the text "TODO story" for cowir-story to replace. Such a branch
## folds only together with the text that replaces it (cowir-main, 2026-12-17); this reds while any placeholder is left in shipped content.

const MARK := "TODO story"
const ROOTS := ["res://data", "res://src/maps"]
const EXTS := ["json", "gd"]


func _files(root: String) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir + "/" + sub)
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() in EXTS:
				out.append(dir + "/" + f)
	return out


func _offenders(path: String, text: String) -> Array:
	var out: Array = []
	var lines := text.split("\n")
	for i in lines.size():
		if lines[i].contains(MARK):
			out.append("%s:%d" % [path.trim_prefix("res://"), i + 1])
	return out


func test_the_scan_can_see_a_placeholder() -> void:
	assert_eq(_offenders("res://data/x.json", "{\n  \"text\": \"TODO story: a planted line\"\n}").size(), 1, "CONTROL: a planted placeholder is found")
	assert_eq(_offenders("res://data/x.json", "{\n  \"text\": \"finished words\"\n}").size(), 0, "CONTROL: finished text is not")


func test_no_placeholder_text_ships() -> void:
	var files: Array = []
	for root in ROOTS:
		files.append_array(_files(root))
	assert_gt(files.size(), 300, "CONTROL: the walk read the shipped data and maps (%d files)" % files.size())
	assert_true(files.has("res://data/examine_texts.json"), "CONTROL: the examine pack, where map placeholders live, is in the corpus")
	var found: Array = []
	for path in files:
		found.append_array(_offenders(path, FileAccess.get_file_as_string(path)))
	assert_eq(found, [], "placeholder text would reach a player; fold the branch that writes these words with it: %s" % [found])
