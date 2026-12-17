extends GutTest

## Regression: no W2-W6 dungeon door was drawn at all (the map paints none, and no marker stood there); a player found it from a sign. Each now shows a stairwell, and a press on it enters.

const DoorPress := preload("res://test/unit/helpers/door_press.gd")
## [world script, the dungeon its door leads to]
const DUNGEONS := [
	["res://src/exploration/SuburbanOverworld.gd", "suburban_underground"],
	["res://src/exploration/SteampunkOverworld.gd", "steampunk_mechanism"],
	["res://src/exploration/IndustrialOverworld.gd", "assembly_core"],
	["res://src/exploration/FuturisticOverworld.gd", "root_process"],
	["res://src/exploration/AbstractOverworld.gd", "null_chamber"],
]

var _vp: SubViewport = null
var _w: Node = null


func before_each() -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)


func after_each() -> void:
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


func _door(target: String) -> AreaTransition:
	for d in DoorPress.doors(_w):
		if d.target_map == target:
			return d
	return null


## How far north of its drawn spot a door's trigger stands: MODE7_TRIGGER_Y_OFFSET in Mode 7, nothing in a flat world.
func _lift() -> Vector2:
	return Vector2(0, InteractGeometry.MODE7_TRIGGER_Y_OFFSET) if _w.get("mode7_enabled") else Vector2.ZERO


## The dungeon marker nearest `at`, or null.
func _marker_near(at: Vector2) -> VillageMarker:
	var best: VillageMarker = null
	for n in _w.find_children("*", "Node2D", true, false):
		if n is VillageMarker and n.is_dungeon and (best == null or n.position.distance_to(at) < best.position.distance_to(at)):
			best = n
	return best


func test_each_dungeon_door_has_a_stairwell_at_it() -> void:
	for row in DUNGEONS:
		await _open(row[0])
		var d := _door(row[1])
		assert_not_null(d, "CONTROL: %s builds its door to %s" % [row[0].get_file(), row[1]])
		if d == null:
			continue
		var anchor: Vector2 = d.position - _lift()
		var m := _marker_near(anchor)
		assert_not_null(m, "%s: a stairwell marks the door to %s" % [row[0].get_file(), row[1]])
		if m != null:
			assert_lt(m.position.distance_to(anchor), 1.0, "%s: the stairwell stands at the door to %s, not %s away" % [row[0].get_file(), row[1], m.position.distance_to(anchor)])
			assert_not_null(m.find_child("Stairwell", false, false), "%s: the marker draws a stairwell, not houses" % row[1])


func test_a_press_drawn_on_the_stairwell_enters_its_dungeon() -> void:
	for row in DUNGEONS:
		await _open(row[0])
		var d := _door(row[1])
		if d == null:
			fail_test("CONTROL: %s builds its door to %s" % [row[0].get_file(), row[1]])
			continue
		var m := _marker_near(d.position - _lift())
		if m == null:
			fail_test("%s: no stairwell to stand on" % row[1])
			continue
		## In Mode 7 he is drawn MODE7_GROUND_DISPLACEMENT_PX north of his body, so to stand on the drawing his body is that far south of it.
		var fired: Array = await DoorPress.press_at(self, _vp, _w, m.position - _lift())
		assert_eq(fired, [row[1]], "%s: a press drawn on the stairwell enters %s" % [row[0].get_file(), row[1]])
