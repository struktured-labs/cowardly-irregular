extends GutTest

## GameLoop._derive_current_scene_music_key asks the live exploration scene which bed it wants, and every exit that
## re-derives the bed (an autogrind ending, the pause-menu fallback) plays the answer. InnInterior, ShopInterior and
## TavernInterior extend Node2D, not BaseInterior, so they inherited no _get_music_track and the deriver answered
## "overworld": ending an autogrind in the inn played the field theme indoors. Same shape as the first cave's fix.

const GameLoopScript := preload("res://src/GameLoop.gd")
const INTERIOR_DIR := "res://src/maps/interiors/"
const ROOMS := {
	"InnInterior.gd": "interior_inn",
	"ShopInterior.gd": "interior_shop",
	"TavernInterior.gd": "interior_tavern",
}


func _derive_for(scene: Node) -> String:
	var gl = autofree(GameLoopScript.new())
	gl._exploration_scene = scene
	return str(gl._derive_current_scene_music_key())


func _interior_maps() -> Array:
	## Every room script in the directory, derived: a Node2D (the placement sweep and other helpers are not).
	var out: Array = []
	for f in DirAccess.get_files_at(INTERIOR_DIR):
		if not f.ends_with(".gd"):
			continue
		var inst: Object = load(INTERIOR_DIR + f).new()
		var is_map: bool = inst is Node2D
		if inst is Node:
			inst.free()
		if is_map:
			out.append(f)
	return out


func test_the_standalone_rooms_answer_the_deriver_with_their_bed() -> void:
	var gl = autofree(GameLoopScript.new())
	assert_true(gl.has_method("_derive_current_scene_music_key"), "CONTROL: a bare GameLoop exposes the deriver")
	for f in ROOMS:
		var room: Node = autofree(load(INTERIOR_DIR + f).new())
		assert_eq(_derive_for(room), ROOMS[f],
			"%s must tell GameLoop its own bed; \"overworld\" means an autogrind ending here plays the field theme indoors" % f)


func test_every_interior_can_say_which_bed() -> void:
	var maps: Array = _interior_maps()
	assert_gt(maps.size(), 20, "CONTROL: the walk found the interior rooms (%d)" % maps.size())
	for f in ROOMS:
		assert_true(maps.has(f), "CONTROL: %s is in the walked set" % f)
	var offenders: Array = []
	for f in maps:
		var inst: Node = load(INTERIOR_DIR + f).new()
		var key: String = _derive_for(inst)
		inst.free()
		if key == "overworld" or key == "":
			offenders.append("%s is a room but the deriver gets \"%s\" for it, so re-deriving its bed plays the field theme" % [f, key])
	assert_eq(offenders, [], "\n".join(offenders))


func test_each_room_plays_the_key_it_names() -> void:
	for f in ROOMS:
		var src: String = FileAccess.get_file_as_string(INTERIOR_DIR + f)
		assert_gt(src.length(), 0, "CONTROL: %s reads" % f)
		assert_true(src.contains("play_area_music(_get_music_track()"),
			"%s's _ready must play the key it gives the deriver, so entering and re-deriving cannot name two beds" % f)
		assert_false(src.contains("play_area_music(\"%s\"" % ROOMS[f]), "%s must not keep a second, literal copy of it" % f)
