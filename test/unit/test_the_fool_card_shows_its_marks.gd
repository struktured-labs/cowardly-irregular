extends GutTest

## "Gains a mark each world she finds you in" and the bag never showed one; only Records counted them (2026-12-28).

const Menu := preload("res://src/ui/ItemsMenu.gd")
const FLAG := "cutscene_flag_fool_card_marks"

var _had: Variant = null


func before_each() -> void:
	_had = GameState.game_constants.get(FLAG)


func after_each() -> void:
	if _had == null:
		GameState.game_constants.erase(FLAG)
	else:
		GameState.game_constants[FLAG] = _had


func test_the_card_counts_its_marks() -> void:
	var card: Dictionary = ItemSystem.get_item("fool_card")
	assert_string_contains(str(card.get("description", "")), "Gains a mark", "CONTROL: the promise")
	GameState.game_constants[FLAG] = 3
	assert_string_contains(Menu._description_of("fool_card", card), "Marks so far: 3.")
	GameState.game_constants.erase(FLAG)
	assert_eq(Menu._description_of("fool_card", card), str(card["description"]), "none yet: nothing to count")


func test_no_other_item_says_so() -> void:
	GameState.game_constants[FLAG] = 3
	var potion: Dictionary = ItemSystem.get_item("potion")
	assert_eq(Menu._description_of("potion", potion), str(potion["description"]))


func test_every_scene_that_marks_it_sets_the_flag_read_here() -> void:
	for w in range(1, 6):
		var text := FileAccess.get_file_as_string("res://data/cutscenes/world%d_orrery.json" % w)
		assert_string_contains(text, "\"fool_card_marks\"", "world %d" % w)
