extends GutTest

## The quest "!" was drawn at its NPC's own z, so the player or a prop standing in front of the giver covered it.

const NPCScript = preload("res://src/exploration/OverworldNPC.gd")


func _abs_z(item: CanvasItem) -> int:
	var z := 0
	var n: Node = item
	while n != null:
		if n is CanvasItem:
			z += (n as CanvasItem).z_index
			if not (n as CanvasItem).z_as_relative:
				return z
		n = n.get_parent()
	return z


func _make_npc() -> Node:
	var holder := Node2D.new()
	holder.y_sort_enabled = true
	add_child_autofree(holder)
	var npc: Node = NPCScript.new()
	npc.npc_name = "Scholar Milo"
	npc.npc_id = "scholar_milo"
	holder.add_child(npc)
	return npc


## A stand-in for whoever walks in front of the giver: a sprite at the default z, south of the NPC.
func _bystander(npc: Node) -> Sprite2D:
	var s := Sprite2D.new()
	s.position = npc.position + Vector2(0, 24)
	npc.get_parent().add_child(s)
	return s


func test_the_marker_draws_above_whoever_stands_in_front() -> void:
	var npc := _make_npc()
	var marker: Label = npc._quest_marker
	assert_not_null(marker, "CONTROL: an interactable NPC builds its quest marker")
	if marker == null:
		return
	var other := _bystander(npc)
	assert_gt(_abs_z(marker), _abs_z(other),
		"the quest marker must draw above a sprite standing in front of the giver (marker z %d, bystander z %d)" % [_abs_z(marker), _abs_z(other)])
	assert_gt(_abs_z(marker), _abs_z(npc),
		"the quest marker must draw above the giver's own layer, not at it")


func test_the_marker_sits_on_the_same_layer_as_the_name_label() -> void:
	var npc := _make_npc()
	var name_label: Label = npc.get("name_label")
	assert_not_null(name_label, "CONTROL: the NPC builds a name label")
	if name_label == null or npc._quest_marker == null:
		return
	assert_eq(_abs_z(name_label), Mode7Prompt.WORLD_Z, "CONTROL: the name label is pinned over the sprites")
	assert_eq(_abs_z(npc._quest_marker), _abs_z(name_label),
		"the quest marker and the name label must share the over-the-sprites layer")


func test_the_marker_stays_in_world_space_over_its_npc() -> void:
	var npc := _make_npc()
	var marker: Label = npc._quest_marker
	assert_not_null(marker)
	if marker == null:
		return
	assert_eq(marker.get_parent(), npc, "the marker is positional: it stays a child of its NPC")
	assert_almost_eq(marker.position.x + marker.size.x / 2.0, 0.0, 0.5, "the marker stays centred over the NPC")
