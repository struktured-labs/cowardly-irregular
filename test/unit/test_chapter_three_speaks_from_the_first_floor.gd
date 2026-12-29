extends GutTest

## #1255: chapter 3 plays the moment the party enters the Whispering Cave, but it told them they had walked past the knight
## on floor 5 and stood where the whispers converge. What lies below is now foretold, not visited.

const SCENE := "res://data/cutscenes/world1_chapter3.json"


func _narration() -> String:
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SCENE))
	var out := PackedStringArray()
	for step in scene.get("steps", scene.get("events", [])):
		if str(step.get("type", "")) == "narration":
			out.append(str(step.get("text", "")))
			for l in step.get("lines", []):
				out.append(str(l))
	return "\n".join(out)


func test_it_does_not_walk_the_party_past_the_knight() -> void:
	var told := _narration()
	assert_true(told.contains("knight in ancient plate"), "CONTROL: the Fighter's duel is still foretold")
	assert_false(told.contains("The party moved past"), "the party is at the door and has passed nobody")


func test_what_lies_below_is_said_to_be_below() -> void:
	for l in _narration().split("\n"):
		if l.contains("knight in ancient plate"):
			assert_true(l.contains("below"), "the knight is on floor 5: %s" % l)
		if l.contains("deepest chamber"):
			assert_true(l.contains("a long way down"), "the party is on floor 1: %s" % l)
