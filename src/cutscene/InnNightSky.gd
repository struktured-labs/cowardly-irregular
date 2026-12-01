extends Control
class_name InnNightSky

## The night an inn rest shows (struktured 2026-11-12: the moon and three Z's were "really lame"): a pixel sky drawn on a
## chunky grid. A crescent moon crosses it, stars twinkle, a cloud drifts, the inn's last window goes dark, and dawn
## climbs the sky as the night ends. Everything is drawn on whole cells from one `progress` (0 = dusk, 1 = morning), so
## the same picture comes out at any frame rate and a skip can jump straight to dawn.
## struktured 2026-11-30 ("its the right idea but gpt2image needs a pass on it"): the same night, now over PAINTED plates
## (tools/gen_inn_night_plates.py, STAND-IN, not the artist's): the Sleepy Slime Inn and its street under the stars, the
## same view with its last window out, and the same view at dawn, all 640x360 on one palette and drawn nearest-neighbour,
## so a plate pixel is a whole number of screen pixels. The moon crosses in front of the sky and behind nothing (its arc
## stays above the roofline), the plate's own stars glint, and dawn is the dawn plate faded up. Without the plates (a
## stripped export) the night falls back to the blocks it was drawn from before.

const NIGHT_TOP := Color(0.03, 0.04, 0.12)
const NIGHT_LOW := Color(0.08, 0.10, 0.26)
const DAWN_TOP := Color(0.36, 0.48, 0.74)
const DAWN_LOW := Color(0.98, 0.72, 0.52)
const MOON := Color(0.96, 0.95, 0.82)
const STAR := Color(0.92, 0.94, 1.0)
const CLOUD := Color(0.20, 0.23, 0.42)
const ROOF := Color(0.02, 0.02, 0.05)
const WINDOW := Color(1.0, 0.82, 0.42)
const MOON_SHADE := Color(0.70, 0.72, 0.80)
const MOON_GLOW := Color(0.80, 0.86, 1.0, 0.10)
const NIGHT_PLATE := "res://assets/inn_night/inn_night_sky.png"
const NIGHT_DARK_PLATE := "res://assets/inn_night/inn_night_sky_dark.png"
const DAWN_PLATE := "res://assets/inn_night/inn_dawn_sky.png"
## The plates' pixel grid; a plate pixel is size.y / PLATE_ROWS screen pixels, two at 720p.
const PLATE_ROWS := 360
## How many of the plate's brightest stars glint, and how long the last window takes to go out (in progress).
const GLINTS := 28
const WINDOW_FADE := 0.04
const BANDS := 10
const STARS := 70
## When dawn starts to climb, and when the moon has set.
## The ditty's last note lands at 4.75 of its 5.7 s (cowir-music 24210): dawn is well up by then.
const DAWN_AT := 0.72
const MOON_SET := 0.82
const WINDOW_OUT := 0.16

var progress := 0.0
## When the last window goes out; InnRestSequence moves it later when the beds shot covers the start of the night.
var window_out := WINDOW_OUT
## Seconds since the night began, for the twinkle only; the picture itself is a function of `progress`.
var clock := 0.0
var _stars: Array[Vector3i] = []
var _night_tex: Texture2D = null
var _dark_tex: Texture2D = null
var _dawn_tex: Texture2D = null
## Plate pixels (x, y) of the stars that glint, and each one's beat.
var _glints: Array[Vector3i] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in STARS:
		_stars.append(Vector3i(rng.randi_range(0, 399), rng.randi_range(0, 150), rng.randi_range(0, 6)))
	if ResourceLoader.exists(NIGHT_PLATE) and ResourceLoader.exists(NIGHT_DARK_PLATE) and ResourceLoader.exists(DAWN_PLATE):
		_night_tex = load(NIGHT_PLATE)
		_dark_tex = load(NIGHT_DARK_PLATE)
		_dawn_tex = load(DAWN_PLATE)
		_find_glints(rng)


## True when the night is painted (the three plates loaded), false on the block fallback.
func has_plates() -> bool:
	return _night_tex != null and _dark_tex != null and _dawn_tex != null


## The plate's brightest sky pixels, so a glint lands on a star the painting already has.
func _find_glints(rng: RandomNumberGenerator) -> void:
	var img: Image = _night_tex.get_image()
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	var found: Array[Vector3i] = []
	var rows := int(img.get_height() * 0.6)
	for y in range(2, rows, 1):
		for x in range(2, img.get_width() - 2):
			if img.get_pixel(x, y).get_luminance() > 0.80:
				found.append(Vector3i(x, y, 0))
	for i in mini(GLINTS, found.size()):
		var pick: Vector3i = found[rng.randi_range(0, found.size() - 1)]
		_glints.append(Vector3i(pick.x, pick.y, rng.randi_range(0, 9)))


## One plate pixel in screen px, a whole number of them.
func plate_px() -> float:
	return maxf(1.0, roundf(size.y / float(PLATE_ROWS)))


func set_night(p: float, seconds: float) -> void:
	progress = clampf(p, 0.0, 1.0)
	clock = seconds
	queue_redraw()


## One sky pixel in screen px: the screen is about 180 cells tall, whatever its size.
func cell() -> float:
	return maxf(2.0, roundf(size.y / 180.0))


## How far dawn has come, 0 at night and 1 at morning.
func dawn() -> float:
	return clampf((progress - DAWN_AT) / (1.0 - DAWN_AT), 0.0, 1.0)


## The moon's centre in CELLS: a low arc from the left edge to the right, setting by MOON_SET.
func moon_cell() -> Vector2i:
	var t: float = clampf(progress / MOON_SET, 0.0, 1.0)
	var cols: float = size.x / cell()
	var rows: float = size.y / cell()
	return Vector2i(roundi(lerpf(cols * 0.12, cols * 0.88, t)), roundi(rows * 0.62 - sin(t * PI) * rows * 0.42))


func _block(cx: int, cy: int, w: int, h: int, colour: Color) -> void:
	var c := cell()
	draw_rect(Rect2(float(cx) * c, float(cy) * c, float(w) * c, float(h) * c), colour)


func _draw() -> void:
	if has_plates():
		_draw_painted()
	else:
		_draw_blocks()


## The painted night: the plate (its window going out early), the moon, the glints, and the dawn plate faded up.
func _draw_painted() -> void:
	var px := plate_px()
	var plate_size := Vector2(640.0, 360.0) * px
	var origin := ((size - plate_size) / 2.0).round()
	var rect := Rect2(origin, plate_size)
	var d := dawn()
	var out: float = clampf((progress - window_out) / WINDOW_FADE, 0.0, 1.0)
	draw_texture_rect(_night_tex, rect, false)
	if out > 0.0:
		draw_texture_rect(_dark_tex, rect, false, Color(1, 1, 1, out))
	if d > 0.0:
		draw_texture_rect(_dawn_tex, rect, false, Color(1, 1, 1, d))
	## Glints: a plate star flares into a small cross on its own beat, and they go as the sky lightens.
	var star_a: float = clampf(1.0 - d * 1.6, 0.0, 1.0)
	if star_a > 0.0:
		var beat := int(clock * 4.0)
		for g in _glints:
			var phase := (beat + g.z) % 10
			if phase > 1:
				continue
			var at := origin + Vector2(g.x, g.y) * px
			var col := Color(STAR.r, STAR.g, STAR.b, star_a * (1.0 if phase == 0 else 0.55))
			draw_rect(Rect2(at - Vector2(px, 0), Vector2(px * 3, px)), col)
			draw_rect(Rect2(at - Vector2(0, px), Vector2(px, px * 3)), col)
	_draw_moon(origin, px)


## A shaded crescent on the plate's grid with a soft dithered halo; it sinks out over the last stretch before MOON_SET.
func _draw_moon(origin: Vector2, px: float) -> void:
	var a: float = clampf((MOON_SET - progress) / 0.06, 0.0, 1.0)
	if a <= 0.0:
		return
	var c := cell()
	var m: Vector2 = Vector2(moon_cell()) * c
	var centre := ((m - origin) / px).round()
	var r := 15
	for y in range(-r - 5, r + 6):
		for x in range(-r - 5, r + 6):
			var dd := x * x + y * y
			var at := origin + (centre + Vector2(x, y)) * px
			if dd <= r * r:
				var bite := (x - 7) * (x - 7) + (y + 3) * (y + 3)
				if bite <= (r - 1) * (r - 1):
					continue
				var rim := bite <= (r + 1) * (r + 1) or dd >= (r - 1) * (r - 1)
				var col: Color = MOON_SHADE if rim else MOON
				draw_rect(Rect2(at, Vector2(px, px)), Color(col.r, col.g, col.b, a))
			elif dd <= (r + 5) * (r + 5) and (x + y) % 2 == 0:
				draw_rect(Rect2(at, Vector2(px, px)), Color(MOON_GLOW.r, MOON_GLOW.g, MOON_GLOW.b, MOON_GLOW.a * a))


## The block night (2026-11-12), kept for a build without the plates.
func _draw_blocks() -> void:
	var c := cell()
	var cols := int(ceil(size.x / c))
	var rows := int(ceil(size.y / c))
	var d := dawn()
	var band_h := int(ceil(float(rows) / float(BANDS)))
	for b in BANDS:
		var t := float(b) / float(BANDS - 1)
		_block(0, b * band_h, cols, band_h, NIGHT_TOP.lerp(NIGHT_LOW, t).lerp(DAWN_TOP.lerp(DAWN_LOW, t), d))
	## Stars thin out as dawn comes, a few at a time, and each one blinks on its own beat.
	for i in _stars.size():
		var s: Vector3i = _stars[i]
		if float(i) / float(_stars.size()) < d * 1.4 or (int(clock * 3.0) + s.z) % 7 == 0:
			continue
		_block(s.x * cols / 400, s.y * rows / 180, 1, 1, STAR)
	if progress < MOON_SET:
		var m := moon_cell()
		for y in range(-6, 7):
			for x in range(-6, 7):
				if x * x + y * y <= 36 and (x - 3) * (x - 3) + (y + 1) * (y + 1) > 30:
					_block(m.x + x, m.y + y, 1, 1, MOON)
	## One cloud, drifting right across the whole night.
	var cloud_x := roundi(lerpf(-40.0, float(cols) + 10.0, progress))
	var cloud_y := roundi(float(rows) * 0.30)
	var cloud_colour: Color = CLOUD.lerp(Color(0.95, 0.78, 0.72), d)
	_block(cloud_x, cloud_y, 34, 5, cloud_colour)
	_block(cloud_x + 6, cloud_y - 3, 16, 4, cloud_colour)
	_block(cloud_x + 18, cloud_y - 2, 10, 3, cloud_colour)
	## The inn's roofline along the bottom, its last lit window going dark early in the night.
	var ground := rows - 22
	_block(0, ground + 10, cols, 12, ROOF)
	var roof_x := int(cols * 0.58)
	for step in 12:
		_block(roof_x + step, ground + 10 - step, 60 - step * 2, 1, ROOF)
	_block(roof_x + 44, ground - 8, 6, 9, ROOF)
	if progress < window_out:
		_block(roof_x + 20, ground + 3, 4, 5, WINDOW)
	elif d > 0.6:
		_block(roof_x + 20, ground + 3, 4, 5, WINDOW.lerp(Color.WHITE, 0.3))
