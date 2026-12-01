extends GutTest

## cowir-cutscenes 2026-11-30 (main 29781): a boss intro foreshadows its signatures with story's `intro_line`, copied into the scene.
## Two copies of one line must agree, or the intro and the voice clip keyed by its text drift apart unseen.

const SCENES := {
	"pyrroth": "world1_pyrroth_intro",
	"glacius": "world1_glacius_intro",
	"voltharion": "world1_voltharion_intro",
	"umbraxis": "world1_umbraxis_intro",
	"chancellor_mordaine": "world1_mordaine_intro",
}


func _spoken(line: String) -> String:
	var m := RegEx.create_from_string("^[^:]+: '(.*)'$").search(line)
	return m.get_string(1) if m else line


func _texts(node, out: Array) -> void:
	if node is Dictionary:
		if node.has("text"):
			out.append(str(node["text"]))
		for v in node.values():
			_texts(v, out)
	elif node is Array:
		for v in node:
			_texts(v, out)


## Returns [checked, missing]: every intro_line of every boss, and those its intro scene does not say verbatim.
func _audit(dialogue: Dictionary, scene_texts: Dictionary) -> Array:
	var checked := 0
	var missing: Array = []
	for boss in SCENES:
		var sigs = dialogue.get(boss, {}).get("signatures", {})
		for id in sigs:
			if not (sigs[id] is Dictionary) or not sigs[id].has("intro_line"):
				continue
			checked += 1
			var want := _spoken(str(sigs[id]["intro_line"]))
			if not scene_texts.get(boss, []).has(want):
				missing.append("%s.%s: '%s' is not said in %s" % [boss, id, want, SCENES[boss]])
	return [checked, missing]


func test_every_intro_line_is_said_in_its_boss_intro() -> void:
	var dialogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))
	var scene_texts := {}
	for boss in SCENES:
		var path := "res://data/cutscenes/%s.json" % SCENES[boss]
		assert_true(FileAccess.file_exists(path), "CONTROL: %s's intro scene exists at %s" % [boss, path])
		var out: Array = []
		_texts(JSON.parse_string(FileAccess.get_file_as_string(path)), out)
		scene_texts[boss] = out
	assert_gt(scene_texts["pyrroth"].size(), 5, "CONTROL: the walk read Pyrroth's dialogue, got %d lines" % scene_texts["pyrroth"].size())
	var r := _audit(dialogue, scene_texts)
	assert_gt(int(r[0]), 0, "CONTROL: at least one signature carries an intro_line")
	assert_eq(r[1], [], "an intro_line in boss_dialogue.json and the boss's intro scene must say the same words")


func test_the_audit_sees_a_line_the_scene_does_not_say() -> void:
	var dialogue := {"pyrroth": {"signatures": {"_comment": "x", "a": {"intro_line": "Pyrroth: 'Brace.'"}, "b": {"hit_lines": []}}}}
	assert_eq(_audit(dialogue, {"pyrroth": ["Brace."]}), [1, []], "a said line passes; a signature with no intro_line is not judged")
	assert_eq(int(_audit(dialogue, {"pyrroth": ["Brace!"]})[1].size()), 1, "a changed word is caught")
	assert_eq(_spoken("Pyrroth: 'It's mine.'"), "It's mine.", "an apostrophe inside the line survives the strip")
