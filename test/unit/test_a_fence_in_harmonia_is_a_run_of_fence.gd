extends GutTest

## One short panel stood alone in the grass by the chapel (cowir-main, 2026-12-27). A fence is a run, and this one is Farmer Aldwick's.


func test_every_panel_has_a_neighbour_and_the_farmer_stands_by_it() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/HarmoniaVillage.gd") as GDScript).new()
	vp.add_child(v)
	var panels: Array[Vector2] = []
	for p in v.props.get_children():
		if p is VillageProp and p.kind == VillageProp.Kind.FENCE:
			panels.append(p.position)
	assert_gt(panels.size(), 2, "CONTROL: Harmonia has a fence")
	for at in panels:
		assert_true(panels.has(at + Vector2(32, 0)) or panels.has(at - Vector2(32, 0)), "the panel at %s stands alone" % at)
	var near := INF
	for n in v.npcs.get_children():
		if str(n.get("npc_name")) == "Farmer Aldwick":
			for at in panels:
				near = minf(near, at.distance_to(n.position))
	assert_lt(near, 96.0, "Aldwick stands by the fence")
