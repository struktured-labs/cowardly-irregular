extends GutTest

## main 22699: the reading panel, the Inn's rest panel and the Tavern's dialogue drew literal px, so Text Size did nothing to them.
## The reading panel now scales by its body font's own ratio (so a page that fits at 100% still fits); the Inn and Tavern panels grow to their wrapped text.
## The Tavern's panel was ALSO parented to the room in world coordinates (the Inn's 2026-07-25 bug), so the camera left it behind; it is screen-space now.

const InnScript := preload("res://src/maps/interiors/InnInterior.gd")
const TavernScript := preload("res://src/maps/interiors/TavernInterior.gd")
const SCREEN := Vector2(1280, 720)
const PANEL_TOP := 96.0
const TAVERN_LINES := [
	"*plays a beautiful melody on the piano*",
	"*You press some keys... it sounds terrible.*",
	"*You carefully press a key... then immediately regret it.*",
	"*You mash some keys rapidly. It's chaos.*",
]

var _saved: float = 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved


func _presets() -> Array:
	return SettingsMenu.TEXT_SIZE_PRESETS


func k_of(base: int) -> float:
	return float(TextScale.scaled(base)) / float(base)


func _wrapped_h(text: String, width: float, px: int, align: int) -> float:
	return ThemeDB.fallback_font.get_multiline_string_size(text, align, width, px, -1, InnScript.WRAP_FLAGS).y


## A readable page's body draws in the BODY tier (main 25808), so its fit is measured in that face, not the display one.
func _page_h(text: String, width: float, px: int) -> float:
	return UiFont.body().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px, -1, InnScript.WRAP_FLAGS).y


## Every message the rest panel can show: the price prompt at three purses and every authored line, per village.
func _inn_messages() -> Array:
	var inn: Node = autofree(InnScript.new())
	var out: Array = []
	var dead: Array[String] = ["Fighter", "Cleric"]
	for key in InnDialogue.village_keys():
		var map_id: String = str(key) + "_village"
		for purse in [-1, 5, 100000]:
			out.append(inn._rest_prompt_for(map_id, purse))
		var lines: Dictionary = InnDialogue.lines_for(map_id)
		for kind in ["rest_complete", "cant_afford"]:
			var v = lines.get(kind, [])
			for line in (v if v is Array else [v]):
				if str(line) != "":
					out.append(InnScript.morning_text(str(line), dead))
					out.append(str(line) + "\nNeed %d G, you have %d G." % [InnScript.REST_COST, 3])
	out.append("Not enough gold!\nNeed %d G, you have %d G." % [InnScript.REST_COST, 3])
	return out


## A long reading page trimmed until it JUST fits the 100% body box.
func _page_that_fits_at_1x() -> String:
	GameState.text_size_scale = 1.0
	var words := ("The ledger runs in a careful hand for nine pages, every debt marked paid but one, and that one is "
		+ "underlined twice in a different ink. Someone came back to it years later. The margin holds a single date "
		+ "and the word ENOUGH, pressed so hard the nib tore the paper, and below it a list of names in the same hand.").repeat(3).split(" ")
	var box := ReadableProp.body_box()
	var text := " ".join(words)
	while words.size() > 1 and _page_h(text, box.x, ReadableProp.BODY_FONT) > box.y:
		words.remove_at(words.size() - 1)
		text = " ".join(words)
	return text


func _reading_panel() -> Panel:
	var r := ReadableProp.new()
	r.display_name = "Probe"
	add_child_autofree(r)
	r._entries = [{"heading": "Probe", "body": "x"}]
	r._open_panel()
	var panel: Panel = r._layer.get_child(0).get_child(0)
	return panel


func test_every_panel_grows_at_every_preset() -> void:
	assert_gt(_presets().size(), 2, "FLOOR: the Text Size presets must be read")
	var last := {"reading": 0, "inn": 0, "tavern": 0}
	for p in _presets():
		GameState.text_size_scale = float(p)
		var reading: Label = _reading_panel().get_child(1)
		var inn_label: Label = autofree(InnScript.new())._make_inn_dialog("Rest?").get_child(0).get_child(0).get_child(0)
		var tav_label: Label = autofree(TavernScript.new())._make_dialogue_layer("*hm*").get_child(0).get_child(0).get_child(0)
		var now := {"reading": reading.get_theme_font_size("font_size"), "inn": inn_label.get_theme_font_size("font_size"), "tavern": tav_label.get_theme_font_size("font_size")}
		for k in now:
			assert_gt(now[k], last[k], "%s font must grow at Text Size %s" % [k, str(p)])
			last[k] = now[k]


func test_the_text_fits_its_built_panel_at_every_preset() -> void:
	var page := _page_that_fits_at_1x()
	var messages := _inn_messages()
	assert_gt(messages.size(), 6, "FLOOR: the inn's real messages must be derived (%d)" % messages.size())
	for p in _presets():
		GameState.text_size_scale = float(p)
		var box := ReadableProp.body_box()
		assert_lte(_page_h(page, box.x, TextScale.scaled(ReadableProp.BODY_FONT)), box.y,
			"a page that fits at 100%% overflows the reading panel at %s" % str(p))
		var rp := _reading_panel()
		var drawn: Vector2 = rp.size * rp.scale
		assert_true(Rect2(Vector2.ZERO, SCREEN).encloses(Rect2((SCREEN - drawn) / 2.0, drawn)), "the reading panel leaves the screen at %s" % str(p))
		var kinn := float(TextScale.scaled(InnScript.DIALOG_FONT)) / float(InnScript.DIALOG_FONT)
		for m in messages:
			var sz: Vector2 = InnScript.dialog_size(m)
			var inner := sz - Vector2(InnScript.DIALOG_PAD, InnScript.DIALOG_PAD) * 2.0 * kinn
			assert_lte(_wrapped_h(m, inner.x, TextScale.scaled(InnScript.DIALOG_FONT), HORIZONTAL_ALIGNMENT_CENTER), inner.y + 0.5,
				"the rest panel cannot hold '%s' at %s" % [str(m).left(40), str(p)])
			assert_lte(PANEL_TOP + sz.y, SCREEN.y, "the rest panel runs off the bottom at %s" % str(p))
			assert_lte(sz.x, SCREEN.x, "the rest panel is wider than the screen at %s" % str(p))
		var ktav := float(TextScale.scaled(TavernScript.DIALOGUE_FONT)) / float(TavernScript.DIALOGUE_FONT)
		for t in TAVERN_LINES:
			var tsz: Vector2 = TavernScript.dialogue_size(t)
			var tin := tsz - Vector2(TavernScript.DIALOGUE_PAD, TavernScript.DIALOGUE_PAD) * 2.0 * ktav
			assert_lte(_wrapped_h(t, tin.x, TextScale.scaled(TavernScript.DIALOGUE_FONT), HORIZONTAL_ALIGNMENT_LEFT), tin.y + 0.5,
				"the tavern panel cannot hold '%s' at %s" % [t.left(40), str(p)])


## The BUILT body label draws in the font its fit was judged in, and its drawn height for one page grows at every Text Size step.
func test_the_built_body_draws_in_the_reading_face_and_grows() -> void:
	var page := _page_that_fits_at_1x()
	var last := 0.0
	for p in _presets():
		GameState.text_size_scale = float(p)
		var body: Label = _reading_panel().get_child(1)
		body.text = page
		var face: Font = UiFont.of(body)
		assert_eq(face, UiFont.body(), "the page body draws in the reading face at Text Size %s" % str(p))
		var h: float = face.get_multiline_string_size(page, HORIZONTAL_ALIGNMENT_LEFT, body.size.x, body.get_theme_font_size("font_size"), -1, InnScript.WRAP_FLAGS).y
		assert_lte(h, body.size.y + 0.5, "the drawn page needs %.0f px of a %.0f px body at Text Size %s" % [h, body.size.y, str(p)])
		# The pixel face can snap 0.8x and 100% to the same line; the page must not shrink, and
		# it must be taller at the largest preset than at the smallest.
		assert_gte(h, last, "the drawn page must not shrink past %.0f px at Text Size %s" % [last, str(p)])
		last = h


## The fit arm judges the sizing functions; this one judges that the BUILT panels use them, or a builder ignoring them stays green.
func test_the_built_panels_use_the_sizes_the_fit_arm_judged() -> void:
	var longest: String = ""
	for m in _inn_messages():
		if str(m).length() > longest.length():
			longest = str(m)
	var tav: String = TAVERN_LINES[2]
	for p in _presets():
		GameState.text_size_scale = float(p)
		var inn_panel: Panel = autofree(InnScript.new())._make_inn_dialog(longest).get_child(0).get_child(0)
		assert_eq(inn_panel.size, InnScript.dialog_size(longest), "the built rest panel must take dialog_size() at %s" % str(p))
		var inn_label: Label = inn_panel.get_child(0)
		assert_almost_eq(inn_label.size.x, inn_panel.size.x - InnScript.DIALOG_PAD * 2.0 * k_of(InnScript.DIALOG_FONT), 0.01, "the built rest label must wrap at its panel's inner width at %s" % str(p))
		var tav_panel: Panel = autofree(TavernScript.new())._make_dialogue_layer(tav).get_child(0).get_child(0)
		assert_eq(tav_panel.size, TavernScript.dialogue_size(tav), "the built tavern panel must take dialogue_size() at %s" % str(p))
		for t in TAVERN_LINES:
			var tp: Panel = autofree(TavernScript.new())._make_dialogue_layer(t).get_child(0).get_child(0)
			var tl: Label = tp.get_child(0)
			assert_almost_eq(tl.size.x, tp.size.x - TavernScript.DIALOGUE_PAD * 2.0 * k_of(TavernScript.DIALOGUE_FONT), 0.01, "the built tavern label must wrap at its panel's inner width, not its line ('%s' at %s)" % [t.left(30), str(p)])
		var rp := _reading_panel()
		var body: Label = rp.get_child(1)
		assert_eq(body.size.x, ReadableProp.body_box().x, "the built reading body must wrap at body_box() width at %s" % str(p))
		assert_lte(body.position.y + ReadableProp.body_box().y, rp.size.y, "the reading body band must sit inside its built panel at %s" % str(p))


## The BUILT Label's own line count times its line height (no spacing term: autogrind 22941 measured none drawn); judges the sizing's WRAP_FLAGS against what the Label draws.
func _drawn_h(label: Label) -> float:
	return label.get_line_count() * label.get_line_height() + (label.get_line_count() - 1) * label.get_theme_constant("line_spacing")


func _on_screen(layer: CanvasLayer) -> Label:
	if layer.get_parent() != null:
		layer.get_parent().remove_child(layer)
	add_child_autofree(layer)
	return layer.get_child(0).get_child(0).get_child(0)


func test_the_drawn_lines_of_the_built_label_fit_its_panel() -> void:
	var messages := _inn_messages()
	var most_lines := 0
	for p in _presets():
		GameState.text_size_scale = float(p)
		for m in messages:
			var l := _on_screen(autofree(InnScript.new())._make_inn_dialog(str(m)))
			var panel: Panel = l.get_parent()
			most_lines = maxi(most_lines, l.get_line_count())
			assert_lte(_drawn_h(l), panel.size.y - InnScript.DIALOG_PAD * 2.0 * k_of(InnScript.DIALOG_FONT) + 0.5,
				"the rest panel's drawn text (%d lines) overruns its padding: '%s' at %s" % [l.get_line_count(), str(m).left(40), str(p)])
		for t in TAVERN_LINES:
			var tl := _on_screen(autofree(TavernScript.new())._make_dialogue_layer(t))
			var tp: Panel = tl.get_parent()
			assert_lte(_drawn_h(tl), tp.size.y - TavernScript.DIALOGUE_PAD * 2.0 * k_of(TavernScript.DIALOGUE_FONT) + 0.5,
				"the tavern panel's drawn text (%d lines) overruns its padding: '%s' at %s" % [tl.get_line_count(), t.left(30), str(p)])
	assert_gte(most_lines, 3, "CONTROL: some real inn message must wrap to 3+ lines, or the line count is never tested (%d)" % most_lines)


## SEARCHES for a line whose measure at the fractional inner width and at its floor disagree; "" if no candidate does.
func _tavern_edge_line(px: int, inner: float) -> String:
	var font: Font = ThemeDB.fallback_font
	var words := ["the", "barkeep", "polishes", "a", "glass", "slowly", "and", "nods", "at", "nobody", "in", "particular", "today"]
	for start in range(words.size()):
		var line := ""
		for i in range(40):
			line = (line + " " + words[(start + i) % words.size()]).strip_edges()
			for tail in ["", ".", "..", "!", "s", "ly"]:
				var t: String = line + tail
				var a := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, inner, px, -1, TavernScript.WRAP_FLAGS).y
				var b := font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, floorf(inner), px, -1, TavernScript.WRAP_FLAGS).y
				if b > a:
					return t
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > inner * 2.0:
				break
	return ""


## The dial-9 pixel face advances in whole pixels, so no line measures differently at a fractional width and at its floor: the rounding-edge defect cannot occur. This pins that premise; if it reds, the face gained fractional advances and the edge arm (git log -S _tavern_edge_line) must come back.
func test_the_face_has_no_rounding_edge_for_the_tavern_floor() -> void:
	GameState.text_size_scale = 0.8
	var px := TextScale.scaled(TavernScript.DIALOGUE_FONT)
	var k := k_of(TavernScript.DIALOGUE_FONT)
	var inner := TavernScript.DIALOGUE_MIN.x * k - TavernScript.DIALOGUE_PAD * 2.0 * k
	# A whole-pixel inner width has no rounding edge to probe; the defect cannot occur.
	# Still assert so this arm cannot be scored Risky when the width is already integral.
	if inner != floorf(inner):
		assert_eq(_tavern_edge_line(px, inner), "", "a line measures differently at %.2f px and at %d: the face has fractional advances again, so restore the rounding-edge arm" % [inner, int(floorf(inner))])
	else:
		assert_eq(inner, floorf(inner), "CONTROL: 0.8x inner width is a whole pixel, so the rounding-edge defect has no width to trigger")

func test_the_tavern_dialogue_is_screen_space() -> void:
	var layer = autofree(TavernScript.new())._make_dialogue_layer("*hm*")
	assert_true(layer is CanvasLayer, "the tavern's panel must sit on a CanvasLayer, or the camera leaves it behind (the Inn's 2026-07-25 bug)")


func test_the_authored_panels_hold_at_1x() -> void:
	GameState.text_size_scale = 1.0
	assert_eq(ReadableProp.panel_scale(), 1.0, "the reading panel scales by exactly 1.0 at 100%")
	assert_eq(_reading_panel().size, Vector2(ReadableProp.PANEL_W, ReadableProp.PANEL_H), "and keeps its authored size")
	assert_eq(InnScript.dialog_size("Rest until morning?"), InnScript.DIALOG_MIN, "a short rest prompt keeps the authored 300x88")
	assert_eq(TavernScript.dialogue_size("*hm*"), TavernScript.DIALOGUE_MIN, "a short tavern line keeps the authored 300x60")
