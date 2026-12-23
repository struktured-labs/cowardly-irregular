extends GutTest

## Harmonia is the first place a demo player sees, and outdoors it had two things to read (2026-12-23). These five stand beside what
## they describe, are read on foot, and change with the story.

const VILLAGE := "res://src/maps/villages/HarmoniaVillage.tscn"
const NEW := ["harmonia_inn_notice", "harmonia_market_prices", "harmonia_grut_stall", "harmonia_broken_cart", "harmonia_north_ridge"]
const TILE := 32
const BV := preload("res://src/maps/villages/BaseVillage.gd")

var _saved: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.story_flags = _saved_story
	SoundManager.stop_music()


func _pack() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/examine_texts.json"))["examines"]


func test_each_is_placed_on_its_own_cell_and_can_be_walked_to() -> void:
	var v = load(VILLAGE).instantiate()
	add_child_autofree(v)
	await get_tree().process_frame
	var start := Vector2i(v.spawn_points["default"] / float(TILE))
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not seen.has(c + d) and v._is_cell_walkable(c + d):
				seen[c + d] = true
				queue.append(c + d)
	assert_gt(seen.size(), 200, "CONTROL: the village is walkable")
	for id in NEW:
		var n: Node2D = v.npcs.get_node_or_null("Examine_" + id)
		assert_not_null(n, "%s is placed" % id)
		if n == null:
			continue
		var cell := Vector2i(floori(n.position.x / TILE), floori(n.position.y / TILE))
		assert_eq(cell, v._examine_anchor_cell(id), "%s stands where it was put" % id)
		assert_true(seen.has(cell), "%s can be reached on foot at %s" % [id, cell])


func test_the_words_follow_the_story() -> void:
	var pack := _pack()
	var changing := 0
	for id in NEW:
		var entry: Dictionary = pack[id]
		for later in entry.get("after", []):
			GameState.story_flags.erase(later["flag"])
			GameState.game_constants.erase("cutscene_flag_" + later["flag"])
		GameState.game_constants["dungeon_flags"] = {}
		assert_eq(BV._examine_text_now(entry), entry["text"], "%s: a new game reads the first text" % id)
		for later in entry.get("after", []):
			changing += 1
			GameState.set_story_flag(later["flag"], true)
			assert_eq(BV._examine_text_now(entry), later["text"], "%s after %s" % [id, later["flag"]])
	assert_gt(changing, 5, "CONTROL: several of them change")


## The castle is Theron's reveal; nothing readable may mention it before then.
func test_the_ridge_keeps_the_secret() -> void:
	assert_false("castle" in str(_pack()["harmonia_north_ridge"]["text"]).to_lower(), "the ridge is 'empty' until the reveal")
