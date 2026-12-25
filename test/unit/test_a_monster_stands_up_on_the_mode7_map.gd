extends GutTest

## Roamers were drawn on the ground texture, so Mode 7 laid them flat and stretched them like a decal, the more the farther from the middle.
## They now stand upright on the overlay, on the very ground the warp showed them on: chase and touch already judge by that spot.

const RoamerScript := preload("res://src/exploration/RoamingMonster.gd")
const VP := Vector2(1280, 720)


func after_each() -> void:
	Mode7Overlay.is_active = false


func test_the_floor_names_what_this_file_drives() -> void:
	var o := Mode7Overlay.new()
	for m in ["_update_billboards", "_mirror_mark", "cleanup"]:
		assert_true(o.has_method(m), "Mode7Overlay.%s must exist" % m)
	o.free()
	var r: Node = RoamerScript.new()
	for m in ["seen_offset", "_show_tell"]:
		assert_true(r.has_method(m), "RoamingMonster.%s must exist" % m)
	r.free()


## The camera and the player sprite as the real overworld sets them.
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
	drawn.z_index = 100
	layer.add_child(drawn)
	o._player_overlay_sprite = drawn
	return {"vp": vp, "player": player, "o": o, "drawn": drawn}


func _roamer_at(f: Dictionary, world: Vector2) -> Node2D:
	var r: Node2D = RoamerScript.new()
	r.monster_id = "goblin"
	r.position = world
	f["vp"].add_child(r)
	r.set_process(false)
	r.set_physics_process(false)
	return r


func _copy_of(f: Dictionary, r: Node2D) -> Sprite2D:
	f["o"]._update_billboards()
	return f["o"]._billboard_sprites.get(r.get_instance_id())


func test_a_roamer_that_touches_the_player_stands_at_their_feet() -> void:
	var f := _field()
	var r := _roamer_at(f, f["player"].global_position + RoamerScript.seen_offset())
	await get_tree().process_frame
	await get_tree().process_frame
	var bb := _copy_of(f, r)
	assert_not_null(bb, "a roamer is drawn on the overlay")
	if bb == null:
		return
	var feet_y: float = f["drawn"].position.y + f["o"].player_display_size * 0.5
	assert_true(bb.visible, "and shown")
	assert_almost_eq(bb.position.x, VP.x * 0.5, 2.0, "level with the player")
	assert_almost_eq(bb.position.y, feet_y, 40.0, "its feet are where the player's are, because that is where it touches them")
	assert_eq(bb.rotation, 0.0, "it stands upright")
	assert_almost_eq(bb.scale.x / bb.scale.y, r.get_node("Sprite").scale.x / r.get_node("Sprite").scale.y, 0.001, "and is not stretched")


func test_only_the_upright_copy_is_seen() -> void:
	var f := _field()
	var r := _roamer_at(f, f["player"].global_position + Vector2(120, -260))
	await get_tree().process_frame
	await get_tree().process_frame
	var bb := _copy_of(f, r)
	var flat: Sprite2D = r.get_node("Sprite")
	assert_not_null(bb, "drawn on the overlay")
	if bb == null:
		return
	assert_eq(flat.self_modulate.a, 0.0, "the flat one on the ground is hidden")
	assert_true(flat.visible, "without touching `visible`, which the roamer uses for its own fades")
	flat.modulate.a = 0.5
	f["o"]._update_billboards()
	assert_lt(bb.modulate.a, 0.6, "a fading roamer fades on the overlay too")
	flat.visible = false
	f["o"]._update_billboards()
	assert_false(bb.visible, "a roamer that has gone is not drawn")


func test_the_mood_mark_stands_over_its_head() -> void:
	var f := _field()
	var r := _roamer_at(f, f["player"].global_position + Vector2(60, -260))
	await get_tree().process_frame
	await get_tree().process_frame
	r._mood = RoamerScript.Mood.ALERTED
	r._show_tell()
	var bb := _copy_of(f, r)
	var mark: Label = f["o"]._billboard_marks.get(r.get_instance_id())
	assert_not_null(mark, "the ! is on the overlay")
	if mark == null or bb == null:
		return
	assert_true(mark.visible, "and shown")
	assert_eq(mark.text, "!", "with the roamer's own mark")
	assert_eq(r.get_node("MoodTell").self_modulate.a, 0.0, "the flat one is hidden")
	var head_y: float = bb.position.y - bb.region_rect.size.y * bb.scale.y
	assert_almost_eq(mark.position.y + mark.size.y, head_y, 2.0, "resting on the head")
	assert_almost_eq(mark.position.x + mark.size.x * 0.5, bb.position.x, 1.0, "centred on it")
	r._mood = RoamerScript.Mood.CALM
	r._show_tell()
	f["o"]._update_billboards()
	assert_false(mark.visible, "a calm roamer shows none")


func test_a_despawned_roamer_leaves_nothing_on_the_overlay() -> void:
	var f := _field()
	var r := _roamer_at(f, f["player"].global_position + Vector2(0, -260))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_not_null(_copy_of(f, r), "control: it was drawn")
	assert_eq(f["o"]._billboard_sprites.size(), 1, "control: one copy")
	r.free()
	f["o"]._update_billboards()
	assert_eq(f["o"]._billboard_sprites.size(), 0, "its copy is let go")
	assert_eq(f["o"]._billboard_marks.size(), 0, "and its mark")


## Travellers were missed the first time: a guard on the road still lay on the grass beside upright slimes.
func test_a_traveller_on_the_road_stands_up_too() -> void:
	var f := _field()
	var t := WanderingNPC.new()
	t.position = f["player"].global_position + Vector2(80, -260)
	f["vp"].add_child(t)
	t.set_process(false)
	t.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var bb: Sprite2D = f["o"]._billboard_sprites.get(t.get_instance_id())
	assert_not_null(bb, "a wandering person is drawn on the overlay")
	if bb == null:
		return
	assert_true(bb.visible, "and shown")
	assert_eq(t.get_node("Sprite").self_modulate.a, 0.0, "the flat one is hidden")
	var tall: float = (bb.region_rect.size.y if bb.region_enabled else float(bb.texture.get_height())) * bb.scale.y
	assert_lt(tall, f["o"].player_display_size, "farther off than the player, so not taller")
	assert_gt(tall, f["o"].player_display_size * 0.3, "but a person, not a doll")
	t.position = f["player"].global_position + RoamerScript.seen_offset()
	f["o"]._update_billboards()
	tall = (bb.region_rect.size.y if bb.region_enabled else float(bb.texture.get_height())) * bb.scale.y
	assert_almost_eq(tall, f["o"].player_display_size, 14.0, "beside the player, a person's height")
