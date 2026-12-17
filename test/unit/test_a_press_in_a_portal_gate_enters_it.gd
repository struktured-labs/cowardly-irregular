extends GutTest

## Regression: in Mode 7 a W2-W5 world portal draws its gate at the trigger, but a press drawn standing in that gate fell 45 px south of the box and entered nothing.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")
const DoorPress := preload("res://test/unit/helpers/door_press.gd")

var _vp: SubViewport = null
var _w: Node = null
var _worlds_was := 0


func before_each() -> void:
	_worlds_was = GameState.worlds_unlocked
	GameState.worlds_unlocked = 6
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)


func after_each() -> void:
	GameState.worlds_unlocked = _worlds_was
	Input.action_release("ui_accept")
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	_w = null
	await get_tree().process_frame


func _open(path: String) -> void:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)
	_w = load(path).new()
	_vp.add_child(_w)
	for _i in range(4):
		await get_tree().physics_frame


func _later_worlds() -> Dictionary:
	var out := {}
	var table: Dictionary = MapTable.read()["table"]
	for id in table:
		if str(id).ends_with("_overworld"):
			out[id] = table[id]
	return out


## World-to-world portals of the open world: W2-W6 "<world>_overworld" targets, and W2's way back to W1.
func _portals() -> Array:
	var out: Array = []
	for n in _w.find_children("*", "Area2D", true, false):
		if n is AreaTransition and (str(n.target_map) == "overworld" or str(n.target_map).ends_with("_overworld")):
			out.append(n)
	return out


## Where the player's BODY stands when he is drawn at `drawn`: that far south of it in Mode 7, on it in a flat world.
func _body_for(drawn: Vector2) -> Vector2:
	return drawn + (Vector2(0, InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX) if _w.get("mode7_enabled") else Vector2.ZERO)


func test_every_portal_is_in_the_corpus() -> void:
	var worlds := _later_worlds()
	assert_gt(worlds.size(), 4, "CONTROL: W2-W6 must all build (found %d)" % worlds.size())
	var n := 0
	var m7 := 0
	for id in worlds:
		await _open(worlds[id])
		n += _portals().size()
		if _w.get("mode7_enabled"):
			m7 += _portals().size()
	assert_gt(n, 8, "CONTROL: W2-W6 carry a portal each way between neighbours plus W2's way home (found %d)" % n)
	assert_gt(m7, 7, "CONTROL: the Mode 7 worlds, where the gate and the box part, are in the corpus (found %d)" % m7)


func test_a_press_drawn_in_a_portal_gate_enters_it() -> void:
	var worlds := _later_worlds()
	var wrong: Array = []
	var judged := 0
	for id in worlds:
		await _open(worlds[id])
		for p in _portals():
			var target := str(p.target_map)
			var pname := str(p.name)
			## The gate is drawn at the transition's own position; stand drawn on its base.
			var fired: Array = await DoorPress.press_at(self, _vp, _w, _body_for(p.position))
			await DoorPress.settle_locks(self)
			judged += 1
			if fired != [target]:
				wrong.append("%s %s (to %s): a press drawn in its gate fired %s" % [id, pname, target, fired])
	assert_gt(judged, 8, "CONTROL: only %d portal presses judged" % judged)
	assert_eq(wrong, [], "%d portal gate(s) a press does not enter: %s" % [wrong.size(), "; ".join(wrong)])
