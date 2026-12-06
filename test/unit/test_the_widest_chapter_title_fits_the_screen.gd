extends GutTest

## The chapter card's title and subtitle span the screen, centred, and never trim; the only card tested is "Chapter Four".
## This takes the widest authored title and subtitle from the scenes and checks each still fits the screen at every Text Size.

const CUTSCENE_DIR := "res://data/cutscenes/"
const TITLE_BASE := 28
const SUB_BASE := 18
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]

var _saved := 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved


func _collect(node: Variant, field: String, out: Dictionary) -> void:
	if node is Dictionary:
		if str(node.get("type", "")) == "chapter_title" and str(node.get(field, "")) != "":
			out[str(node[field])] = true
		for k in node:
			_collect(node[k], field, out)
	elif node is Array:
		for x in node:
			_collect(x, field, out)


func _authored(field: String) -> Array:
	var seen := {}
	for f in DirAccess.get_files_at(CUTSCENE_DIR):
		if f.ends_with(".json"):
			_collect(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENE_DIR + f)), field, seen)
	return seen.keys()


func _width(text: String, px: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _screen_w() -> float:
	return float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280))


## The widest text of a field at a size, measured, not guessed from its letter count.
func _widest(texts: Array, px: int) -> Array:
	var best := ["", 0.0]
	for t in texts:
		var w := _width(str(t), px)
		if w > float(best[1]):
			best = [str(t), w]
	return best


func test_the_corpus_is_read() -> void:
	var titles := _authored("title")
	var subs := _authored("subtitle")
	assert_gt(titles.size(), 12, "CONTROL: expected the authored chapter titles (18 on 2026-12-06), read %d" % titles.size())
	assert_gt(subs.size(), 12, "CONTROL: expected the authored chapter subtitles, read %d" % subs.size())
	assert_gt(_screen_w(), 600.0, "CONTROL: the screen width is read")


func test_the_card_text_grows_with_text_size() -> void:
	GameState.text_size_scale = 1.0
	var t1 := TextScale.scaled(TITLE_BASE)
	GameState.text_size_scale = 2.0
	assert_gt(TextScale.scaled(TITLE_BASE), t1, "CONTROL: the title size grows from 100% to 200%, or the fit arm proves nothing")


func test_the_widest_authored_title_and_subtitle_fit_at_every_text_size() -> void:
	var over: Array = []
	for p in PRESETS:
		GameState.text_size_scale = float(p)
		for spec in [["title", TITLE_BASE], ["subtitle", SUB_BASE]]:
			var w := _widest(_authored(str(spec[0])), TextScale.scaled(int(spec[1])))
			if float(w[1]) > _screen_w():
				over.append("%s '%s' is %.0f px at %s, screen %.0f" % [spec[0], w[0], float(w[1]), str(p), _screen_w()])
	assert_eq(over, [], "a chapter card runs off the screen: %s" % [over])


## The fit arm must be able to fail: the widest subtitle, three times over, does not fit at 200%.
func test_a_card_that_cannot_fit_is_caught() -> void:
	GameState.text_size_scale = 2.0
	var w := _widest(_authored("subtitle"), TextScale.scaled(SUB_BASE))
	var s := str(w[0])
	assert_gt(_width(s + " " + s + " " + s, TextScale.scaled(SUB_BASE)), _screen_w(),
		"CONTROL: an impossible subtitle must measure wider than the screen, or the fit arm is blind")


## The card's labels must still be screen-wide, centred and untrimmed, or this file measures the wrong box.
func test_the_card_still_spans_the_screen() -> void:
	var src := FileAccess.get_file_as_string("res://src/cutscene/CutsceneDirector.gd")
	var at := src.find("func _step_chapter_title(")
	assert_gt(at, -1, "CONTROL: the chapter card's step is found")
	var body := src.substr(at, 2500)
	assert_true(body.contains("title_label.size = Vector2(screen_size.x"), "the title label is no longer screen-wide: re-derive this file's box")
	assert_true(body.contains("sub_label.size = Vector2(screen_size.x"), "the subtitle label is no longer screen-wide: re-derive this file's box")
	assert_true(body.contains("TextScale.scaled(%d)" % TITLE_BASE) and body.contains("TextScale.scaled(%d)" % SUB_BASE),
		"the card's base font sizes changed: update TITLE_BASE / SUB_BASE")
