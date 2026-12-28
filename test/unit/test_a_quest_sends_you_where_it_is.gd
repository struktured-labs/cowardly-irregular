extends GutTest

## Two objectives named the wrong place and a traveller the wrong number of floors (read against the maps, 2026-12-27).

const DIRS := "res://src/maps/villages/"

var _constants: Dictionary = {}


## After the cave, when the trouble these quests are about has come.
func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	GameState.game_constants["cutscene_flag_rat_king_defeated"] = true


func after_each() -> void:
	GameState.game_constants = _constants


func _village(stem: String) -> Node2D:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load(DIRS + stem + ".gd") as GDScript).new()
	vp.add_child(v)
	return v


func _objective(quest: String, step: int) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests/%s.json" % quest))
	for o in data["objectives"]:
		if int(o["step"]) == step:
			return str(o["description"])
	return ""


func _masterite(v: Node2D, archetype: String) -> Node2D:
	for n in v.npcs.get_children():
		if n is MasteriteEncounter and n.archetype == archetype:
			return n
	return null


func test_the_man_in_gold_armor_is_by_the_south_gate() -> void:
	var v := _village("SandriftVillage")
	var warden := _masterite(v, "warden")
	var gate := v.transitions.get_node_or_null("Exit") as Node2D
	assert_not_null(warden, "CONTROL: the Warden is placed")
	assert_not_null(gate, "CONTROL: the village has its exit")
	if warden == null or gate == null:
		return
	assert_gt(gate.position.y, v._get_map_pixel_size().y * 0.75, "CONTROL: the exit is in the south")
	assert_lt(warden.position.distance_to(gate.position), 8 * 32.0, "he stands on the road to it")
	assert_string_contains(_objective("w1_sandrift_water_on_the_road", 2), "south gate")
	assert_false(FileAccess.get_file_as_string("res://data/quests/w1_sandrift_water_on_the_road.json").contains("road east"), "nor does the quest say east anywhere else")
	for n in v.npcs.get_children():
		if str(n.get("npc_id")) == "caravan_master_kes":
			assert_string_contains("\n".join(n.dialogue_lines), "in gold armor by the south gate", "and Kes says so too")
			assert_false("\n".join(n.dialogue_lines).contains("road east"), "nor does Kes")


func test_the_hunter_is_in_the_trees_south_of_vesper() -> void:
	var v := _village("EldertreeVillage")
	var tempo := _masterite(v, "tempo")
	var vesper: Node2D = null
	for n in v.npcs.get_children():
		if str(n.get("npc_id")) == "elder_vesper":
			vesper = n
	assert_not_null(tempo, "CONTROL: the Tempo is placed")
	assert_not_null(vesper, "CONTROL: so is Elder Vesper")
	if tempo == null or vesper == null:
		return
	var way: Vector2 = tempo.position - vesper.position
	assert_gt(way.y, absf(way.x), "south of the elder, not some other way")
	assert_lt(way.length(), 6 * 32.0, "and just south")
	assert_string_contains(_objective("w1_eldertree_rangers_empty_house", 3), "south of Elder Vesper")


func test_the_guard_knows_how_deep_the_cave_goes() -> void:
	var cave: Object = (load("res://src/maps/dungeons/WhisperingCave.gd") as GDScript).new()
	var word: String = ["", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight"][cave.total_floors]
	cave.free()
	assert_string_contains(FileAccess.get_file_as_string("res://src/exploration/OverworldScene.gd"), "That cave goes deep. %s floors, they say." % word)
