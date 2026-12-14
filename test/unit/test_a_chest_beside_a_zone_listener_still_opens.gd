extends GutTest

## 🐛 STANDING IN OR BESIDE THE WHISPERING CAVE FLOOR 5 CHEST AND PRESSING CONFIRM EXAMINED THE TALLY WALL.
##
## (struktured, 2026-12-05: "when I stand inside or next to the chest it examines the wall edges instead,
## and I'm like three character lengths from the wall".)
##
## CAUSE: zone-listener classes (TallyWall, QuestExaminePoint, BulletinBoard, SavePoint, ...) read ui_accept
## in `_input` and mark it handled. That runs BEFORE OverworldPlayer's `_unhandled_input` emits
## `interaction_requested`, so OverworldController's nearest-anchor arbitration never saw the press. The
## TallyWall grab circle is 96px (3 tiles, stretched 1.67x vertically) and the wall is parked 3 tiles from
## `cave_f5`'s chest — the whole chest neighbourhood sat inside the wall's circle and the wall ate every press.
##
## FIX: `InteractGeometry.press_yields_to_nearer` — a zone listener gives the press up when the press probe
## would land on something with `interact()` that is strictly nearer the player than the zone itself.

const CAVE := "res://src/maps/dungeons/WhisperingCave.gd"
const TILE := 32.0
const FACINGS := {"down": 0, "up": 1, "left": 2, "right": 3}

var _vp: SubViewport = null


class StubPlayer extends Node2D:
	var current_direction = 0
	func set_can_move(_b: bool) -> void:
		pass


class Contender extends Area2D:
	func _init() -> void:
		collision_layer = 4
		collision_mask = 2
		var c := CollisionShape2D.new()
		var s := CircleShape2D.new()
		s.radius = 40.0
		c.shape = s
		add_child(c)
	func interact(_p: Node2D) -> void:
		pass


func _build_cave(floor_n: int) -> Node2D:
	_vp = SubViewport.new()
	_vp.size = Vector2i(64, 64)
	_vp.world_2d = World2D.new()
	add_child_autofree(_vp)
	var d = load(CAVE).new()
	d.current_floor = floor_n
	_vp.add_child(d)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return d


func _find(root: Node, pred: Callable) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if pred.call(n):
			out.append(n)
	return out


## The cave builds its REAL player (group "player"); borrow it rather than add a second one, because the
## zone listeners ask the group for "the" player. A bare viewport (no cave) gets a stub.
func _player_in(vp: Node, pos: Vector2, facing: int) -> Node2D:
	for n in get_tree().get_nodes_in_group("player"):
		if n is Node2D and n.is_inside_tree() and vp.is_ancestor_of(n) and not (n is StubPlayer):
			(n as Node2D).global_position = pos
			n.current_direction = facing
			return n
	var p := StubPlayer.new()
	p.add_to_group("player")
	p.current_direction = facing
	vp.add_child(p)
	p.global_position = pos
	return p


func _drop(p: Node) -> void:
	if not (p is StubPlayer):
		return
	p.remove_from_group("player")
	p.queue_free()


func _wall_and_chest(cave: Node2D) -> Dictionary:
	var walls := _find(cave, func(n): return n is TallyWall)
	var chests := _find(cave, func(n): return n is TreasureChest and n.chest_id == "cave_f5")
	assert_eq(walls.size(), 1, "floor 5 has the tally wall")
	assert_eq(chests.size(), 1, "floor 5 has the cave_f5 chest")
	return {"wall": walls[0], "chest": chests[0]}


func test_standing_in_or_beside_the_f5_chest_the_wall_yields() -> void:
	var cave: Node2D = await _build_cave(5)
	var wc := _wall_and_chest(cave)
	var wall: TallyWall = wc["wall"]
	var chest: TreasureChest = wc["chest"]
	var cells: Array = [Vector2.ZERO, Vector2(TILE, 0), Vector2(-TILE, 0), Vector2(0, TILE), Vector2(0, -TILE)]
	var kept: Array = []
	var checked := 0
	for off in cells:
		var feet: Vector2 = chest.global_position + off
		for f in FACINGS:
			var p := _player_in(_vp, feet, FACINGS[f])
			await get_tree().physics_frame
			## The cave's real player is a CharacterBody2D: a cell inside solid rock is depenetrated to
			## wherever it can stand, so judge the position it ACTUALLY holds, and only where the chest is in grab range.
			if InteractGeometry.feet(p).distance_to(chest.global_position) > InteractGeometry.CHEST_GRAB_RADIUS_FLAT:
				_drop(p)
				continue
			checked += 1
			if not InteractGeometry.press_yields_to_nearer(wall, p):
				kept.append("%s facing %s" % [off, f])
			_drop(p)
	assert_gt(checked, 12, "most of the chest's neighbourhood is standable")
	assert_eq(kept, [], "the wall kept a press the chest should have won: %s" % [kept])


func test_the_wall_still_answers_when_it_is_the_nearest_thing() -> void:
	var cave: Node2D = await _build_cave(5)
	var wc := _wall_and_chest(cave)
	var wall: TallyWall = wc["wall"]
	## #427: a press goes to what you FACE, so each side faces the wall (up, down, left, right).
	var faces := {Vector2(0, TILE): 1, Vector2(0, -TILE): 0, Vector2(TILE, 0): 2, Vector2(-TILE, 0): 3}
	for off in faces:
		var p := _player_in(_vp, wall.global_position + off, faces[off])
		await get_tree().physics_frame
		assert_false(InteractGeometry.press_yields_to_nearer(wall, p), "wall must answer a press made at its own foot (%s)" % off)
		_drop(p)


func test_a_confirm_beside_the_chest_is_left_unhandled_for_the_chest() -> void:
	var cave: Node2D = await _build_cave(5)
	var wc := _wall_and_chest(cave)
	var wall: TallyWall = wc["wall"]
	var chest: TreasureChest = wc["chest"]
	var p := _player_in(_vp, chest.global_position + Vector2(TILE, 0), 2)
	await get_tree().physics_frame
	wall._player_in_zone = true  # the 96px circle covers this cell; pinned rather than left to physics timing
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	wall._input(ev)
	assert_false(_vp.is_input_handled(), "TallyWall ate a press made beside the chest — the chest never hears it")
	assert_false(wall._busy, "TallyWall started examining while the player stood beside the chest")
	_drop(p)


func test_contenders_never_both_yield() -> void:
	## Strictly-nearer is asymmetric: of two overlapping contenders that both have interact(), exactly one yields.
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var a := Contender.new()
	var b := Contender.new()
	vp.add_child(a)
	vp.add_child(b)
	a.position = Vector2(0, 0)
	b.position = Vector2(30, 0)
	var p := _player_in(vp, Vector2(6, 0), 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ay := InteractGeometry.press_yields_to_nearer(a, p)
	var by := InteractGeometry.press_yields_to_nearer(b, p)
	assert_true(by and not ay, "the nearer contender (a) answers; the farther (b) yields (a=%s b=%s)" % [ay, by])
