extends GutTest

## Every physics step of a walk rebuilt all five members' query rows, twice, to look for a speed bonus that only a menu can change, and rebuilt the terrain tables. A TV runs two or more steps a frame.

const PlayerScript := preload("res://src/exploration/OverworldPlayer.gd")


class Walker extends PlayerScript:
	var asked := 0
	var bonus := 1.0

	func _party_movement_speed_bonus() -> float:
		asked += 1
		return bonus


class Tables extends BaseTileGenerator:
	var read := 0

	func _get_rough_terrain_speeds() -> Dictionary:
		read += 1
		return {0: 0.5}

	func _get_tile_order() -> Array:
		return [0]


class Field extends Node2D:
	var tile_generator: Variant = null


var _dash_was: bool


func before_each() -> void:
	_dash_was = GameState.dash_always_on
	GameState.dash_always_on = false


func after_each() -> void:
	Input.action_release("ui_right")
	GameState.dash_always_on = _dash_was


## A walker alone in its own world, so nothing else's bodies or triggers touch it.
func _walker() -> Walker:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var field := Field.new()
	field.name = "Plain"
	vp.add_child(field)
	var w := Walker.new()
	field.add_child(w)
	w.set_physics_process(false)
	return w


func _steps(w: Walker, n: int) -> void:
	for i in n:
		w._physics_process(1.0 / 60.0)


func test_a_walk_asks_for_the_party_bonus_once() -> void:
	var w := _walker()
	w.bonus = 1.5
	Input.action_press("ui_right")
	_steps(w, 30)
	assert_true(w.is_moving, "CONTROL: the player is walking")
	assert_eq(w.asked, 1, "one walk, one look at the party")
	assert_almost_eq(w.velocity.length(), (w.interior_speed if w._is_interior else w.move_speed) * 1.5, 0.5, "and the bonus still speeds every step")


func test_a_new_bonus_counts_from_the_next_walk() -> void:
	var w := _walker()
	Input.action_press("ui_right")
	_steps(w, 5)
	var plain := w.velocity.length()
	Input.action_release("ui_right")
	_steps(w, 1)
	assert_false(w.is_moving, "CONTROL: the player stopped, as a menu makes them")
	w.bonus = 1.5
	Input.action_press("ui_right")
	_steps(w, 1)
	assert_almost_eq(w.velocity.length(), plain * 1.5, 0.5, "gear changed while standing speeds the next walk")


func test_a_menu_stops_a_walk_even_with_the_direction_held() -> void:
	var w := _walker()
	Input.action_press("ui_right")
	_steps(w, 5)
	w.can_move = false
	_steps(w, 1)
	assert_false(w.is_moving, "a blocked player is not mid-stride")
	w.can_move = true
	_steps(w, 5)
	assert_eq(w.asked, 2, "so walking on afterwards looks at the party again")


func test_the_terrain_tables_are_read_once_per_generator() -> void:
	var w := _walker()
	var field: Field = w.get_parent()
	var layer := TileMapLayer.new()
	layer.name = "TileMap"
	field.add_child(layer)
	var first := Tables.new()
	field.tile_generator = first
	for i in 10:
		w._get_terrain_speed_modifier()
	assert_eq(first.read, 1, "ten steps, one read")
	var second := Tables.new()
	field.tile_generator = second
	w._get_terrain_speed_modifier()
	assert_eq(second.read, 1, "a new map's generator is read afresh")
	for g in [first, second]:
		if g is Node:
			g.free()
