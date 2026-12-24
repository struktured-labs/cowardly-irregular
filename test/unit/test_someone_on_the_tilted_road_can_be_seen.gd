extends GutTest

## world1_mordaine_watch_road stands Mordaine on a rise beside the road, on a map drawn through the Mode 7 tilt, which stood up only the player (found 2026-12-24 by World 2's photographs).

var _was: bool


func before_each() -> void:
	_was = Mode7Overlay.is_active


func after_each() -> void:
	Mode7Overlay.is_active = _was


func _stage(offset: Vector2) -> Array:
	var stage := Node2D.new()
	add_child_autofree(stage)
	var player := Node2D.new()
	var body := Sprite2D.new()
	body.name = "Sprite"
	body.texture = ImageTexture.create_from_image(Image.create(48, 48, false, Image.FORMAT_RGBA8))
	player.add_child(body)
	var cam := Camera2D.new()
	cam.name = "Camera"
	player.add_child(cam)
	stage.add_child(player)
	cam.make_current()
	Mode7Overlay.apply_camera(cam, true)
	var m := Mode7Overlay.new()
	stage.add_child(m)
	m.setup(stage, player)
	var her := CutsceneActor.build("mordaine", {"kind": "npc", "archetype": "chancellor_mordaine", "facing": "down"})
	her.position = offset
	stage.add_child(her)
	return [m, her]


func test_she_is_drawn_upright_and_as_tall_as_the_player() -> void:
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_mordaine_watch_road.json"))
	var at: Array = scene["steps"].filter(func(s): return s["type"] == "spawn_actor")[0]["at_offset"]
	var t := _stage(Vector2(at[0], at[1]))
	await get_tree().process_frame
	t[0].process_frame()
	var bb: Sprite2D = t[0]._billboard_sprites.get(t[1].get_instance_id())
	assert_not_null(bb, "the tilt stands her up where the scene puts her")
	if bb == null:
		return
	assert_true(bb.visible)
	assert_false(t[1]._sprite.visible, "and not smeared on the ground as well")
	assert_between(bb.scale.y * t[1]._frame_px, 50.0, 200.0, "a person, not a doll or a giant beside the 120 px player")
	t[1].modulate.a = 0.5
	t[0].process_frame()
	assert_almost_eq(bb.modulate.a, 0.5, 0.01, "a fade is seen")


func test_in_a_village_nothing_changes() -> void:
	Mode7Overlay.is_active = false
	var a := CutsceneActor.build("x", {"kind": "npc", "archetype": "farmer"})
	add_child_autofree(a)
	assert_false(a.is_in_group(Mode7Overlay.BILLBOARD_GROUP))
