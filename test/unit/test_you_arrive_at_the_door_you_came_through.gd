extends GutTest

## #1255: rooms whose exit was typed off its gap had the exit centred on the gap, but you still arrived at the old spot, a tile beside the door.

const ROOMS := "res://src/maps/interiors/"


func _rooms() -> Array:
	var out := []
	for f in ResourceLoader.list_directory(ROOMS):
		if f.ends_with("Interior.gd") and f != "BaseInterior.gd":
			out.append(f)
	return out


func _build(f: String) -> Node:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var room: Node = (load(ROOMS + f) as GDScript).new()
	vp.add_child(room)
	return room


## The exit on the bottom wall nearest the authored entrance, which is the door the entrance was written for.
func _bottom_exit(room: Node) -> Node2D:
	var rows: Array = room._get_layout()
	var authored_x: float = room.spawn_points["entrance"].x * 32.0
	var best: Node2D = null
	for e in room.transitions.get_children():
		if not (e is AreaTransition) or rows.is_empty() or floori(e.position.y / 32.0) != rows.size() - 1:
			continue
		if best == null or absf(e.position.x - authored_x) < absf(best.position.x - authored_x):
			best = e
	return best


func test_you_arrive_straight_above_the_exit() -> void:
	var judged := []
	var moved := 0
	for f in _rooms():
		var room: Node = _build(f)
		if not (room is BaseInterior):
			continue
		var door := _bottom_exit(room)
		if door == null:
			continue
		judged.append(f)
		if absf(room.spawn_points["entrance"].x * 32.0 - door.position.x) > 1.0:
			moved += 1
		assert_almost_eq(room.player.position.x, door.position.x, 0.5, "%s: you arrive straight above the exit" % f)
		room.player.position = Vector2.ZERO
		room.spawn_player_at("entrance")
		assert_almost_eq(room.player.position.x, door.position.x, 0.5, "%s: and coming back through it does the same" % f)
		var cell := Vector2i((room.player.position / 32.0).floor())
		var rows: Array = room._get_layout()
		assert_ne(str(rows[cell.y])[cell.x], "W", "%s: on open floor, not in the wall" % f)
	assert_gt(moved, 0, "at least one arrival must follow a recentered door")
	assert_gt(judged.size(), 25, "control: the rooms were judged")
	# Each room reported in #1255 must actually reach both arrival checks.
	for room_name in ["HarmoniaLibrary", "HarmoniaChapel", "EldertreeHollowTree", "ScripturaGuild",
			"FrostholdWardenHut", "IronhavenWatchtower", "Blacksmith"]:
		assert_has(judged, room_name + "Interior.gd")


## The examines are placed from the authored entrance; only the arrival follows the door.
func test_the_authored_entrance_stays_for_the_examines() -> void:
	var room: Node = _build("BlacksmithInterior.gd")
	assert_eq(room.spawn_points["entrance"], Vector2(10.5, 12), "the anchor the examine offsets are measured from is untouched")


## A room that names another arrival keeps it.
func test_another_arrival_is_not_moved() -> void:
	var room: Node = _build("BlacksmithInterior.gd")
	room.spawn_points["by_the_forge"] = Vector2(3, 3)
	room.spawn_player_at("by_the_forge")
	assert_eq(room.player.position, Vector2(96, 96))
