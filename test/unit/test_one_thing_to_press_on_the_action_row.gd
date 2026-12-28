extends GutTest

## In Mode 7 a door, a chest, a crystal and a stone all lift their words to one screen row. Between Scriptura's gate and the chest below it
## "Treasure" was printed over "Road to Scriptura (Capital)" (2026-12-27). Only the thing Confirm would take speaks now.

var _was_mode7: bool = false


func before_each() -> void:
	_was_mode7 = Mode7Overlay.is_active
	Mode7Overlay.is_active = true


func after_each() -> void:
	Mode7Overlay.is_active = _was_mode7


func _player_at(p: Vector2) -> CharacterBody2D:
	var pl := CharacterBody2D.new()
	pl.add_to_group("player")
	add_child_autofree(pl)
	pl.global_position = p
	return pl


func _gate_at(p: Vector2, who: Node2D) -> AreaTransition:
	var g := AreaTransition.new()
	g.indicator_text = "Road to Scriptura (Capital)"
	g.require_interaction = true
	var c := CollisionShape2D.new()
	c.shape = RectangleShape2D.new()
	g.add_child(c)
	add_child_autofree(g)
	g.global_position = p
	g._player_in_zone = who != null
	return g


func _chest_at(p: Vector2) -> TreasureChest:
	var c := TreasureChest.new()
	c.chest_id = "test_action_row_chest"
	add_child_autofree(c)
	c.global_position = p
	c.name_label.visible = true
	return c


func _speaks(l: CanvasItem) -> bool:
	return l.visible and l.self_modulate.a > 0.5


func test_the_nearer_of_a_gate_and_a_chest_speaks_alone() -> void:
	GameState.story_flags.erase("chest_test_action_row_chest")
	for gate_is_near in [true, false]:
		var player := _player_at(Vector2(2000, 2000))
		var gate := _gate_at(Vector2(2000, 1960) if gate_is_near else Vector2(2000, 1910), player)
		var chest := _chest_at(Vector2(2000, 2090) if gate_is_near else Vector2(2000, 2040))
		gate._indicator_label.visible = true
		for i in 2:
			Mode7Prompt.share_action_row(gate, gate._indicator_label, true)
			Mode7Prompt.share_action_row(chest, chest.name_label, true)
		assert_eq([_speaks(gate._indicator_label), _speaks(chest.name_label)], [gate_is_near, not gate_is_near], "one word on the row, the nearer thing's")
		for n in [gate, chest, player]:
			n.free()


func test_a_flat_map_keeps_every_word_over_its_own_thing() -> void:
	_player_at(Vector2(2000, 2000))
	var chest := _chest_at(Vector2(2000, 2090))
	_chest_at(Vector2(2000, 2040))
	Mode7Prompt.share_action_row(chest, chest.name_label, true)
	assert_false(_speaks(chest.name_label), "CONTROL: in Mode 7 the farther chest is quiet")
	Mode7Prompt.share_action_row(chest, chest.name_label, false)
	assert_true(_speaks(chest.name_label), "off Mode 7 it speaks again")


## Derived from source: every script that places on ROW_ACTION must take part, or a new owner overlaps again.
func test_every_action_row_owner_takes_part() -> void:
	var found := 0
	for f in DirAccess.get_files_at("res://src/exploration"):
		if not f.ends_with(".gd"):
			continue
		var src := FileAccess.get_file_as_string("res://src/exploration/" + f)
		if not src.contains("Mode7Prompt.ROW_ACTION"):
			continue
		found += 1
		assert_true(src.contains("\tadd_to_group(Mode7Prompt.ACTION_GROUP)"), "%s joins the group" % f)
		assert_true(src.contains("func _action_row_label()"), "%s names its label" % f)
		assert_true(src.contains("Mode7Prompt.share_action_row("), "%s yields the row" % f)
	assert_gt(found, 3, "CONTROL: the ROW_ACTION owners were found (%d)" % found)
