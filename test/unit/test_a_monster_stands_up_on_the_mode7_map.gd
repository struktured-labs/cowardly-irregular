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


## A slime drawn at the ground's scale was a third as big per pixel as the hero beside it, and the roamer is what the player has to see coming.
func test_a_roamer_is_drawn_in_the_heros_pixel_size() -> void:
	var f := _field()
	var near := _roamer_at(f, f["player"].global_position + RoamerScript.seen_offset())
	var far := _roamer_at(f, f["player"].global_position + RoamerScript.seen_offset() + Vector2(0, -200))
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var a: Sprite2D = f["o"]._billboard_sprites.get(near.get_instance_id())
	var b: Sprite2D = f["o"]._billboard_sprites.get(far.get_instance_id())
	assert_true(a != null and b != null, "both are drawn")
	if a == null or b == null:
		return
	var hero_px: float = f["o"].player_display_size / Mode7Overlay.HERO_ART_PX
	var own: float = near.get_node("Sprite").scale.y
	assert_almost_eq(a.scale.y / own, hero_px, hero_px * 0.12, "beside the hero, one of its pixels is one of theirs")
	assert_lt(b.scale.y, a.scale.y * 0.95, "and it is smaller farther off")
	assert_gt(a.region_rect.size.y * a.scale.y, f["o"].player_display_size * 0.5, "so a 32 px creature is over half the hero's height")


## The number the overlay falls back to must be the size the heroes are really drawn at.
func test_the_heros_art_height_is_the_manifests() -> void:
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["overworld_player_sheets"]
	var judged := 0
	for id in sheets:
		if sheets[id] is Dictionary and sheets[id].has("frame_height"):
			judged += 1
			assert_eq(float(sheets[id]["frame_height"]), Mode7Overlay.HERO_ART_PX, "%s's frame" % id)
	assert_gt(judged, 4, "control: the party's sheets were read")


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


## Two scenes of the demo's end are seen from above: the street kept its people hidden there, because their flat sprites were only un-hidden by `visible`.
func test_a_scene_seen_from_above_has_its_people_and_no_monsters() -> void:
	var f := _field()
	var walker := WanderingNPC.new()
	walker.npc_name = "Passer-by"
	walker.sprite_archetype = "young_man"
	walker.position = f["player"].global_position + Vector2(80, -240)
	f["vp"].add_child(walker)
	walker.set_process(false)
	walker.set_physics_process(false)
	var monster := _roamer_at(f, f["player"].global_position + Vector2(-80, -240))
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var person: Sprite2D = walker.get_node("Sprite")
	var foe: Sprite2D = monster.get_node("Sprite")
	assert_eq([person.self_modulate.a, foe.self_modulate.a], [0.0, 0.0], "control: both stand on the overlay, their flat sprites hidden")
	f["o"]._mode7_layer = f["o"]._player_overlay_layer
	f["o"].set_flat(true)
	assert_eq(person.self_modulate.a, 1.0, "the street has its people")
	assert_eq(foe.self_modulate.a, 0.0, "and no monster strolls through the scene")
	f["o"].set_flat(false)
	f["o"]._update_billboards()
	assert_eq(person.self_modulate.a, 0.0, "and the tilt has them standing again")


## A dog hung in the sky over the end of the demo: the ground stops well below the haze band a far roamer was judged by.
func test_nobody_stands_in_the_sky() -> void:
	for world in ["medieval", "suburban"]:
		var f := _field()
		var o: Mode7Overlay = f["o"]
		o.apply_preset(world)
		var ground_ends: float = (o.horizon + exp(-o.ground_y / o.near_scale)) * VP.y
		var here: Vector2 = f["player"].global_position + RoamerScript.seen_offset()
		var r := _roamer_at(f, here)
		await get_tree().process_frame
		await get_tree().process_frame
		var shown := 0
		var gone := 0
		var last_alpha := 1.0
		for north in range(0, 1200, 8):
			r.global_position = here - Vector2(0, north)
			var bb := _copy_of(f, r)
			if bb == null or not bb.visible:
				gone += 1
				continue
			shown += 1
			last_alpha = bb.modulate.a
			assert_gte(bb.position.y, ground_ends - 1.0, "%s: %d px north it stands above the last of the ground" % [world, north])
		assert_gt(shown, 20, "control: %s: it was drawn on the way" % world)
		assert_gt(gone, 5, "control: %s: and walked out of sight" % world)
		assert_lt(last_alpha, 0.5, "%s: it fades out with the ground instead of vanishing" % world)


## The fade is the shader's own; two numbers for one edge must agree.
func test_the_ground_fades_where_the_shader_fades_it() -> void:
	var code := FileAccess.get_file_as_string("res://src/shaders/mode7.gdshader")
	assert_true(code.contains("float edge_margin = %s;" % str(Mode7Overlay.GROUND_EDGE)), "GROUND_EDGE must be the shader's edge_margin")


func test_leaving_a_field_retires_only_its_own_prompt_anchors() -> void:
	var f := _field()
	var r := _roamer_at(f, f["player"].global_position + RoamerScript.seen_offset())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_not_null(_copy_of(f, r))
	var id := r.get_instance_id()
	var other: int = f["player"].get_instance_id()
	assert_true(Mode7Overlay.drawn_tops.has(id))
	Mode7Overlay.drawn_tops[other] = Vector2.ONE
	f["o"].cleanup()
	assert_false(Mode7Overlay.drawn_tops.has(id))
	assert_true(Mode7Overlay.drawn_tops.has(other))
	Mode7Overlay.drawn_tops.erase(other)
