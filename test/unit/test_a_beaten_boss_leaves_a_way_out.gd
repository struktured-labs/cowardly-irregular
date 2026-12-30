extends GutTest

## Beating a dungeon's boss left the party four or five floors down with nothing to do but walk back. A gate to the front door now
## stands near the boss floor's stair once the boss is gone.

const DIR := "res://src/maps/dungeons/"
const CAVES := ["WhisperingCave", "FireDragonCave", "IceDragonCave", "LightningDragonCave", "ShadowDragonCave", "CastleHarmonia", "ContrarianDepths",
	"SuburbanUnderground", "SteampunkMechanism", "AssemblyCore", "RootProcess", "NullChamber"]  # the later worlds' masterite dungeons got the gate too

var _saved: Dictionary = {}
var _party: Array[Dictionary] = []
var _music_world := ""
var _music_area := ""
var _world := 0


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_music_world = SoundManager._current_world_suffix  # a cave's _ready plays its area music, which sets the world the next "boss" resolves to
	_music_area = SoundManager._current_area
	_world = GameState.current_world
	_party = GameState.player_party
	var somebody: Array[Dictionary] = [{"name": "Hero"}]
	GameState.player_party = somebody  # DragonCave reads a beaten boss only for a party


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.player_party = _party
	SoundManager._current_world_suffix = _music_world
	SoundManager._current_area = _music_area
	GameState.current_world = _world


func _boss_floor(stem: String, beaten: bool) -> Node2D:
	var cave: Node2D = (load(DIR + stem + ".gd") as GDScript).new()
	var flag: String = "cave_rat_king_defeated" if stem == "WhisperingCave" else cave.boss_flag_key
	GameState.game_constants["dungeon_flags"] = {flag: beaten}
	GameState.game_constants.erase("%s_skipped" % cave.get("cave_id"))
	cave.current_floor = cave.total_floors
	cave.set_meta("restoring_floor", true)
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	vp.add_child(cave)
	return cave


func _way_out(cave: Node2D) -> AreaTransition:
	return cave.transitions.get_node_or_null("WayOut") as AreaTransition


## Every cell the party can walk to from `start`; the stairs and the boss's cell included.
func _reach(rows: Array, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var todo: Array[Vector2i] = [start]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n: Vector2i = c + d
			if n.y < 0 or n.y >= rows.size() or n.x < 0 or n.x >= str(rows[n.y]).length() or seen.has(n):
				continue
			if str(rows[n.y])[n.x] in "MlGZVFNOW":
				continue
			seen[n] = true
			todo.append(n)
	return seen


func test_no_way_out_while_the_boss_stands() -> void:
	for stem in CAVES:
		assert_null(_way_out(_boss_floor(stem, false)), "%s: walk in, fight, then leave" % stem)


func test_once_beaten_it_stands_where_the_party_can_reach_it() -> void:
	for stem in CAVES:
		var cave := _boss_floor(stem, true)
		var gate := _way_out(cave)
		assert_not_null(gate, "%s has a way out" % stem)
		if gate == null:
			continue
		assert_true(gate.require_interaction, "%s: pressed, never walked into" % stem)
		var rows: Array = cave.floor_layouts[cave.total_floors]
		var cell := Vector2i(gate.position / 32.0)
		assert_true(_reach(rows, Vector2i(cave.spawn_points["boss"] / 32.0)).has(cell), "%s: %s can be walked to from the fight" % [stem, cell])
		for key in ["stairs_down", "boss"]:
			if cave.spawn_points.has(key):
				var gap: Vector2 = (gate.position - cave.spawn_points[key]).abs()
				assert_gte(maxf(gap.x, gap.y), 48.0, "%s: clear of %s" % [stem, key])


## Out by the front door, exactly as if they had walked: same map, same spot, and the next visit starts on floor 1.
func test_it_leads_to_the_front_door() -> void:
	for stem in CAVES:
		var cave := _boss_floor(stem, true)
		var gate := _way_out(cave)
		if gate == null:
			assert_not_null(gate, stem)
			continue
		var went: Array = []
		cave.area_transition.connect(func(map, spawn): went.append([map, spawn]))
		var key := ("whispering_cave" if stem == "WhisperingCave" else str(cave.cave_id)) + "_floor"
		GameState.game_constants[key] = cave.total_floors
		gate.transition_triggered.emit(gate.target_map, gate.target_spawn)
		var door: Array = ["overworld", "cave_entrance"] if stem == "WhisperingCave" else [cave.overworld_exit_map, cave.overworld_exit_spawn]
		assert_eq(went, [door], "%s: outside its own front door" % stem)
		assert_false(GameState.game_constants.has(key), "%s: the next visit starts at the top" % stem)


## In the castle the cell below the gate is rock (cowir-main, 2026-12-28): Confirm has to take it from every floor cell around it, by the
## game's own press.
func test_confirm_takes_it_from_every_floor_cell_around() -> void:
	var from := {Vector2i.LEFT: OverworldPlayer.Direction.RIGHT, Vector2i.RIGHT: OverworldPlayer.Direction.LEFT,
		Vector2i.UP: OverworldPlayer.Direction.DOWN, Vector2i.DOWN: OverworldPlayer.Direction.UP}
	for stem in CAVES:
		var cave := _boss_floor(stem, true)
		var gate := _way_out(cave)
		assert_not_null(gate, stem)
		if gate == null:
			continue
		var went: Array = []
		cave.area_transition.connect(func(map, _spawn): went.append(map))
		var rows: Array = cave.floor_layouts[cave.total_floors]
		var cell := Vector2i(gate.position / 32.0)
		var pressed := 0
		for step: Vector2i in from:
			var at: Vector2i = cell + step
			if not str(rows[at.y])[at.x] in ".i":
				continue
			cave.player.teleport((Vector2(at) + Vector2(0.5, 0.5)) * 32.0)
			cave.player.current_direction = from[step]
			gate._triggered = false
			went.clear()
			for i in 4:
				await get_tree().physics_frame
			cave.controller._on_interaction_requested()
			assert_eq(went.size(), 1, "%s: from %s, facing the gate at %s" % [stem, at, cell])
			pressed += 1
		assert_gt(pressed, 2, "%s: CONTROL: the gate has floor around it (%d cells)" % [stem, pressed])
		if stem == "CastleHarmonia":
			assert_eq(str(rows[cell.y + 1])[cell.x], "M", "CONTROL: in the castle the cell below is rock")


## The stair up to a beaten boss's floor still warned "Boss floor ahead"; it says where the way out is instead.
func test_the_floor_below_stops_warning_of_a_boss_that_is_gone() -> void:
	var judged := 0
	for stem in CAVES:
		if stem == "WhisperingCave":
			continue  # Rat King and annex signs are covered in test_the_first_cave_signs_its_stairs
		for beaten in [false, true]:
			var cave := _boss_floor(stem, beaten)
			var below: Array = cave.floor_layouts.get(cave.total_floors - 1, [])
			if not "".join(PackedStringArray(below)).contains("U"):
				continue  # the Warren's floor 3 has no stair up: you go down to go up, by portal
			judged += 1
			cave.current_floor = cave.total_floors - 1
			cave.tile_map.clear()
			cave._generate_map_for_floor(cave.current_floor)
			for i in 2:
				await get_tree().process_frame
			var says: Array = []
			for n in cave.transitions.get_children():
				if n is Signpost and n.sign_text.begins_with("▲"):
					says.append(n.sign_text)
			assert_eq(says.size(), 1, "%s: CONTROL: one sign at the stair up" % stem)
			if says.is_empty():
				continue
			if beaten:
				assert_eq(says[0], "▲ Floor %d · way out" % cave.total_floors, stem)
			else:
				var warns: String = "▲ %s ⚠" % cave.boss_sign_name if cave.boss_sign_name != "" else "▲ Boss floor ahead ⚠"
				assert_eq(says[0], warns, "%s: CONTROL: the warning while the boss stands" % stem)
	assert_gt(judged, 15, "CONTROL: the stair below the boss was read in most dungeons, beaten and not (%d)" % judged)



## World 1's stairs name the dragon or the Chancellor waiting up there, by the name the fight itself shows.
func test_a_world1_boss_stair_names_who_waits() -> void:
	var monsters: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var named := 0
	for stem in ["FireDragonCave", "IceDragonCave", "LightningDragonCave", "ShadowDragonCave", "CastleHarmonia"]:
		var cave = load("res://src/maps/dungeons/%s.gd" % stem).new()
		var full: String = ""
		if monsters is Dictionary and (monsters as Dictionary).has(cave.boss_id):
			full = str(monsters[cave.boss_id].get("name", ""))
		elif monsters is Array:
			for m in monsters:
				if str(m.get("id", "")) == cave.boss_id:
					full = str(m.get("name", ""))
		assert_ne(cave.boss_sign_name, "", "%s names its boss" % stem)
		assert_true(full.begins_with(cave.boss_sign_name), "%s: '%s' is how the fight names %s ('%s')" % [stem, cave.boss_sign_name, cave.boss_id, full])
		named += 1
		cave.free()
	assert_eq(named, 5, "CONTROL: five caves read")


func test_rivet_row_tunnels_have_no_boss_and_exit_into_town() -> void:
	var cave := _boss_floor("RivetRowTunnels", false)
	assert_eq(cave.boss_id, "", "no fight waits on the second floor")
	cave.current_floor = 1
	cave.tile_map.clear()
	cave._generate_map_for_floor(1)
	var stairs := []
	for n in cave.transitions.get_children():
		if n is Signpost and not n.is_queued_for_deletion():
			if n.sign_text.begins_with("▲") or n.sign_text.begins_with("▼"):
				stairs.append(n.sign_text)
	assert_eq(stairs.size(), 2)
	assert_has(stairs, "▲ Floor 2")
	assert_has(stairs, "▼ Exit to Rivet Row")
