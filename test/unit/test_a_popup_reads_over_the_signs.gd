extends GutTest

## Castle Harmonia F4: "The chest is empty." had "Castle Harmonia · Floor 4 / 4" drawn through it. The chest's box sat at
## z 100 relative to the chest and a sign's label is pinned at absolute z 100, so the tie went to tree order and the sign won.

const OWNERS := ["TreasureChest", "OverworldNPC", "VillageFountain", "VillageInn", "VillageShop"]


## The z the renderer sorts by: a relative item adds every parent's z up to the first absolute one.
static func _drawn_z(item: CanvasItem) -> int:
	var z := 0
	var node: Node = item
	while node is CanvasItem:
		z += (node as CanvasItem).z_index
		if not (node as CanvasItem).z_as_relative:
			break
		node = node.get_parent()
	return z


func _place(n: Node) -> Node:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	vp.add_child(n)
	return n


## Every label a sign pins over the sprites, at the z it is drawn at.
func _sign_label_zs() -> Array:
	var sign := Signpost.new()
	sign.sign_text = "Castle Harmonia · Floor 4 / 4"
	_place(sign)
	var out: Array = []
	for l in sign.find_children("*", "Label", true, false):
		out.append(_drawn_z(l))
	return out


func test_every_popup_box_draws_over_every_sign_label() -> void:
	var signs := _sign_label_zs()
	assert_false(signs.is_empty(), "CONTROL: a sign has a label to compare with")
	var highest_sign: int = signs.max() if not signs.is_empty() else 0
	assert_eq(highest_sign, Mode7Prompt.WORLD_Z, "CONTROL: the sign's label is the one pinned over the sprites")
	var judged := 0
	for owner_name in OWNERS:
		var owner: Node = _place((load("res://src/exploration/%s.gd" % owner_name) as GDScript).new())
		await get_tree().process_frame
		var box: Variant = owner.get("dialogue_box")
		assert_true(box is CanvasItem, "%s builds its popup box" % owner_name)
		if not box is CanvasItem:
			continue
		assert_gt(_drawn_z(box as CanvasItem), highest_sign, "%s: its popup draws over a sign's label, not tied with it" % owner_name)
		judged += 1
	assert_eq(judged, OWNERS.size(), "CONTROL: every popup owner was judged")


## The old setting: a box at z 100 under a z-0 owner draws at 100, the sign's own z, so the comparison above reds on it.
func test_control_the_old_box_ties_with_the_sign() -> void:
	var owner := Node2D.new()
	_place(owner)
	var box := Control.new()
	box.z_index = 100
	owner.add_child(box)
	assert_eq(_drawn_z(box), Mode7Prompt.WORLD_Z, "the old box drew at the sign label's z: a tie, which tree order settles")
	assert_false(_drawn_z(box) > Mode7Prompt.WORLD_Z, "so the popup arm's comparison fails on the old setting")


## The box's z is absolute: under an owner standing on a low floor layer it still draws over the sign; a relative z sank with the layer.
func test_a_popup_on_a_low_layer_still_draws_over_the_sign() -> void:
	var highest_sign: int = _sign_label_zs().max()
	var judged := 0
	for owner_name in OWNERS:
		var floor_layer := Node2D.new()
		floor_layer.z_index = -5
		_place(floor_layer)
		var owner: Node = (load("res://src/exploration/%s.gd" % owner_name) as GDScript).new()
		floor_layer.add_child(owner)
		await get_tree().process_frame
		var box: Variant = owner.get("dialogue_box")
		if not box is CanvasItem:
			continue
		assert_gt(_drawn_z(box as CanvasItem), highest_sign, "%s: a popup under a z -5 layer still draws over a sign's label" % owner_name)
		judged += 1
	assert_eq(judged, OWNERS.size(), "CONTROL: every popup owner was judged on the low layer")
