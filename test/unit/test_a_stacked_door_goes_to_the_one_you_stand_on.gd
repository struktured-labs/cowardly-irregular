extends GutTest

## Regression: drawn on the painted Fire Dragon Cave (or Sandrift), a press entered the door stacked south of it, because overlaps were ranked by door node distance.

const OVERWORLD := "res://src/exploration/OverworldScene.tscn"
## [door drawn on, the door stacked against it, where a press on it must go]
const STACKS := [
	["FireDragonCave", "IronhavenEntrance", "fire_dragon_cave"],
	["IronhavenEntrance", "FireDragonCave", "ironhaven_village"],
	["SandriftEntrance", "LightningDragonCave", "sandrift_village"],
	["LightningDragonCave", "SandriftEntrance", "lightning_dragon_cave"],
]

var _vp: SubViewport = null
var _w: Node = null


func before_each() -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)
	_w = load(OVERWORLD).instantiate()
	_vp.add_child(_w)
	for _i in range(4):
		await get_tree().physics_frame


func after_each() -> void:
	Input.action_release("ui_accept")
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	_w = null
	await get_tree().process_frame


func _doors() -> Array:
	var out: Array = []
	for n in _w.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n.get_parent() == _w.get("transitions"):
			out.append(n)
	return out


func _door(door_name: String) -> AreaTransition:
	for d in _doors():
		if str(d.name) == door_name:
			return d
	return null


## Where the player stands when he is drawn on this door's painted landmark.
func _on_painting(d: AreaTransition) -> Vector2:
	return d.global_position + Vector2(0, OverworldScene.TILE_SIZE * 3 + InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX)


func _stand(at: Vector2) -> Node2D:
	var player: Node2D = _w.get("player")
	player.global_position = Vector2(-9000, -9000)
	for _i in range(3):
		await get_tree().physics_frame
	player.global_position = at
	for _i in range(4):
		await get_tree().physics_frame
	return player


## A real Confirm press through the viewport: returns the target_map of every door that fired.
func _press_at(at: Vector2) -> Array:
	var fired: Array = []
	var cbs: Array = []
	for d in _doors():
		var cb := func(m: String, _s: String): fired.append(m)
		d.transition_triggered.connect(cb)
		cbs.append([d, cb])
	await _stand(at)
	var ev := InputEventAction.new()
	ev.action = "ui_accept"
	ev.pressed = true
	_vp.push_input(ev)
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = "ui_accept"
	up.pressed = false
	_vp.push_input(up)
	await get_tree().process_frame
	for pair in cbs:
		pair[0].transition_triggered.disconnect(pair[1])
	return fired


func test_the_stacked_doors_are_built() -> void:
	for s in STACKS:
		assert_not_null(_door(s[0]), "%s is built" % s[0])
		assert_not_null(_door(s[1]), "%s is built" % s[1])


func test_the_contested_paintings_really_lie_in_both_doors() -> void:
	for s in [STACKS[0], STACKS[2]]:
		var mine: AreaTransition = _door(s[0])
		var other: AreaTransition = _door(s[1])
		var player: Node2D = await _stand(_on_painting(mine))
		assert_eq(mine._get_player_in_zone(), player, "CONTROL: drawn on the painted %s, the player is in its door" % s[0])
		assert_eq(other._get_player_in_zone(), player, "CONTROL: and in %s's too, so the tie-break decides" % s[1])


func test_a_press_on_each_stacked_painting_enters_that_door() -> void:
	for s in STACKS:
		var fired: Array = await _press_at(_on_painting(_door(s[0])))
		assert_eq(fired, [s[2]], "a Confirm press drawn on the painted %s enters %s, not %s" % [s[0], s[2], s[1]])
