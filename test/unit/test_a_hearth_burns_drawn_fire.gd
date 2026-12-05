extends GutTest

## struktured 2026-11-30 (via cowir-main 29746): "the fireplace fire is not up to par with the rest of the sprite work,
## upgrade it." Every fireplace takes the drawn 8-frame strip (manifest prop_art hearth_fire_<room>[_<village>]),
## stands it INSIDE its own opening, and pulses its light with each frame's heat; the procedural flame stays the fallback.

const InnScript := preload("res://src/maps/interiors/InnInterior.gd")
const TavernScript := preload("res://src/maps/interiors/TavernInterior.gd")
const LibraryScript := preload("res://src/maps/interiors/HarmoniaLibraryInterior.gd")
const FIRE := "res://assets/sprites/interiors/fire/hearth_fire_%s.png"
const OPEN_HEARTH := "res://assets/sprites/interiors/harmonia/hearth_inn_open.png"


func after_each() -> void:
	VillageProp.prop_art_override = null


func _manifest_entry(key: String) -> Dictionary:
	VillageProp.prop_art_override = null
	VillageProp._prop_art_cache = null
	return VillageProp._prop_art_section().get(key, {})


func _room(script: GDScript) -> Node:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var r: Node = script.new()
	vp.add_child(r)
	return r


## A centred sprite's rect, or a corner-anchored one's, in the room's coordinates.
func _rect(s: Sprite2D) -> Rect2:
	var size := s.texture.get_size()
	var at := s.global_position + s.offset - (size / 2.0 if s.centered else Vector2.ZERO)
	return Rect2(at, size)


func _fire(room: Node) -> Sprite2D:
	return room.find_child("FireFlame", true, false) if room.find_child("FireFlame", true, false) else room.get("_fire_sprite")


func test_every_fireplace_has_a_drawn_strip_in_the_manifest() -> void:
	for key in ["inn", "tavern", "harmonia_library", "inn_harmonia"]:
		var e := _manifest_entry("hearth_fire_" + key)
		assert_eq(str(e.get("path", "")), FIRE % key, "hearth_fire_%s does not point at its strip" % key)
		assert_eq(int(e.get("frames", 0)), 8, "hearth_fire_%s is not 8 frames" % key)
		assert_eq((e.get("heat", []) as Array).size(), 8, "hearth_fire_%s has no heat per frame for the light to follow" % key)


func test_the_painted_inn_burns_the_drawn_fire_inside_its_surround() -> void:
	VillageProp.prop_art_override = {}
	var proc := _room(InnScript)
	assert_eq(proc._fire_frames.size(), 3, "CONTROL: with no art the inn keeps its 3 procedural frames")
	VillageProp.prop_art_override = {"hearth_fire_inn": _manifest_entry("hearth_fire_inn")}
	var inn := _room(InnScript)
	var fire := _fire(inn)
	assert_not_null(fire, "the painted inn lost its fire")
	assert_eq(inn._fire_frames.size(), 8, "the inn did not take the drawn strip")
	var surround: Sprite2D = inn.find_child("FireplaceSurround", true, false).get_child(0)
	assert_true(_rect(surround).encloses(_rect(fire)), "the fire %s spills out of its surround %s" % [_rect(fire), _rect(surround)])
	assert_almost_eq(_rect(fire).end.y, _rect(surround).end.y, 1.0, "the fire does not stand on the hearth's floor")


func test_the_light_follows_the_drawn_frames() -> void:
	VillageProp.prop_art_override = {"hearth_fire_inn": _manifest_entry("hearth_fire_inn")}
	var inn := _room(InnScript)
	var seen := {}
	for i in range(8):
		inn._animate_fireplace(InnScript.FIRE_SPEED)
		seen[snappedf(float(inn._fire_light.get_meta("max_energy", 0.0)), 0.001)] = true
	assert_gt(seen.size(), 3, "the hearth light did not change with the fire's frames: %s" % str(seen.keys()))


func test_an_open_mouthed_drawn_hearth_takes_the_fire_in_its_opening() -> void:
	var hearth := _manifest_entry("hearth_inn_harmonia")
	assert_eq(str(hearth.get("path", "")), OPEN_HEARTH, "Harmonia's hearth is not the open-mouthed redraw")
	VillageProp.prop_art_override = {"hearth_inn": hearth, "hearth_fire_inn": _manifest_entry("hearth_fire_inn_harmonia")}
	var inn := _room(InnScript)
	var fire := _fire(inn)
	assert_not_null(fire, "the open hearth stood empty")
	var mouth := Rect2(Vector2(12 * 32 + 35, 2 * 32 + 15), Vector2(46, 37))
	assert_true(mouth.grow(1).encloses(_rect(fire)), "the fire %s is not inside the hearth's opening %s" % [_rect(fire), mouth])
	var closed := hearth.duplicate()
	closed.erase("open_mouth")
	VillageProp.prop_art_override = {"hearth_inn": closed, "hearth_fire_inn": _manifest_entry("hearth_fire_inn_harmonia")}
	assert_null(_fire(_room(InnScript)), "CONTROL: a drawn hearth with its fire painted in burns no second one")


func test_the_tavern_and_the_library_burn_the_drawn_fire_inside_their_fireplaces() -> void:
	VillageProp.prop_art_override = {"hearth_fire_tavern": _manifest_entry("hearth_fire_tavern"), "hearth_fire_harmonia_library": _manifest_entry("hearth_fire_harmonia_library")}
	var tavern := _room(TavernScript)
	assert_eq(tavern._fire_frames.size(), 8, "the tavern did not take the drawn strip")
	var mantle: Sprite2D = tavern.find_child("Fireplace", true, false).get_child(0)
	assert_true(_rect(mantle).encloses(_rect(tavern._fire_sprite)), "the tavern fire %s spills out of its mantle %s" % [_rect(tavern._fire_sprite), _rect(mantle)])
	var library := _room(LibraryScript)
	assert_eq(library._fire_frames.size(), 8, "the library did not take the drawn strip")
	var arch: Sprite2D = library.find_child("Fireplace", true, false).get_child(0)
	assert_true(_rect(arch).encloses(_rect(library._fire_sprite)), "the library fire %s spills out of its arch %s" % [_rect(library._fire_sprite), _rect(arch)])
