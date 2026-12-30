extends GutTest

## #1255: Maple Heights' "Kid on Bicycle" spoke from the shopkeeper's bearded portrait.

const DialogueScript := preload("res://src/cutscene/CutsceneDialogue.gd")
const SCENE := "res://data/cutscenes/world2_maple_heights_npcs.json"


func _lines_of(speaker: String, node: Variant) -> Array:
	var out: Array = []
	if node is Array:
		for x in node:
			out.append_array(_lines_of(speaker, x))
	elif node is Dictionary:
		if str(node.get("speaker", "")) == speaker:
			out.append(node)
		for v in node.values():
			out.append_array(_lines_of(speaker, v))
	return out


func test_the_kid_has_a_childs_face() -> void:
	var lines := _lines_of("Kid on Bicycle", JSON.parse_string(FileAccess.get_file_as_string(SCENE)))
	assert_eq(lines.size(), 2, "CONTROL: the kid's two lines are found")
	for l in lines:
		assert_eq(str(l.get("portrait", "")), "child", "\"%s\" is said by a %s" % [l["text"], l.get("portrait", "")])
		assert_eq(str(l.get("theme", "")), "child")


func test_the_childs_face_exists() -> void:
	assert_true(DialogueScript.CHARACTER_THEMES.has("child"), "no colours for a child's box")
	assert_true(ResourceLoader.exists("res://assets/sprites/portraits/npcs/child.png"), "no child portrait")
