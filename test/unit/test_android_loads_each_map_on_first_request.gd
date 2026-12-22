extends GutTest

## Android fills GameLoop's map table on demand, and desktop runs load every map up front, so no other test sees a first request.

const Loop = preload("res://src/GameLoop.gd")

var _kept: Dictionary


func before_each() -> void:
	_kept = Loop._maps
	Loop._maps = {}


func after_each() -> void:
	Loop._maps = _kept


func test_desktop_loads_every_map_up_front() -> void:
	Loop._fill_maps(false)
	assert_gt(Loop.MAP_PATHS.size(), 50, "CONTROL: GameLoop's map table was read")
	assert_eq(Loop._maps.size(), Loop.MAP_PATHS.size(), "desktop holds every map before one is asked for")


func test_android_builds_each_map_on_its_first_request() -> void:
	Loop._fill_maps(true)
	assert_eq(Loop._maps.size(), 0, "Android holds no map before one is asked for")
	var asked := 0
	for key in Loop.MAP_PATHS:
		var first = Loop._map_resource(key)
		asked += 1
		assert_eq(Loop._maps.size(), asked, "asking for %s loads that map and no other" % key)
		var scene = _build(first)
		assert_true(scene is Node, "%s builds a scene on its first request" % key)
		if scene is Node:
			scene.free()
		assert_same(Loop._map_resource(key), first, "%s is the same resource the second time" % key)
	assert_gt(asked, 50, "CONTROL: every map was asked for")


## Builds a map the way GameLoop does: scripts by new(), packed scenes by instantiate().
func _build(res: Variant) -> Variant:
	if res is PackedScene:
		return res.instantiate()
	return res.new() if res is GDScript else null
