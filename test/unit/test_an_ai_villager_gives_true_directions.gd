extends GutTest

## An AI villager was told only "Harmonia Village", so asked the way to the cave it had to make one up; Boris's own notes
## said his south gate faces the cave, which lies to the northwest. The prompt now carries the painted map's directions.

const PlaceFacts := preload("res://src/llm/PlaceFacts.gd")

var _world: int = 1
var _constants: Dictionary = {}
var _story: Dictionary = {}


func before_each() -> void:
	_world = GameState.current_world
	_constants = GameState.game_constants.duplicate(true)
	_story = GameState.story_flags.duplicate(true)
	GameState.current_world = 1


func after_each() -> void:
	GameState.current_world = _world
	GameState.game_constants.clear()
	GameState.game_constants.merge(_constants)
	GameState.story_flags.clear()
	GameState.story_flags.merge(_story)


func _prompts() -> Dictionary:
	return {
		"opening": DialoguePrompts.build_npc_opening("Guard Boris", "a guard", "Harmonia", []),
		"reply": DialoguePrompts.build_npc_reply("Guard Boris", "a guard", "Harmonia", [], "Halt.", "Where is the cave?"),
		"merged": DialoguePrompts.build_combined_reply("Guard Boris", "a guard", "Harmonia", [], "Halt.", "Where is the cave?", 3),
	}


func test_every_villager_prompt_carries_the_way_to_the_cave() -> void:
	var all: Dictionary = _prompts()
	for which in all:
		assert_string_contains(all[which], "the Whispering Cave: a short walk to the northwest", which)


## Every place is on the map, and its direction points the same way as the step from the village.
func test_each_direction_agrees_with_the_painted_map() -> void:
	var at: Dictionary = PlaceFacts.tiles()
	var said: String = PlaceFacts.text()
	assert_true(at.has(PlaceFacts.HOME), "CONTROL: the village is on the map")
	for letter in PlaceFacts.NAMED:
		assert_true(at.has(letter), "%s is on the map" % PlaceFacts.NAMED[letter])
		var step: Vector2 = at[letter] - at[PlaceFacts.HOME]
		var line: String = said.get_slice("- %s: " % PlaceFacts.NAMED[letter], 1).get_slice("\n", 0)
		var word: String = line.get_slice(" to the ", 1)
		if absf(step.y) > absf(step.x) * 0.5:
			assert_eq(word.begins_with("south"), step.y > 0.0, "%s: %s" % [PlaceFacts.NAMED[letter], line])
		if absf(step.x) > absf(step.y) * 0.5:
			assert_eq(word.ends_with("east"), step.x > 0.0, "%s: %s" % [PlaceFacts.NAMED[letter], line])


func test_the_map_read_is_the_one_the_overworld_is_built_from() -> void:
	assert_eq([PlaceFacts.MAP_IMAGE, PlaceFacts.MAP_WORLD], WorldAtlas.WORLDS[1])


func test_the_secrets_stay_secret() -> void:
	var said: String = PlaceFacts.text(true).to_lower()
	for word in ["warren", "portal", "hidden", "passage"]:
		assert_false(said.contains(word), "'%s' is the player's to find" % word)


func test_the_castle_is_named_only_once_it_stands_on_the_map() -> void:
	var scene = load("res://src/exploration/OverworldScene.gd")
	assert_eq(PlaceFacts.CASTLE_NEEDS, Array(scene.W1_SPINE_FLAGS), "the same steps open it")
	var fresh = load("res://test/unit/helpers/fresh_campaign.gd").new()
	fresh.clear()
	assert_false(DialoguePrompts.place_facts().contains("Castle Harmonia"), "CONTROL: a fresh campaign")
	GameState.story_flags["rat_king_defeated"] = true
	assert_false(DialoguePrompts.place_facts().contains("Castle Harmonia"), "the Rat King alone does not open it")
	for f in PlaceFacts.CASTLE_NEEDS:
		GameState.story_flags[f] = true
	assert_string_contains(DialoguePrompts.place_facts(), "Castle Harmonia: right beside the Whispering Cave")


func test_scriptura_is_named_once_its_road_is_open() -> void:
	load("res://test/unit/helpers/fresh_campaign.gd").new().clear()
	assert_eq(DialoguePrompts.place_facts().contains("Scriptura"), GameState.castle_harmonia_revealed(), "named exactly while the road is open")
	assert_false(PlaceFacts.text(true, false).contains("Scriptura"))
	assert_string_contains(PlaceFacts.text(false, true), "Scriptura, the capital: its road starts right outside the village gate")


func test_other_worlds_say_nothing_of_this_land() -> void:
	GameState.current_world = 2
	assert_eq(DialoguePrompts.place_facts(), "")


func test_boris_is_not_told_his_gate_faces_the_cave() -> void:
	assert_false(FileAccess.get_file_as_string("res://data/cutscenes/npc_showcase_personas.json").contains("faces the cave"))
