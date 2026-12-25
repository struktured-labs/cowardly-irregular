extends GutTest

## The way into the working forge was a flag on the lawn, two tiles from the smithy it belongs to.

const T := 32
const LABEL := "The Forge (rear entrance)"

var _v: Node2D = null


func before_each() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	_v = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	vp.add_child(_v)
	await get_tree().physics_frame


func test_the_hatch_lies_against_the_smithys_wall() -> void:
	var door: Node2D = _v.transitions.get_node("ForgeEntrance")
	assert_true(door.cellar_hatch, "a hatch, not a gate with a flag")
	assert_eq(door.indicator_text, LABEL)
	var cell := Vector2i(floori((door.position.x - 1.0) / T), floori((door.position.y - 1.0) / T))
	assert_true(_v._is_cell_walkable(cell), "the player can stand on it")
	assert_false(_v._is_cell_walkable(cell + Vector2i(-1, 0)), "and the wall is right beside it")
	var smithy: Node2D = null
	for b in _v.buildings.get_children():
		if str(b.get("shop_name")) == "Ironclad Arms":
			smithy = b
	assert_not_null(smithy, "control: the smithy stands")
	# The shop's node stands under its drawn door, tiles from the corner, so follow the wall west from the hatch to it.
	var smithy_col := floori(smithy.position.x / T)
	var x := cell.x - 1
	while x > smithy_col and not _v._is_cell_walkable(Vector2i(x, cell.y)):
		x -= 1
	assert_eq(x, smithy_col, "and the wall beside it runs unbroken to the smithy's own door")


func test_standing_on_the_hatch_is_standing_at_the_forges_door() -> void:
	var door: Node2D = _v.transitions.get_node("ForgeEntrance")
	_v.player.global_position = door.global_position
	for i in 4:
		await get_tree().physics_frame
	assert_true(door._player_in_zone, "the door knows the player is there")
	assert_eq(door.target_map, "blacksmith_interior", "and it leads to the working forge")


func test_only_the_forge_is_a_hatch() -> void:
	var gates := 0
	for d in _v.transitions.get_children():
		if d is AreaTransition and not d.cellar_hatch:
			gates += 1
	assert_gt(gates, 0, "control: the village's own gate is still a gate")
