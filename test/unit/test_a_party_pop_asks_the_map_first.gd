extends GutTest

## PartyPopGround: the row a scene asks for when there is room for it, the nearest open floor when there is not.
## The sweep stands the hero on every walkable cell of every Whispering Cave floor, which covers wherever the two shipped pops can start.

const CAVE := preload("res://src/maps/dungeons/WhisperingCave.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const PARTY := ["fighter", "cleric", "mage", "rogue", "bard"]
const TALKERS := ["rogue", "fighter"]

var _viewport: SubViewport
var _constants: Dictionary = {}
var _pool: Array = []


class Stage extends Node2D:
	const TILE_SIZE := 32
	var current_floor := 1
	var floor_traps := {}


func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	_pool = Array(EncounterSystem.current_enemy_pool).duplicate()
	_viewport = SubViewport.new()
	_viewport.world_2d = World2D.new()
	add_child(_viewport)


func after_each() -> void:
	GameState.game_constants = _constants
	var typed: Array[String] = []
	for id in _pool:
		typed.append(str(id))
	EncounterSystem.current_enemy_pool = typed
	_viewport.queue_free()
	await get_tree().process_frame


func after_all() -> void:
	SoundState.restore()


func _open_field() -> Array:
	var stage := Stage.new()
	_viewport.add_child(stage)
	var hero := Node2D.new()
	stage.add_child(hero)
	hero.global_position = Vector2(336, 336)
	return [stage, hero]


func _wall(stage: Node2D, box: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	var c := CollisionShape2D.new()
	c.shape = RectangleShape2D.new()
	(c.shape as RectangleShape2D).size = box.size
	body.add_child(c)
	stage.add_child(body)
	body.global_position = box.get_center()


func test_open_ground_keeps_the_authored_row() -> void:
	var f := _open_field()
	await get_tree().physics_frame
	var got: Dictionary = PartyPopGround.new(f[0], f[1]).place(PARTY, TALKERS, 22.0, 24.0)
	var offsets := PartyPop.formation_offsets(5, 22.0)
	for i in 5:
		assert_eq(got["row"][PARTY[i]], f[1].global_position + offsets[i], "%s keeps the place the scene asked for" % PARTY[i])
	for job in TALKERS:
		assert_eq(got["out"][job], got["row"][job] + Vector2(0, 24), "%s steps out in full" % job)


func test_nobody_is_put_on_the_far_side_of_a_wall() -> void:
	var f := _open_field()
	_wall(f[0], Rect2(352, 100, 8, 500))
	for _i in 3:
		await get_tree().physics_frame
	var got: Dictionary = PartyPopGround.new(f[0], f[1]).place(PARTY, TALKERS, 22.0, 24.0)
	for job in PARTY:
		assert_lt((got["row"][job] as Vector2).x, 352.0, "%s stays on the hero's side" % job)


func test_nobody_is_put_on_a_trap() -> void:
	var f := _open_field()
	f[0].floor_traps = {1: [{"kind": "spikes", "cells": [[9, 10], [11, 10]]}]}
	await get_tree().physics_frame
	var got: Dictionary = PartyPopGround.new(f[0], f[1]).place(PARTY, TALKERS, 22.0, 24.0)
	for spots in [got["row"], got["out"]]:
		for job in spots:
			var feet: Vector2 = spots[job] + Vector2(0, 8)
			for cell in [Rect2(288, 320, 32, 32), Rect2(352, 320, 32, 32)]:
				assert_false(cell.has_point(feet), "%s at %s is on a trap" % [job, spots[job]])


func test_a_hero_walled_in_keeps_everyone_on_the_heros_own_floor() -> void:
	var f := _open_field()
	for box in [Rect2(300, 300, 72, 20), Rect2(300, 352, 72, 20), Rect2(300, 300, 20, 72), Rect2(352, 300, 20, 72)]:
		_wall(f[0], box)
	for _i in 3:
		await get_tree().physics_frame
	var got: Dictionary = PartyPopGround.new(f[0], f[1]).place(PARTY, TALKERS, 22.0, 24.0)
	assert_eq((got["row"] as Dictionary).size(), 5, "everyone still has a place")
	for job in PARTY:
		assert_true(Rect2(320, 320, 32, 32).has_point(got["row"][job] + Vector2(0, 8)), "%s is inside the closet, not in its walls" % job)


func test_every_cell_of_the_first_cave() -> void:
	var stood := 0
	var crowded: Array = []
	for floor_num in range(1, 8):
		GameState.game_constants["whispering_cave_floor"] = floor_num
		var cave: Node2D = CAVE.new()
		_viewport.add_child(cave)
		for _i in 4:
			await get_tree().physics_frame
		var rows: Array = cave.floor_layouts[cave.current_floor]
		assert_eq(cave.current_floor, floor_num, "CONTROL: on floor %d" % floor_num)
		var bad: Array = []
		for y in rows.size():
			for x in str(rows[y]).length():
				if str(rows[y])[x] in "MGl":
					continue
				stood += 1
				var at := Vector2(x * 32 + 16, y * 32 + 16)
				cave.player.global_position = at
				var got: Dictionary = PartyPopGround.new(cave, cave.player).place(PARTY, TALKERS, 22.0, 24.0)
				var on_hero := 0
				for spots in [got["row"], got["out"]]:
					for job in spots:
						var p: Vector2 = spots[job]
						on_hero += 1 if p == at and spots == got["row"] else 0
						for side in [-8.0, 0.0, 8.0]:
							var c := Vector2i(((p + Vector2(side, 8)) / 32.0).floor())
							if str(rows[c.y])[c.x] in "MGl":
								bad.append("hero %s: %s at %s" % [Vector2i(x, y), job, p])
				# A dead end one cell deep has no room for five; there they share the hero's floor. No pop starts in one.
				if on_hero > 1 and (floor_num == 1 or str(rows[y])[x] == "D"):
					crowded.append("floor %d %s" % [floor_num, Vector2i(x, y)])
		assert_eq(bad, [], "floor %d: nobody in stone" % floor_num)
		cave.queue_free()
		await get_tree().process_frame
	assert_gt(stood, 400, "CONTROL: the sweep covered the cave")
	assert_eq(crowded, [], "and wherever a shipped pop starts (floor one, every arrival stair) nobody shares the hero's place")
