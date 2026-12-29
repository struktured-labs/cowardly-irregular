extends GutTest

## 2026-12-24: Theron says the castle "has not always been visible", but the minimap, the world map, the goal strip, the quest log and two wanderers named it before he did, and the arrow led past him.

const TrackerScript = preload("res://src/exploration/QuestTracker.gd")
const LogScript = preload("res://src/ui/QuestLog.gd")
const SceneScript = preload("res://src/exploration/OverworldScene.gd")
const REVEAL := "world1_harmonia_after_cave_complete"

var _saved_story: Dictionary = {}
var _saved_constants: Dictionary = {}
var _saved_worlds: int = 1


func before_each() -> void:
	_saved_story = GameState.story_flags.duplicate(true)
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_worlds = GameState.worlds_unlocked
	_state([])


func after_each() -> void:
	GameState.story_flags = _saved_story
	GameState.game_constants = _saved_constants
	GameState.worlds_unlocked = _saved_worlds


## A fresh game holding exactly these flags.
func _state(flags: Array) -> void:
	GameState.game_constants = GameState.DEFAULT_GAME_CONSTANTS.duplicate(true)
	GameState.game_constants["dungeon_flags"] = {}
	GameState.story_flags = {}
	GameState.worlds_unlocked = 1
	for f in flags:
		GameState.game_constants["cutscene_flag_" + str(f)] = true


func _strip() -> String:
	var host := Node.new()
	add_child_autofree(host)
	var tracker: Node = TrackerScript.new()
	host.add_child(tracker)
	tracker.setup(host)
	return str(tracker._label.text)


func _log_text() -> String:
	var ql = LogScript.new()
	autofree(ql)
	var out: Array = []
	for line in ql._build_quest_lines():
		out.append(str(line["text"]))
	return "\n".join(out)


func _log_active() -> String:
	var ql = LogScript.new()
	autofree(ql)
	return ql._find_active_objective_text()


## Every label the minimap draws, for a map holding the castle, a cave and a village.
func _minimap_labels() -> Array:
	var host := Node2D.new()
	add_child_autofree(host)
	var player := Node2D.new()
	host.add_child(player)
	var mm := OverworldMinimap.new()
	host.add_child(mm)
	mm.setup(host, player, 100, 80, 32, {
		"castle_entrance": Vector2(900, 700), "castle_harmonia_entrance": Vector2(900, 700),
		"cave_entrance": Vector2(1600, 1200), "village_entrance": Vector2(600, 1800)})
	var out: Array = []
	for n in mm._canvas.get_children():
		if n is Label:
			out.append((n as Label).text)
	return out


func test_nothing_names_the_castle_before_the_reveal() -> void:
	for flags in [[], ["prologue_complete", "chapter1_complete"], ["chapter1_complete", "chapter3_complete", "rat_king_defeated", "world1_rat_king_defeat_complete", "chapter4_complete"]]:
		_state(flags)
		assert_false(GameState.castle_harmonia_revealed(), "not revealed with %s" % str(flags))
		assert_false(_strip().to_lower().contains("castle"), "goal strip with %s: %s" % [str(flags), _strip()])
		var text := _log_text().to_lower()
		assert_true(text.contains("►  speak with elder theron"), "CONTROL: the active objective is visible")
		for word in ["castle", "mordaine", "chancellor"]:
			assert_false(text.contains(word), "quest log says '%s' with %s" % [word, str(flags)])
		var labels := _minimap_labels()
		assert_true(labels.has("Village"), "CONTROL: the minimap legend was built")
		assert_false(labels.has("Castle"), "minimap with %s: %s" % [str(flags), str(labels)])


func test_after_the_reveal_everything_names_it() -> void:
	_state(["rat_king_defeated", "world1_rat_king_defeat_complete", REVEAL])
	assert_true(GameState.castle_harmonia_revealed(), "Theron's scene reveals it")
	assert_eq(_strip(), "> Break the dragon seals. Next: Pyrroth, by Ironhaven", "the strip moves on to the seals")
	var text := _log_text()
	assert_true(text.contains("✓  The castle appears on the ridge"), "the log ticks the reveal")
	assert_false(text.contains("Confront Chancellor Mordaine"), "the reveal does not spoil a later goal")
	for obj in LogScript.CHAPTERS[0]["objectives"]:
		if obj["flag"] == "world1_mordaine_defeated":
			break
		if obj["flag"] != "":
			GameState.story_flags[obj["flag"]] = true
	assert_string_contains(_log_text(), "►  Confront Chancellor Mordaine in Castle Harmonia")
	assert_eq(_minimap_labels().count("Castle"), 2, "the minimap draws the castle and its legend row")


func test_the_world_map_waits_too() -> void:
	var saved: Dictionary = GameState.world_atlas.duplicate(true)
	GameState.world_atlas = {}
	WorldAtlas.reveal(1, Vector2i(10, 10), {"castle_entrance": Vector2(330, 330), "cave_entrance": Vector2(290, 330)}, 32)
	assert_true(WorldAtlas.places(1).has("castle_entrance"), "CONTROL: the party has walked past the castle's spot")
	var before := WorldAtlasView.shown_places(1)
	_state(["rat_king_defeated", REVEAL])
	var after := WorldAtlasView.shown_places(1)
	GameState.world_atlas = saved
	assert_false(before.has("castle_entrance"), "hidden before the reveal")
	assert_true(before.has("cave_entrance"), "CONTROL: other places stay")
	assert_true(after.has("castle_entrance"), "shown after it, with nothing walked again")


func test_between_the_rat_king_and_the_reveal_everything_leads_home() -> void:
	_state(["chapter1_complete", "chapter3_complete", "rat_king_defeated", "world1_rat_king_defeat_complete"])
	for f in ["prologue_complete", "talked_to_theron", "spotlight_unlocked_cleric", "spotlight_unlocked_rogue", "spotlight_unlocked_mage", "spotlight_unlocked_fighter"]:
		GameState.game_constants["cutscene_flag_" + f] = true
	assert_eq(_strip(), "> Take the news back to Harmonia", "the strip sends the party home")
	assert_eq(_log_active(), "Tell Harmonia what came out of the cave", "the log agrees")
	var scene = SceneScript.new()
	add_child_autofree(scene)
	await get_tree().process_frame
	var village: Vector2 = scene.spawn_points.get("village_entrance", Vector2.ZERO)
	assert_ne(village, Vector2.ZERO, "CONTROL: the village is on the map")
	assert_eq(scene._get_objective_position(), village, "the arrow points at Harmonia, not past it")
	var hint: String = scene._spine_telegraph_text(GameState)
	assert_true(hint.contains("Harmonia") and not hint.to_lower().contains("castle"), "the wanderers send them home: " + hint)
	GameState.game_constants["cutscene_flag_" + REVEAL] = true
	assert_ne(scene._get_objective_position(), village, "after the reveal the arrow leaves for a seal")


## No save loses the castle: one already past the reveal never saw the scene, or skipped it.
func test_a_save_past_the_reveal_keeps_the_castle() -> void:
	for flags in [["rat_king_defeated", "ice_dragon_defeated"], ["castle_warden_defeated"], ["world1_mordaine_defeated"]]:
		_state(flags)
		assert_true(GameState.castle_harmonia_revealed(), "revealed with %s" % str(flags))
		assert_ne(_log_active(), "Tell Harmonia what came out of the cave", "and not sent back with %s" % str(flags))
	_state([])
	GameState.worlds_unlocked = 2
	assert_true(GameState.castle_harmonia_revealed(), "World 2 open means Mordaine is behind them")
	_state(["fire_dragon_defeated"])
	assert_false(GameState.castle_harmonia_revealed(), "a dragon alone is not enough: the Rat King comes first")


func test_the_real_dungeon_flags_count() -> void:
	_state([])
	GameState.game_constants["dungeon_flags"] = {"rat_king_defeated": true}
	assert_eq(_strip(), "> Take the news back to Harmonia", "a Rat King stored where the cave writes it moves the strip")
	GameState.game_constants["dungeon_flags"]["fire_dragon_defeated"] = true
	assert_true(_strip().contains("dragon seals"), "a seal broken first is not sent back: " + _strip())
