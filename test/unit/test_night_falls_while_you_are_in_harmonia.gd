extends GutTest

## Who is out was decided when the player entered, so whoever was inside at nightfall kept the day's people until the next visit.
## The clock is turned in a village that is already built. People come and go out of sight, and never during a talk.

const DAY := 0.3
const NIGHT := 0.8
const DAY_PEOPLE := ["Berit", "Market Seller Odette", "Gardener Nessa", "Wheelwright Corbin", "Hoop Boy Wim", "Young Pip", "Wandering Merchant"]
const NIGHT_PEOPLE := ["Lamplighter Tam"]
const ALWAYS := ["Elder Theron", "Scholar Milo", "Phil the Lost", "Bram Smith"]

var _v: Node2D = null
var _saved_phase: float = 0.0
var _saved_constants: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved_phase = GameState.day_phase
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)


func after_each() -> void:
	GameState.day_phase = _saved_phase
	GameState.game_constants = _saved_constants
	GameState.story_flags = _saved_story
	InputLockManager.pop_lock("shift_test")


func _enter(phase: float) -> void:
	GameState.day_phase = phase
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	_v = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	vp.add_child(_v)
	_v.get_node("ShiftClock").stop()
	await get_tree().process_frame


func _out() -> Array:
	var names: Array = []
	for n in _v.npcs.get_children():
		if "npc_name" in n and not n.is_queued_for_deletion():
			names.append(str(n.npc_name))
	return names


## Stand somewhere, let the camera follow, and give the clock enough ticks for everybody.
func _ticks_at(cell: Vector2i, n: int = 14) -> void:
	_v.player.position = (Vector2(cell) + Vector2(0.5, 0.5)) * 32.0
	_v.camera.reset_smoothing()
	_v.camera.force_update_scroll()
	for i in n:
		_v._change_shift()
		await get_tree().process_frame


func test_nightfall_sends_them_home_and_the_lamplighter_comes() -> void:
	await _enter(DAY)
	for who in DAY_PEOPLE:
		assert_true(_out().has(who), "control: %s is out by day" % who)
	GameState.day_phase = NIGHT
	assert_true(GameState.is_night(), "control: the clock says night")
	for cell in [Vector2i(5, 5), Vector2i(38, 5), Vector2i(5, 30), Vector2i(38, 30)]:
		await _ticks_at(cell)
	var out := _out()
	for who in DAY_PEOPLE:
		assert_false(out.has(who), "%s has gone home" % who)
	for who in NIGHT_PEOPLE + ALWAYS:
		assert_true(out.has(who), "%s is out by night" % who)
	GameState.day_phase = DAY
	for cell in [Vector2i(5, 5), Vector2i(38, 5), Vector2i(5, 30), Vector2i(38, 30)]:
		await _ticks_at(cell)
	out = _out()
	for who in DAY_PEOPLE + ALWAYS:
		assert_eq(out.count(who), 1, "%s is back in the morning, once" % who)
	assert_false(out.has("Lamplighter Tam"), "and the lamplighter sleeps")


func test_nobody_vanishes_or_appears_in_front_of_the_player() -> void:
	await _enter(DAY)
	GameState.day_phase = NIGHT
	await _ticks_at(Vector2i(8, 27))
	assert_true(_out().has("Gardener Nessa"), "Nessa works beside the player, so she stays until they look away")
	await _ticks_at(Vector2i(38, 5))
	assert_false(_out().has("Gardener Nessa"), "then she is gone")


func test_a_talk_or_a_scene_holds_everybody() -> void:
	await _enter(DAY)
	var before := _out().size()
	GameState.day_phase = NIGHT
	InputLockManager.push_lock("shift_test")
	await _ticks_at(Vector2i(38, 5))
	assert_eq(_out().size(), before, "nobody moves while something holds the screen")
	InputLockManager.pop_lock("shift_test")
	await _ticks_at(Vector2i(38, 5))
	assert_ne(_out().size(), before, "control: and afterwards they do")


## A door frees the village and builds it again on the way out, so dusk indoors is settled by the clock at the door.
func test_dusk_indoors_is_settled_when_you_step_out() -> void:
	await _enter(DAY)
	assert_true(_out().has("Berit"), "control: out when the player went in")
	_v.queue_free()
	await get_tree().process_frame
	await _enter(NIGHT)
	var out := _out()
	for who in DAY_PEOPLE:
		assert_false(out.has(who), "%s went home meanwhile" % who)
	assert_eq(out.count("Lamplighter Tam"), 1, "the lamplighter is out, once")
	await _ticks_at(Vector2i(38, 5))
	assert_eq(_out().count("Lamplighter Tam"), 1, "and the clock does not send a second one")


func _flora() -> Node:
	return _person("Flora")


func _person(who: String) -> Node:
	for n in _v.npcs.get_children():
		if str(n.get("npc_name")) == who:
			return n
	return null


## She stays out at night, but what she says is the hour's: the same lines a player entering then would hear.
func test_flora_says_what_the_hour_says() -> void:
	GameState.story_flags.erase("world1_mordaine_defeated")
	GameState.game_constants.erase("cutscene_flag_world1_mordaine_defeated")
	GameState.game_constants["dungeon_flags"] = {}
	await _enter(NIGHT)
	var entered_by_night: Array = _flora().dialogue_lines
	await _enter(DAY)
	var by_day: Array = _flora().dialogue_lines
	assert_ne(by_day, entered_by_night, "control: she has lines of her own for the night")
	GameState.day_phase = NIGHT
	_v._change_shift()
	assert_eq(_flora().dialogue_lines, entered_by_night, "night falls and she says the night's")
	GameState.day_phase = DAY
	_v._change_shift()
	assert_eq(_flora().dialogue_lines, by_day, "and the day's in the morning")


## Boris had lines for the night too, and kept them past sunrise: "the gate is closed at sundown", said at noon. Before the cave and after it.
func test_boris_says_what_the_hour_says() -> void:
	var before_cave: Array = []
	for cave_done in [false, true]:
		GameState.game_constants["cutscene_flag_world1_harmonia_after_cave_complete"] = cave_done
		await _enter(DAY)
		var by_day: Array = _person("Guard Boris").dialogue_lines
		await _enter(NIGHT)
		var by_night: Array = _person("Guard Boris").dialogue_lines
		assert_ne(by_day, before_cave, "control: the cave changed what he says")
		before_cave = by_day
		assert_ne(by_day, by_night, "control: he has lines of his own for the night (cave done: %s)" % cave_done)
		GameState.day_phase = DAY
		_v._change_shift()
		assert_eq(_person("Guard Boris").dialogue_lines, by_day, "the sun comes up and he says the day's (cave done: %s)" % cave_done)
		GameState.day_phase = NIGHT
		_v._change_shift()
		assert_eq(_person("Guard Boris").dialogue_lines, by_night, "and the night's when it falls (cave done: %s)" % cave_done)
