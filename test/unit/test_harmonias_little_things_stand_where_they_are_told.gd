extends GutTest

## The texts named a cart, a knight, washing and beans nobody could see. Each now stands beside the person or the words it belongs to.

const VILLAGE := "res://src/maps/villages/HarmoniaVillage.gd"
const T := 32.0

var _saved_flags: Dictionary = {}
var _saved_constants: Dictionary = {}
var _saved_phase: float = 0.0


func before_each() -> void:
	_saved_flags = GameState.story_flags.duplicate(true)
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_phase = GameState.day_phase
	GameState.day_phase = 0.3


func after_each() -> void:
	GameState.story_flags = _saved_flags
	GameState.game_constants = _saved_constants
	GameState.day_phase = _saved_phase


func _build(done: Array) -> Node2D:
	for f in ["rat_king_defeated", "world1_mordaine_defeated"]:
		GameState.story_flags.erase(f)
		GameState.game_constants.erase("cutscene_flag_" + f)
		GameState.game_constants.erase(f)
		GameState.game_constants["dungeon_flags"] = {}
		if done.has(f):
			GameState.story_flags[f] = true
		assert_eq(GameState.is_story_flag_set(f), done.has(f), "control: %s is as this test wants it" % f)
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load(VILLAGE) as GDScript).new()
	vp.add_child(v)
	return v


func _pieces(v: Node2D) -> Dictionary:
	var out := {}
	for p in v.props.get_children():
		if p.has_meta("piece"):
			out[p.get_meta("piece")] = p
	return out


func _who(v: Node2D, who: String) -> Node2D:
	for n in v.npcs.get_children():
		if str(n.get("npc_name")) == who or n.name == who:
			return n
	return null


func test_marta_waits_for_a_wheel_until_the_road_is_safe() -> void:
	var before := _pieces(_build([]))
	assert_true(before.has("cart_broken") and before.has("cart_wheel"), "a cart off its wheel, and the wheel with Corbin")
	assert_false(before.has("cart_mended") or before.has("bunting"), "nothing mended, nothing to celebrate")
	var after := _pieces(_build(["rat_king_defeated"]))
	assert_true(after.has("cart_mended"), "the Rat King falls and the cart rolls")
	assert_false(after.has("cart_broken") or after.has("cart_wheel"), "the old one is gone")
	assert_true(_pieces(_build(["rat_king_defeated", "world1_mordaine_defeated"])).has("bunting"), "and the day the ledger closed there is bunting")


func test_each_thing_is_beside_whom_it_belongs_to() -> void:
	var v := _build([])
	var got := _pieces(v)
	for pair in [["washing_line", "Berit"], ["bean_rows", "Gardener Nessa"], ["cart_wheel", "Wheelwright Corbin"],
			["cart_broken", "Examine_harmonia_broken_cart"], ["kneeling_knight", "Examine_harmonia_statue"], ["inn_notice", "Examine_harmonia_inn_notice"]]:
		var who := _who(v, pair[1])
		assert_true(got.has(pair[0]) and who != null, "%s and %s are both there" % pair)
		if got.has(pair[0]) and who != null:
			assert_lt(got[pair[0]].position.distance_to(who.position), 5.0 * T, "%s is by %s" % pair)
	assert_not_null(_who(v, "Hoop Boy Wim").get_node_or_null("Hoop"), "and Wim has his hoop")


func test_nothing_solid_stands_on_a_person_or_a_text() -> void:
	var v := _build([])
	var judged := 0
	for n in v.npcs.get_children():
		if n is Node2D and (n.get("npc_name") != null or str(n.name).begins_with("Examine_")):
			judged += 1
			assert_false(v._prop_blocked.has(Vector2i((n.position / T).floor())), "%s stands in the open" % n.name)
	assert_gt(judged, 15, "control: the village was read")


func test_no_piece_hides_somebody_who_stands_still() -> void:
	var v := _build([])
	var got := _pieces(v)
	for id in got:
		var spr: Sprite2D = got[id].get_node("Sprite")
		var pic := Rect2(got[id].position + spr.position, spr.texture.get_size())
		for n in v.npcs.get_children():
			if n is Node2D and n.get("npc_name") != null and n.position.y < got[id].position.y:
				assert_false(pic.has_point(n.position + Vector2(0, -8)), "%s stands in front of %s" % [id, str(n.npc_name)])


## The staged reveal of the castle puts the party on the lawn's north edge: nothing drawn may stand in front of them.
func test_nothing_is_drawn_over_the_marks_of_the_after_cave_scene() -> void:
	var got := _pieces(_build(["rat_king_defeated"]))
	assert_true(got.has("washing_line"), "control: the washing is out")
	for mark in [Vector2(18.5, 16.5), Vector2(20, 16.5)]:
		var body := Rect2(mark * T + Vector2(-16, -24), Vector2(32, 48))
		for id in got:
			var spr: Sprite2D = got[id].get_node("Sprite")
			assert_false(Rect2(got[id].position + spr.position, spr.texture.get_size()).intersects(body), "%s covers a hero at %s" % [id, str(mark)])


func test_the_bunting_reaches_from_stall_to_stall() -> void:
	var v := _build(["rat_king_defeated", "world1_mordaine_defeated"])
	var bunting: Node2D = _pieces(v).get("bunting")
	assert_not_null(bunting, "control: it hangs")
	if bunting == null:
		return
	var spr: Sprite2D = bunting.get_node("Sprite")
	var left: float = bunting.position.x + spr.position.x
	var stalls: Array = v.props.get_children().filter(func(p): return p is VillageProp and p.kind == VillageProp.Kind.STALL)
	assert_eq(stalls.size(), 2, "control: two market stalls")
	assert_eq([left, left + spr.texture.get_width()], [19 * T, 26 * T], "from the west stall's edge to the east stall's")
	assert_false(v._is_cell_walkable(Vector2i(22, 25)), "the pole stops you")
	assert_true(v._is_cell_walkable(Vector2i(21, 25)) and v._is_cell_walkable(Vector2i(23, 25)), "the flags do not")
