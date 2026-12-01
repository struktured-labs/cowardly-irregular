extends GutTest

## A timed plate opens its gate for TIMED_PLATE_SECONDS. The only clock was a small bar over the gate, and the gate
## closed in silence. It now ticks once per second lost and slams when it shuts (tools/gen_timed_gate_cues.py).

const CUES := ["timed_gate_tick", "timed_gate_shut"]
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	for k in CUES:
		SoundManager._sfx_cooldowns.erase(k)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func after_all() -> void:
	SoundState.restore()


func _mech() -> DungeonMechanics:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	vp.add_child(cave)
	cave.current_floor = 1
	var mech: DungeonMechanics = cave._mechanics_layer
	mech.set_process(false)
	return mech


func _heard(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


## Set the floor-1 gate to `ms` from now, run one clock step, and say which of the two cues it played.
func _step(mech: DungeonMechanics, ms: int) -> String:
	for k in CUES:
		SoundManager._sfx_cooldowns.erase(k)
	mech._timed_open_until[1] = int(Time.get_ticks_msec()) + ms
	mech._sound_timed_gate()
	var out := ""
	for k in CUES:
		if _heard(k):
			out += ("," if out != "" else "") + k
	return out


func test_the_floor_names_what_this_file_drives() -> void:
	var mech := _mech()
	assert_not_null(mech, "DragonCave builds a mechanics layer")
	assert_true(mech.has_method("_sound_timed_gate"), "DungeonMechanics._sound_timed_gate must exist")
	for p in ["_timed_open_until", "_timed_gate_beat"]:
		assert_true(p in mech, "DungeonMechanics.%s must exist" % p)


func test_each_cue_is_registered_with_a_file_and_its_generator() -> void:
	for k in CUES:
		var e: Dictionary = SoundManager._sfx_manifest.get(k, {})
		assert_false(e.is_empty(), "%s must be in the sfx manifest" % k)
		assert_true(ResourceLoader.exists("res://" + str(e.get("file", ""))), "%s must name a file that loads" % k)
		assert_eq(str(e.get("source", "")), "tools/gen_timed_gate_cues.py " + k, "%s must name the script that regenerates it" % k)


func test_the_rule_ticks_per_second_lost_and_slams_at_zero() -> void:
	assert_eq(DungeonMechanics.timed_gate_cue(6, 5), "timed_gate_tick", "a second gone is a tick")
	assert_eq(DungeonMechanics.timed_gate_cue(1, 0), "timed_gate_shut", "the last second gone is the slam")
	assert_eq(DungeonMechanics.timed_gate_cue(3, 0), "timed_gate_shut", "a long frame that skips to zero still slams")
	assert_eq(DungeonMechanics.timed_gate_cue(5, 5), "", "the same second says nothing")
	assert_eq(DungeonMechanics.timed_gate_cue(0, 6), "", "the plate opening it is plate_engage's moment, not a tick")
	assert_eq(DungeonMechanics.timed_gate_cue(2, 6), "", "stepping the plate again winds the clock up in silence")
	assert_eq(DungeonMechanics.timed_gate_cue(0, 0), "", "a closed gate that stays closed is silent")


func test_an_open_gate_ticks_then_slams_once() -> void:
	var mech := _mech()
	assert_eq(_step(mech, -1), "", "CONTROL: a gate that was never opened is silent")
	assert_eq(_step(mech, 5600), "", "CONTROL: the frame it opens belongs to the plate")
	assert_eq(_step(mech, 4600), "timed_gate_tick", "a second later the clock must tick")
	assert_eq(_step(mech, 4500), "", "and not again inside the same second")
	assert_eq(_step(mech, -1), "timed_gate_shut", "when the time runs out the gate must be heard shutting")
	assert_eq(_step(mech, -1), "", "and a shut gate does not slam every frame")


func test_coming_back_to_a_floor_does_not_slam_a_gate_that_shut_while_away() -> void:
	var mech := _mech()
	_step(mech, 3500)
	mech._cave.current_floor = 2
	for k in CUES:
		SoundManager._sfx_cooldowns.erase(k)
	mech._sound_timed_gate()
	assert_false(_heard("timed_gate_shut"), "leaving a floor while its gate is open must not slam it")
	mech._cave.current_floor = 1
	assert_eq(_step(mech, -1), "", "a gate that ran out while the player was on another floor must not slam on their return")
	assert_eq(_step(mech, 2500), "", "CONTROL: it opens again in silence")
	assert_eq(_step(mech, -1), "timed_gate_shut", "CONTROL: and slams when it shuts in front of them")
