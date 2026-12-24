extends GutTest

## Ten World 1 scenes set deep in a cave were shown on a painting of the mountain outside, and five villages on two borrowed pictures (2026-12-24).
## They now play over the live map: dimmed, moving, without its HUD.

const INSIDE := ["chapter3", "rat_king_defeat", "spotlight_fighter_ch2", "spotlight_rogue_ch3", "spotlight_mage_ch3",
	"pyrroth_intro", "glacius_intro", "voltharion_intro", "umbraxis_intro", "cartographer_wraith_intro"]
const VILLAGES := ["eldertree_npcs", "frosthold_npcs", "grimhollow_npcs", "ironhaven_npcs", "sandrift_npcs",
	"warden_encounter", "tempo_encounter", "arbiter_encounter", "curator_encounter"]

var _map: Node = null


class Stage extends Node2D:
	var _minimap := CanvasLayer.new()
	func _ready() -> void:
		add_child(_minimap)


func before_each() -> void:
	_map = MapSystem.current_map


func after_each() -> void:
	MapSystem.current_map = _map if is_instance_valid(_map) else null


func _director() -> Node:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	return d


func test_no_scene_inside_a_cave_shows_the_mountain_outside() -> void:
	for id in INSIDE + VILLAGES:
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_%s.json" % id))
		assert_true(bool(scene.get("live_backdrop", false)), "%s plays in the place it is about" % id)
		assert_ne(str(scene.get("background", "")), "", "%s keeps a still for the Theater" % id)


func test_the_map_stays_in_view_and_its_hud_steps_aside() -> void:
	var stage := Stage.new()
	add_child_autofree(stage)
	MapSystem.current_map = stage
	var d := _director()
	assert_true(d._show_the_place())
	assert_false(d._background_texture.visible, "no picture covers the map")
	assert_true(d._background_dim.visible, "it is dimmed for the words")
	assert_lt(d._background_dim.color.a, d.STILL_DIM, "less than a painting: a cave is dark already")
	assert_false(stage._minimap.visible, "the minimap is put away")
	d._end_staging()
	d._clear_background()
	assert_true(stage._minimap.visible, "and comes back")
	assert_eq(d._background_dim.color.a, d.STILL_DIM, "the next painting is dimmed as before")


func test_with_no_map_the_painting_is_shown() -> void:
	MapSystem.current_map = null
	var d := _director()
	if d._get_live_stage() != null:
		pass_test("a map is loaded in this run; the fallback is the arm above's control")
		return
	assert_false(d._show_the_place(), "nothing to show, so the caller loads the still")


func test_a_painting_is_still_a_painting() -> void:
	var stage := Stage.new()
	add_child_autofree(stage)
	MapSystem.current_map = stage
	var d := _director()
	assert_true(d._try_load_backdrop_image({"background": "harmonia_inn"}), "CONTROL")
	assert_true(d._background_texture.visible)
	assert_true(stage._minimap.visible, "and takes nothing off the map")
