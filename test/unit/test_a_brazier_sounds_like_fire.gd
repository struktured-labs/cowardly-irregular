extends GutTest

## The Fire cave's brazier puzzle borrowed a small-key pickup for taking flame and a stone passage for lighting a
## brazier, and the carried flame ran out in silence. Each beat now has its own cue (tools/gen_brazier_cues.py).

const LAYOUTS := {
	1: ["MMMMMMMM", "MF.N.llM", "MMMMMMMM"],
}
const CUES := ["brazier_take_flame", "brazier_light", "flame_gutter"]
const BORROWED := ["pickup_small", "passage_grind"]
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	GameState.game_constants.erase("fire_dragon_cave_fire")
	for k in CUES + BORROWED:
		SoundManager._sfx_cooldowns.erase(k)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func after_all() -> void:
	SoundState.restore()


func _fire() -> DungeonFire:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	cave.floor_layouts[1] = LAYOUTS[1]
	vp.add_child(cave)
	cave.current_floor = 1
	cave.tile_map.clear()
	cave._generate_map_for_floor(1)
	return cave._fire_layer


func _id(eternal: bool) -> String:
	for b in DungeonFire.scan_braziers(LAYOUTS):
		if bool(b["eternal"]) == eternal:
			return str(b["id"])
	return ""


func _heard(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


func test_the_floor_names_what_this_file_drives() -> void:
	var fire := _fire()
	assert_not_null(fire, "DragonCave builds a fire layer")
	for m in ["use_brazier", "_process"]:
		assert_true(fire.has_method(m), "DungeonFire.%s must exist" % m)
	for p in ["_flame_until_ms", "_carried"]:
		assert_true(p in fire, "DungeonFire.%s must exist" % p)
	assert_ne(_id(true), "", "CONTROL: F scans as an eternal brazier")
	assert_ne(_id(false), "", "CONTROL: N scans as a cold one")


func test_each_cue_is_registered_with_a_file_and_its_generator() -> void:
	for k in CUES:
		var e: Dictionary = SoundManager._sfx_manifest.get(k, {})
		assert_false(e.is_empty(), "%s must be in the sfx manifest" % k)
		assert_true(ResourceLoader.exists("res://" + str(e.get("file", ""))), "%s must name a file that loads" % k)
		assert_eq(str(e.get("source", "")), "tools/gen_brazier_cues.py " + k, "%s must name the script that regenerates it" % k)


func test_taking_the_flame_is_a_catch_not_a_key() -> void:
	var fire := _fire()
	fire.use_brazier(_id(true))
	assert_true(_heard("brazier_take_flame"), "taking flame from a lit brazier must sound like fire catching")
	assert_false(_heard("pickup_small"), "and not like a small key picked off the floor")
	assert_false(_heard("brazier_light"), "taking is not lighting")


func test_lighting_a_brazier_is_a_whoomph_not_a_stone_door() -> void:
	var fire := _fire()
	fire.use_brazier(_id(false))
	assert_false(_heard("brazier_light"), "CONTROL: a cold brazier touched without a flame does not light")
	fire.use_brazier(_id(true))
	fire.use_brazier(_id(false))
	assert_true(_heard("brazier_light"), "lighting a cold brazier must sound like a bowl catching")
	assert_false(_heard("passage_grind"), "and not like a stone passage grinding open")


func test_the_flame_running_out_is_heard_once() -> void:
	var fire := _fire()
	fire.use_brazier(_id(true))
	if fire._carried == null:
		fire._carried = Sprite2D.new()
		fire.add_child(fire._carried)
	fire._carried.visible = true
	fire._process(0.0)
	assert_false(_heard("flame_gutter"), "CONTROL: a flame with time left does not gutter")
	fire._flame_until_ms = Time.get_ticks_msec() - 1
	fire._process(0.0)
	assert_true(_heard("flame_gutter"), "the carried flame running out must be heard, or the player cannot tell the flame has to be fetched again")
	SoundManager._sfx_cooldowns.erase("flame_gutter")
	fire._process(0.0)
	assert_false(_heard("flame_gutter"), "a flame that is already out does not gutter again every frame")
