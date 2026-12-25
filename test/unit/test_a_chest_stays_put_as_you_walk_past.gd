extends GutTest

## struktured, 2026-12-25: "sometimes I see treasures 'teleport' around the screen / on the overworld".
## A far chest lay on the ground picture; 400 px away it swapped in one frame to a standing copy drawn at another row, about 53 px off.

const VP := Vector2(1280, 720)
const STEP := 4.0
const REACH := 700.0
## At this pace the ground itself moves at most 7.8 px a frame, just below the screen; a swap of drawings was 55 px or more.
const MOST_PX := 10.0
const FAINT := 0.15


func after_each() -> void:
	Mode7Overlay.is_active = false


func _field(preset: String) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(VP)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var player := Node2D.new()
	player.position = Vector2(4000, 4000)
	vp.add_child(player)
	var body := Sprite2D.new()
	body.name = "Sprite"
	body.texture = ImageTexture.create_from_image(Image.create(32, 48, false, Image.FORMAT_RGBA8))
	player.add_child(body)
	var cam := Camera2D.new()
	cam.name = "Camera"
	player.add_child(cam)
	Mode7Overlay.apply_camera(cam, true)
	cam.make_current()
	var o := Mode7Overlay.new()
	vp.add_child(o)
	o.apply_preset(preset)
	o._player_ref = player
	o._last_player_pos = player.position
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	o._player_overlay_layer = layer
	var drawn := Sprite2D.new()
	drawn.position = o.player_screen_pos
	layer.add_child(drawn)
	o._player_overlay_sprite = drawn
	return {"vp": vp, "player": player, "cam": cam, "o": o}


func _thing(kind: String) -> Node2D:
	match kind:
		"chest":
			var c := TreasureChest.new()
			c.chest_id = "test_chest_stays_put"
			return c
		"sign":
			var s := Signpost.new()
			s.sign_text = "→ Ironhaven Village"
			return s
	return CutsceneActor.build("walker", {"kind": "party", "job": "fighter"})


## Walks the player along `path`, one STEP a frame, and says what was seen of `thing`.
func _walk(f: Dictionary, thing: Node2D, path: Array) -> Dictionary:
	var player: Node2D = f["player"]
	var o: Mode7Overlay = f["o"]
	var flat: Sprite2D = thing.get_node("Sprite")
	var said := {"jump": 0.0, "lying": 0, "popped": 0.0, "shown": 0, "frames": 0}
	var was := Vector2.INF
	var was_seen := 0.0
	var was_drawn := false
	var first := true
	for goal in path:
		while player.position.distance_to(goal) > 0.01:
			player.position = player.position.move_toward(goal, STEP)
			(f["cam"] as Camera2D).force_update_scroll()
			o.process_frame()
			said["frames"] += 1
			if flat.visible and flat.self_modulate.a > 0.0:
				said["lying"] += 1
			var up: Sprite2D = o._billboard_sprites.get(thing.get_instance_id()) as Sprite2D
			var drawn: bool = up != null and up.visible
			var on_glass := false
			if drawn:
				var tall: float = up.texture.get_height() * up.scale.y
				on_glass = Rect2(Vector2.ZERO, VP).intersects(Rect2(up.position - Vector2(tall, tall), Vector2(tall * 2.0, tall)))
			var seen: float = up.modulate.a if on_glass else 0.0
			if not first:
				if drawn != was_drawn:
					said["popped"] = maxf(said["popped"], maxf(seen, was_seen))
				elif drawn and (on_glass or was_seen > 0.0):
					said["jump"] = maxf(said["jump"], up.position.distance_to(was))
			said["shown"] += int(seen > FAINT)
			was_drawn = drawn
			was_seen = seen
			was = up.position if up != null else Vector2.INF
			first = false
	return said


## A drawing may start or stop only where nobody sees it: off the glass, or faded out with the ground.
func _judge(said: Dictionary, what: String) -> void:
	assert_gt(int(said["frames"]), 100, "CONTROL: %s: the walk happened" % what)
	assert_gt(int(said["shown"]), 50, "CONTROL: %s: it was in plain sight for part of the walk" % what)
	assert_eq(int(said["lying"]), 0, "%s: never drawn a second time, lying on the ground" % what)
	assert_lt(float(said["popped"]), FAINT, "%s: it comes and goes with the ground, it does not pop" % what)
	assert_lt(float(said["jump"]), MOST_PX, "%s: its drawing never jumps from one frame to the next" % what)


func test_every_kind_of_thing_in_every_tilted_world_stays_on_its_spot() -> void:
	assert_eq(Mode7Overlay.WORLD_PRESETS.size(), 5, "CONTROL: five worlds are tilted; the sixth is flat")
	for preset in Mode7Overlay.WORLD_PRESETS.keys():
		for kind in ["chest", "sign", "person"]:
			var f := _field(preset)
			var thing := _thing(kind)
			assert_not_null(thing, "CONTROL: a %s was built" % kind)
			if thing == null:
				continue
			var at: Vector2 = f["player"].position
			thing.position = at + Vector2(0, -REACH)
			f["vp"].add_child(thing)
			await get_tree().process_frame
			## Straight north past it, a little to one side, out the other way, then back again.
			var beside := Vector2(60, 0)
			var past := at + beside + Vector2(0, -REACH * 2.0)
			var said := _walk(f, thing, [at + beside, past, at + beside])
			_judge(said, "%s, %s, north and back" % [preset, kind])
			f["vp"].queue_free()
			await get_tree().process_frame


func test_a_chest_off_to_the_side_stays_put_too() -> void:
	for ahead in [0.0, -150.0, -300.0]:
		var f := _field("medieval")
		var chest := _thing("chest")
		var at: Vector2 = f["player"].position
		chest.position = at + Vector2(0, ahead)
		f["vp"].add_child(chest)
		await get_tree().process_frame
		_judge(_walk(f, chest, [at + Vector2(-REACH, 0), at + Vector2(REACH, 0), at]), "a chest %d px ahead, walked past sideways" % int(-ahead))


func test_a_chest_does_not_hop_with_the_heros_steps() -> void:
	var f := _field("medieval")
	var chest := _thing("chest")
	chest.position = f["player"].position + Vector2(0, -200)
	f["vp"].add_child(chest)
	await get_tree().process_frame
	f["cam"].force_update_scroll()
	f["o"].process_frame()
	var up: Sprite2D = f["o"]._billboard_sprites.get(chest.get_instance_id())
	assert_not_null(up, "CONTROL: the chest is drawn")
	if up == null:
		return
	var stood: float = up.position.y
	var moved := 0.0
	var bobbed := 0.0
	for i in range(40):
		## Side to side: his feet go, the row of the chest does not.
		f["player"].position.x += STEP if i % 2 == 0 else -STEP
		f["o"]._bob_timer += 0.3
		f["o"].process_frame()
		moved = maxf(moved, absf(up.position.y - stood))
		bobbed = maxf(bobbed, absf(f["o"]._player_overlay_sprite.position.y - f["o"].player_screen_pos.y))
	assert_gt(bobbed, 1.0, "CONTROL: the drawn hero did bob")
	assert_lt(moved, 0.05, "the chest stays on its row while he walks")


## You open it where you see it: on the chest's own spot, its foot is drawn at the hero's feet.
func test_a_chest_you_stand_on_is_drawn_at_your_feet() -> void:
	for preset in Mode7Overlay.WORLD_PRESETS.keys():
		var f := _field(preset)
		var chest := _thing("chest")
		chest.position = f["player"].position
		f["vp"].add_child(chest)
		await get_tree().process_frame
		f["cam"].force_update_scroll()
		f["o"].process_frame()
		var up: Sprite2D = f["o"]._billboard_sprites.get(chest.get_instance_id())
		assert_not_null(up, "%s: CONTROL: the chest is drawn" % preset)
		if up == null:
			continue
		var feet := Vector2(f["o"].player_screen_pos.x, f["o"].player_screen_pos.y + f["o"].player_display_size * 0.5)
		assert_lt(up.position.distance_to(feet), 40.0, "%s: chest at %s, feet at %s" % [preset, up.position, feet])
		assert_almost_eq(up.modulate.a, 1.0, 0.01, "%s: and solid" % preset)
