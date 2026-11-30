extends GutTest

## test_autogrind_backstab_can_still_crit_regression turned ability crits off mid-test with only an inline restore, so an abort between left every later file without them.

const ROOT := "res://test"
const RULES := "res://src/battle/DamageRules.gd"
const INLINE_ONLY := "res://test/unit/test_autogrind_backstab_can_still_crit_regression.gd"


func _files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), out)


## The dials are DamageRules' static vars, read off its own source so a new dial is judged the day it lands.
func _dials() -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("(?m)^static var (\\w+)")
	for m in re.search_all(FileAccess.get_file_as_string(RULES)):
		out.append(m.get_string(1))
	return out


func _writes(text: String, dial: String) -> bool:
	return RegEx.create_from_string("DamageRules\\." + dial + "\\s*=(?!=)").search(text) != null


func _teardown_text(src: String) -> String:
	var out := ""
	for chunk in ("\n" + src).split("\nfunc "):
		var head: String = chunk.get_slice("(", 0).strip_edges()
		if head == "after_each" or head == "after_all":
			out += chunk
	return out


## Dials this file turns that no teardown turns back.
func _left_turned(src: String, dials: Array) -> Array:
	var tear := _teardown_text(src)
	var out: Array = []
	for d in dials:
		if _writes(src, d) and not _writes(tear, d):
			out.append(d)
	return out


func _writers(dials: Array) -> Dictionary:
	var all: Array = []
	_files(ROOT, all)
	var out := {}
	for p in all:
		if p.ends_with("test_a_test_cannot_leave_a_damage_dial_turned.gd"):
			continue
		var src := FileAccess.get_file_as_string(p)
		for d in dials:
			if _writes(src, d):
				out[p] = src
				break
	return out


func test_control_the_dials_are_read_off_damage_rules() -> void:
	var dials := _dials()
	for d in ["enemy_spread", "crit_mode", "abilities_inherit_swing_crit"]:
		assert_has(dials, d, "CONTROL: %s is a DamageRules dial" % d)


func test_control_the_walk_finds_the_files_that_turn_a_dial() -> void:
	var found := _writers(_dials())
	assert_gt(found.size(), 8, "CONTROL: the walk must see the files that turn a dial (9 on .858)")
	assert_true(found.has(INLINE_ONLY), "CONTROL: including the one that only restored inline")


func test_control_the_detector_tells_inline_from_teardown() -> void:
	var dials := ["abilities_inherit_swing_crit"]
	var inline := "func test_x() -> void:\n\tvar was = DamageRules.abilities_inherit_swing_crit\n\tDamageRules.abilities_inherit_swing_crit = false\n\tDamageRules.abilities_inherit_swing_crit = was\n"
	var kept := inline + "\n\nfunc after_each() -> void:\n\tDamageRules.abilities_inherit_swing_crit = _was\n"
	var compared := inline + "\n\nfunc after_each() -> void:\n\tassert_true(DamageRules.abilities_inherit_swing_crit == true)\n"
	assert_eq(_left_turned(inline, dials), dials, "CONTROL: a restore inside the test body does not count; an abort skips it")
	assert_eq(_left_turned(kept, dials), [], "CONTROL: a teardown that sets it back counts")
	assert_eq(_left_turned(compared, dials), dials, "CONTROL: a teardown that only compares it does not set it back")


func test_every_file_that_turns_a_dial_turns_it_back_in_teardown() -> void:
	var dials := _dials()
	var found := _writers(dials)
	var bad: Array = []
	for p in found:
		var left := _left_turned(found[p], dials)
		if not left.is_empty():
			bad.append("%s: %s" % [p, ", ".join(left)])
	assert_eq(bad, [], "these turn a DamageRules dial with no teardown that turns it back, so an abort leaves every later file on the wrong damage rule")
