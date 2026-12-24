extends GutTest

## Dr. Temporal said "This device materialized overnight ... step on the pad" from the first minute of a new game; the device only
## exists once Mordaine has fallen (World 1 read-through, 2026-12-23). Driven on the real village, both sides of the gate.

const VILLAGE := "res://src/maps/villages/HarmoniaVillage.tscn"
const FALLEN := "cutscene_flag_world1_mordaine_defeated"

var _saved: Dictionary = {}
var _saved_worlds: int = 1


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_worlds = GameState.worlds_unlocked
	GameState.worlds_unlocked = 1
	GameState.game_constants.erase(FALLEN)


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.worlds_unlocked = _saved_worlds
	SoundManager.stop_music()


## [what he says, whether the device stands in the village]
func _village() -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var v = load(VILLAGE).instantiate()
	vp.add_child(v)
	await get_tree().process_frame
	var said := ""
	for n in v.find_children("*", "Area2D", true, false):
		if str(n.get("npc_name")) == "Dr. Temporal":
			said = " ".join(PackedStringArray(n.dialogue_lines))
	return [said, v.find_child("SuburbanPortal", true, false) != null]


func test_he_speaks_of_the_device_only_when_it_is_there() -> void:
	var before: Array = await _village()
	assert_ne(before[0], "", "CONTROL: he stands in Harmonia from the start")
	assert_false(before[1], "CONTROL: no device in a new game")
	assert_false("Step on the pad" in before[0], "there is no pad to step on yet: %s" % before[0])
	GameState.game_constants[FALLEN] = true
	var after: Array = await _village()
	assert_true(after[1], "CONTROL: the device arrives once Mordaine has fallen")
	assert_true("Step on the pad" in after[0], "and now he sends you onto it: %s" % after[0])
