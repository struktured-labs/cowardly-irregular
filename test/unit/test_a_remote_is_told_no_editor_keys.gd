extends GutTest

## With only a TV remote the autobattle editor's More Actions read "Copy share code (Shift+E)", "(Tab)", "(T)": keys it does not have.

const ED := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const SPEC := {"title": "More Actions", "kind": "more_actions", "selected": 2, "options": [
	{"id": "set_target", "label": "Choose this action's target   (T)"},
	{"id": "toggle_row", "label": "Enable / disable this rule    (Tab)"},
	{"id": "copy_code", "label": "Copy share code               (Shift+E)"},
	{"id": "compose", "label": "Compose rules with AI         (K)"}]}

const RemoteInputState := preload("res://test/unit/helpers/remote_input_state.gd")
var _input_state: RemoteInputState


func before_each() -> void:
	_input_state = RemoteInputState.new()


func after_each() -> void:
	_input_state.restore()


func _labels(tv: bool) -> Array:
	KeyLabel.tv_remote = tv
	var ed = load(ED).new()
	autofree(ed)
	return ed._with_remote_rows(SPEC.duplicate(true))["options"].map(func(o): return str(o["label"]))


func test_a_remote_reads_no_key_and_keeps_its_rows() -> void:
	var said := _labels(true)
	assert_eq(said.slice(0, 3), ["Choose this action's target", "Enable / disable this rule", "Copy share code"])
	assert_has(said, "Undo the last delete", "its own rows still come last")
	assert_eq(said[3], "Compose rules with AI")


## Other lists keep their brackets: "Ignis (8 MP)" names a cost, not a key.
func test_another_list_keeps_its_brackets() -> void:
	KeyLabel.tv_remote = true
	var ed = load(ED).new()
	autofree(ed)
	var spec := {"title": "Ability", "kind": "ability_id", "selected": 0, "options": [{"id": "fire", "label": "Ignis (8 MP)"}]}
	assert_eq(ed._with_remote_rows(spec)["options"][0]["label"], "Ignis (8 MP)")


func test_a_keyboard_and_a_pad_still_see_the_keys() -> void:
	assert_eq(_labels(false), SPEC["options"].map(func(o): return o["label"]))
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_string_contains(_labels(true)[2], "(Shift+E)", "a pad on the TV")


func test_the_chosen_row_and_the_spec_are_not_changed() -> void:
	KeyLabel.tv_remote = true
	var ed = load(ED).new()
	autofree(ed)
	var spec := SPEC.duplicate(true)
	var out: Dictionary = ed._with_remote_rows(spec)
	assert_eq(out["selected"], 2)
	assert_eq(out["options"][2]["id"], "copy_code")
	assert_eq(spec, SPEC, "building remote rows must leave the caller's keyboard labels and row count intact")
	assert_eq(ed._with_remote_rows(spec)["options"], out["options"], "reopening must not append duplicate remote actions")
