extends GutTest

## Harmonia's trees grew from a 20 px pole to a crown three tiles wide: one drawn over a chest, a door or a person hides it from the player.

var _v: Node2D = null


func before_all() -> void:
	var phase: float = GameState.day_phase
	GameState.day_phase = 0.3
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child(vp)
	_v = (load("res://src/maps/villages/HarmoniaVillage.tscn") as PackedScene).instantiate()
	vp.add_child(_v)
	GameState.day_phase = phase


func after_all() -> void:
	_v.get_parent().free()


func _plants() -> Array:
	return _v.props.get_children().filter(func(p): return p.has_meta("plant"))


func _picture(p: Node2D) -> Rect2:
	var spr: Sprite2D = p.get_node("Sprite")
	return Rect2(p.position + spr.position, spr.texture.get_size())


## What a player looks for: chests, doors, people who stand, things to read and to press.
func _wanted() -> Dictionary:
	var out := {}
	for box in [_v.treasures, _v.transitions, _v.npcs]:
		for n in box.get_children():
			if n is Node2D:
				out["%s (%s)" % [n.name, str(n.get("npc_name"))]] = n.position
	return out


func test_every_plant_has_its_own_picture() -> void:
	var seen := {}
	for p in _plants():
		seen[p.get_meta("plant")] = seen.get(p.get_meta("plant"), 0) + 1
		assert_string_contains(p.art_path, "/harmonia/", "%s is drawn in Harmonia's look" % p.get_meta("plant"))
	assert_gt(_plants().size(), 10, "control: the village is planted")
	assert_eq(seen.get("tree_gold", 0), 1, "one golden tree is a landmark, two are a pattern")


func test_no_crown_hides_what_the_player_looks_for() -> void:
	var wanted := _wanted()
	assert_gt(wanted.size(), 20, "control: there is plenty to hide")
	for p in _plants():
		var pic := _picture(p)
		for who in wanted:
			var at: Vector2 = wanted[who]
			if at.y < p.position.y:
				assert_false(pic.grow(4.0).has_point(at + Vector2(0, -8)), "%s at %s stands in front of %s at %s" % [p.get_meta("plant"), str(p.position), who, str(at)])


func test_plants_stand_on_grass_and_off_the_roads() -> void:
	for p in _plants():
		var cell := Vector2i(floori(p.position.x / 32.0), int(p.position.y / 32.0) - 1)
		assert_true(str(_v._map_rows[cell.y])[cell.x] in "gf.", "%s at %s stands on grass" % [p.get_meta("plant"), str(cell)])


## People on their rounds: a bush on the line stops them, a crown in front of it swallows them again and again.
func test_every_round_is_free_and_in_the_open() -> void:
	var walked := 0
	for n in _v.npcs.get_children():
		if not n.has_method("get_patrol"):
			continue
		var line: Array = n.get_patrol()
		for i in line.size():
			var from: Vector2 = line[i]
			var to: Vector2 = line[(i + 1) % line.size()]
			for t in 41:
				var at: Vector2 = from.lerp(to, t / 40.0)
				walked += 1
				if _v._prop_blocked.has(Vector2i((at / 32.0).floor())):
					assert_true(false, "%s walks into something at %s" % [n.npc_name, str(at)])
					break
				var hidden := _plants().filter(func(p): return at.y < p.position.y and _picture(p).has_point(at + Vector2(0, -8)))
				if not hidden.is_empty():
					assert_true(false, "%s vanishes behind a %s at %s" % [n.npc_name, hidden[0].get_meta("plant"), str(at)])
					break
	assert_gt(walked, 400, "control: the rounds were walked")
