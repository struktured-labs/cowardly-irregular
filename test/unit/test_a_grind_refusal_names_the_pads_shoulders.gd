extends GutTest

## Two console refusals told a pad player "Export first: [E], or OPTIONS ▸ Export to File" and
## "Delete one first: [D], or OPTIONS ▸ Delete Last Preset". A pad has no E or D key, and "OPTIONS"
## named no button. Its route is the options ring its L/R shoulders open, which the hint strip under
## the log already says ("LB/RB or [O] OPTIONS"). With a pad, the refusal now names those shoulders.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const UI_PATH := "res://src/ui/autogrind/AutogrindUI.gd"

const PADS := {
	"nintendo": "Nintendo Switch Pro Controller",
	"xbox": "Xbox Series Controller",
	"playstation": "Sony DualSense Wireless Controller",
}

## Literal, not derived: a derived expectation moves with the table the subject reads.
const SHOULDERS := {"nintendo": "L/R", "xbox": "LB/RB", "playstation": "L1/R1"}

## The two refusals, as (keyboard key, ring row id).
const ROUTES := [["E", "export"], ["D", "delete_preset"]]

var _ag_state: Dictionary
var _ui


func before_each() -> void:
	_ag_state = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_ui = load(UI_PATH).new()
	add_child_autofree(_ui)


func after_each() -> void:
	AutogrindSystem._test_disable_persistence = false
	AutobattleSystem._test_disable_persistence = false
	AutogrindState.restore(_ag_state)


func test_a_pad_is_told_the_shoulders_not_a_key_it_does_not_have() -> void:
	for family in PADS.keys():
		for route in ROUTES:
			var row: String = _ui._options_row_name(route[1])
			assert_ne(row, "", "precondition: the ring offers the %s row" % route[1])
			var text: String = _ui._options_route(route[0], route[1], PADS[family])
			gut.p("  %-12s %s" % [family, text])
			assert_eq(text, "%s OPTIONS ▸ %s" % [SHOULDERS[family], row],
				"%s pad: the refusal must name the shoulders that open the ring, then the row" % family)
			assert_false(text.contains("[%s]" % route[0]),
				"%s pad: '[%s]' is a keyboard key the pad does not have: '%s'" % [family, route[0], text])


func test_the_keyboard_keeps_its_key() -> void:
	## CONTROL: no pad attached (run_tests.sh hides the host's), so the keyboard wording is unchanged.
	assert_eq(_ui._options_route("E", "export"), "[E], or OPTIONS ▸ %s" % _ui._options_row_name("export"))
	assert_eq(_ui._options_route("D", "delete_preset"), "[D], or OPTIONS ▸ %s" % _ui._options_row_name("delete_preset"))


func test_the_refusal_and_the_strip_name_the_same_shoulders() -> void:
	for family in PADS.keys():
		var strip: String = _ui._hint_strip_text(PADS[family])
		assert_true(strip.contains("%s or [O] OPTIONS" % SHOULDERS[family]),
			"precondition: the %s strip must name its shoulders for OPTIONS, got '%s'" % [family, strip])
		assert_true(_ui._options_route("E", "export", PADS[family]).begins_with(SHOULDERS[family] + " OPTIONS"),
			"%s: the refusal and the strip under it must name the same buttons" % family)


func test_every_ring_route_in_the_console_goes_through_the_helper() -> void:
	## Headless runs have no pad, so a refusal that went back to a literal "[E], or OPTIONS ▸" would
	## read the same as the helper's keyboard branch. Read the source instead: the route text is
	## written once, inside _options_route, and nowhere else in the file.
	var src: String = FileAccess.get_file_as_string(UI_PATH)
	assert_ne(src, "", "precondition: the console's source is readable")
	var body_start: int = src.find("func _options_route(")
	assert_gt(body_start, -1, "precondition: _options_route exists")
	var body_end: int = src.find("\nfunc ", body_start + 1)
	assert_gt(body_end, body_start, "precondition: _options_route has an end")
	var inside: int = src.substr(body_start, body_end - body_start).count("OPTIONS ▸")
	assert_eq(inside, 3, "CONTROL: the helper writes the route once per branch: a TV remote, a keyboard, a pad")
	assert_eq(src.count("OPTIONS ▸"), inside,
		"a refusal wrote 'OPTIONS ▸' itself instead of asking _options_route, so a pad reads a key it lacks")
	for route in ROUTES:
		assert_true(src.contains('_options_route("%s", "%s")' % route),
			"the %s refusal asks _options_route for its wording" % route[1])
