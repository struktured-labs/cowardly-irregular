extends GutTest

## The attic's door was typed half a tile left of its gap: the mat lay on the wall and half the opening did not let you out.

const BaseInteriorScript := preload("res://src/maps/interiors/BaseInterior.gd")
const ROOMS := "res://src/maps/interiors/"


func test_the_nearest_gap_is_found() -> void:
	assert_eq(BaseInteriorScript.gap_nearest("WWWWWWDDWWWWWW", 6.5), Vector2i(6, 7))
	assert_eq(BaseInteriorScript.gap_nearest("WW..WWWWW.WW", 9.0), Vector2i(9, 9), "of two openings, the nearer")
	assert_eq(BaseInteriorScript.gap_nearest("WWWW", 2.0), Vector2i(-1, -1), "a wall with no opening")


## Judged by the bodies the player meets, not by the plan: under the mat it must be open from side to side.
func test_every_rooms_mat_lies_on_open_ground() -> void:
	var judged := 0
	for f in ResourceLoader.list_directory(ROOMS):
		if not f.ends_with("Interior.gd") or f == "BaseInterior.gd":
			continue
		var vp := SubViewport.new()
		vp.world_2d = World2D.new()
		add_child_autofree(vp)
		var room: Node = (load(ROOMS + f) as GDScript).new()
		vp.add_child(room)
		for i in 3:
			await get_tree().physics_frame
		for e in room.find_children("*", "", true, false):
			if not (e is AreaTransition) or not e._leaves_a_room or not e.show_gate_visual:
				continue
			judged += 1
			for dx in [-14.0, 0.0, 14.0]:
				var q := PhysicsPointQueryParameters2D.new()
				q.position = e.global_position + Vector2(dx, 0)
				var walls := []
				for hit in room.get_world_2d().direct_space_state.intersect_point(q, 8):
					if hit.collider is TileMapLayer or hit.collider is StaticBody2D:
						walls.append(hit.collider.name)
				assert_eq(walls, [], "%s: %s's mat lies on a wall at x %+d" % [f, e.name, int(dx)])
	assert_gt(judged, 25, "control: the rooms' doors were judged")
