extends GutTest

## Harmonia's south gate is a drawn gatehouse: its opening is the road, the player walks out under the bridge, the banner frame is gone.

const VILLAGE := "res://src/maps/villages/HarmoniaVillage.gd"
const T := 32.0

var _v: Node2D = null


func before_each() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	_v = (load(VILLAGE) as GDScript).new()
	vp.add_child(_v)


func after_each() -> void:
	VillageProp.prop_art_override = null


func test_the_opening_is_the_road() -> void:
	var house: Node2D = _v.props.get_node_or_null("Gatehouse")
	assert_not_null(house, "the gatehouse stands")
	if house == null:
		return
	var spr: Sprite2D = house.get_node("Sprite")
	var img: Image = spr.texture.get_image()
	var left: float = house.position.x + spr.position.x
	var road := str(_v._map_rows[33])
	var ground: int = img.get_height() - 4
	var open := 0
	for px in img.get_width():
		var x: float = left + px + 0.5
		var on_road: bool = road[int(x / T)] == "X"
		var solid: bool = img.get_pixel(px, ground).a > 0.5
		open += int(on_road and not solid)
		if on_road and solid:
			assert_true(false, "a tower stands on the road at x %.0f" % x)
	assert_gt(open, 100, "control: the road runs through the opening")


func test_the_player_walks_out_under_the_bridge() -> void:
	var house: Node2D = _v.props.get_node("Gatehouse")
	var way_out: Node2D = _v.transitions.get_node("Exit")
	assert_eq(house.position, way_out.position, "the foot is on the way out, so anyone inside the village is drawn behind it")
	assert_true(_v.props.y_sort_enabled, "control: and drawn in order of their feet")
	assert_false(way_out.show_gate_visual, "no banner frame inside the gate")
	assert_true(way_out.label_without_gate, "but it still says where it leads")


func test_the_lamps_stand_clear_of_the_towers() -> void:
	var house: Node2D = _v.props.get_node("Gatehouse")
	var spr: Sprite2D = house.get_node("Sprite")
	var pic := Rect2(house.position + spr.position, spr.texture.get_size())
	var lamps := 0
	for p in _v.props.get_children():
		if p is VillageProp and p.kind == VillageProp.Kind.LAMP_POST:
			lamps += 1
			assert_false(pic.has_point(p.position + Vector2(0, -50)), "the lantern at %s is in the open" % str(p.position))
	assert_gt(lamps, 4, "control: Harmonia has its lamps")


func test_without_the_picture_the_banner_frame_stays() -> void:
	VillageProp.prop_art_override = {}
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load(VILLAGE) as GDScript).new()
	vp.add_child(v)
	assert_null(v.props.get_node_or_null("Gatehouse"), "no art, no gatehouse")
	assert_true(v.transitions.get_node("Exit").show_gate_visual, "and the frame marks the way out")
