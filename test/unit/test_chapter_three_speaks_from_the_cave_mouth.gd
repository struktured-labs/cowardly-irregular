extends GutTest
## 2026-12-29 (cowir-story, issue #1255): Chapter 3 plays on entering the Whispering Cave, yet it narrated the deepest chamber as a place the party stood in, and the knight as already passed.


func test_it_plays_at_the_entrance_and_only_looks_ahead() -> void:
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_chapter3.json"))
	assert_eq(str(scene["background"]), "cave_entrance", "CONTROL: the scene stands at the cave mouth")
	var said := JSON.stringify(scene["steps"]) if scene.has("steps") else JSON.stringify(scene)
	for arrived in ["The deepest chamber was where", "The party moved past"]:
		assert_false(said.contains(arrived), "the party has not been there yet: '%s'" % arrived)
	assert_true(said.contains("Somewhere far below"), "the bottom of the cave is ahead of them")
	assert_true(said.contains("For one of them."), "and the knight is still waiting, for the Fighter's duel that follows")
