extends GutTest

## His 2026-11-30 play log printed "[INTERACT] Found: @Area2D@114750" for 48 of 67 interactions: doors, chests and
## exits built without a name, so a bug report from the log could not say what he pressed. The label names the kind
## and what it leads to whenever the node's own name is engine-generated.


func _anon(node: Node) -> Node:
	add_child_autofree(node)
	return node


func test_an_unnamed_chest_says_it_is_a_chest_and_which() -> void:
	var chest := TreasureChest.new()
	chest.chest_id = "chest_ilog_7"
	_anon(chest)
	assert_true(str(chest.name).begins_with("@"), "CONTROL: an unnamed node gets an engine-generated name: %s" % chest.name)
	var label := OverworldController.interact_label(chest)
	assert_string_contains(label, "TreasureChest")
	assert_string_contains(label, "chest_ilog_7")


func test_an_unnamed_door_says_where_it_goes() -> void:
	var door := AreaTransition.new()
	door.target_map = "ironhaven_strike_registry"
	_anon(door)
	assert_true(str(door.name).begins_with("@"), "CONTROL: an unnamed node gets an engine-generated name: %s" % door.name)
	var label := OverworldController.interact_label(door)
	assert_string_contains(label, "AreaTransition")
	assert_string_contains(label, "ironhaven_strike_registry")


func test_a_named_node_keeps_its_own_name() -> void:
	var lever := Area2D.new()
	lever.name = "Lever_sw2"
	_anon(lever)
	assert_eq(OverworldController.interact_label(lever), "Lever_sw2")


func test_an_unnamed_plain_area_still_says_where_it_is() -> void:
	var area := Area2D.new()
	area.position = Vector2(48, 96)
	_anon(area)
	var label := OverworldController.interact_label(area)
	assert_false(label.begins_with("@"), "a bare Area2D must not print its generated name: %s" % label)
	assert_string_contains(label, "48")
