extends GutTest

## At night the words over doors and people were tinted dark blue with the ground, and the hero in dark red vanished between lamps
## (cowir-main and cowir-adhoc, from the first night pictures of Harmonia).

const NIGHT := 0.75
const NOON := 0.3


func _village() -> Node2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	vp.add_child(v)
	return v


func _is_bright(l: Label) -> bool:
	return l.material is CanvasItemMaterial and (l.material as CanvasItemMaterial).light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED


func test_every_word_in_the_village_is_left_out_of_the_tint() -> void:
	var v := _village()
	await get_tree().process_frame
	var judged := 0
	for l in v.find_children("*", "Label", true, false):
		judged += 1
		assert_true(_is_bright(l), "%s '%s' is tinted with the ground" % [l.get_path(), l.text])
	assert_gt(judged, 40, "control: the village's words were judged")


## People come and go after the village is built, and their names come with them.
func test_a_word_added_later_is_bright_too() -> void:
	var v := _village()
	await get_tree().process_frame
	var late := Node2D.new()
	var word := Label.new()
	late.add_child(word)
	v.add_child(late)
	assert_true(_is_bright(word), "a name that arrives at nightfall must be readable")


func test_a_word_somewhere_else_and_one_with_its_own_look_are_left_alone() -> void:
	var v := _village()
	var outside := Label.new()
	add_child_autofree(outside)
	assert_null(outside.material, "not this village's")
	var own := Label.new()
	var look := CanvasItemMaterial.new()
	own.material = look
	v.add_child(own)
	assert_eq(own.material, look, "a word with its own material keeps it")


func test_the_hero_carries_a_light_at_night_only() -> void:
	var v := _village()
	await get_tree().process_frame
	var light: PointLight2D = v.lighting._player_light
	assert_not_null(light, "the village gives the hero a light")
	if light == null:
		return
	v.lighting.phase_override = NOON
	v.lighting._process(0.0)
	assert_eq(light.energy, 0.0, "nothing to see by at noon")
	v.lighting.phase_override = NIGHT
	v.lighting._process(0.0)
	assert_gt(light.energy, 0.2, "lit at night")
	assert_lt(light.energy, 0.9, "but dimmer than a street lamp")
	v.player.position += Vector2(200, 40)
	v.lighting._process(0.0)
	assert_eq(light.position, v.player.position, "and it goes where they go")


## The cave's light must not take up the village's habit: some later caves are paler than dusk.
func test_a_caves_light_burns_whatever_the_ambient() -> void:
	var cave := DungeonLighting.new()
	cave.ambient = Color(0.96, 0.96, 0.96)
	add_child_autofree(cave)
	var hero := Node2D.new()
	add_child_autofree(hero)
	var light := cave.add_player_light(hero)
	cave._process(0.0)
	assert_almost_eq(light.energy, 0.85, 0.001, "full in a pale cave")
	assert_eq(VillageLighting.lamp_energy_for(cave.ambient, 0.85), 0.0, "CONTROL: the village's rule would have put it out")


func test_leaving_the_village_stops_the_listening() -> void:
	var v := _village()
	var rig: BrightWords = v.lighting.get_node("BrightWords")
	assert_true(get_tree().node_added.is_connected(rig._on_node_added), "CONTROL: it listens while it stands")
	v.get_parent().remove_child(v)
	assert_false(get_tree().node_added.is_connected(rig._on_node_added), "and not after")
	v.free()


## Rooms that dim themselves: the inn by its own rig, the chapel and the library by a plain tint, whatever the hour.
func test_a_dim_rooms_signs_are_bright() -> void:
	for f in ["InnInterior", "HarmoniaChapelInterior", "HarmoniaLibraryInterior"]:
		var vp := SubViewport.new()
		vp.world_2d = World2D.new()
		add_child_autofree(vp)
		var room: Node = (load("res://src/maps/interiors/%s.gd" % f) as GDScript).new()
		vp.add_child(room)
		await get_tree().process_frame
		assert_gt(room.find_children("*", "CanvasModulate", true, false).size(), 0, "CONTROL: %s dims itself" % f)
		var leave := 0
		for l in room.find_children("*", "Label", true, false):
			leave += int(l.text.contains("Leave"))
			assert_true(_is_bright(l), "%s: '%s' is dimmed with the room" % [f, l.text])
		assert_gt(leave, 0, "CONTROL: %s has its way out named" % f)
