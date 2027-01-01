extends GutTest

## WorldToast's fade ran on a tween owned by the HOST, so a label freed early left that tween running and its
## callback reached a freed capture ("Lambda capture at index 0 was freed", 5x in the .948 guard run). The fade is now the label's own.

var _host: Node2D


func before_each() -> void:
	_host = Node2D.new()
	add_child_autofree(_host)


func _new_tween(before: Array) -> Tween:
	for tw in get_tree().get_processed_tweens():
		if not before.has(tw):
			return tw
	return null


# The bug was the fade running to its END after the label died: its last step called the freed capture.
func test_a_freed_toast_never_reaches_the_end_of_its_fade() -> void:
	var before: Array = get_tree().get_processed_tweens()
	var lbl: Label = WorldToast.show(_host, "A chest, open.", 96.0, 0.0, Color.WHITE, 18.0, 20.0, 0.05, 0.0, false, "WorldToast", 0.05)
	assert_not_null(lbl, "CONTROL: show placed a label")
	var tw := _new_tween(before)
	assert_not_null(tw, "CONTROL: showing a toast starts a fade")
	var ended := [false]
	tw.finished.connect(func(): ended[0] = true)
	lbl.free()
	var until := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.05).timeout
	assert_false(ended[0], "a toast freed early takes its fade with it, so the fade's last step never calls into it")


func test_a_toast_left_alone_runs_its_fade_and_frees_itself() -> void:
	var before: Array = get_tree().get_processed_tweens()
	var lbl: Label = WorldToast.show(_host, "Locked.", 96.0, 0.0, Color.WHITE, 18.0, 20.0, 0.05, 0.0, false, "WorldToast", 0.05)
	var tw := _new_tween(before)
	assert_not_null(tw, "CONTROL: showing a toast starts a fade")
	var ended := [false]
	tw.finished.connect(func(): ended[0] = true)
	var until := Time.get_ticks_msec() + 3000
	while (is_instance_valid(lbl) or not ended[0]) and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.05).timeout
	assert_true(ended[0], "CONTROL: a fade left alone reaches its end, so 'never reached' above can fail")
	assert_false(is_instance_valid(lbl), "a toast that runs its course removes itself")
