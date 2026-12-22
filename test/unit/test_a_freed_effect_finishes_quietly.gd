extends GutTest

## An effect freed mid-flight logged "Lambda capture at index 0 was freed" from each finish lambda (10 in one suite run).
## Every finish now goes through _finish_effect with a WeakRef; test_an_effect_freed_mid_flight_still_finishes pins the behaviour.

const SRC := "res://src/battle/EffectSystem.gd"


func test_no_tween_callback_lambda_captures_the_effect() -> void:
	var src := FileAccess.get_file_as_string(SRC)
	assert_ne(src, "", "EffectSystem.gd unreadable")
	var lambdas := 0
	var re := RegEx.create_from_string("tween_callback\\(func\\(\\)[^:]*:")
	for m in re.search_all(src):
		lambdas += 1
		var body := src.substr(m.get_end(), 400)
		var cut := body.find("\nfunc ")
		if cut >= 0:
			body = body.substr(0, cut)
		var lines: PackedStringArray = body.split("\n")
		var own := ""
		for i in lines.size():
			if i > 0 and not lines[i].begins_with("\t\t") and lines[i].strip_edges() != "":
				break
			own += lines[i] + "\n"
		assert_false(RegEx.create_from_string("\\beffect\\b").search(own) != null,
			"a tween_callback lambda names `effect`; route it through _finish_effect: %s" % own.substr(0, 160))
	assert_gt(lambdas, 0, "CONTROL: the scan found at least one tween_callback lambda to read")


func test_every_effect_ends_through_the_weak_finish() -> void:
	var src := FileAccess.get_file_as_string(SRC)
	var n := src.count("tween_callback(_finish_effect.bind(weakref(effect), on_complete))")
	assert_gte(n, 11, "the eleven effect animations end through _finish_effect (found %d)" % n)


func test_a_freed_effect_still_calls_back() -> void:
	var calls := [0]
	var node := Node2D.new()
	var ref: WeakRef = weakref(node)
	node.free()
	EffectSystem._finish_effect(ref, func(): calls[0] += 1)
	assert_eq(calls[0], 1, "a freed effect's on_complete still runs, so whoever waits on it is not left hanging")
	var live := Node2D.new()
	add_child(live)
	EffectSystem._finish_effect(weakref(live), func(): calls[0] += 1)
	assert_true(live.is_queued_for_deletion(), "CONTROL: a live effect is freed by its finish")
	assert_eq(calls[0], 2, "and its on_complete runs too")
