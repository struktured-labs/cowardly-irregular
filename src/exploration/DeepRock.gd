class_name DeepRock
extends Node2D

## Solid rock that touches no open cell is drawn nearly black. The wall tile has a lit ledge on top, and filled a whole floor with them,
## so rock and corridor read alike (seen in cowir-player's cave run, 2026-12-26). Looks only: the tiles below still stop the player.

const TILE: int = 32
## Seen through the cave's own dark, which takes about two thirds of it.
const ROCK := Color(0.10, 0.09, 0.16)
## How far the dark bites into the wall beside it, one number per 4 px of edge, so the line is broken and not ruled.
const BITE := [2, 4, 6, 4, 2, 6, 4, 8]

var _cells: Dictionary = {}


## Rock with rock on all eight sides, and past the map's edge. A hidden way ("H") counts as rock: the dark must not point at it.
static func deep_cells(rows: Array, size: Vector2i) -> Dictionary:
	var out := {}
	for y in size.y:
		for x in size.x:
			if _letter(rows, x, y, size) != "M":
				continue
			var closed := true
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					closed = closed and _letter(rows, x + dx, y + dy, size) in ["M", "H"]
			if closed:
				out[Vector2i(x, y)] = true
	return out


static func _letter(rows: Array, x: int, y: int, size: Vector2i) -> String:
	if x < 0 or y < 0 or x >= size.x or y >= size.y or y >= rows.size() or x >= str(rows[y]).length():
		return "M"
	return str(rows[y])[x]


func rebuild(rows: Array, size: Vector2i) -> void:
	_cells = deep_cells(rows, size)
	queue_redraw()


func _draw() -> void:
	for c: Vector2i in _cells:
		var at := Vector2(c * TILE)
		draw_rect(Rect2(at, Vector2(TILE, TILE)), ROCK)
		for i in 8:
			var n: float = BITE[(i + c.x * 3 + c.y * 5) % 8]
			if not _cells.has(c + Vector2i.UP):
				draw_rect(Rect2(at + Vector2(i * 4, -n), Vector2(4, n)), ROCK)
			if not _cells.has(c + Vector2i.DOWN):
				draw_rect(Rect2(at + Vector2(i * 4, TILE), Vector2(4, n)), ROCK)
			if not _cells.has(c + Vector2i.LEFT):
				draw_rect(Rect2(at + Vector2(-n, i * 4), Vector2(n, 4)), ROCK)
			if not _cells.has(c + Vector2i.RIGHT):
				draw_rect(Rect2(at + Vector2(TILE, i * 4), Vector2(n, 4)), ROCK)
