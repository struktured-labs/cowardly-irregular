extends GutTest

## The field HUD re-themed its labels every frame, and every hidden sign or villager name measured every other one, so a quiet overworld still cost script time on a TV.


## Counts the group walks its label's owner would cause: each other owner is asked for its row label.
class Owner extends Node2D:
	var label := Label.new()
	var asked := 0

	func _init() -> void:
		add_child(label)
		add_to_group(Mode7Prompt.INFO_GROUP)

	func _info_row_label() -> CanvasItem:
		asked += 1
		return label


func _player_at(where: Vector2) -> Node2D:
	var p := Node2D.new()
	p.add_to_group("player")
	add_child_autofree(p)
	p.position = where
	return p


func _row_owner(where: Vector2, shown: bool) -> Owner:
	var o := Owner.new()
	add_child_autofree(o)
	o.position = where
	o.label.visible = shown
	return o


func test_a_hidden_name_asks_nobody() -> void:
	_player_at(Vector2.ZERO)
	var hidden := _row_owner(Vector2(10, 0), false)
	var other := _row_owner(Vector2(20, 0), true)
	Mode7Prompt.share_info_row(hidden, hidden.label, true)
	assert_eq(other.asked, 0, "a hidden label measures no other owner")
	hidden.label.visible = true
	Mode7Prompt.share_info_row(hidden, hidden.label, true)
	assert_gt(other.asked, 0, "CONTROL: a shown one does")


func test_only_the_nearest_name_still_draws() -> void:
	_player_at(Vector2.ZERO)
	var near := _row_owner(Vector2(10, 0), false)
	var far := _row_owner(Vector2(90, 0), true)
	for o in [near, far]:
		Mode7Prompt.share_info_row(o, o.label, true)
	assert_eq(far.label.self_modulate.a, 1.0, "a hidden nearer name does not mute the one on screen")
	near.label.visible = true
	for o in [near, far]:
		Mode7Prompt.share_info_row(o, o.label, true)
	assert_eq(near.label.self_modulate.a, 1.0, "the nearest name draws the frame it is shown")
	assert_eq(far.label.self_modulate.a, 0.0, "and the farther one gives way")


func _themed(label: Label) -> Array:
	var n := [0]
	label.theme_changed.connect(func() -> void: n[0] += 1)
	return n


func test_the_threat_meter_re_themes_nothing() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	var spawner := Node.new()
	host.add_child(spawner)
	var meter := ThreatMeter.new()
	host.add_child(meter)
	meter.setup(host, host, spawner)
	var themed := _themed(meter._icon_label)
	for i in 5:
		meter.update(Vector2.ZERO)
	assert_eq(meter._icon_label.self_modulate.a, 0.0, "no monster, no '!'")
	var monster := Node2D.new()
	spawner.add_child(monster)
	monster.position = Vector2(30, 0)
	meter.update(Vector2.ZERO)
	assert_gt(meter._icon_label.self_modulate.a, 0.5, "a close monster lights the '!'")
	assert_gt(meter._icon_label.self_modulate.r, 0.9, "in red")
	assert_eq(themed[0], 0, "and neither re-themes the label")


func test_the_edge_label_fades_in_whole() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	var border := MapBorderIndicator.new()
	host.add_child(border)
	border.setup(host, host, 100, 70, 32)
	var north: Label = border._labels["north"]
	var themed := _themed(north)
	border.update(Vector2(1600, 127))
	assert_true(north.visible, "the edge is announced")
	assert_lt(north.self_modulate.a, 0.05, "faint at first, its shadow too")
	border._pulse_time = PI / 6.0 - 2.4 * border.get_process_delta_time()  # update() lands on the pulse's crest at any frame rate
	border.update(Vector2(1600, 2))
	assert_gt(north.self_modulate.a, 0.8, "and plain at the edge")
	assert_eq(themed[0], 0, "without re-theming the label")
