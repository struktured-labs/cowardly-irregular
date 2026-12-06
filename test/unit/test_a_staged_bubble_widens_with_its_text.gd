extends GutTest

## A staged `say` bubble grew its font with Text Size but kept a fixed 128 px wrap width, so at
## 200% (28 px) a line held about eight letters and AUTOWRAP_WORD_SMART split longer words mid-word.

const ActorScript = preload("res://src/cutscene/CutsceneActor.gd")
const LINE := "Absolutely unforgettable, interdimensional nonsense."

var _saved := 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.set_text_size_scale(_saved)


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step")
	return p


func _label_at(s: float, text: String) -> Label:
	GameState.set_text_size_scale(s)
	var a: Node2D = ActorScript.new()
	add_child_autofree(a)
	a.say(text, 0.0)
	return a._bubble.get_child(0) as Label


func _widest_word(lb: Label) -> float:
	var f: Font = lb.get_theme_font("font")
	var px: int = lb.get_theme_font_size("font_size")
	var w := 0.0
	for word in lb.text.split(" ", false):
		w = maxf(w, f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return w


func test_the_font_grows_at_every_step() -> void:
	var last := 0
	for s in _presets():
		var px: int = _label_at(s, LINE).get_theme_font_size("font_size")
		assert_gt(px, last, "the bubble font grows at %s, or the fit arm measures one size" % s)
		last = px


func test_no_word_is_split_at_any_text_size() -> void:
	for s in _presets():
		var lb := _label_at(s, LINE)
		var widest := _widest_word(lb)
		assert_lte(widest, lb.custom_minimum_size.x, "@%s the widest word (%.0f px) must fit the wrap width (%.0f px), or it splits mid-word" % [s, widest, lb.custom_minimum_size.x])


func test_one_x_keeps_the_authored_cap() -> void:
	assert_almost_eq(_label_at(1.0, LINE).custom_minimum_size.x, ActorScript.BUBBLE_MAX_WIDTH, 0.01, "at 100% a long line wraps at the authored 128")


## The impossible input: a word longer than any cap must overrun it, so the fit arm can fail.
func test_an_impossible_word_overruns() -> void:
	var lb := _label_at(2.0, "Supercalifragilisticexpialidocious-Unbreakably-Long")
	assert_gt(_widest_word(lb), lb.custom_minimum_size.x, "CONTROL: a word wider than any cap is measured as overrunning")
