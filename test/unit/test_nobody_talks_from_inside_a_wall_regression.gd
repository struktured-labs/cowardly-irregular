extends GutTest

## Regression (struktured 2026-12-25): "when the party breaks up to talk about the stairs ... some of them are stuck in the cave walls when talking".
## Plays both shipped party pops on the real Whispering Cave and looks at the cave's own map under every figure. Names nothing of the fix, so it runs on older code too.

const CAVE := preload("res://src/maps/dungeons/WhisperingCave.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const STAIR := "event_chat_cave_stair_trope"
const CHEST := "event_chat_first_dungeon_loot"
const STONE := "MGl"

var _viewport: SubViewport
var _cave: Node2D
var _saved_map = null
var _constants: Dictionary = {}
var _pool: Array = []
var _seen: Dictionary = {}


class FakeDialogue extends CanvasLayer:
	signal dialogue_finished
	var on_show: Callable
	func show_dialogue(_lines: Array) -> void:
		on_show.call()
		dialogue_finished.emit.call_deferred()
	func skip_all() -> void:
		dialogue_finished.emit.call_deferred()


func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	_pool = Array(EncounterSystem.current_enemy_pool).duplicate()
	_saved_map = MapSystem.current_map
	_seen = {}
	_viewport = SubViewport.new()
	_viewport.world_2d = World2D.new()
	add_child(_viewport)


func after_each() -> void:
	MapSystem.current_map = _saved_map
	GameState.game_constants = _constants
	var typed: Array[String] = []
	for id in _pool:
		typed.append(str(id))
	EncounterSystem.current_enemy_pool = typed
	_viewport.queue_free()
	await get_tree().process_frame


func after_all() -> void:
	SoundState.restore()


func _enter(floor_num: int) -> void:
	GameState.game_constants["whispering_cave_floor"] = floor_num
	_cave = CAVE.new()
	_viewport.add_child(_cave)
	MapSystem.current_map = _cave
	for _i in 4:
		await get_tree().physics_frame


func _figures() -> Array:
	return _cave.get_children().filter(func(c): return c is CutsceneActor and not c.is_queued_for_deletion())


func _play(id: String, at: Vector2) -> void:
	_cave._transitioning = true  # the lock the cave holds while the party arrives, or the stair under them fires
	_cave.player.teleport(at)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_cave._transitioning = false
	var d := CutsceneDirector.new()
	add_child_autofree(d)
	var fake := FakeDialogue.new()
	fake.on_show = func():
		for a in _figures():
			_seen[a.name] = a.global_position
	d.add_child(fake)
	d._dialogue = fake
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
	await d.play_cutscene_from_data(id, data)
	await get_tree().process_frame


func _char_under(point: Vector2) -> String:
	var cell := Vector2i((point / 32.0).floor())
	return str(_cave.floor_layouts[_cave.current_floor][cell.y])[cell.x]


## What is wrong with each figure's place, in words; empty when everyone stands on open floor.
func _complaints() -> Array:
	var out: Array = []
	for who in _seen:
		var feet: Vector2 = _seen[who] + Vector2(0, 8)
		for side in [-8.0, 0.0, 8.0]:
			if _char_under(feet + Vector2(side, 0)) in STONE:
				out.append("%s stands in stone at %s" % [who, _seen[who]])
				break
		if _char_under(feet) in "UDA":
			out.append("%s stands on a stair at %s" % [who, _seen[who]])
		for chest in get_tree().get_nodes_in_group("treasure"):
			if _cave.is_ancestor_of(chest) and Rect2(chest.global_position - Vector2(16, 16), Vector2(32, 32)).has_point(feet):
				out.append("%s stands on a chest at %s" % [who, _seen[who]])
	return out


func test_the_stair_chat_on_floor_four() -> void:
	await _enter(4)
	var at: Vector2 = _cave.spawn_points["stairs_down"]
	await _play(STAIR, at)
	assert_eq(_seen.size(), 5, "CONTROL: the whole party is out and talking")
	assert_eq(_complaints(), [], "everyone stands on open floor")
	assert_eq(_figures().size(), 0, "nobody is left behind")
	assert_true(_cave.player.visible, "the hero is back")
	assert_eq(_cave.current_floor, 4, "CONTROL: all of it happened on floor four")
	assert_eq(_cave.player.global_position, at, "where they stood")


func test_the_first_chest_from_every_side() -> void:
	await _enter(1)
	var chest: Node2D = null
	for c in get_tree().get_nodes_in_group("treasure"):
		if _cave.is_ancestor_of(c) and c.chest_id == "cave_f1":
			chest = c
	assert_not_null(chest, "CONTROL: the first chest is on floor one")
	if chest == null:
		return
	var tried := 0
	for off in [Vector2(-32, 0), Vector2(32, 0), Vector2(0, -32), Vector2(0, 32)]:
		var at: Vector2 = chest.global_position + off
		if _char_under(at) in STONE:
			continue
		tried += 1
		_seen = {}
		await _play(CHEST, at)
		assert_eq(_seen.size(), 5, "CONTROL: five figures from %s" % off)
		assert_eq(_complaints(), [], "opened from %s" % off)
	assert_gt(tried, 0, "CONTROL: the chest can be reached")
