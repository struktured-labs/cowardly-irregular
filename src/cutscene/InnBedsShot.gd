extends Control
class_name InnBedsShot

## The inn night's optional first shot (struktured 2026-11-30, t339u: "mildly curious about the heroes tucked"): the
## guest room, five beds in a row, and the CURRENT party asleep in them, each member's own battle sprite head on a
## pillow with the quilt tucked up to the chin and a little Z drifting up. The room is a painted STAND-IN plate
## (tools/gen_inn_beds_plate.py, one palette with the street plates); the heads are the party's real sprites, cut from
## frame 0 of their idle sheet, never repainted. InnRestSequence.SHOW_PARTY_BEDS turns the whole beat off in one line.

const ROOM := "res://assets/inn_night/inn_beds_room.png"
const PLATE := Vector2(640, 360)
const PLATE_ROWS := 360
## Pillow anchors on the room plate, measured from it: x = the pillow's centre, y = the quilt's turned-down edge the
## chin tucks under. Left to right, one bed per party slot (the party is at most five).
const PILLOWS: Array[Vector2i] = [Vector2i(70, 175), Vector2i(181, 175), Vector2i(320, 175), Vector2i(437, 175),
	Vector2i(559, 175)]
## How far below the quilt's edge a head's crop runs before the quilt is laid back over it (the tuck).
const TUCK := 6
## The head in frame 0 of each starter's idle sheet (256-px cells), measured by eye, running TUCK px past the eyes so
## the quilt covers the mouth and chin, not the face; any other job falls back to the top of its figure.
const HEAD_RECTS := {
	"fighter": Rect2i(98, 62, 36, 40),
	"cleric": Rect2i(96, 78, 42, 46),
	"mage": Rect2i(100, 56, 50, 62),
	"rogue": Rect2i(98, 80, 34, 36),
	"bard": Rect2i(96, 77, 44, 39),
}
const Z_INK := Color(0.92, 0.94, 1.0)
const Z_EDGE := Color(0.05, 0.03, 0.09)
const Z_GLYPH := ["#####", "...#.", "..#..", ".#...", "#####"]
const Z_SMALL := ["###", ".#.", "###"]

var clock := 0.0
var _room: Texture2D = null
## One entry per bed: the head texture, or null for an empty bed.
var _heads: Array = []


static func has_room() -> bool:
	return ResourceLoader.exists(ROOM)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if has_room():
		_room = load(ROOM)


## The jobs asleep tonight, in party order; "" leaves that bed empty (someone who did not wake).
func set_sleepers(job_ids: Array) -> void:
	_heads.clear()
	for i in mini(job_ids.size(), PILLOWS.size()):
		_heads.append(head_texture(str(job_ids[i])))
	queue_redraw()


func sleeper_count() -> int:
	var n := 0
	for h in _heads:
		n += 1 if h != null else 0
	return n


func set_clock(seconds: float) -> void:
	clock = seconds
	queue_redraw()


## A job's sleeping head: frame 0 of its idle sheet, cut to the head. null when the job has no sheet.
static func head_texture(job_id: String) -> Texture2D:
	if job_id == "":
		return null
	var path := "res://assets/sprites/jobs/%s/idle.png" % job_id
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path)
	var img: Image = sheet.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	var cell := img.get_height()
	var frame := img.get_region(Rect2i(0, 0, cell, cell))
	var r: Rect2i
	if HEAD_RECTS.has(job_id):
		r = HEAD_RECTS[job_id]
	else:
		var bb := frame.get_used_rect()
		var w := maxi(8, int(bb.size.x * 0.5))
		r = Rect2i(bb.position.x + (bb.size.x - w) / 2, bb.position.y, w, maxi(8, int(bb.size.y * 0.3)))
	return ImageTexture.create_from_image(frame.get_region(r))


func plate_px() -> float:
	return maxf(1.0, roundf(size.y / float(PLATE_ROWS)))


func _draw() -> void:
	if _room == null:
		return
	var px := plate_px()
	var origin := ((size - PLATE * px) / 2.0).round()
	draw_texture_rect(_room, Rect2(origin, PLATE * px), false)
	for i in _heads.size():
		var head: Texture2D = _heads[i]
		if head == null:
			continue
		var anchor: Vector2i = PILLOWS[i]
		var hs: Vector2 = head.get_size()
		var top_left := Vector2(anchor.x - floori(hs.x / 2.0), anchor.y + TUCK - hs.y)
		draw_texture_rect(head, Rect2(origin + top_left * px, hs * px), false)
		## The tuck: the quilt's own pixels laid back over the chin, from its edge down past the crop.
		var lip := Rect2(Vector2(top_left.x - 2, anchor.y), Vector2(hs.x + 4, TUCK + 2))
		draw_texture_rect_region(_room, Rect2(origin + lip.position * px, lip.size * px), lip)
		_draw_z(origin, px, Vector2(top_left.x + hs.x - 2, top_left.y + 4), i)


## A Z drifting up and right from a sleeper with a smaller one trailing it, each sleeper on its own beat.
func _draw_z(origin: Vector2, px: float, from: Vector2, i: int) -> void:
	var t := fposmod(clock * 0.8 + float(i) * 0.37, 1.0)
	_glyph(origin, px, (from + Vector2(t * 8.0, -t * 16.0)).round(), Z_GLYPH, sin(t * PI))
	var t2 := fposmod(t + 0.5, 1.0)
	_glyph(origin, px, (from + Vector2(-3.0 + t2 * 6.0, 2.0 - t2 * 12.0)).round(), Z_SMALL, sin(t2 * PI) * 0.8)


func _glyph(origin: Vector2, px: float, at: Vector2, rows: Array, a: float) -> void:
	for pass_i in 2:
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				if row[x] != "#":
					continue
				if pass_i == 0:
					for o in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
						draw_rect(Rect2(origin + (at + Vector2(x, y) + o) * px, Vector2(px, px)), Color(Z_EDGE, a))
				else:
					draw_rect(Rect2(origin + (at + Vector2(x, y)) * px, Vector2(px, px)), Color(Z_INK, a))
