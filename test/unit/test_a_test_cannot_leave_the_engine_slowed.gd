extends GutTest

## test_speech_bubble_concurrency_cap set Engine.time_scale to 0.5 in before_each with no teardown, so every later file in the run played at half speed.

const ROOT := "res://test"
const LEAKER := "res://test/unit/test_speech_bubble_concurrency_cap.gd"
const SET_SCALE := "Engine\\.time_scale\\s*=(?!=)"


func _files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), out)


## The hook functions in `src` named by `names` that assign Engine.time_scale.
func _hooks_setting_scale(src: String, names: Array) -> int:
	var re := RegEx.create_from_string(SET_SCALE)
	var n := 0
	for chunk in ("\n" + src).split("\nfunc "):
		var head: String = chunk.get_slice("(", 0).strip_edges()
		if head in names and re.search(chunk) != null:
			n += 1
	return n


func _slows_and_leaves(src: String) -> bool:
	return _hooks_setting_scale(src, ["before_each", "before_all"]) > 0 and _hooks_setting_scale(src, ["after_each", "after_all"]) == 0


func _setters() -> Dictionary:
	var all: Array = []
	_files(ROOT, all)
	var out := {}
	for p in all:
		var src := FileAccess.get_file_as_string(p)
		if _hooks_setting_scale(src, ["before_each", "before_all"]) > 0:
			out[p] = src
	return out


func test_control_the_walk_finds_the_files_that_slow_the_engine_in_setup() -> void:
	var found := _setters()
	assert_gt(found.size(), 20, "CONTROL: the walk must see the files that set Engine.time_scale in setup (31 on .856)")
	assert_true(found.has(LEAKER), "CONTROL: including the one that leaked")


func test_control_the_detector_tells_a_leak_from_a_restore() -> void:
	var leak := "func before_each() -> void:\n\tEngine.time_scale = 0.5\n\n\nfunc test_x() -> void:\n\tpass\n"
	var kept := leak + "\n\nfunc after_each() -> void:\n\tEngine.time_scale = _saved\n"
	var compared := "func before_each() -> void:\n\tEngine.time_scale = 0.5\n\n\nfunc after_each() -> void:\n\tassert_true(Engine.time_scale == 1.0)\n"
	assert_true(_slows_and_leaves(leak), "CONTROL: setup without a teardown reads as a leak")
	assert_false(_slows_and_leaves(kept), "CONTROL: a teardown that sets it back reads as kept")
	assert_true(_slows_and_leaves(compared), "CONTROL: a teardown that only compares the scale does not put it back")


func test_every_file_that_slows_the_engine_in_setup_puts_it_back() -> void:
	var leaks: Array = []
	var found := _setters()
	for p in found:
		if _slows_and_leaves(found[p]):
			leaks.append(p)
	assert_eq(leaks, [], "these set Engine.time_scale in before_each/before_all and never set it back, so every later file runs at that speed")


func test_the_concurrency_cap_file_hands_back_the_scale_it_found() -> void:
	var prior := Engine.time_scale
	var outside := 0.75 if not is_equal_approx(prior, 0.75) else 0.8
	Engine.time_scale = outside
	var t: Node = load(LEAKER).new()
	t.before_each()
	assert_ne(Engine.time_scale, outside, "CONTROL: its setup really changes the scale")
	if t.has_method("after_each"):
		t.after_each()
	var after := Engine.time_scale
	t.free()
	Engine.time_scale = prior
	assert_almost_eq(after, outside, 0.0001, "its teardown must hand back the scale it found, not leave the run at half speed")
