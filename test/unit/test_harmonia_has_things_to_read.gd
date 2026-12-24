extends GutTest

## Harmonia is the first place a demo player sees, and outdoors it had two things to read (2026-12-23). These five stand beside what
## they describe, are read on foot, and change with the story.

const VILLAGE := "res://src/maps/villages/HarmoniaVillage.tscn"
const NEW := ["harmonia_inn_notice", "harmonia_market_prices", "harmonia_grut_stall", "harmonia_broken_cart", "harmonia_north_ridge", "harmonia_green_house", "harmonia_statue"]
const TILE := 32

var _saved: Dictionary = {}
var _saved_story: Dictionary = {}
var _saved_phase: float = 0.0
var _saved_worlds: int = 1


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	_saved_phase = GameState.day_phase
	_saved_worlds = GameState.worlds_unlocked
	GameState.worlds_unlocked = 1


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.story_flags = _saved_story
	GameState.day_phase = _saved_phase
	GameState.worlds_unlocked = _saved_worlds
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
		_forget_the_castle()
		GameState.story_flags.erase("chapter1_complete")
		GameState.game_constants.erase("cutscene_flag_chapter1_complete")
		assert_eq(ReadableProp.text_now(entry), entry["text"], "%s: a new game reads the first text" % id)
		for later in entry.get("after", []):
			changing += 1
			GameState.set_story_flag("world1_harmonia_after_cave_complete" if later["flag"] == "castle_harmonia_revealed" else later["flag"], true)
			assert_eq(ReadableProp.text_now(entry), later["text"], "%s after %s" % [id, later["flag"]])
	assert_gt(changing, 5, "CONTROL: several of them change")


## The castle is Theron's reveal; nothing readable may mention it before then.
func test_the_ridge_keeps_the_secret() -> void:
	var ridge: Dictionary = _pack()["harmonia_north_ridge"]
	assert_false("castle" in str(ridge["text"]).to_lower(), "the ridge is 'empty' until the reveal")
	_forget_the_castle()
	assert_false(GameState.castle_harmonia_revealed(), "CONTROL: a new game has not seen it")
	assert_eq(ReadableProp.text_now(ridge), ridge["text"], "and it says so")
	GameState.set_story_flag("rat_king_defeated", true)
	GameState.set_story_flag("fire_dragon_defeated", true)
	assert_true("castle" in ReadableProp.text_now(ridge).to_lower(), "a player whose map already shows it is not told the ridge is empty")


## Every flag that settles castle_harmonia_revealed(), unset.
func _forget_the_castle() -> void:
	for f in ["world1_harmonia_after_cave_complete", "world1_mordaine_defeated", "castle_warden_defeated", "rat_king_defeated",
			"fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]:
		GameState.story_flags.erase(f)
		GameState.game_constants.erase(f)
		GameState.game_constants.erase("cutscene_flag_" + f)
	GameState.game_constants["dungeon_flags"] = {}


## [every villager's name -> node] in a freshly entered Harmonia, by day or by night.
func _people(night: bool) -> Dictionary:
	GameState.day_phase = 0.8 if night else 0.3
	var v = load(VILLAGE).instantiate()
	add_child_autofree(v)
	await get_tree().process_frame
	var out := {}
	for n in v.npcs.get_children():
		if n.get("npc_name") != null:
			out[str(n.npc_name)] = n
	return out


const WORKERS := ["Berit", "Market Seller Odette", "Gardener Nessa", "Wheelwright Corbin", "Hoop Boy Wim"]


func test_the_lawns_have_people_by_day_and_they_go_home_at_night() -> void:
	var day: Dictionary = await _people(false)
	for who in WORKERS + ["Young Pip", "Wandering Merchant"]:
		assert_true(day.has(who), "%s is out by day" % who)
	assert_false(day.has("Lamplighter Tam"), "the lamps are not lit by day")
	var night: Dictionary = await _people(true)
	for who in WORKERS + ["Young Pip", "Wandering Merchant"]:
		assert_false(night.has(who), "%s has gone home" % who)
	assert_true(night.has("Lamplighter Tam"), "and the lamplighter walks")
	for who in ["Elder Theron", "Scholar Milo", "Phil the Lost", "Bram Smith", "Farmer Aldwick"]:
		assert_true(night.has(who), "%s stays: a scene or a quest looks for him" % who)


func test_the_new_people_notice_what_happened() -> void:
	GameState.game_constants.erase("cutscene_flag_world1_harmonia_after_cave_complete")
	GameState.game_constants.erase("cutscene_flag_world1_mordaine_defeated")
	GameState.story_flags.erase("world1_mordaine_defeated")
	GameState.game_constants["dungeon_flags"] = {}
	var before: Dictionary = await _people(false)
	GameState.game_constants["cutscene_flag_world1_harmonia_after_cave_complete"] = true
	var after: Dictionary = await _people(false)
	GameState.set_story_flag("world1_mordaine_defeated", true)
	var last: Dictionary = await _people(false)
	for who in WORKERS.slice(0, 4):
		assert_ne(before[who].dialogue_lines, after[who].dialogue_lines, "%s notices the cave" % who)
		assert_ne(after[who].dialogue_lines, last[who].dialogue_lines, "%s notices Mordaine" % who)


## Nobody new may stand where another press already answers (nearest wins, so the loser goes mute).
func test_nobody_new_crowds_another() -> void:
	var day: Dictionary = await _people(false)
	for who in WORKERS.slice(0, 4):
		for other in day:
			if other != who and not (other in ["Wandering Merchant", "Hoop Boy Wim"]):
				assert_gt(day[who].position.distance_to(day[other].position), 1.9 * TILE, "%s stands on top of %s" % [who, other])


func test_the_mapmakers_attic_can_be_read() -> void:
	var room = load("res://src/maps/interiors/HarmoniaCartographerInterior.gd").new()
	add_child_autofree(room)
	await get_tree().process_frame
	for id in ["cartographer_rejected_drafts", "cartographer_drawing_table"]:
		assert_not_null(room.npcs.get_node_or_null("Examine_" + id), "%s is placed" % id)
	assert_false("castle" in str(_pack()["cartographer_rejected_drafts"]["text"]).to_lower(), "the attic keeps the ridge's secret too")


## Every resident's words in a new game, before Theron's reveal: nobody may mention the castle yet.
func test_nobody_in_harmonia_spoils_the_castle() -> void:
	_forget_the_castle()
	var heard := 0
	var spoilers: Array = []
	for path in [VILLAGE, "res://src/maps/interiors/HarmoniaCartographerInterior.gd", "res://src/maps/interiors/HarmoniaChapelInterior.gd",
			"res://src/maps/interiors/HarmoniaLibraryInterior.gd"]:
		var place = load(path).instantiate() if path.ends_with(".tscn") else load(path).new()
		add_child_autofree(place)
		await get_tree().process_frame
		for n in place.npcs.get_children():
			var said := ""
			if n.get("dialogue_lines") != null:
				said = " ".join(PackedStringArray(n.dialogue_lines))
			elif n.get("dialogue") != null:
				said = str(n.dialogue)
			heard += 1 if said != "" else 0
			if "castle" in said.to_lower():
				spoilers.append("%s: %s" % [n.get("npc_name"), said])
	assert_gt(heard, 20, "CONTROL: the residents were heard, %d of them" % heard)
	assert_eq(spoilers, [], "the castle is Theron's to reveal: %s" % [spoilers])


## Night falls while the player stands in the village: people go and come only where nobody is looking (cowir-ai and cowir-sprites, 2026-12-24).
func _names_of(v: Node) -> Array:
	var out: Array = []
	for n in v.npcs.get_children():
		if n.get("npc_name") != null and not n.is_queued_for_deletion():
			out.append(str(n.npc_name))
	return out


## A village by day whose camera sees only `around`, in cells.
func _watched_village(around: Vector2i) -> Node:
	GameState.day_phase = 0.3
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v = load(VILLAGE).instantiate()
	vp.add_child(v)
	var eye := Camera2D.new()
	vp.add_child(eye)
	eye.global_position = Vector2(around * TILE)
	eye.make_current()
	eye.reset_smoothing()
	await get_tree().process_frame
	await get_tree().process_frame
	v.get_node("HoursClock").stop()
	return v


func test_night_falls_on_a_player_who_is_already_there() -> void:
	var v: Node = await _watched_village(Vector2i(5, 3))
	assert_true("Berit" in _names_of(v) and "Young Pip" in _names_of(v), "CONTROL: it is day")
	v._keep_hours()
	assert_true("Berit" in _names_of(v), "CONTROL: nothing changes while it stays day")
	GameState.day_phase = 0.8
	assert_true(GameState.is_night(), "CONTROL: night has fallen")
	v._keep_hours()
	for who in WORKERS + ["Young Pip", "Wandering Merchant"]:
		assert_false(who in _names_of(v), "%s has gone home" % who)
	assert_true("Lamplighter Tam" in _names_of(v), "and the lamplighter has come")
	assert_true("Elder Theron" in _names_of(v), "CONTROL: those who keep no hours stay")
	await get_tree().process_frame
	GameState.day_phase = 0.3
	v._keep_hours()
	assert_true("Berit" in _names_of(v), "and in the morning she is back")
	assert_false("Lamplighter Tam" in _names_of(v), "and he is not")
	assert_eq(_names_of(v).count("Berit"), 1, "once")


func test_flora_says_what_the_hour_says() -> void:
	for f in ["world1_harmonia_after_cave_complete", "world1_mordaine_defeated"]:
		GameState.story_flags.erase(f)
		GameState.game_constants.erase("cutscene_flag_" + f)
	GameState.game_constants["dungeon_flags"] = {}
	var v: Node = await _watched_village(Vector2i(5, 3))
	var flora: Node = null
	for n in v.npcs.get_children():
		if str(n.get("npc_name")) == "Flora":
			flora = n
	assert_not_null(flora, "CONTROL: Flora is there")
	var by_day: Array = flora.dialogue_lines
	GameState.day_phase = 0.8
	v._keep_hours()
	var by_night: Array = flora.dialogue_lines
	assert_ne(by_night, by_day, "her night lines come with the night")
	var entered_at_night: Dictionary = await _people(true)
	assert_eq(by_night, entered_at_night["Flora"].dialogue_lines, "the same ones a player entering at night hears")
	GameState.day_phase = 0.3
	v._keep_hours()
	assert_eq(flora.dialogue_lines, by_day, "and the day's in the morning")


func test_nobody_vanishes_while_the_player_looks() -> void:
	var v: Node = await _watched_village(Vector2i(23, 18))
	GameState.day_phase = 0.8
	v._keep_hours()
	assert_true("Berit" in _names_of(v), "Berit is on screen, so she is still there")
	assert_false("Gardener Nessa" in _names_of(v), "CONTROL: Nessa was out of sight, and left")
	v.get_viewport().get_camera_2d().global_position = Vector2(5, 3) * TILE
	v.get_viewport().get_camera_2d().force_update_scroll()
	v._keep_hours()
	assert_false("Berit" in _names_of(v), "she leaves once nobody is looking")


func test_nobody_leaves_in_the_middle_of_a_talk() -> void:
	var v: Node = await _watched_village(Vector2i(5, 3))
	GameState.day_phase = 0.8
	InputLockManager.push_lock("test_hours")
	v._keep_hours()
	assert_true("Berit" in _names_of(v), "a conversation holds everyone where they are")
	InputLockManager.pop_lock("test_hours")
	v._keep_hours()
	assert_false("Berit" in _names_of(v), "CONTROL: and then she goes")
