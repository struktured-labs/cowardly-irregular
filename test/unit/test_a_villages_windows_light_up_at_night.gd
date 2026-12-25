extends GutTest

## At night Harmonia's houses went black: no window lit, not even the tavern's. Each drawn house carries its panes as a second picture.

const MANIFEST := "res://data/sprite_manifest.json"
const NOON := 0.30
const NIGHT := 0.65


func _village() -> Node2D:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	vp.add_child(v)
	return v


func _panes(v: Node) -> Array:
	return v.find_children("WindowLights", "Sprite2D", true, false)


func _at(v: Node2D, phase: float) -> void:
	v.lighting.phase_override = phase
	v.lighting._process(0.0)


func test_every_house_in_harmonia_lights_up_at_night_and_not_by_day() -> void:
	var v := _village()
	var panes := _panes(v)
	assert_eq(panes.size(), v.BUILDING_ART.size(), "every drawn house has its lit panes")
	_at(v, NOON)
	for p in panes:
		assert_false(p.visible, "%s is dark at noon" % p.get_parent().get_parent().name)
	_at(v, NIGHT)
	assert_lt(v.lighting.color.get_luminance(), 0.7, "control: it is dark outside")
	for p in panes:
		assert_true(p.visible, "%s is lit at night" % p.get_parent().get_parent().name)
		var seen: Color = p.modulate * v.lighting.color
		assert_almost_eq(seen.r, 1.0, 0.02, "the night tint does not dim a lit pane")
		assert_almost_eq(seen.b, 1.0, 0.02, "nor turn it blue")


func test_the_panes_sit_on_their_own_house() -> void:
	for p in _panes(_village()):
		var house: Sprite2D = p.get_parent()
		assert_eq(p.texture.get_size(), house.texture.get_size(), "same canvas as %s" % house.get_parent().name)
		assert_eq([p.position, p.offset, p.centered], [Vector2.ZERO, house.offset, house.centered], "laid exactly over it")


## A repainted house moves its windows; the panes must still fall on it, and only on part of it.
func test_the_lit_pixels_are_on_the_house_and_few() -> void:
	var art: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))["building_art"]
	var checked := 0
	for key in art:
		if not (art[key] is Dictionary) or not art[key].has("lights"):
			continue
		var house: Image = (load(art[key]["path"]) as Texture2D).get_image()
		var lights: Image = (load(art[key]["lights"]) as Texture2D).get_image()
		var lit := 0
		var astray := 0
		for y in lights.get_height():
			for x in lights.get_width():
				if lights.get_pixel(x, y).a > 0.5:
					lit += 1
					astray += int(house.get_pixel(x, y).a < 0.5)
		assert_eq(astray, 0, "%s lights air beside the house" % key)
		assert_between(lit, 40, house.get_width() * house.get_height() / 8, "%s: its lit panes" % key)
		checked += 1
	assert_gte(checked, 8, "control: Harmonia's houses were checked")


## Deliberate, not a missed house: somebody hums inside and nobody answers the door, so one upstairs window is lit and the rest stay dark.
func test_the_humming_house_shows_one_window() -> void:
	var lights: Image = (load("res://assets/sprites/buildings/medieval/lights_harmonia_house.png") as Texture2D).get_image()
	var box := lights.get_used_rect()
	assert_gt(box.size.x, 5, "control: one window is lit")
	assert_lt(box.size.x, 20, "and only one, not a row of them: %s" % str(box))
	assert_lt(box.end.y, lights.get_height() * 2 / 3, "upstairs")
