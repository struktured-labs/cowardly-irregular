extends GutTest

## Pad prompts print a face glyph in a plain Label. The PlayStation shapes ○ □ △ were not in the pixel face, so they fell
## to a smooth Noto glyph at another size; ● ○ (autobattle ON/OFF) and ■ □ (EXP pips) are the same shapes. The circled
## letters were left to Noto (a cut-out in a 5-wide cell read as "0" at 1x, 0ab7cf8d4) until struktured picked the
## "pixel pill": a 7-wide pill with the letter cut out, so every face glyph a pad prints is now the pixel face's own.

const SHAPES := ["○", "□", "△", "●", "■"]
const PILLS := ["Ⓐ", "Ⓑ", "Ⓧ", "Ⓨ"]


func _face_glyphs() -> Array:
	var out: Array = []
	for family in InputProfileManager.FACE_GLYPHS:
		for idx in InputProfileManager.FACE_GLYPHS[family]:
			out.append(str(InputProfileManager.FACE_GLYPHS[family][idx]))
	return out


func test_every_face_glyph_is_in_the_face() -> void:
	var glyphs := _face_glyphs()
	assert_gte(glyphs.size(), 12, "CONTROL: three families of four face buttons were read")
	var missing := ""
	for g in glyphs:
		for ch in g:
			if not UiFont.draws(ch):
				missing += ch
	assert_eq(missing, "", "face glyphs a prompt prints that the pixel face does not draw")


## The pill: seven columns, seven rows, rounded corners, a solid 2-px wall each side, and the letter cut out between.
func test_the_lettered_faces_are_seven_wide_pills() -> void:
	var glyphs := _face_glyphs()
	var seen: Array = []
	for ch in PILLS:
		assert_true(glyphs.has(ch), "CONTROL: '%s' is a face glyph some pad prints" % ch)
		assert_true(UiFont.draws(ch), "'%s' is drawn by the pixel face" % ch)
		var rows: Array = UiFontGlyphs.GLYPHS.get(ch, [])
		assert_eq(rows.size(), UiFontGlyphs.ROWS, "'%s' has seven rows" % ch)
		for row in rows:
			assert_eq(str(row).length(), 7, "'%s' is seven columns" % ch)
		if rows.size() != UiFontGlyphs.ROWS:
			continue
		assert_eq(str(rows[0]), ".#####.", "'%s' has a rounded top" % ch)
		assert_eq(str(rows[6]), ".#####.", "'%s' has a rounded bottom" % ch)
		var cut := 0
		for y in range(1, 6):
			var r: String = str(rows[y])
			assert_eq(r.substr(0, 2) + r.substr(5, 2), "####", "'%s' row %d keeps its 2-px walls" % [ch, y])
			cut += r.substr(2, 3).count(".")
		assert_gt(cut, 2, "'%s' has a letter cut out of it" % ch)
		assert_false(seen.has(rows), "'%s' is not a copy of another pill" % ch)
		seen.append(rows)


func test_the_playstation_layout_is_whole_in_the_face() -> void:
	# The real string the controls screen prints, not a list typed here.
	var s: String = InputProfileManager.face_layout_diagram("playstation")
	assert_false(s.contains("?"), "CONTROL: the diagram names all four buttons: %s" % s)
	var missing := ""
	for ch in s:
		if not UiFont.draws(ch):
			missing += ch
	assert_eq(missing, "", "playstation layout '%s' leaves the face" % s)


func test_each_shape_is_one_cell_of_the_face() -> void:
	for ch in SHAPES:
		var rows: Array = UiFontGlyphs.GLYPHS.get(ch, [])
		assert_eq(rows.size(), UiFontGlyphs.ROWS, "'%s' has seven rows" % ch)
		for row in rows:
			assert_eq(str(row).length(), 5, "'%s' is five columns, like the letters beside it" % ch)


func test_the_built_face_draws_the_table_rows() -> void:
	var f: FontFile = UiFont.display()
	var size := Vector2i(UiFont.nominal(), 0)
	var img: Image = f.get_texture_image(0, size, 0)
	for ch in SHAPES + PILLS:
		var rows: Array = UiFontGlyphs.GLYPHS.get(ch, [])
		assert_eq(rows.size(), UiFontGlyphs.ROWS, "'%s' is in the face's table" % ch)
		if rows.is_empty():
			continue
		var r: Rect2 = f.get_glyph_uv_rect(0, size, ch.unicode_at(0))
		assert_eq(Vector2i(r.size), Vector2i(str(rows[0]).length(), UiFontGlyphs.ROWS), "'%s' cell in the built face" % ch)
		var lit := 0
		var same := true
		for y in rows.size():
			for x in str(rows[y]).length():
				var on: bool = img.get_pixel(int(r.position.x) + x, int(r.position.y) + y).a > 0.5
				lit += int(on)
				if on != (str(rows[y])[x] == "#"):
					same = false
		assert_true(same, "'%s' in the built face is the table's rows" % ch)
		assert_gt(lit, 5, "CONTROL: '%s' lit some pixels" % ch)


## A pill is wider than the 5-column cell the atlas was laid out for; with its outline it ran into its neighbour's
## cell, so one glyph's edge drew inside the next. Every glyph keeps its own rect in both built faces.
func test_no_glyph_runs_into_its_atlas_neighbour() -> void:
	var size := Vector2i(UiFont.nominal(), 0)
	var chars: Array = UiFont.glyph_table().keys()
	assert_gt(chars.size(), 100, "CONTROL: the whole table is judged")
	for pair in [["display", UiFont.display(false)], ["outlined", UiFont.display(true)]]:
		var f: FontFile = pair[1]
		var rects: Array = []
		for ch in chars:
			rects.append([ch, f.get_glyph_uv_rect(0, size, str(ch).unicode_at(0))])
		var hits: Array = []
		for a in rects.size():
			for b in range(a + 1, rects.size()):
				if (rects[a][1] as Rect2).intersects(rects[b][1] as Rect2):
					hits.append("%s/%s" % [rects[a][0], rects[b][0]])
		assert_eq(hits, [], "%s face: glyph rects that overlap in the atlas: %s" % [pair[0], hits.slice(0, 8)])
