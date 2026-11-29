extends GutTest

## .856 seat: "Resumed function '_finalize_layout()' after await, but class instance is gone" x2, from the victory quip's bubble
## when its scene was freed inside the layout frame. The pass now runs on a one-shot frame connection bound to the bubble, so a free drops it.

var _host: Node = null
var _saved_scale: float = 1.0


func before_each() -> void:
	_saved_scale = Engine.time_scale
	Engine.time_scale = BattleSpeechBubble.SUPPRESS_TIME_SCALE * 0.5
	_host = Node2D.new()
	add_child_autofree(_host)


func after_each() -> void:
	Engine.time_scale = _saved_scale


func _frame_links_to(id: int) -> int:
	var n := 0
	for c in get_tree().process_frame.get_connections():
		if (c["callable"] as Callable).get_object_id() == id:
			n += 1
	return n


func test_control_a_bubble_lays_out_on_the_next_frame_through_its_own_connection() -> void:
	var b := BattleSpeechBubble.spawn(_host, Vector2(320, 400), "Fighter", "A line long enough to wrap once.")
	assert_not_null(b, "CONTROL: the bubble spawned below the suppression speed")
	assert_eq(_frame_links_to(b.get_instance_id()), 1, "the layout pass waits on a frame connection the bubble owns, not on an await")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_not_null(b._panel, "and the pass ran a frame later")
	assert_eq(_frame_links_to(b.get_instance_id()), 0, "and let go of the frame signal")


func test_a_bubble_freed_before_its_layout_frame_leaves_nothing_to_resume() -> void:
	var b := BattleSpeechBubble.spawn(_host, Vector2(320, 400), "Mage", "Freed before it settles.")
	assert_not_null(b, "CONTROL: the bubble spawned")
	var id := b.get_instance_id()
	assert_eq(_frame_links_to(id), 1, "CONTROL: its layout pass is still waiting when it is freed")
	b.free()
	assert_eq(_frame_links_to(id), 0, "a freed bubble must leave no layout pass on the tree's frame signal")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(instance_from_id(id)), "CONTROL: the bubble is gone")
