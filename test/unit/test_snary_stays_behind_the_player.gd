extends GutTest

## struktured on .886: "Snary still walks in front of u sometimes instead of behind". Each arm is one of the cases grokbot listed.

const STEP := OverworldPlayer.STEP_DISTANCE
const MARGIN := CompanionFollower.AHEAD_MARGIN

var _state = null


func before_each() -> void:
	_state = load("res://test/unit/helpers/companion_state.gd").new()
	_state.snapshot()
	GameState.story_flags = {}
	InputLockManager.pop_lock(CompanionFollower.CUTSCENE_LOCK)


func after_each() -> void:
	InputLockManager.pop_lock(CompanionFollower.CUTSCENE_LOCK)
	_state.restore()


class FakeScene extends Node2D:
	var player: Node2D = null


func _follower() -> CompanionFollower:
	var f := CompanionFollower.new()
	add_child_autofree(f)
	return f


## How far he stands past the player along the way the player is heading; positive is in front.
func _lead(f: CompanionFollower, pos: Vector2, heading: Vector2) -> float:
	return (f.global_position - pos).dot(heading)


## Walks `frames` frames of 2px in `dir`; returns the end and the worst lead seen once `settle` frames into the leg.
func _leg(f: CompanionFollower, pos: Vector2, dir: Vector2, frames: int, settle: int = 24) -> Array:
	var worst := -INF
	for i in frames:
		pos += dir * 2.0
		f.follow(pos, 0.016)
		if i >= settle:
			worst = maxf(worst, _lead(f, pos, dir))
	return [pos, worst]


## Stands the player still for `frames` frames; returns his lead at the end, along `heading`.
func _stand(f: CompanionFollower, pos: Vector2, heading: Vector2, frames: int = 90) -> float:
	for _i in frames:
		f.follow(pos, 0.016)
	return _lead(f, pos, heading)


func test_a_reversal_then_a_ninety_degree_turn_leaves_him_behind() -> void:
	var f := _follower()
	var pos := Vector2(400, 400)
	f.follow(pos, 0.016)
	pos = _leg(f, pos, Vector2.RIGHT, 60)[0]
	pos = _leg(f, pos, Vector2.LEFT, 6)[0]
	var r: Array = _leg(f, pos, Vector2.DOWN, 60)
	assert_lte(r[1], MARGIN, "walking on down after the turn, he is not in front (worst lead %.1f)" % r[1])
	assert_lte(_stand(f, r[0], Vector2.DOWN), MARGIN, "and when the player stops he is not parked in front")


func test_a_corner_then_a_reversal_leaves_him_behind() -> void:
	var f := _follower()
	var pos := Vector2(400, 400)
	f.follow(pos, 0.016)
	pos = _leg(f, pos, Vector2.RIGHT, 60)[0]
	pos = _leg(f, pos, Vector2.DOWN, 10)[0]
	var r: Array = _leg(f, pos, Vector2.UP, 60)
	assert_lte(r[1], MARGIN, "walking back up the corner, he is not in front (worst lead %.1f)" % r[1])
	assert_lte(_stand(f, r[0], Vector2.UP), MARGIN, "and not parked in front when the player stops")


func test_turning_again_mid_reslot_never_runs_him_through_the_player() -> void:
	var f := _follower()
	var pos := Vector2(400, 400)
	f.follow(pos, 0.016)
	pos = _leg(f, pos, Vector2.RIGHT, 60)[0]
	pos = _leg(f, pos, Vector2.LEFT, 3)[0]
	assert_true(f._reslotting, "CONTROL: the 180 started a re-slot")
	var closest := INF
	for _i in 3:
		pos += Vector2.RIGHT * 2.0
		f.follow(pos, 0.016)
		closest = minf(closest, f.global_position.distance_to(pos))
	for _i in 90:
		f.follow(pos, 0.016)
		closest = minf(closest, f.global_position.distance_to(pos))
	assert_gt(closest, STEP * 0.5, "he walks round the player, not through him (closest %.1f px)" % closest)
	assert_lte(_lead(f, pos, Vector2.RIGHT), MARGIN, "and ends behind the way the player last walked")


func test_a_reslot_from_in_front_goes_round_not_through() -> void:
	var f := _follower()
	var pos := Vector2(400, 400)
	f.follow(pos, 0.016)
	pos = _leg(f, pos, Vector2.RIGHT, 60)[0]
	pos = _leg(f, pos, Vector2.LEFT, 2)[0]
	var closest := INF
	var ahead_frames := 0
	for _i in 90:
		f.follow(pos, 0.016)
		closest = minf(closest, f.global_position.distance_to(pos))
		if _lead(f, pos, Vector2.LEFT) > MARGIN:
			ahead_frames += 1
	assert_gt(closest, STEP * 0.5, "from in front he walks round the player's side (closest %.1f px)" % closest)
	assert_lt(ahead_frames, 12, "and spends under a fifth of a second in front (%d frames)" % ahead_frames)


func test_turning_back_inside_the_first_tile_after_a_warp_leaves_him_behind() -> void:
	var f := _follower()
	var pos := Vector2(400, 400)
	f.follow(pos, 0.016)
	pos = _leg(f, pos, Vector2.RIGHT, 8, 0)[0]
	var r: Array = _leg(f, pos, Vector2.LEFT, 40)
	assert_lte(r[1], MARGIN, "turning back before a tile is walked, he is not in front (worst lead %.1f)" % r[1])
	assert_lte(_stand(f, r[0], Vector2.LEFT), MARGIN, "nor parked in front")


func test_pacing_back_and_forth_never_parks_him_in_front() -> void:
	var f := _follower()
	var pos := Vector2(400, 400)
	f.follow(pos, 0.016)
	pos = _leg(f, pos, Vector2.RIGHT, 40)[0]
	var dir := Vector2.LEFT
	for n in [5, 9, 3, 14, 6, 2, 11]:
		pos = _leg(f, pos, dir, n, n)[0]
		var lead := _stand(f, pos, dir, 60)
		assert_lte(lead, MARGIN, "after a %d-frame pace %s and a stop, he is not in front (lead %.1f)" % [n, dir, lead])
		dir = -dir


func test_after_a_snap_the_player_draws_over_him_not_under() -> void:
	var scene := FakeScene.new()
	add_child_autofree(scene)
	var layer := Node2D.new()
	layer.y_sort_enabled = true
	scene.add_child(layer)
	scene.player = Node2D.new()
	layer.add_child(scene.player)
	scene.player.global_position = Vector2(64, 96)
	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, true)
	var f: CompanionFollower = CompanionFollower.attach_if_joined(scene)
	f._process(0.016)
	assert_eq(f.get_parent(), layer, "CONTROL: he stands in the player's own layer")
	assert_eq(f.global_position, scene.player.global_position, "CONTROL: a new map stacks him on the player")
	assert_lt(f.get_index(), scene.player.get_index(), "on a Y-sort tie the later child draws on top, so he must come before the player")
	var later := Node2D.new()
	layer.add_child(later)
	layer.move_child(scene.player, layer.get_child_count() - 1)
	layer.move_child(f, layer.get_child_count() - 1)
	f._process(0.016)
	assert_lt(f.get_index(), scene.player.get_index(), "and he goes back under the player whenever the layer is reordered")
