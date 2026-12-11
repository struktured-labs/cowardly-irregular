extends GutTest

## ⛔ THE PANEL DID NOT GROW WITH ITS OWN FONTS. CutsceneDialogue has scaled speaker/body/hint
## through TextScale since tick 222, but `BOX_HEIGHT` is a const and `_text_label` is
## `clip_contents = true` — so the box held 150px at every Text Size while the line height doubled.
## Measured on the real panel at 1248px wide, against the 535 authored dialogue/narration steps:
##
##   scale  font  line_h  holds   CLIPPED
##   1.00    16    23.0   4        0 of 535     <- why nobody saw it
##   1.25    20    28.0   3       19
##   1.50    24    34.0   3       52
##   2.00    32    45.0   2      344            <- 64% of the game's dialogue
##
## 🔑 `BattleDialogue._dialogue_metrics` already carried the repair, and ITS comment cites this file
## as the model: "Text Size uses the same TextScale helper as cutscene dialogue. The panel grows
## with it so the line stays inside the box." The sibling was fixed; the surface it copied was not.
##
## This file judges the METRICS, not the spelling of a const, and its corpus is the authored pack —
## so new dialogue joins the population without editing the test.

const CUTSCENES := "res://data/cutscenes"
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]

var _saved: float = 1.0


func before_each() -> void:
	if GameState and "text_size_scale" in GameState:
		_saved = float(GameState.text_size_scale)


func after_each() -> void:
	if GameState and "text_size_scale" in GameState:
		GameState.text_size_scale = _saved


## Every authored dialogue/narration body, from the pack on disk.
func _lines() -> Array:
	var out: Array = []
	var d := DirAccess.open(CUTSCENES)
	if d == null:
		return out
	for f in d.get_files():
		if not f.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [CUTSCENES, f]))
		if not (parsed is Dictionary):
			continue
		_collect_lines((parsed as Dictionary).get("steps", []), str(f), out)
	return out


## Every line a dialogue or narration step shows: its own text and each of its lines[], at any depth (branch cases nest steps).
func _collect_lines(node: Variant, file: String, out: Array) -> void:
	if node is Array:
		for v in node:
			_collect_lines(v, file, out)
	elif node is Dictionary:
		if str(node.get("type", "")) in ["dialogue", "narration"]:
			var t: String = str(node.get("text", "")).strip_edges()
			if t != "":
				out.append({"text": t, "file": file})
			for l in node.get("lines", []):
				if l is Dictionary and str(l.get("text", "")).strip_edges() != "":
					out.append({"text": str(l["text"]).strip_edges(), "file": file})
		for k in node:
			if k != "lines":
				_collect_lines(node[k], file, out)


## The live panel at one Text Size: its own box, text rect and hint, read after a layout pass.
func _panel(scale: float) -> Dictionary:
	GameState.text_size_scale = scale
	var dlg = load("res://src/cutscene/CutsceneDialogue.gd").new()
	add_child_autofree(dlg)
	for _i in 3:
		await get_tree().process_frame
	var box: Control = dlg.get("_dialogue_box")
	var lbl: RichTextLabel = dlg.get("_text_label")
	var hint = dlg.get("_advance_hint")
	return {"box": box, "lbl": lbl, "hint": hint, "dlg": dlg}


func test_the_corpus_is_real() -> void:
	var rows: Array = _lines()
	assert_gt(rows.size(), 2500, "CONTROL: only %d authored dialogue lines read; a walk of top-level steps alone found ~560 and missed every lines[] entry" % rows.size())
	gut.p("  authored dialogue/narration lines: %d" % rows.size())


func test_the_walk_reaches_nested_lines() -> void:
	var out: Array = []
	_collect_lines([{"type": "narration", "text": "a"}, {"type": "dialogue", "lines": [{"text": "b"}, {"text": " "}]},
		{"type": "branch", "cases": {"x": [{"type": "dialogue", "lines": [{"text": "c"}]}]}}, {"type": "wait"}], "t.json", out)
	assert_eq(out.map(func(r): return r["text"]), ["a", "b", "c"], "top-level text, lines[] and a branch case's lines are all read; blanks are not")


## THE ARM THE DEFECT FAILED: at every Text Size the player can pick, every authored line must fit
## the text rect the panel actually gives it.
func test_every_authored_line_fits_at_every_text_size() -> void:
	var rows: Array = _lines()
	for scale in PRESETS:
		var p: Dictionary = await _panel(scale)
		var lbl: RichTextLabel = p["lbl"]
		assert_not_null(lbl, "CONTROL: the panel must build a text label at scale %.2f" % scale)
		## Measured in the face the body DRAWS: under the pixel UI face the fallback is the display face, not the body's.
		var font: Font = UiFont.of(lbl)
		assert_eq(font, UiFont.body(), "CONTROL: the dialogue body draws in the reading face at scale %.2f" % scale)
		var px: int = TextScale.scaled(16)
		var line_h: float = maxf(1.0, float(font.get_height(px)))
		var holds: int = int(floor(lbl.size.y / line_h))
		var clipped: Array = []
		for r in rows:
			var need: int = int(ceil(font.get_multiline_string_size(
				str(r["text"]), HORIZONTAL_ALIGNMENT_LEFT, lbl.size.x, px).y / line_h))
			if need > holds:
				clipped.append("%s (needs %d, holds %d)" % [r["file"], need, holds])
		gut.p("  scale %.2f: font %d, line %.1f, rect %.0fx%.0f, holds %d — clipped %d of %d" % [
			scale, px, line_h, lbl.size.x, lbl.size.y, holds, clipped.size(), rows.size()])
		assert_eq(clipped.size(), 0,
			"at Text Size %.0f%% these authored lines are cut off by a panel that did not grow with its own fonts: %s" % [
				scale * 100.0, ", ".join(clipped.slice(0, 4))])


## The default must not move: 100% and 80% keep the authored 150px panel exactly.
func test_the_default_panel_is_unchanged() -> void:
	for scale in [0.8, 1.0]:
		var p: Dictionary = await _panel(scale)
		var box: Control = p["box"]
		assert_not_null(box, "CONTROL: the panel must build at scale %.2f" % scale)
		assert_almost_eq(box.size.y, 150.0, 0.5,
			"at %.0f%% the panel must stay the authored 150px — this fix must not move the default layout" % [scale * 100.0])


## And the hint stays inside the panel at every size, or the player loses the advance prompt.
func test_the_advance_hint_stays_inside_the_panel() -> void:
	var outside: Array = []
	for scale in PRESETS:
		var p: Dictionary = await _panel(scale)
		var box: Control = p["box"]
		var hint = p["hint"]
		if box == null or hint == null:
			continue
		if hint.position.y >= box.size.y:
			outside.append("%.0f%% (hint y %.0f, box %.0f)" % [scale * 100.0, hint.position.y, box.size.y])
	assert_eq(outside, [], "the advance hint fell outside the panel: %s" % [outside])


## The prompt's widest form: a pad's button, a page counter and the Log key, as _finish_typing builds it.
func _widest_hint() -> String:
	return "%s  (10/12)   [%s] Log" % [load("res://src/cutscene/CutsceneDialogue.gd").advance_hint_text("Xbox Wireless Controller"),
		InputProfileManager.hint_for_action("ui_up")]


## Where the label's text ends on screen, from its alignment and the measured string.
func _drawn_right(hint: Label) -> float:
	var w: float = hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.get_theme_font_size("font_size")).x
	var span: float = maxf(hint.size.x, w)
	match hint.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_RIGHT:
			return hint.position.x + span
		HORIZONTAL_ALIGNMENT_CENTER:
			return hint.position.x + (span + w) / 2.0
		_:
			return hint.position.x + w


## Rendered at .874: at 200% the prompt sat a fixed 140px from the edge and its arrow drew over the right border.
func test_the_advance_hint_ends_inside_the_right_border() -> void:
	var outside: Array = []
	var measured := 0
	for scale in PRESETS:
		var p: Dictionary = await _panel(scale)
		var box: Control = p["box"]
		var hint = p["hint"]
		if box == null or hint == null:
			continue
		for text in [load("res://src/cutscene/CutsceneDialogue.gd").advance_hint_text(), _widest_hint()]:
			hint.text = text
			await get_tree().process_frame
			measured += 1
			var right: float = _drawn_right(hint)
			if right > box.size.x - 4.0:
				outside.append("%.0f%% '%s' ends at %.0f, border at %.0f" % [scale * 100.0, text, right, box.size.x - 4.0])
	assert_eq(measured, PRESETS.size() * 2, "CONTROL: every preset built a panel with a hint to measure")
	assert_eq(outside, [], "the advance hint ran past the panel's right border: %s" % [outside])


## Rendered at .874: at 100% the prompt sat a fixed 20px above the box's bottom and its letters drew on the bottom border.
func test_the_advance_hint_ends_above_the_bottom_border() -> void:
	var outside: Array = []
	var measured := 0
	for scale in PRESETS:
		var p: Dictionary = await _panel(scale)
		var box: Control = p["box"]
		var hint = p["hint"]
		if box == null or hint == null:
			continue
		hint.text = _widest_hint()
		p["dlg"]._place_advance_hint()  # what the dialogue runs after every prompt text change
		await get_tree().process_frame
		measured += 1
		## Top-aligned, so the text ends at its own height below the label's top whatever the rect's height.
		var bottom: float = hint.position.y + hint.get_minimum_size().y
		if bottom > box.size.y - 4.0:
			outside.append("%.0f%%: hint ends at %.1f, border starts at %.1f" % [scale * 100.0, bottom, box.size.y - 4.0])
	assert_eq(measured, PRESETS.size(), "CONTROL: every preset built a panel with a hint to measure")
	assert_eq(outside, [], "the advance hint ran onto the panel's bottom border: %s" % [outside])
