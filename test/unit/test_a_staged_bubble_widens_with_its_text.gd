extends GutTest

## A staged `say` bubble grew its font with Text Size but kept a fixed 128 px wrap width, so at
## 200% (28 px) a line held about eight letters and AUTOWRAP_WORD_SMART split longer words mid-word.

const ActorScript = preload("res://src/cutscene/CutsceneActor.gd")
const LINE := "Absolutely nothing about this is negotiable, friend."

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


## The claim is relative to 100%: a word that fits the authored bubble keeps fitting as the text grows.
func test_a_word_that_fits_at_one_x_fits_at_every_size() -> void:
	var base := _label_at(1.0, LINE)
	var fits: Array = []
	for word in LINE.split(" ", false):
		if _word_w(base, word) <= base.custom_minimum_size.x:
			fits.append(word)
	var widest := 0.0
	for word in fits:
		widest = maxf(widest, _word_w(base, word))
	assert_gt(widest, base.custom_minimum_size.x * 0.5, "FLOOR: a kept word must be over half the cap at 100%%, or doubling it proves nothing (%.0f)" % widest)
	for s in _presets():
		var lb := _label_at(s, LINE)
		for word in fits:
			assert_lte(_word_w(lb, word), lb.custom_minimum_size.x, "@%s '%s' (%.0f px) fits at 100%% and must still fit the wrap width (%.0f px)" % [s, word, _word_w(lb, word), lb.custom_minimum_size.x])


func _word_w(lb: Label, word: String) -> float:
	return lb.get_theme_font("font").get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.get_theme_font_size("font_size")).x


func test_one_x_keeps_the_authored_cap() -> void:
	assert_almost_eq(_label_at(1.0, LINE).custom_minimum_size.x, ActorScript.BUBBLE_MAX_WIDTH, 0.01, "at 100% a long line wraps at the authored 128")


## The impossible input: a word longer than any cap must overrun it, so the fit arm can fail.
func test_an_impossible_word_overruns() -> void:
	var lb := _label_at(2.0, "Supercalifragilisticexpialidocious-Unbreakably-Long")
	assert_gt(_widest_word(lb), lb.custom_minimum_size.x, "CONTROL: a word wider than any cap is measured as overrunning")
