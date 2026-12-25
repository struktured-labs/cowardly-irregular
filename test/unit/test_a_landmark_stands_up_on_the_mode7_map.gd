extends GutTest

## Statues, wells and campfires lay flat on the tilted map while signs, monsters and people already stood up.

const VP := Vector2(1280, 720)


func after_each() -> void:
	Mode7Overlay.is_active = false


func _field() -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(VP)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var player := Node2D.new()
	player.global_position = Vector2(2000, 2000)
	vp.add_child(player)
	var cam := Camera2D.new()
	player.add_child(cam)
	Mode7Overlay.is_active = true
	Mode7Overlay.apply_camera(cam, true)
	cam.make_current()
	var o := Mode7Overlay.new()
	vp.add_child(o)
	o._player_ref = player
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	o._player_overlay_layer = layer
	var drawn := Sprite2D.new()
	drawn.position = Vector2(VP.x * 0.5, VP.y * 0.75 - o.player_display_size * 0.5)
	layer.add_child(drawn)
	o._player_overlay_sprite = drawn
	return {"vp": vp, "player": player, "o": o}


func _landmark(f: Dictionary, type: int, offset: Vector2) -> Landmark:
	var lm := Landmark.new()
	lm.landmark_type = type
	lm.position = f["player"].global_position + offset
	f["vp"].add_child(lm)
	return lm


func test_a_statue_stands_and_the_flat_one_is_hidden() -> void:
	var f := _field()
	var statue := _landmark(f, Landmark.Type.STATUE, Vector2(60, -200))
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var up: Sprite2D = f["o"]._billboard_sprites.get(statue.get_instance_id())
	assert_not_null(up, "drawn upright on the overlay")
	if up == null:
		return
	assert_true(up.visible, "and shown")
	assert_eq(up.scale.x, up.scale.y, "not squashed by the tilt")
	assert_eq(statue.get_node("Sprite").self_modulate.a, 0.0, "seen once")


func test_a_stone_circle_stays_on_the_ground() -> void:
	var f := _field()
	var ring := _landmark(f, Landmark.Type.STONE_CIRCLE, Vector2(60, -200))
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	assert_false(f["o"]._billboard_sprites.has(ring.get_instance_id()), "a ring seen from above lies flat")
	assert_eq(ring.get_node("Sprite").self_modulate.a, 1.0, "and is still seen there")


func test_every_other_kind_stands() -> void:
	var stood := 0
	for type in Landmark.Type.values():
		var lm := Landmark.new()
		lm.landmark_type = type
		add_child_autofree(lm)
		assert_eq(lm.is_in_group(Mode7Overlay.PAINTED_BILLBOARD_GROUP), not Landmark.LIES_FLAT.has(type), "%s" % Landmark.Type.keys()[type])
		stood += int(lm.is_in_group(Mode7Overlay.PAINTED_BILLBOARD_GROUP))
	assert_gt(stood, 10, "control: the kinds were built")


## A staged scene is seen from above: what stood on the overlay must be back on the ground, or it is gone for the scene.
func test_a_staged_scene_still_shows_them() -> void:
	var f := _field()
	var statue := _landmark(f, Landmark.Type.STATUE, Vector2(60, -200))
	await get_tree().process_frame
	await get_tree().process_frame
	var monster: Node2D = load("res://src/exploration/RoamingMonster.gd").new()
	monster.monster_id = "goblin"
	monster.position = f["player"].global_position + Vector2(-60, -200)
	f["vp"].add_child(monster)
	monster.set_process(false)
	monster.set_physics_process(false)
	f["o"]._update_billboards()
	assert_eq(statue.get_node("Sprite").self_modulate.a, 0.0, "control: hidden while its copy stands")
	f["o"].enabled = true
	f["o"]._mode7_layer = f["o"]._player_overlay_layer
	f["o"].set_flat(true)
	assert_eq(statue.get_node("Sprite").self_modulate.a, 1.0, "seen from above, it is on the ground again")
	assert_eq(monster.get_node("Sprite").self_modulate.a, 0.0, "a monster stays out of the scene")
	f["o"].set_flat(false)
	f["o"]._update_billboards()
	assert_eq(statue.get_node("Sprite").self_modulate.a, 0.0, "and stands up when the tilt is back")
