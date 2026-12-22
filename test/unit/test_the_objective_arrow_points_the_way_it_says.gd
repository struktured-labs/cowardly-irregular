extends GutTest

## A target 40 degrees above due right read a plain "Objective >": the diagonals only owned 26-45 degrees off vertical.

const FAR := 1000.0

var _arrow: ObjectiveArrow
var _player: Node2D


func before_each() -> void:
	_player = Node2D.new()
	add_child_autofree(_player)
	_arrow = ObjectiveArrow.new()
	add_child_autofree(_arrow)
	_arrow.setup(self, _player)
	autofree(_arrow._canvas)


## The arrow text drawn for a target `degrees` counter-clockwise from due right, as a player reads the screen.
func _drawn_at(degrees: float) -> String:
	_arrow.set_target(Vector2.RIGHT.rotated(-deg_to_rad(degrees)) * FAR)
	_arrow.update(Vector2.ZERO)
	return _arrow._arrow_label.text


func test_each_heading_owns_the_45_degrees_around_it() -> void:
	var headings := {0: "right", 45: "up_right", 90: "up", 135: "up_left", 180: "left", 225: "down_left", 270: "down", 315: "down_right"}
	assert_eq(headings.size(), ObjectiveArrow.ARROWS.size(), "CONTROL: every arrow has a heading")
	for centre in headings:
		for off in [-20, 0, 20]:
			assert_eq(_drawn_at(centre + off), ObjectiveArrow.ARROWS[headings[centre]], "a target at %d degrees" % (centre + off))


func test_the_pulse_fades_the_label_without_a_new_colour() -> void:
	_drawn_at(0)
	var themed := [0]
	_arrow._arrow_label.theme_changed.connect(func() -> void: themed[0] += 1)
	var seen := {}
	for i in 12:
		_arrow._pulse_time = i * 0.2
		_arrow.update(Vector2.ZERO)
		seen[snappedf(_arrow._arrow_label.self_modulate.a, 0.01)] = true
	assert_gt(seen.size(), 5, "the arrow still pulses")
	assert_eq(themed[0], 0, "a pulse re-themes nothing")


func test_the_box_follows_a_new_text_size() -> void:
	var before := _arrow.box_size()
	_arrow._arrow_label.add_theme_font_size_override("font_size", 40)
	assert_gt(_arrow.box_size().x, before.x, "a kept box is measured again when the text grows")
