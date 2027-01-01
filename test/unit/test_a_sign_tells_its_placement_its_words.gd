extends GutTest

## A sign placed without its words gets no caption keep-out, so it can cover a save crystal (Castle F1's foyer narration, .948).
## Every dungeon call to _signpost_position must pass the sign's text as its third argument.

const DIR := "res://src/maps/dungeons/"


func test_every_dungeon_sign_passes_its_words_to_its_placement() -> void:
	var calls := 0
	var bad: Array = []
	var call := RegEx.create_from_string("_signpost_position\\(([^\\n]*)\\)")
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".gd"):
			continue
		var lines := FileAccess.get_file_as_string(DIR + f).split("\n")
		for i in lines.size():
			var line: String = lines[i]
			if line.strip_edges().begins_with("#") or line.contains("func _signpost_position"):
				continue
			for m in call.search_all(line):
				calls += 1
				var depth := 0
				var commas := 0
				for ch in m.get_string(1):
					if ch == "(":
						depth += 1
					elif ch == ")":
						depth -= 1
					elif ch == "," and depth == 0:
						commas += 1
				if commas < 2:
					bad.append("%s:%d  %s" % [f, i + 1, line.strip_edges()])
	assert_gt(calls, 12, "CONTROL: the dungeons place signs through _signpost_position (%d calls)" % calls)
	assert_eq(bad, [], "a sign placed without its words cannot keep its caption off a crystal:\n" + "\n".join(bad))
