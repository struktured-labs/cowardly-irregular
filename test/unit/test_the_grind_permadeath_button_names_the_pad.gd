extends GutTest

## The console's permadeath button read "OPTIONS / [P] PERMADEATH: OFF" whatever the player held.
## A pad has no P key; it reaches permadeath through the options ring its L/R shoulders open.
## The hint strip under it already said "LB/RB or [O] OPTIONS", so the two disagreed on one screen.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

const PADS := {
	"nintendo": "Nintendo Switch Pro Controller",
	"xbox": "Xbox Series Controller",
	"playstation": "Sony DualSense Wireless Controller",
}

## Literal, not derived: a derived expectation moves with the table the subject reads.
const SHOULDERS := {"nintendo": "L/R", "xbox": "LB/RB", "playstation": "L1/R1"}

var _ag_state: Dictionary
var _ui


func before_each() -> void:
	_ag_state = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	_ui = preload("res://src/ui/autogrind/AutogrindUI.gd").new()
	add_child_autofree(_ui)


func after_each() -> void:
	AutogrindSystem._test_disable_persistence = false
	AutogrindState.restore(_ag_state)


func test_a_pad_is_told_the_shoulders_not_a_key_it_does_not_have() -> void:
	for family in PADS.keys():
		for on in [false, true]:
			var caption: String = _ui._permadeath_caption(on, PADS[family])
			gut.p("  %-12s %s" % [family, caption])
			assert_true(caption.begins_with(SHOULDERS[family] + " OPTIONS"),
				"%s pad: the button must name the shoulders that open the options ring, got '%s'" % [family, caption])
			assert_false(caption.contains("[P]"),
				"%s pad: '[P]' is a keyboard key the pad does not have: '%s'" % [family, caption])
			assert_true(caption.ends_with("PERMADEATH: %s" % ("ON" if on else "OFF")),
				"%s pad: the state must still read off the stake, got '%s'" % [family, caption])


func test_the_keyboard_keeps_its_p_key() -> void:
	## CONTROL: no pad attached (run_tests.sh hides the host's), so the keyboard caption must be untouched.
	assert_eq(_ui._permadeath_caption(false), "OPTIONS / [P] PERMADEATH: OFF")
	assert_eq(_ui._permadeath_caption(true), "OPTIONS / [P] PERMADEATH: ON")


func test_the_button_and_the_strip_name_the_same_shoulders() -> void:
	for family in PADS.keys():
		var strip: String = _ui._hint_strip_text(PADS[family])
		assert_true(strip.contains("%s or [O] OPTIONS" % SHOULDERS[family]),
			"precondition: the %s strip must name its shoulders for OPTIONS, got '%s'" % [family, strip])
		assert_true(_ui._permadeath_caption(false, PADS[family]).begins_with(SHOULDERS[family]),
			"%s: the button and the strip under it must name the same buttons" % family)


func test_the_built_button_shows_the_caption() -> void:
	_ui._build_ui()
	await wait_frames(2)
	var label: Label = _ui._permadeath_toggle_label
	assert_not_null(label, "the console must build its permadeath button")
	if label == null:
		return
	assert_eq(label.text, _ui._permadeath_caption(AutogrindSystem.permadeath_staking_enabled),
		"the built button must render _permadeath_caption, not a literal of its own")
	assert_lte(label.get_minimum_size().x + 2.0 * _ui._grew(8), _ui._toggle_w() + 0.5,
		"the button must be sized from the caption it shows")
