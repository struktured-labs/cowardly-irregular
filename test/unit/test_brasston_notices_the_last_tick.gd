extends GutTest
## 2026-12-22 (cowir-story): World 3 ends with every clock in Brasston stopping, but Pendle still said "If it stops, Brasston stops" and Sprocket still heard a countdown.

const FLAG := "cutscene_flag_world3_complete"
const BEFORE := {"Pendle": "If it stops, Brasston stops", "Sprocket": "Like a countdown", "Brigadier Flux": "the Regulator knows exactly"}
const AFTER := {"Pendle": "Then it started again", "Sprocket": "Everything stopped", "Brigadier Flux": "the Regulator's gone"}

var _had: bool
var _was: Variant


func before_each() -> void:
	_had = GameState.game_constants.has(FLAG)
	_was = GameState.game_constants.get(FLAG)


func after_each() -> void:
	if _had:
		GameState.game_constants[FLAG] = _was
	else:
		GameState.game_constants.erase(FLAG)


## The lines each named villager holds in a freshly built Brasston overworld.
func _lines(over: bool) -> Dictionary:
	GameState.game_constants[FLAG] = over
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var world: Node = load("res://src/exploration/SteampunkOverworld.gd").new()
	vp.add_child(world)
	var out := {}
	for n in world.find_children("*", "", true, false):
		if n is OverworldNPC and BEFORE.has(n.npc_name):
			out[n.npc_name] = " | ".join(PackedStringArray(n.dialogue_lines))
	return out


func test_the_clock_keeper_knows_the_clock_stopped() -> void:
	var before := _lines(false)
	var after := _lines(true)
	for who in BEFORE:
		assert_true(str(before.get(who, "")).contains(BEFORE[who]), "CONTROL: %s speaks their usual lines while the Mechanism runs" % who)
		assert_false(str(after.get(who, "")).contains(BEFORE[who]), "%s still talks as if the Mechanism never stopped" % who)
		assert_true(str(after.get(who, "")).contains(AFTER[who]), "%s has noticed" % who)
