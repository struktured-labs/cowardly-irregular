extends GutTest

## Every room's exit was the outdoor gate: two posts, an arch and a flag standing on the floor, labelled "Enter Village".

const ROOMS := "res://src/maps/interiors/"
const AreaTransitionScript := preload("res://src/exploration/AreaTransition.gd")


func _exits(n: Node) -> Array:
	var out: Array = []
	for c in n.find_children("*", "", true, false):
		if c is AreaTransition:
			out.append(c)
	return out


func _build(script: GDScript) -> Node:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var n: Node = script.new()
	vp.add_child(n)
	return n


func test_no_room_in_any_world_has_a_gate_on_its_floor() -> void:
	var rooms := 0
	for f in ResourceLoader.list_directory(ROOMS):
		if not f.ends_with("Interior.gd") or f == "BaseInterior.gd":
			continue
		var room := _build(load(ROOMS + f) as GDScript)
		var exits := _exits(room)
		assert_gt(exits.size(), 0, "%s has a way out" % f)
		rooms += 1
		for e in exits:
			assert_true(e._leaves_a_room, "%s: %s draws the outdoor gate indoors" % [f, e.name])
			if e._indicator_label != null and e.indicator_text == "":
				assert_eq(e._indicator_label.text, "Leave", "%s: you leave a room, you don't enter the village" % f)
	assert_gt(rooms, 25, "control: the rooms were found")


func test_an_outdoor_door_keeps_its_gate() -> void:
	var vp := SubViewport.new()
	add_child_autofree(vp)
	var door := AreaTransitionScript.new()
	door.target_map = "harmonia_village"
	vp.add_child(door)
	assert_false(door._leaves_a_room, "a door outside a room keeps the gate")
	assert_eq(door._indicator_label.text, "Enter Village", "and its label")
