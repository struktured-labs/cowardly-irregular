extends GutTest

## Rivet Row Tunnels F2 at 200% (.960 pictures): the floor sign wrapped as "Rivet Row Maintenance Tunnels ·" / "Floor 2 / 2", a stray dot ending the line.

const LONG := "Rivet Row Maintenance Tunnels · Floor 2 / 2"

var _was_scale: float = 1.0


func before_each() -> void:
	_was_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _was_scale


func _shown(text: String, scale: float) -> Label:
	GameState.text_size_scale = scale
	var sign := Signpost.new()
	sign.sign_text = text
	add_child_autofree(sign)
	sign._layout_flat()
	return sign._label


func test_a_line_that_fits_is_untouched() -> void:
	assert_eq(Signpost.flat_text(LONG, 4000.0, 14), LONG, "a line that fits keeps its separator")
	assert_eq(Signpost.flat_text("Exit", 10.0, 14), "Exit", "a line with no separator is never rewritten")
	assert_eq(Signpost.flat_text("A · B\nC", 10.0, 14), "A · B\nC", "an authored line break is the author's")


func test_a_line_too_long_breaks_where_its_dot_was() -> void:
	assert_eq(Signpost.flat_text(LONG, 100.0, 14), "Rivet Row Maintenance Tunnels\nFloor 2 / 2")


func test_the_real_sign_ends_no_line_on_a_dot_at_every_size() -> void:
	var big: float = SettingsMenu.TEXT_SIZE_PRESETS.max()
	assert_gt(_shown(LONG, big).get_line_count(), 1, "CONTROL: at %s the floor sign must need two lines, or the break is never tested" % str(big))
	for p in SettingsMenu.TEXT_SIZE_PRESETS:
		var l := _shown(LONG, float(p))
		for line in l.text.split("\n"):
			assert_false(line.strip_edges().ends_with("·") or line.strip_edges().begins_with("·"), "a line of the floor sign starts or ends on its dot at %s: '%s'" % [str(p), line])
		if l.get_line_count() > 1:
			assert_eq(l.text, "Rivet Row Maintenance Tunnels\nFloor 2 / 2", "at %s the two lines are the place and the floor" % str(p))


func test_a_sign_that_fits_keeps_its_dot_on_one_line() -> void:
	var l := _shown("Stormspire Cavern · Floor 1 / 5", 1.0)
	assert_eq(l.get_line_count(), 1, "CONTROL: this floor sign fits one line at 100%")
	assert_eq(l.text, "Stormspire Cavern · Floor 1 / 5", "a sign that fits keeps its separator")
