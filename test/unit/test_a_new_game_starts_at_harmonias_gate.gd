extends GutTest

## A New Game used to start at (80, 50), 108 steps from Harmonia on the edge of a level 4 forest, before any story.
## It now starts on the road outside the village, in the monster-free box. Every other arrival keeps "default".

const OverworldSceneScript := preload("res://src/exploration/OverworldScene.gd")
const GameLoopScript := preload("res://src/GameLoop.gd")
const SpawnerScript := preload("res://src/exploration/MonsterSpawner.gd")
const PlayerScript := preload("res://src/exploration/OverworldPlayer.gd")

const RoamerScript := preload("res://src/exploration/RoamingMonster.gd")

const T := 32

var _scene: Node2D = null
var _saved_party: Array = []


class QuietLoop extends GameLoopScript:
	func _ready() -> void:
		pass


func before_each() -> void:
	_saved_party = GameState.player_party.duplicate(true)
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	_scene = OverworldSceneScript.new()
	vp.add_child(_scene)
	await get_tree().physics_frame
	await get_tree().physics_frame


func after_each() -> void:
	GameState.player_party.clear()
	for m in _saved_party:
		GameState.player_party.append(m)


func _start() -> Vector2:
	return _scene.spawn_points.get("new_game", Vector2.ZERO)


func _tile(p: Vector2) -> Vector2i:
	return Vector2i(int(p.x / T), int(p.y / T))


## The door's trigger box in world space, read from the built collision shape.
func _gate_rect() -> Rect2:
	var door: Node2D = _scene.transitions.get_node_or_null("VillageEntrance")
	if door == null:
		return Rect2()
	for c in door.get_children():
		if c is CollisionShape2D:
			var size: Vector2 = (c.shape as RectangleShape2D).size
			return Rect2(c.global_position - size / 2.0, size)
	return Rect2()


## The solid tiles the player really meets: the displaced collider clone.
func _blocked_at(p: Vector2) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = p
	q.collide_with_areas = false
	for hit in _scene.get_world_2d().direct_space_state.intersect_point(q, 16):
		if hit.collider is TileMapLayer or hit.collider is StaticBody2D:
			return true
	return false


func test_the_start_is_on_the_road_in_the_safe_box() -> void:
	var at := _start()
	assert_ne(at, Vector2.ZERO, "the overworld must register the new_game spawn")
	var t := _tile(at)
	assert_eq(_scene.biome_char_at(t.x, t.y), ".", "a New Game starts on the road, not at %s" % str(t))
	assert_true(_scene.monster_spawner._in_safe_zone(at), "no monster may appear on the starting tile %s" % str(t))
	assert_false(_blocked_at(at), "the starting tile must be clear of the colliders the player hits")


func test_the_start_is_outside_the_door_and_the_walk_to_it_is_clear() -> void:
	var gate := _gate_rect()
	assert_gt(gate.size.x, 0.0, "the Harmonia door box must be found")
	var at := _start()
	assert_false(gate.grow(14.0).has_point(at), "starting inside the door would turn a stray Confirm into an entry")
	var steps := 0
	while not gate.has_point(at) and steps < 12 * T:
		at.x -= 4.0
		steps += 4
		assert_false(_blocked_at(at), "the walk west to the gate is blocked at %s" % str(_tile(at)))
		assert_true(_scene.monster_spawner._in_safe_zone(at), "the walk to the gate leaves the safe box at %s" % str(_tile(at)))
	assert_true(gate.has_point(at), "walking west along the road must reach Harmonia's door")


func test_the_collider_probe_can_see_a_wall() -> void:
	var solid := 0
	for y in range(40, 70):
		for x in range(0, 40):
			if _blocked_at(Vector2(x * T + 16, y * T + 16)):
				solid += 1
	assert_gt(solid, 0, "control: the sea south of Harmonia must read as blocked, or the clear walk proves nothing")


func test_the_first_road_outside_the_box_is_slime_country() -> void:
	var queue: Array[Vector2i] = [_tile(_start())]
	var seen := {queue[0]: true}
	var exits: Array[Vector2i] = []
	while not queue.is_empty():
		var t: Vector2i = queue.pop_front()
		if not _scene.monster_spawner._in_safe_zone(Vector2(t * T) + Vector2(16, 16)):
			exits.append(t)
			continue
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = t + d
			if not seen.has(n) and _scene.biome_char_at(n.x, n.y) == ".":
				seen[n] = true
				queue.append(n)
	assert_gt(exits.size(), 0, "the road from the start must lead out of the safe box")
	var pools: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_pools.json"))
	for t in exits:
		var pool_id: String = _scene._pool_id_map()[_scene._get_zone_for_tile(t.x, t.y)]
		assert_true(pools.get(pool_id, []).has("slime"), "the road leaves the box at %s into %s, which has no slimes" % [str(t), pool_id])


func test_a_new_game_arrives_facing_the_village() -> void:
	_scene.player.current_direction = PlayerScript.Direction.DOWN
	_scene.spawn_player_at("new_game")
	assert_eq(_scene.player.position, _start(), "the new_game spawn must place the player")
	assert_eq(_scene.player.current_direction, PlayerScript.Direction.LEFT, "Harmonia is to the west")
	_scene.player.current_direction = PlayerScript.Direction.DOWN
	_scene.spawn_player_at("village_entrance")
	assert_eq(_scene.player.current_direction, PlayerScript.Direction.DOWN, "other arrivals keep their own facing")


func test_other_arrivals_keep_the_old_default() -> void:
	assert_eq(_scene.spawn_points["default"], Vector2(80 * T + 16, 50 * T + 16), "loaded saves without a position must not move")


func test_a_save_loaded_after_a_new_game_drops_the_new_game_spot() -> void:
	var gl: QuietLoop = autofree(QuietLoop.new())
	GameState.player_party.clear()
	gl._spawn_point = "new_game"
	gl._restore_party_from_save_data()
	assert_eq(gl._spawn_point, "default", "a loaded save must fall back to the old spot, not the New Game one")
	gl._spawn_point = "village_entrance"
	gl._restore_party_from_save_data()
	assert_eq(gl._spawn_point, "village_entrance", "a real door's spawn must survive a load")


## Not spawning in the box was not enough: roamers walked in and stood beside a new player.
func test_a_roamer_turns_back_at_the_box() -> void:
	var spawner: Node = _scene.monster_spawner
	spawner.set_enabled(false)
	var foe: Node2D = RoamerScript.new()
	foe.monster_id = "slime"
	foe.set_player_ref(_scene.player)
	foe.ground_check = spawner.can_roam
	_scene.add_child(foe)
	foe.set_process(false)
	foe.set_physics_process(false)
	var outside := Vector2(18 * T + 16, 48 * T + 16)
	foe.global_position = outside
	foe._spawn_origin = outside
	foe._state = 0
	var got_in := false
	for i in 400:
		foe._dir = Vector2.LEFT
		foe._move(0.05)
		got_in = got_in or spawner.in_harmonias_box(foe.global_position)
	assert_lt(foe.global_position.x, outside.x - 8.0, "control: the roamer must really walk west before it stops")
	assert_false(got_in, "a roamer walked into Harmonia's box, to %s" % str(_tile(foe.global_position)))


## Roamers judge the player where they are DRAWN, and touch from TOUCH_RADIUS_PX away: that whole reach must sit inside the box.
func test_no_roamer_at_the_edge_can_reach_a_new_player() -> void:
	var seen := _start() - Vector2(0, InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX)
	var reach: float = RoamerScript.TOUCH_RADIUS_PX + 16.0
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		assert_true(_scene.monster_spawner.in_harmonias_box(seen + dir * reach), "a roamer at the box's edge could touch a new player from %s" % str(_tile(seen + dir * reach)))


func test_the_other_worlds_boxes_do_not_wall_off_world_one() -> void:
	var spawner: Node = _scene.monster_spawner
	assert_true(spawner._in_safe_zone(Vector2(130 * T, 26 * T)), "control: World 2's village box is in the shared spawn list")
	assert_false(spawner.in_harmonias_box(Vector2(130 * T, 26 * T)), "roamers must still walk World 1 where World 2 has its village")


## One tile nearer, the interact probe reached the door from the start and every stray Confirm walked the player in.
func test_a_confirm_at_the_start_does_not_reach_the_door() -> void:
	_scene.monster_spawner.set_enabled(false)
	var went := [0]
	_scene.transitions.get_node("VillageEntrance").transition_triggered.connect(func(_m, _s): went[0] += 1)
	_scene.spawn_player_at("new_game")
	for i in 4: await get_tree().physics_frame
	_scene.controller._on_interaction_requested()
	assert_eq(went[0], 0, "a Confirm at the starting tile must not enter Harmonia")
	_scene.player.position.x -= T
	for i in 4: await get_tree().physics_frame
	_scene.controller._on_interaction_requested()
	assert_eq(went[0], 1, "control: one tile nearer, the same press must reach the door")
