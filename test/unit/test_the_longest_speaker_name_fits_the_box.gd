extends GutTest

## The name fit guard spoke "Chancellor Mordaine" (19 letters); the corpus holds 27-letter speakers ("Warden of the Assembly Line").
## The name label neither trims nor clips, so at a large Text Size the longest authored name must still end inside the box.

const CUTSCENE_DIR := "res://data/cutscenes/"

var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _collect(node: Variant, out: Dictionary) -> void:
	if node is Dictionary:
		if node.get("speaker") is String:
			out[node["speaker"]] = true
		for k in node:
			_collect(node[k], out)
	elif node is Array:
		for x in node:
			_collect(x, out)


## Every authored speaker, longest first.
func _speakers() -> Array:
	var seen := {}
	for f in DirAccess.get_files_at(CUTSCENE_DIR):
		if f.ends_with(".json"):
			_collect(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENE_DIR + f)), seen)
	var out: Array = seen.keys()
	out.sort_custom(func(a, b): return str(a).length() > str(b).length())
	return out


func _box(scale: float, speaker: String) -> CutsceneDialogue:
	GameState.text_size_scale = scale
	var d := CutsceneDialogue.new()
	add_child_autofree(d)
	d.show_dialogue([{"speaker": speaker, "text": "A line."}])
	return d


## How far past the box's inner right edge the drawn name runs (<= 0 means it fits).
func _overrun(d: CutsceneDialogue) -> float:
	var l: Label = d._speaker_label
	var font: Font = l.get_theme_font("font")
	var px: int = l.get_theme_font_size("font_size")
	var ends: float = l.position.x + font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return ends - (d._dialogue_box.size.x - CutsceneDialogue.TILE_SIZE)


func test_the_corpus_is_read() -> void:
	var s := _speakers()
	assert_gt(s.size(), 100, "CONTROL: expected the authored speaker roster, read %d" % s.size())
	assert_gt(str(s[0]).length(), 20, "CONTROL: the longest speaker is a long name, got %s" % str(s[0]))


func test_the_name_grows_with_text_size() -> void:
	var name: String = str(_speakers()[0])
	var small := _box(1.0, name)
	var big := _box(2.0, name)
	await get_tree().process_frame
	assert_gt(big._speaker_label.get_theme_font_size("font_size"), small._speaker_label.get_theme_font_size("font_size"),
		"CONTROL: the name's font grows from 100% to 200%, or the fit arm below proves nothing")


func test_the_longest_names_end_inside_the_box_at_every_text_size() -> void:
	var names: Array = _speakers().slice(0, 5)
	for p in SettingsMenu.TEXT_SIZE_PRESETS:
		for n in names:
			var d := _box(float(p), str(n))
			await get_tree().process_frame
			assert_eq(d._speaker_label.text, str(n), "CONTROL: the box shows the speaker as authored")
			var over := _overrun(d)
			assert_true(over <= 0.0, "'%s' runs %.0f px past the dialogue box at Text Size %s" % [n, over, str(p)])


## The arm above must be able to fail: a name three times the longest overruns at 200%.
func test_a_name_that_cannot_fit_is_caught() -> void:
	var n: String = str(_speakers()[0])
	var d := _box(2.0, n + " " + n + " " + n)
	await get_tree().process_frame
	assert_gt(_overrun(d), 0.0, "CONTROL: an impossible name must measure as an overrun, or the fit arm is blind")
