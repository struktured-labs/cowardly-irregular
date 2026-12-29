extends GutTest

## The Rat King's fall was the news of the year and nobody in the tavern had heard it: Osric still said the cave was hungry, Sir Reginald
## shuddered at a dead king, the smithy's knight counted what came out of the cave. Built through the real rooms.

const ROOMS := "res://src/maps/interiors/%s.gd"
## room -> who has to have heard it.
const HEARD := {
	"TavernInterior": ["Osric", "Old Mack", "Aria", "Sir Reginald", "Melody", "Guard Henryk"],
	"BlacksmithInterior": ["Sir Dallow"],
	"HarmoniaChapelInterior": ["Elowen Dray"],
}

var _saved_constants: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	GameState.game_constants = GameState.DEFAULT_GAME_CONSTANTS.duplicate(true)
	GameState.game_constants["dungeon_flags"] = {}
	GameState.story_flags = {}


func after_each() -> void:
	GameState.game_constants = _saved_constants
	GameState.story_flags = _saved_story


## Everybody in the room, by name -> all they say.
func _talk(room: String) -> Dictionary:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var made: Node = (load(ROOMS % room) as GDScript).new()
	vp.add_child(made)
	for i in 2:
		await get_tree().process_frame
	var out := {}
	for n in made.find_children("*", "Area2D", true, false):
		if n.get("dialogue_lines") is Array and str(n.get("npc_name")) != "":
			out[str(n.npc_name)] = "\n".join(n.dialogue_lines)
	return out


func test_the_rooms_change_their_talk_when_the_king_falls() -> void:
	for room in HEARD:
		GameState.game_constants.erase("cutscene_flag_rat_king_defeated")
		var before: Dictionary = await _talk(room)
		GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
		var after: Dictionary = await _talk(room)
		for who in HEARD[room]:
			assert_true(before.has(who), "CONTROL: %s is in %s" % [who, room])
			assert_true(after.has(who), "and still there afterwards")
			assert_ne(after.get(who, ""), before.get(who, ""), "%s has heard the Rat King fell" % who)
			var said := str(after.get(who, "")).to_lower()
			assert_false(said.contains("castle") or said.contains("chancellor"), "%s does not give the castle away" % who)


## Osric and Henryk have a third set of lines for the Chancellor, and it wins.
func test_the_chancellors_news_is_newer() -> void:
	GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
	var king: Dictionary = await _talk("TavernInterior")
	GameState.game_constants["dungeon_flags"] = {"world1_mordaine_defeated": true}
	var chancellor: Dictionary = await _talk("TavernInterior")
	for who in ["Osric", "Guard Henryk"]:
		assert_ne(chancellor[who], king[who], "%s moves on to the Chancellor" % who)
	assert_eq(chancellor["Aria"], king["Aria"], "CONTROL: the others keep the cave's news")
