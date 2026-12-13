extends Control
class_name PixelExpMeter

## The post-victory EXP gauge as a 16-bit JRPG meter (struktured 2026-11-29: "want to look more 8/16bit
## for starters, larger ... a fun satisfying meter that animates"). Chunky segmented cells in a black
## pixel frame with a bronze rim, each cell carrying a highlight row and a shadow row. Drawn with
## axis-aligned rects snapped to PX, so it stays crisp (nearest-neighbour) at every size.
##
## `ratio` is the fill of the CURRENT level, 0..1. The overlay animates it; the meter only draws.
## `flash` whitens the gauge for the level-up beat, `head_glint` lights the leading edge while it fills.

const CELLS := 20
## One art pixel, in screen pixels. The card text is the 5x7 Cowir Pixel face at 2x, so the gauge matches it.
const PX := 2.0
const FRAME := Color(0.0, 0.0, 0.0)
const RIM := Color(0.62, 0.48, 0.18)
const WELL := Color(0.06, 0.05, 0.12)
const EMPTY := Color(0.18, 0.16, 0.32)
const EMPTY_SHADE := Color(0.11, 0.1, 0.21)
## Green while there is a way to go, warming to gold as the level gets close.
const FILL_LO := Color(0.24, 0.8, 0.42)
const FILL_HI := Color(1.0, 0.84, 0.24)
const GLINT := Color(1.0, 1.0, 0.92)

var ratio: float = 0.0:
	set(v):
		ratio = clampf(v, 0.0, 1.0)
		queue_redraw()
var flash: float = 0.0:
	set(v):
		flash = clampf(v, 0.0, 1.0)
		queue_redraw()
var head_glint: bool = false:
	set(v):
		head_glint = v
		queue_redraw()
## A KO's bar (Posthumous Credit) still fills, in muted colours.
var dimmed: bool = false:
	set(v):
		dimmed = v
		queue_redraw()


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The colour of the cell at `t` (0 = first cell, 1 = last): green until past half, then towards gold.
static func cell_color(t: float) -> Color:
	return FILL_LO.lerp(FILL_HI, clampf((t - 0.5) / 0.5, 0.0, 1.0))


static func _snap(v: float) -> float:
	return floorf(v / PX) * PX


## Cell geometry for a gauge `w` wide: [x of the first cell, the pitch from one cell to the next, the
## run the cells cover]. The pitch is not snapped, the cell edges are (rounded to whole pixels), so the
## cells always fill the well edge to edge and differ by at most a pixel. Pure, for tests.
static func layout(w: float, inset: float = 3.0 * PX) -> Array:
	var x0: float = inset
	var run: float = maxf(float(CELLS) * 2.0, floorf(w) - 2.0 * inset)
	return [x0, (run + PX) / float(CELLS), run]


## The frame's thickness for a gauge `h` tall: outline + rim + well (3 art px), or outline + rim only
## for the thin compact gauge, which would otherwise have no room left for its cells.
static func inset_for(h: float) -> float:
	return 3.0 * PX if h >= 16.0 else 2.0 * PX


## [left, width] of cell `i` in a gauge laid out by layout().
static func cell_span(geo: Array, i: int) -> Vector2:
	var a: float = roundf(float(geo[0]) + float(i) * float(geo[1]))
	var b: float = roundf(float(geo[0]) + float(i + 1) * float(geo[1])) - PX
	return Vector2(a, maxf(1.0, b - a))


## How many cells read as full at `r` (a partly filled cell counts once it is half drawn).
static func lit_cells(r: float) -> int:
	return int(floorf(clampf(r, 0.0, 1.0) * float(CELLS) + 0.5))


func _draw() -> void:
	var w: float = _snap(size.x)
	var h: float = _snap(size.y)
	var inset := inset_for(h)
	if w < PX * 12.0 or h < 2.0 * inset + PX:
		return
	draw_rect(Rect2(0, 0, w, h), FRAME)
	draw_rect(Rect2(PX, PX, w - 2.0 * PX, h - 2.0 * PX), RIM)
	if inset > 2.0 * PX:
		draw_rect(Rect2(2.0 * PX, 2.0 * PX, w - 4.0 * PX, h - 4.0 * PX), WELL)
	var geo := layout(w, inset)
	var x0: float = geo[0]
	var run: float = geo[2]
	var y0: float = inset
	var ch: float = h - 2.0 * inset
	var shaded: bool = ch >= 4.0 * PX
	var filled: float = ratio * run
	for i in range(CELLS):
		var span := cell_span(geo, i)
		var cx: float = span.x
		var cw: float = span.y
		draw_rect(Rect2(cx, y0, cw, ch), EMPTY)
		if shaded:
			draw_rect(Rect2(cx, y0 + ch - PX, cw, PX), EMPTY_SHADE)
		var covered: float = cw if ratio >= 1.0 else _snap(clampf(x0 + filled - cx, 0.0, cw))
		if covered <= 0.0:
			continue
		var c: Color = cell_color((float(i) + 0.5) / float(CELLS))
		if dimmed:
			c = c.lerp(Color(0.45, 0.42, 0.5), 0.6)
		draw_rect(Rect2(cx, y0, covered, ch), c)
		draw_rect(Rect2(cx, y0, covered, PX), c.lightened(0.5))
		if shaded:
			draw_rect(Rect2(cx, y0 + ch - PX, covered, PX), c.darkened(0.4))
	if head_glint and ratio > 0.0 and ratio < 1.0:
		var lead: float = _snap(x0 + filled)
		draw_rect(Rect2(maxf(x0, lead - PX), y0, PX, ch), GLINT)
	if flash > 0.0:
		draw_rect(Rect2(PX, PX, w - 2.0 * PX, h - 2.0 * PX), Color(1.0, 0.97, 0.75, 0.85 * flash))
