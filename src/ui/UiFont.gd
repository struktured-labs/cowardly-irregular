extends RefCounted
class_name UiFont

## The one place the UI's typeface comes from (struktured 2026-11-11: "I like this digital old school font look
## you got going on for victory / dmg numbers ... lets use that as much as we are able for all fonts").
##
## The damage numbers are PixelText: drawn glyphs, not a font, so a Label could never use them. This builds a
## real bitmap FontFile from the SAME glyph table (plus UiFontGlyphs' lowercase and punctuation), so Labels,
## Buttons, wrapping and BBCode all work, and the symbols the table does not draw fall through to the Noto chain
## instead of turning to tofu. The old face is not on that chain (its taller line box would size every Label); the
## Latin the table does not draw falls to LATIN_FALLBACK, last, whose line box is fitted inside the pixel box.
##
## Two tiers. DISPLAY (headings, menu rows, labels, numbers) is the pixel face and is the theme default.
## BODY (text you read in sentences, text you type) follows `read_tier`. The default is the pixel face
## (struktured 2026-11-29: use it almost everywhere). `READ_TIER_DEFAULT` still keeps the old face for
## a collage or a way back (`COWIR_UIFONT_READ=default`).
##
## A 5x7 face is only sharp at whole multiples, so sizes SNAP: a requested size draws at
## round(size / nominal()) times the drawn pixels (never below 1x). Measure with the font, not with arithmetic.
##
## Anything that measures or draws text itself asks here, never ThemeDB.fallback_font:
##   UiFont.of(node)      the font that node really draws with (use this when you have the node)
##   UiFont.display()     the pixel face     UiFont.body()    the reading face

const FACE_NAME := "Cowir Pixel 5x7"
## The requested size that draws the glyphs 1:1; a size draws at round(size / nominal) times that, never below 1x.
## It decides where the steps fall: 10 = 1x up to 14 px, 2x from 15 (the first collage: rows and their small
## print came out one size) · 9 = 2x from 14 · 8 = 2x from 12, 3x from 20. COWIR_UIFONT_NOMINAL overrides it
## for a render; the shipped value is this constant.
const NOMINAL_SIZE := 9
const NOMINAL_CHOICES := [8, 9, 10]
static var _nominal: int = 0
const _FONT_FALLBACKS := preload("res://src/ui/FontFallbacks.gd")
const ROWS := 7
const DESCENT_ROWS := 2
const ASCENT := 9
const DESCENT := 3
const SPACE_ADVANCE := 3
const ATLAS_COLS := 16
## The face keeps its own oversampling so a resized window cannot empty it (see _build).
const OWN_OVERSAMPLING := 1.0
## Anonymous Pro, re-boxed and renamed (OFL-AnonymousPro.txt): the Latin behind the pixel face.
const LATIN_FALLBACK := "res://assets/fonts/fallback/CowirLatinFallback-Regular.ttf"
const READ_TIER_DEFAULT := "default"
const READ_TIER_PIXEL := "pixel"
## Theme slots that carry text you READ or TYPE; they follow read_tier.
const READ_SLOTS := {
	"RichTextLabel": ["normal_font", "bold_font", "italics_font", "bold_italics_font", "mono_font"],
	"LineEdit": ["font"],
	"TextEdit": ["font"],
	"TooltipLabel": ["font"],
}

static var read_tier: String = READ_TIER_PIXEL
static var _display: FontFile = null
static var _outlined: FontFile = null
static var _body: Font = null
static var _stock: Dictionary = {}
static var _installed: bool = false


## Every character the face draws itself, as { char: rows }.
static func glyph_table() -> Dictionary:
	var t: Dictionary = PixelText.GLYPHS.duplicate()
	for k in UiFontGlyphs.GLYPHS:
		t[k] = UiFontGlyphs.GLYPHS[k]
	for k in UiFontGlyphs.OVERRIDES:
		t[k] = UiFontGlyphs.OVERRIDES[k]
	for k in UiFontGlyphs.ACCENTED:
		var pair: Array = UiFontGlyphs.ACCENTED[k]
		t[k] = UiFontGlyphs.accent(t[pair[0]], pair[1])
	for k in UiFontGlyphs.ALIASES:
		t[k] = t[UiFontGlyphs.ALIASES[k]]
	return t


static func draws(ch: String) -> bool:
	return ch == " " or glyph_table().has(ch)


## The face a plain Label draws: the pixel face once installed, the engine's own otherwise (COWIR_UIFONT=off, a
## failed install, after uninstall). Measure with this when there is no node yet; it can never be a different
## face from the Label it sizes. `outlined` bakes PixelText's dark rim and shadow in, for light text over art;
## never use it with a dark text colour (the rim and the ink become one blob).
static func display(outlined: bool = false) -> Font:
	if not _installed:
		return ThemeDB.fallback_font
	_ensure_built()
	return _outlined if outlined else _display


## The reading face (RichTextLabel / LineEdit / TextEdit / tooltips): read_tier's pick once installed, the
## engine's own otherwise. Measure text those nodes draw with this, never with display().
static func body() -> Font:
	if not _installed:
		return ThemeDB.fallback_font
	_ensure_built()
	return _display if read_tier == READ_TIER_PIXEL else _body


## The font a node draws with, so a measurement and the drawing can never be two fonts.
static func of(c: Control, slot: StringName = &"") -> Font:
	if c == null or not is_instance_valid(c):
		return display()
	var key: StringName = slot
	if key == &"":
		key = &"normal_font" if c is RichTextLabel else &"font"
	var f: Font = c.get_theme_font(key)
	return f if f != null else display()


## Put a node in the reading tier whatever its class (a wrapped Label that holds a description).
static func as_body(c: Control, slot: StringName = &"font") -> void:
	if c != null and is_instance_valid(c):
		c.add_theme_font_override(slot, body())


static func nominal() -> int:
	if _nominal == 0:
		var asked: int = int(OS.get_environment("COWIR_UIFONT_NOMINAL"))
		_nominal = asked if asked in NOMINAL_CHOICES else NOMINAL_SIZE
	return _nominal


static func scale_for(font_size: int) -> int:
	return maxi(1, roundi(float(font_size) / float(nominal())))


## Smallest requested size that draws at 2x. Below this the 5x7 face is 1x and reads as tiny
## (item lists and gray descriptions were authored at 9–12).
static func body_px() -> int:
	return int(ceili(float(nominal()) * 1.5))


## What a WORD_SMART Label of `width` draws `text` at (one with no line_spacing override of its own): whole line heights plus FontFallbacks' line_spacing between lines, which get_multiline_string_size does not count (2 px short at nominal 10).
static func wrapped_height(text: String, font: Font, px: int, width: float) -> float:
	var para := TextParagraph.new()
	para.width = width
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.add_string(text, font, px)
	var lines: int = maxi(1, para.get_line_count())
	return lines * font.get_height(px) + (lines - 1) * _FONT_FALLBACKS.cached_correction(font, px)


static func is_installed() -> bool:
	return _installed


## Make the pixel face the default everywhere. Called once by FontFallbacks after it has chained the symbols.
static func install(tier: String = "") -> void:
	# The one switch back to the old face (the collage's "before" frames; a way out if a screen is unreadable).
	if OS.get_environment("COWIR_UIFONT") == "off":
		print("[UIFONT] face=engine-default (COWIR_UIFONT=off)")
		return
	_ensure_built()
	var env: String = OS.get_environment("COWIR_UIFONT_READ")
	if tier != "":
		read_tier = tier
	elif env == READ_TIER_PIXEL or env == READ_TIER_DEFAULT:
		read_tier = env
	var theme: Theme = ThemeDB.get_default_theme()
	if _display == null or theme == null:
		push_error("[UIFONT] NOT installed: face=%s theme=%s. The UI is drawing the engine default." % [_display, theme])
		return
	# Before the default changes: a read slot the engine left empty resolves to the default font, so read
	# afterwards it would "be" the pixel face and the read tier could never keep the old one.
	_capture_stock(theme)
	theme.default_font = _display
	ThemeDB.fallback_font = _display
	_apply_read_tier(theme)
	_installed = true
	print("[UIFONT] face=%s glyphs=%d nominal=%d read_tier=%s" % [FACE_NAME, glyph_table().size(), nominal(), read_tier])


## Undo install (tests, and the collage's "before" frames).
static func uninstall() -> void:
	if not _installed:
		return
	var theme: Theme = ThemeDB.get_default_theme()
	theme.default_font = _body
	ThemeDB.fallback_font = _body
	for type in READ_SLOTS:
		for slot in READ_SLOTS[type]:
			var key := "%s/%s" % [type, slot]
			if _stock.get(key) != null:
				theme.set_font(slot, type, _stock[key])
			else:
				theme.clear_font(slot, type)
	_installed = false


static func _capture_stock(theme: Theme) -> void:
	for type in READ_SLOTS:
		for slot in READ_SLOTS[type]:
			var key := "%s/%s" % [type, slot]
			if _stock.has(key):
				continue
			var f: Font = theme.get_font(slot, type) if theme.has_font(slot, type) else null
			_stock[key] = f if (f != null and f != _display) else null


static func _apply_read_tier(theme: Theme) -> void:
	for type in READ_SLOTS:
		for slot in READ_SLOTS[type]:
			var key := "%s/%s" % [type, slot]
			match read_tier:
				READ_TIER_PIXEL:
					theme.set_font(slot, type, _display)
				_:
					theme.set_font(slot, type, _stock.get(key) if _stock.get(key) != null else _body)


static func _ensure_built() -> void:
	if _display != null:
		return
	_body = ThemeDB.fallback_font
	_display = _build(false)
	_outlined = _build(true)
	if _body != null:
		# Flat, so "the symbol fonts are on the default font's chain" stays true for everything that walks it.
		# The old face is NOT on it: Godot sizes every Label by its chain's tallest line box, and Open Sans's
		# (ascent 1.069 em) made a 1x pixel line 13-18 px instead of 12 (.804 slot 1). The symbol fonts were
		# fitted inside the pixel box instead (tools/fit_fallback_metrics.py), and the Latin the old face
		# supplied is drawn by the face itself (UiFontGlyphs.ACCENTS + the Latin-1 signs in GLYPHS).
		var chain: Array[Font] = []
		for fb in _body.fallbacks:
			chain.append(fb)
		# LAST, so every symbol still comes from Noto: Latin the table does not draw (É, ß, a model's other
		# scripts) instead of tofu, boxed inside the pixel box like the rest (main 25569).
		var latin = load(LATIN_FALLBACK)
		if latin is Font:
			chain.append(latin)
		else:
			push_warning("[UIFONT] %s did not load: Latin the face does not draw will be tofu" % LATIN_FALLBACK)
		_display.fallbacks = chain
		_outlined.fallbacks = chain


static func _build(rim: bool) -> FontFile:
	var table: Dictionary = glyph_table()
	var nom: int = nominal()
	var pad: int = 1 if rim else 0
	var cell := Vector2i(5 + pad * 2 + 2, ROWS + DESCENT_ROWS + pad * 2 + 2)
	var chars: Array = table.keys()
	var grid_rows: int = int(ceil(float(chars.size()) / float(ATLAS_COLS)))
	var img := Image.create(cell.x * ATLAS_COLS, cell.y * grid_rows, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var f := FontFile.new()
	# FIRST, before any glyph is drawn into it (setting it clears the font's cache). A window that changes size changes
	# the engine's global font oversampling, and the engine then CLEARS the size cache of every font that follows it. A
	# loaded font redraws itself from its file; this one has no file, so its glyphs and metrics were gone for the rest of
	# the run and every character fell through to the Latin fallback (struktured's 3440x1362 window, 2026-11-19).
	# A face with its own oversampling is left alone. 1.0 is also simply right: the drawing is whole pixels.
	f.oversampling = OWN_OVERSAMPLING
	f.font_name = FACE_NAME
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.generate_mipmaps = false
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.fixed_size = nom
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	var size := Vector2i(nom, 0)
	f.set_cache_ascent(0, nom, ASCENT)
	f.set_cache_descent(0, nom, DESCENT)
	f.set_cache_underline_position(0, nom, 1.0)
	f.set_cache_underline_thickness(0, nom, 1.0)
	f.set_cache_scale(0, nom, 1.0)
	var rects: Dictionary = {}
	for i in chars.size():
		var ch: String = chars[i]
		var rows: Array = table[ch]
		var w: int = str(rows[0]).length()
		var origin := Vector2i((i % ATLAS_COLS) * cell.x, (i / ATLAS_COLS) * cell.y)
		var ink := {}
		for y in rows.size():
			for x in w:
				if str(rows[y])[x] == "#":
					ink[origin + Vector2i(x + pad, y + pad)] = true
		if rim:
			var edge := {}
			for p in ink:
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var q: Vector2i = p + Vector2i(dx, dy)
						if not ink.has(q):
							edge[q] = true
			for p in edge.keys() + ink.keys():
				var s: Vector2i = p + Vector2i(1, 1)
				if not ink.has(s) and not edge.has(s):
					img.set_pixelv(s, PixelText.SHADOW)
			for p in edge:
				img.set_pixelv(p, PixelText.OUTLINE)
		for p in ink:
			img.set_pixelv(p, Color.WHITE)
		rects[ch] = Rect2(origin, Vector2(w + pad * 2 + pad, rows.size() + pad * 2 + pad))
	f.set_texture_image(0, size, 0, img)
	for ch in rects:
		var code: int = ch.unicode_at(0)
		var r: Rect2 = rects[ch]
		f.set_glyph_advance(0, nom, code, Vector2(str(table[ch][0]).length() + 1, 0))
		f.set_glyph_offset(0, size, code, Vector2(-pad, -ROWS - pad))
		f.set_glyph_size(0, size, code, r.size)
		f.set_glyph_uv_rect(0, size, code, r)
		f.set_glyph_texture_idx(0, size, code, 0)
	var space: int = " ".unicode_at(0)
	f.set_glyph_advance(0, nom, space, Vector2(SPACE_ADVANCE, 0))
	f.set_glyph_offset(0, size, space, Vector2.ZERO)
	f.set_glyph_size(0, size, space, Vector2.ZERO)
	f.set_glyph_uv_rect(0, size, space, Rect2())
	f.set_glyph_texture_idx(0, size, space, -1)
	return f
