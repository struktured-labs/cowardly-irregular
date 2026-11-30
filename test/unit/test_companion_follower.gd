extends GutTest

## The field follower: which sheet he wears, where he stands relative to the player, which way he
## faces, and when he is on the map at all.

const STEP := OverworldPlayer.STEP_DISTANCE

var _state = null


func before_each() -> void:
	_state = load("res://test/unit/helpers/companion_state.gd").new()
	_state.snapshot()
	GameState.story_flags = {}
	InputLockManager.pop_lock(CompanionFollower.CUTSCENE_LOCK)


func after_each() -> void:
	InputLockManager.pop_lock(CompanionFollower.CUTSCENE_LOCK)
	_state.restore()


## A stand-in exploration scene: a `player` property and a Y-sorted layer the player lives in.
class FakeScene extends Node2D:
	var player: Node2D = null


func _scene_with_player(at: Vector2) -> FakeScene:
	var scene := FakeScene.new()
	add_child_autofree(scene)
	var layer := Node2D.new()
	layer.name = "Entities"
	scene.add_child(layer)
	scene.player = Node2D.new()
	scene.player.z_index = 3
	layer.add_child(scene.player)
	scene.player.global_position = at
	return scene


func _follower() -> CompanionFollower:
	var f := CompanionFollower.new()
	add_child_autofree(f)
	return f


func test_the_stand_in_sheet_is_a_real_4x4_grid() -> void:
	var tex: Texture2D = CompanionFollower.load_sheet(CompanionData.SPRITE_OVERWORLD_FALLBACK)
	assert_not_null(tex, "the goblin overworld sheet is the fallback and must load")
	if tex != null:
		assert_eq(tex.get_size(), Vector2(CompanionFollower.CELL * 4, CompanionFollower.CELL * 4))


func test_he_wears_his_own_sheet_when_it_exists_and_the_stand_in_when_it_does_not() -> void:
	var own: Texture2D = CompanionFollower.load_sheet(CompanionData.SPRITE_OVERWORLD)
	var f := _follower()
	assert_not_null(f._sprite.texture, "he is never invisible for want of art")
	assert_eq(f.using_fallback_sheet, own == null, "the fallback shows exactly when his own sheet is missing")
	if own != null:
		assert_eq(f._sprite.texture, own)
		assert_eq(own.get_width(), own.get_height(), "his walk sheet is square")
		assert_eq(own.get_width() % 4, 0, "his walk sheet is a 4x4 grid")
		assert_eq(f._cell, CompanionFollower.cell_of(own), "the loader derives the cell from the sheet, so 32px and 48px both work")


func test_a_missing_or_misshapen_sheet_is_refused() -> void:
	assert_null(CompanionFollower.load_sheet("res://assets/sprites/monsters/overworld/no_such_sheet.png"), "a missing sheet is null, not an error")
	# The goblin BATTLE sheet is a horizontal strip, not a 4x4 walk grid.
	assert_true(ResourceLoader.exists("res://assets/sprites/monsters/goblin.png"), "precondition: the misshapen sample exists")
	assert_null(CompanionFollower.load_sheet("res://assets/sprites/monsters/goblin.png"), "a sheet that is not the 4x4 grid is refused, not mis-sliced")
	assert_push_warning("not a 4x4 grid")


func test_he_trails_one_tile_behind_along_the_path_walked() -> void:
	var f := _follower()
	var pos := Vector2(100, 100)
	f.follow(pos, 0.016)
	assert_eq(f.global_position, pos, "first sight of the player: he stands on the spot")
	for _i in 48:
		pos.x += 2.0
		f.follow(pos, 0.016)
	assert_almost_eq(f.global_position.x, pos.x - STEP, 0.01, "after a straight walk he is exactly one tile back")
	assert_almost_eq(f.global_position.y, pos.y, 0.01)
	assert_eq(f.facing_row, CompanionFollower.ROW_RIGHT, "he faces the way he is stepping")

	# The player turns a corner: he is still on the horizontal leg, so he keeps walking right.
	for _i in 4:
		pos.y += 2.0
		f.follow(pos, 0.016)
	assert_almost_eq(f.global_position.y, 100.0, 0.01, "he follows the path, he does not cut the corner")
	assert_eq(f.facing_row, CompanionFollower.ROW_RIGHT, "his facing is his own step, not the player's")
	for _i in 30:
		pos.y += 2.0
		f.follow(pos, 0.016)
	assert_almost_eq(f.global_position.x, pos.x, 0.01)
	assert_almost_eq(f.global_position.y, pos.y - STEP, 0.01, "one tile back on the new leg")
	assert_eq(f.facing_row, CompanionFollower.ROW_DOWN)


func test_he_waits_until_the_player_is_a_tile_away() -> void:
	var f := _follower()
	f.follow(Vector2.ZERO, 0.016)
	f.follow(Vector2(10, 0), 0.016)
	f.follow(Vector2(20, 0), 0.016)
	assert_eq(f.global_position, Vector2.ZERO, "inside one tile he has not started moving")


func test_each_direction_picks_its_own_row() -> void:
	assert_eq(CompanionFollower.row_for_step(Vector2(0, 2), 3), CompanionFollower.ROW_DOWN)
	assert_eq(CompanionFollower.row_for_step(Vector2(-2, 0), 0), CompanionFollower.ROW_LEFT)
	assert_eq(CompanionFollower.row_for_step(Vector2(2, 0), 0), CompanionFollower.ROW_RIGHT)
	assert_eq(CompanionFollower.row_for_step(Vector2(0, -2), 0), CompanionFollower.ROW_UP)
	assert_eq(CompanionFollower.row_for_step(Vector2.ZERO, CompanionFollower.ROW_LEFT), CompanionFollower.ROW_LEFT, "standing still keeps his facing")


func test_a_warp_snaps_him_to_the_player() -> void:
	var f := _follower()
	var pos := Vector2(0, 0)
	f.follow(pos, 0.016)
	for _i in 40:
		pos.x += 2.0
		f.follow(pos, 0.016)
	assert_ne(f.global_position, pos, "precondition: he is trailing")
	var far := pos + Vector2(STEP * 20, STEP * 5)
	f.follow(far, 0.016)
	assert_eq(f.global_position, far, "a floor change or door puts him on the player, not a walk across the map")


func test_he_is_only_on_the_map_once_he_has_joined() -> void:
	var scene := _scene_with_player(Vector2(64, 64))
	assert_false(GameState.companion_joined(), "precondition: not joined")
	assert_null(CompanionFollower.attach_if_joined(scene), "no follower before the join")
	assert_null(scene.get_node_or_null("CompanionFollower"))

	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, true)
	var f: CompanionFollower = CompanionFollower.attach_if_joined(scene)
	assert_not_null(f, "joined: he is spawned")
	assert_eq(CompanionFollower.attach_if_joined(scene), f, "one per scene, however often the hook runs")


func test_he_starts_on_the_player_in_the_players_own_layer() -> void:
	var scene := _scene_with_player(Vector2(64, 96))
	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, true)
	var f: CompanionFollower = CompanionFollower.attach_if_joined(scene)
	f._process(0.016)
	assert_eq(f.get_parent(), scene.player.get_parent(), "beside the player, so the map's Y-sort treats them alike")
	assert_eq(f.global_position, Vector2(64, 96), "a new map starts him on the player")
	assert_eq(f.z_index, 3)
	assert_true(f.visible)
	assert_eq(f.get_child_count(), 1, "a sprite and nothing else: no collision body")
	assert_false(f is CollisionObject2D)


func test_he_hides_when_the_player_is_hidden_or_a_cutscene_holds_the_lock() -> void:
	var scene := _scene_with_player(Vector2(64, 96))
	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, true)
	var f: CompanionFollower = CompanionFollower.attach_if_joined(scene)
	f._process(0.016)
	assert_true(f.visible, "control: visible in ordinary exploration")
	scene.player.visible = false
	f._process(0.016)
	assert_false(f.visible, "a staged scene hides the player; he goes with it")
	scene.player.visible = true
	InputLockManager.push_lock(CompanionFollower.CUTSCENE_LOCK)
	f._process(0.016)
	assert_false(f.visible, "any playing cutscene hides him")
	InputLockManager.pop_lock(CompanionFollower.CUTSCENE_LOCK)
	f._process(0.016)
	assert_true(f.visible, "and he is back when it ends")


func test_the_exploration_scene_hook_calls_the_spawner() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var at: int = src.find("func _start_exploration")
	assert_gt(at, -1)
	assert_true(src.substr(at, src.find("\nfunc ", at + 1) - at).contains("_refresh_companion_follower()"),
		"every exploration scene is installed by _start_exploration; the follower hook belongs after its player spawn")
