extends GutTest

## The Theater (field menu → Theater) ignored Text Size: six literal font sizes on a header, a tab row of fixed 140 px
## tabs, the scene list and a one-line footer (census 22697). Fonts now follow the setting; tabs size to their text and
## flow onto a second row, the footer wraps and the list ends above it, and the unlock count is placed by its measured
## width. Exactly the authored layout at 100%.
## Every fit judgement measures text off the FONT, never a Label's own size (which grows to whatever it holds).

const GALLERY := preload("res://src/ui/CutsceneGallery.gd")

var _saved := 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.set_text_size_scale(_saved)


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step, or the preset loop proves nothing")
	return p


func _gallery(s: float) -> Control:
	GameState.set_text_size_scale(s)
	var g: Control = GALLERY.new()
	add_child_autofree(g)
	return g


func _w(lb: Label) -> float:
	return lb.get_theme_font("font").get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.get_theme_font_size("font_size")).x


func _h(lb: Label) -> float:
	return lb.get_theme_font("font").get_height(lb.get_theme_font_size("font_size"))


func test_the_floor_names_every_member_this_file_drives() -> void:
	var g := _gallery(1.0)
	for f in ["_build_ui", "_place_count", "wrapped_h"]:
		assert_true(g.has_method(f), "CutsceneGallery.%s must exist" % f)
	assert_true("_k" in g and "_world_tabs" in g and "_footer" in g and "_item_scroll" in g, "the members this file reads exist")
	assert_gt(g._world_tabs.size(), 3, "PRECONDITION: the Theater has a tab per world")


func test_the_theater_grows_with_the_text() -> void:
	var seen: Array = []
	for s in _presets():
		var g := _gallery(s)
		seen.append([g._title_label.get_theme_font_size("font_size"), (g._world_tabs[0] as Label).get_theme_font_size("font_size"),
			g._footer.get_theme_font_size("font_size"), g._count_label.get_theme_font_size("font_size"),
			(g._item_rows[0] as Label).get_theme_font_size("font_size")])
	for i in range(1, seen.size()):
		for j in seen[i].size():
			assert_gt(seen[i][j], seen[i - 1][j], "every Theater font grows at every Text Size step: %s" % [seen])


## The footer's lines come from the BUILT label after layout, so a wrong wrapped_h() cannot vouch for itself.
func test_every_line_fits_and_nothing_prints_through_anything() -> void:
	var bad: Array = []
	for s in _presets():
		var g := _gallery(s)
		await get_tree().process_frame
		var vp: Vector2 = g.get_viewport_rect().size
		var screen := Rect2(Vector2.ZERO, vp)
		var title := Rect2(g._title_label.position, Vector2(_w(g._title_label), _h(g._title_label)))
		var count := Rect2(g._count_label.position, Vector2(_w(g._count_label), _h(g._count_label)))
		for r in [title, count]:
			if not screen.encloses(r):
				bad.append("@%s header %s leaves the screen" % [s, r])
		if title.intersects(count):
			bad.append("@%s the count prints through the title" % s)
		var tabs: Array = []
		for t in g._world_tabs:
			var box := Rect2((t as Label).position, (t as Label).size)
			if not screen.encloses(box) or _w(t) > box.size.x or _h(t) > box.size.y + 0.5:
				bad.append("@%s tab '%s' %s does not hold its text (%.0f x %.0f)" % [s, t.text, box, _w(t), _h(t)])
			for o in tabs:
				if box.grow(-0.5).intersects(o):
					bad.append("@%s tab '%s' overlaps another" % [s, t.text])
			if box.intersects(title) or box.intersects(count):
				bad.append("@%s tab '%s' prints through the header" % [s, t.text])
			tabs.append(box)
		var list := Rect2(g._item_scroll.position, g._item_scroll.size)
		for b in tabs:
			if (b as Rect2).end.y > list.position.y:
				bad.append("@%s the list starts under a tab" % s)
		var f: Label = g._footer
		var foot := Rect2(f.position, Vector2(f.size.x, f.get_line_count() * _h(f)))
		if f.get_line_count() < 1 or not screen.encloses(foot):
			bad.append("@%s footer (%d lines) %s leaves the screen" % [s, f.get_line_count(), foot])
		if list.end.y > foot.position.y or list.size.y < _h(g._item_rows[0]) * 3:
			bad.append("@%s the list %s runs into the footer %s or holds under three rows" % [s, list, foot])
		var row: Label = g._item_rows[0]
		if row.custom_minimum_size.y < _h(row):
			bad.append("@%s a row is shorter than its text" % s)
		var px: int = row.get_theme_font_size("font_size")
		for world in g._items_by_world:
			for e in g._items_by_world[world]:
				var w: float = row.get_theme_font("font").get_string_size("▸ " + str(e.title), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				if w > list.size.x:
					bad.append("@%s '%s' is wider than the list" % [s, e.title])
	assert_eq(bad.size(), 0, "every line fits and nothing overlaps: %s" % [bad.slice(0, 8)])


func test_one_x_is_the_authored_layout() -> void:
	var g := _gallery(1.0)
	var vp: Vector2 = g.get_viewport_rect().size
	assert_eq(g._k, 1.0, "at 100% the layout factor is 1")
	## A tab is 140 wide unless its words need more, and starts 10 past the last; a face change moves the 140 case, not the rule.
	var x := 24.0
	for i in g._world_tabs.size():
		var t := g._world_tabs[i] as Label
		var want_w: float = maxf(140.0, CutsceneGallery._text_w(t.text, TextScale.scaled(14)) + 10.0)
		assert_almost_eq(t.position, Vector2(x, 56), Vector2.ONE, "tab %d at its authored spot" % i)
		assert_almost_eq(t.size, Vector2(want_w, 28), Vector2.ONE, "tab %d is 140 wide or as wide as its words" % i)
		x += want_w + 10.0
	assert_true(g._world_tabs.any(func(t): return is_equal_approx((t as Label).size.x, 140.0)), "CONTROL: at 100% some tab still sits at the authored 140")
	assert_almost_eq(g._item_scroll.position, Vector2(24, 92), Vector2.ONE, "the list at its authored spot")
	# The item scroll stays inside the 720p stage; typography may eat a few
	# pixels of the authored 132 px chrome band.
	assert_almost_eq(g._item_scroll.size.x, vp.x - 48.0, 1.0, "and its authored width")
	assert_lte(g._item_scroll.size.y, vp.y - 132.0 + 1.0, "and no taller than the authored band")
	assert_gte(g._item_scroll.size.y, vp.y - 148.0, "and typography only trims a little chrome")
	assert_gte(g._item_scroll.position.y, 0.0, "it stays on stage")
	assert_lte(g._item_scroll.position.y + g._item_scroll.size.y, vp.y + 1.0, "it stays on stage")
	# The footer sits 12 px above the bottom, tall enough for the pixel line (was a flat 20,
	# which put it at vp.y - 32). Don't read _footer.size.y: it is not the laid-out line.
	assert_almost_eq(g._footer.position.x, 24.0, 1.0, "the footer at its authored x")
	assert_lte(g._footer.position.y, vp.y - 32.0, "at least the authored 32 px from the bottom")
	assert_gte(g._footer.position.y, vp.y - 48.0, "and typography only uses a little more than that band")
	assert_almost_eq(g._count_label.position.x + _w(g._count_label), vp.x - 20, 1.0, "the count ends at its authored right edge")
	assert_eq((g._item_rows[0] as Label).custom_minimum_size.y, 28.0, "rows keep their authored height")


## At 200% the footer wrapped inside "Z / Esc / RClick: Close", leaving "Z / Esc /" alone at a line end.
func test_the_footer_breaks_only_between_entries_at_every_preset() -> void:
	var wrapped_somewhere := false
	for s in _presets():
		var g := _gallery(s)
		var lb: Label = g._footer
		var lines: PackedStringArray = lb.text.split("\n")
		wrapped_somewhere = wrapped_somewhere or lines.size() > 1
		for line in lines:
			assert_lte(_w_of(lb, line), lb.size.x, "at %.2f a footer line fits its width, so the label adds no break of its own: '%s'" % [s, line])
		for e in GALLERY.footer_entries():
			var whole := false
			for line in lines:
				whole = whole or (line as String).contains(str(e))
			assert_true(whole, "at %.2f the entry '%s' sits whole on one footer line: %s" % [s, e, lines])
	assert_true(wrapped_somewhere, "CONTROL: the footer needs more than one line at some preset, or this arm judges nothing")


func _w_of(lb: Label, t: String) -> float:
	return lb.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.get_theme_font_size("font_size")).x
