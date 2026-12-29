extends GutTest

## Scriptura's entrance sat inside the castle's gate. When the castle came to ask for all four dragons (bad8511ca, 2026-08-22) the capital
## went with it: Rowan's, the Tally's and the Guild's quests, and Theron's own "go ask them", sent the party to a road that was not there.

const DRAGONS := ["fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]

var _saved_constants: Dictionary = {}
var _saved_story: Dictionary = {}
var _saved_worlds: int = 1


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	_saved_worlds = GameState.worlds_unlocked
	GameState.worlds_unlocked = 1
	GameState.story_flags = {}
	GameState.game_constants["dungeon_flags"] = {}
	for flag in DRAGONS + ["rat_king_defeated", "world1_harmonia_after_cave_complete", "castle_warden_defeated", "world1_mordaine_defeated"]:
		GameState.game_constants.erase(flag)
		GameState.game_constants.erase("cutscene_flag_" + flag)


func after_each() -> void:
	GameState.game_constants = _saved_constants
	GameState.story_flags = _saved_story
	GameState.worlds_unlocked = _saved_worlds


func _world() -> Node2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var w: Node2D = (load("res://src/exploration/OverworldScene.gd") as GDScript).new()
	vp.add_child(w)
	return w


func _signed(w: Node2D) -> bool:
	for n in w.get_children():
		if n is Signpost and "Scriptura" in n.sign_text:
			return true
	return false


func test_the_road_opens_with_therons_scene_and_the_castle_stays_shut() -> void:
	var before := _world()
	assert_null(before.transitions.get_node_or_null("ScripturaEntrance"), "not before the cave")
	assert_false(_signed(before), "and no sign to a road that is not there")
	GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
	assert_null(_world().transitions.get_node_or_null("ScripturaEntrance"), "not before Theron's scene either: it names the castle")
	GameState.game_constants["cutscene_flag_world1_harmonia_after_cave_complete"] = true
	var after := _world()
	assert_not_null(after.transitions.get_node_or_null("ScripturaEntrance"), "with every dragon still alive, the capital can be reached")
	assert_true(_signed(after), "and it is signed")
	assert_true(after.spawn_points.has("scriptura_return"), "and the way back has its spot")
	assert_null(after.transitions.get_node_or_null("CastleHarmonia"), "CONTROL: the castle still waits for the four seals")


func test_it_is_still_there_after_the_chancellor() -> void:
	GameState.game_constants["dungeon_flags"] = {"world1_mordaine_defeated": true}
	assert_not_null(_world().transitions.get_node_or_null("ScripturaEntrance"))


## A save from before this fix, past the Rat King with every dragon alive, written to JSON and loaded: the road is there, nothing to replay.
func test_an_old_save_past_the_cave_finds_the_road() -> void:
	var here: Dictionary = GameState.to_dict()
	GameState.game_constants["dungeon_flags"] = {"cave_rat_king_defeated": true}
	GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
	GameState.game_constants["cutscene_flag_world1_harmonia_after_cave_complete"] = true
	var on_disk := JSON.stringify(GameState.to_dict())
	GameState.game_constants = {"dungeon_flags": {}}
	assert_null(_world().transitions.get_node_or_null("ScripturaEntrance"), "CONTROL: nothing left over before the load")
	GameState.from_dict(JSON.parse_string(on_disk))
	var w := _world()
	assert_not_null(w.transitions.get_node_or_null("ScripturaEntrance"), "the loaded party finds the road")
	assert_true(_signed(w), "and its sign")
	assert_null(w.transitions.get_node_or_null("CastleHarmonia"), "CONTROL: the castle still waits")
	GameState.from_dict(JSON.parse_string(JSON.stringify(here)))


## Every other town had its name on the minimap and on the painted world map; the capital was on neither.
func test_both_maps_name_the_capital_once_the_road_is_open() -> void:
	for open in [false, true]:
		if open:
			GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
			GameState.game_constants["cutscene_flag_world1_harmonia_after_cave_complete"] = true
		var w := _world()
		assert_eq(w.spawn_points.has("scriptura_entrance"), open, "the place is known when the road is there")
		var host := Node2D.new()
		add_child_autofree(host)
		var player := Node2D.new()
		host.add_child(player)
		var minimap := OverworldMinimap.new()
		host.add_child(minimap)
		minimap.setup(host, player, w.MAP_WIDTH, w.MAP_HEIGHT, 32, w.spawn_points)
		var names: Array = []
		for n in minimap._canvas.get_children():
			if n is Label:
				names.append(n.text)
		assert_true(names.has("Harmonia"), "CONTROL: the minimap names its towns")
		assert_eq(names.has("Capital"), open)
	assert_eq(WorldAtlasView.place_label("scriptura_entrance"), "Scriptura", "the painted map says it in full")
