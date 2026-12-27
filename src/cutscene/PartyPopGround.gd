extends RefCounted
class_name PartyPopGround

## Where a party pop may stand its puppets on the live map: on open floor the hero could walk straight to, never in a wall,
## on a stair, chest, sign, crystal, person or trap. With no room for the authored row they queue where there is room, closer if need be.

const FEET := Vector2(20, 12)  ## a figure's stance; the hero's own collider is a 6 px circle, which would let a shoulder into the stone
const STEP := 8.0
## [how far from the hero, how far apart], tried in order; a spacing above 0 replaces the authored one.
const TRIES := [[96.0, 0.0], [144.0, 0.0], [96.0, 16.0], [144.0, 12.0]]
const APART := 14.0
const BODY := Vector2(32, 32)  ## what a chest, sign or person covers; their collider is only how far you can reach them from
const ZONE := 64.0  ## a trigger box bigger than this both ways is a room, not a thing

var _space: PhysicsDirectSpaceState2D = null
var _center := Vector2.ZERO
var _taken: Array[Rect2] = []


func _init(stage: Node2D, player: Node2D) -> void:
	_center = player.global_position
	_space = player.get_world_2d().direct_space_state if player.is_inside_tree() else null
	if _space != null:
		_find_things()
	_find_traps(stage)


func _find_things() -> void:
	var around := RectangleShape2D.new()
	around.size = Vector2.ONE * 352.0
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = around
	q.transform = Transform2D(0.0, _center)
	q.collision_mask = InteractGeometry.LAYER_INTERACTABLE
	q.collide_with_areas = true
	q.collide_with_bodies = false
	for hit in _space.intersect_shape(q, 256):
		var area := hit["collider"] as Area2D
		if area == null:
			continue
		var node := area.shape_owner_get_owner(area.shape_find_owner(int(hit["shape"]))) as CollisionShape2D
		if node == null:
			continue
		var size := BODY
		if node.shape is RectangleShape2D:
			size = (node.shape as RectangleShape2D).size
			if minf(size.x, size.y) > ZONE:
				continue
		_taken.append(Rect2(node.global_position - size / 2.0, size))


## A cave lists its traps as cells in floor_traps, {floor: [{"cells": [[x, y], ...]}]}; they have no collider to find.
func _find_traps(stage: Node2D) -> void:
	if not ("floor_traps" in stage and "current_floor" in stage and "TILE_SIZE" in stage):
		return
	var tile := float(stage.TILE_SIZE)
	for spec in (stage.floor_traps as Dictionary).get(int(stage.current_floor), []):
		for cell in spec["cells"]:
			_taken.append(Rect2(stage.to_global(Vector2(float(cell[0]), float(cell[1])) * tile), Vector2(tile, tile)))


static func feet_at(pos: Vector2) -> Rect2:
	return Rect2(pos + InteractGeometry.PLAYER_COLLISION_OFFSET - FEET / 2.0, FEET)


func _hits_wall(at: Vector2, shape: Shape2D) -> bool:
	if _space == null:
		return false
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.transform = Transform2D(0.0, at + InteractGeometry.PLAYER_COLLISION_OFFSET)
	q.collision_mask = 1
	return not _space.intersect_shape(q, 1).is_empty()


func can_stand(pos: Vector2) -> bool:
	var feet := feet_at(pos)
	for thing in _taken:
		if thing.intersects(feet):
			return false
	var stance := RectangleShape2D.new()
	stance.size = FEET
	return not _hits_wall(pos, stance)


## A puppet walks in a straight line, so the line itself has to be floor.
func can_walk(from: Vector2, to: Vector2) -> bool:
	var body := CircleShape2D.new()
	body.radius = InteractGeometry.PLAYER_COLLISION_RADIUS - 1.0
	var steps := maxi(1, int(ceil(from.distance_to(to) / 4.0)))
	for i in range(1, steps + 1):
		if _hits_wall(from.lerp(to, float(i) / steps), body):
			return false
	return true


func _open(pos: Vector2) -> bool:
	return can_stand(pos) and can_walk(_center, pos)


## {"row": {job: where it stands}, "out": {speaker: where it steps to}}. The authored row when it all fits, else the nearest floor there is.
func place(jobs: Array, speakers: Array, spacing: float, out_px: float) -> Dictionary:
	var offsets := PartyPop.formation_offsets(jobs.size(), spacing)
	var row := {}
	var fits := true
	for i in jobs.size():
		row[jobs[i]] = _center + offsets[i]
		fits = fits and _open(row[jobs[i]])
	if not fits:
		var spots := _spots(jobs.size(), spacing)
		for i in jobs.size():
			row[jobs[i]] = spots[i]
	var out := {}
	for job in speakers:
		out[job] = _step_out(row, out, job, out_px)
	return {"row": row, "out": out}


## Straight down as far as there is floor and nobody in the way; in a corridor that is nowhere, and the speaker talks from its place.
func _step_out(row: Dictionary, out: Dictionary, job: Variant, out_px: float) -> Vector2:
	var from: Vector2 = row[job]
	var px := out_px
	while px >= STEP:
		var to := from + Vector2(0.0, px)
		var free := can_stand(to) and can_walk(from, to)
		for other in row:
			if other != job and (out.get(other, row[other]) as Vector2).distance_to(to) < APART:
				free = false
		if free:
			return to
		px -= STEP
	return from


## `count` places nearest the hero, left to right. Beside first, behind before in front; whoever is still without a place stands on the hero's own.
func _spots(count: int, spacing: float) -> Array[Vector2]:
	var best: Array[Vector2] = []
	for attempt in TRIES:
		var gap: float = spacing if float(attempt[1]) <= 0.0 else minf(spacing, float(attempt[1]))
		var found := _pick(count, float(attempt[0]), gap)
		if found.size() > best.size():
			best = found
		if best.size() >= count:
			break
	while best.size() < count:
		best.append(_center)
	best.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	return best


func _pick(count: int, reach: float, gap: float) -> Array[Vector2]:
	var near: Array = []
	var n := int(reach / STEP)
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var off := Vector2(x, y) * STEP
			if off.length() <= reach:
				near.append([off.length() + absf(off.y) * (0.5 if off.y < 0.0 else 1.0), off])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Vector2] = []
	for entry in near:
		var spot: Vector2 = _center + (entry[1] as Vector2)
		var clear := true
		for other in out:
			clear = clear and other.distance_to(spot) >= gap
		if clear and _open(spot):
			out.append(spot)
			if out.size() == count:
				break
	return out
