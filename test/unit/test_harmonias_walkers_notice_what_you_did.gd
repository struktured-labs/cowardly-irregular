extends GutTest

## Eight people walk Harmonia and each had one line for the whole game: Kid Acrees said the cart had never moved beside a mended cart.

var _saved_constants: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	GameState.story_flags = {}
	for flag in ["rat_king_defeated", "world1_mordaine_defeated"]:
		GameState.game_constants.erase(flag)
		GameState.game_constants.erase("cutscene_flag_" + flag)
	GameState.game_constants["dungeon_flags"] = {}


func after_each() -> void:
	GameState.game_constants = _saved_constants
	GameState.story_flags = _saved_story


func _walkers() -> Dictionary:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/HarmoniaVillage.gd") as GDScript).new()
	vp.add_child(v)
	var out := {}
	for n in v.npcs.get_children():
		if n is WanderingNPC:
			out[str(n.npc_name)] = n
	return out


func test_each_says_something_new_after_the_cave_and_after_the_chancellor() -> void:
	var later: Dictionary = load("res://src/maps/villages/HarmoniaVillage.gd")._WALKERS_LATER
	var walkers := _walkers()
	assert_gt(later.size(), 5, "control: walkers have later lines")
	for who in later:
		assert_true(walkers.has(who), "%s has later lines and walks the village" % who)
		if not walkers.has(who):
			continue
		var said := [walkers[who]._get_current_dialogue()]
		assert_eq(said[0], walkers[who].dialogue, "control: %s starts on the first line" % who)
		GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
		said.append(walkers[who]._get_current_dialogue())
		GameState.game_constants["cutscene_flag_world1_mordaine_defeated"] = true
		said.append(walkers[who]._get_current_dialogue())
		GameState.game_constants.erase("cutscene_flag_rat_king_defeated")
		GameState.game_constants.erase("cutscene_flag_world1_mordaine_defeated")
		assert_ne(said[1], said[0], "%s noticed the Rat King fall" % who)
		assert_ne(said[2], said[1], "%s noticed the Chancellor go" % who)


## Whoever walks here all day and all night is on the list, so the next artist villager is not forgotten.
func test_nobody_who_always_walks_here_is_left_out() -> void:
	var later: Dictionary = load("res://src/maps/villages/HarmoniaVillage.gd")._WALKERS_LATER
	var by_day_or_night := ["Wandering Merchant", "Hoop Boy Wim", "Lamplighter Tam"]
	for who in _walkers():
		assert_true(later.has(who) or by_day_or_night.has(who), "%s says one line for the whole game" % who)
