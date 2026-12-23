extends GutTest

## Harmonia's anvil rang from the left wherever the player stood, and the smithy is on the right of the map. An event with `at`
## now rings from that tile: panned by which side of the view it is on, louder beside it than across the village.

const VILLAGE := "res://src/maps/villages/HarmoniaVillage.gd"
const TILE := 32.0


class StubOwner extends Node:
	var _music_base_db: float = -12.0
	const AMBIENT_OFFSET_DB := -16.0
	var _current_ambient_key: String = ""

	func play_ambient(key: String, _trim_db: float = 0.0) -> void:
		_current_ambient_key = key


var _scape: AmbientSoundscape


func before_each() -> void:
	var stub := StubOwner.new()
	add_child_autofree(stub)
	_scape = AmbientSoundscape.new()
	_scape.audible = false
	stub.add_child(_scape)
	_scape.start("harmonia_village", "day")


func _event(key: String) -> Dictionary:
	for ev in AmbientSoundscape.layer_for(AmbientSoundscape.load_recipes()["harmonia_village"], "day")["events"]:
		if ev["keys"].has(key):
			return ev
	return {}


## The same rolled shot heard from a tile, so only the distance differs.
func _heard_from(tile: Vector2, key: String) -> Dictionary:
	_scape.listener_override = (tile + Vector2(0.5, 0.5)) * TILE
	_scape.fired.clear()
	_scape.seed_rng(7)
	_scape._fire(_event(key))
	return _scape.fired[0]


func test_the_anvil_is_on_the_side_the_smithy_is_on() -> void:
	assert_gt(float(_heard_from(Vector2(23, 15), "anvil_strike")["pan"]), 0.4, "from the square the smithy is to the right")
	assert_lt(float(_heard_from(Vector2(42, 6), "anvil_strike")["pan"]), -0.2, "from beyond it, to the left")
	assert_almost_eq(float(_heard_from(Vector2(37, 12), "anvil_strike")["pan"]), 0.0, 0.01, "straight below it, in the middle")


func test_the_anvil_grows_as_the_player_walks_up_to_it() -> void:
	var far: float = _heard_from(Vector2(8, 28), "anvil_strike")["volume_db"]
	var half: float = _heard_from(Vector2(25, 12), "anvil_strike")["volume_db"]
	var beside: float = _heard_from(Vector2(37, 8), "anvil_strike")["volume_db"]
	assert_gt(half, far + 1.0)
	assert_gt(beside, half + 1.0)
	assert_almost_eq(beside - far, AmbientSoundscape.NEAR_DB - AmbientSoundscape.FAR_DB, 0.01, "the whole range is used across the village")


func test_a_sound_without_a_place_keeps_its_own_pan() -> void:
	var ev := {"keys": ["chicken_cluck"], "pan": [0.3, 0.3], "vol_db": [-9.0, -9.0]}
	for tile in [Vector2(5, 5), Vector2(40, 30)]:
		_scape.listener_override = tile * TILE
		_scape.fired.clear()
		_scape._fire(ev)
		assert_almost_eq(float(_scape.fired[0]["pan"]), 0.3, 0.001)
		assert_almost_eq(float(_scape.fired[0]["volume_db"]), -9.0, 0.001)


func test_the_hens_are_with_farmer_aldwick() -> void:
	assert_gt(float(_heard_from(Vector2(6, 4), "chicken_cluck")["pan"]), 0.4)
	assert_lt(float(_heard_from(Vector2(23, 15), "chicken_cluck")["pan"]), -0.4, "from the square they are to the left")


## The village is about to be rebuilt: a smithy that moves must take its anvil along.
func test_the_anvil_stands_at_the_smithy() -> void:
	var re := RegEx.create_from_string("blacksmith\\.position = Vector2\\((\\d+) \\* TILE_SIZE, (\\d+) \\* TILE_SIZE\\)")
	var hit := re.search(FileAccess.get_file_as_string(VILLAGE))
	assert_not_null(hit, "VOID: the smithy's position line was not found")
	if hit == null:
		return
	var smithy := Vector2(float(hit.get_string(1)), float(hit.get_string(2)))
	var at: Array = _event("anvil_strike")["at"][0]
	assert_lt(smithy.distance_to(Vector2(float(at[0]), float(at[1]))), 3.0, "the anvil rings from somewhere the smithy is not")
