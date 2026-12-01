extends GutTest

## Regression (struktured's 2026-11-30 play log, Infernal Grotto, three times right after plate_engage): "ERROR: Can't change
## this state while flushing queries ... at: area_set_shape_disabled". DungeonMechanics' timed plate rebuilt the floor inside
## its body_entered callback, and the lock and mirror triggers did the same from interact(). The puzzle layer's plate and lever
## were deferred on 2026-10-05/12 (test_a_plate_does_not_rebuild_mid_physics); these, and the Fire cave's brazier, were the siblings left behind.
## A rebuild queue-frees every node in the layer, so "nothing freed during the call, everything replaced a frame later" is
## the rebuild itself, observed, not a proxy for it.

const DUNGEON_DIR := "res://src/maps/dungeons"
const Mechanics = preload("res://src/exploration/DungeonMechanics.gd")

var _saved_constants: Dictionary = {}
var _saved_forced_encounter: bool = false


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_forced_encounter = EncounterSystem.forced_encounter_next_step


func after_each() -> void:
	GameState.game_constants = _saved_constants.duplicate(true)
	EncounterSystem.forced_encounter_next_step = _saved_forced_encounter


## The first dungeon (by file name) whose layouts carry `kind`, standing on that floor: [cave, floor, entry] or [].
func _cave_with(kind: String) -> Array:
	var files: Array = Array(DirAccess.get_files_at(DUNGEON_DIR))
	files.sort()
	for f in files:
		if not str(f).ends_with(".gd"):
			continue
		var script = load(DUNGEON_DIR + "/" + str(f))
		if script == null or not script.can_instantiate():
			continue
		var probe = script.new()
		if not (probe is Node) or not ("floor_layouts" in probe) or not ("_mechanics_layer" in probe):
			if probe is Node:
				probe.free()
			continue
		var entries: Array = _scan(kind, probe.floor_layouts)
		probe.free()
		if entries.is_empty():
			continue
		var entry: Dictionary = entries[0]
		var vp := SubViewport.new()
		vp.size = Vector2i(64, 64)
		add_child_autofree(vp)
		var cave = script.new()
		vp.add_child(cave)
		cave.current_floor = int(entry["floor"])
		cave._generate_map_for_floor(int(entry["floor"]))
		return [cave, int(entry["floor"]), entry]
	return []


func _scan(kind: String, layouts: Dictionary) -> Array:
	match kind:
		"timed_plate":
			return Mechanics.scan_timed_plates(layouts)
		"lock":
			return Mechanics.scan_locks(layouts).filter(func(l): return str(l["resource"]) == "key")
		"mirror":
			return Mechanics.scan_mirror_levers(layouts)
	return []


func _alive(nodes: Array) -> int:
	var n := 0
	for c in nodes:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			n += 1
	return n


func _trigger(mech, cls, key: String, value: String) -> Node:
	for c in mech._container.get_children():
		if is_instance_of(c, cls) and str(c.get(key)) == value:
			return c
	return null


func test_a_timed_plate_rebuilds_after_the_physics_callback_returns() -> void:
	var got := _cave_with("timed_plate")
	assert_false(got.is_empty(), "CONTROL: some dungeon carries a timed plate")
	if got.is_empty():
		return
	var cave = got[0]
	var f: int = got[1]
	await get_tree().process_frame
	EncounterSystem.forced_encounter_next_step = false
	var mech = cave._mechanics_layer
	mech._timed_open_until.clear()
	var before: Array = mech._container.get_children()
	assert_gt(before.size(), 0, "CONTROL: the floor has mechanics nodes for a rebuild to replace")
	mech._on_timed_plate_entered(cave.player, f)
	assert_eq(_alive(before), before.size(), "the timed plate rebuilt the floor inside its body_entered callback (area_set_shape_disabled while flushing)")
	assert_gt(int(mech._timed_open_until.get(f, 0)), Time.get_ticks_msec(), "the plate's timer still starts at once")
	await get_tree().process_frame
	assert_eq(_alive(before), 0, "CONTROL: the deferred rebuild still happens on the next idle step")


func test_a_key_door_opens_after_the_interact_query_returns() -> void:
	var got := _cave_with("lock")
	assert_false(got.is_empty(), "CONTROL: some dungeon carries a key door")
	if got.is_empty():
		return
	var cave = got[0]
	var lock_id: String = str(got[2]["id"])
	await get_tree().process_frame
	EncounterSystem.forced_encounter_next_step = false
	var mech = cave._mechanics_layer
	for pk in Mechanics.scan_pickups(cave.floor_layouts):
		mech._collected[str(pk["id"])] = true
	var trigger := _trigger(mech, Mechanics.LockTrigger, "lock_id", lock_id)
	assert_not_null(trigger, "CONTROL: the door %s has its LockTrigger on this floor" % lock_id)
	if trigger == null:
		return
	var before: Array = mech._container.get_children()
	trigger.interact(cave.player)
	assert_eq(_alive(before), before.size(), "the key door rebuilt the floor inside interact(), which runs in the physics query flush")
	await get_tree().process_frame
	assert_true(bool(mech._opened.get(lock_id, false)), "CONTROL: the deferred open still opens the door")
	assert_eq(_alive(before), 0, "CONTROL: and still rebuilds the floor")


func test_a_mirror_turns_after_the_interact_query_returns() -> void:
	var got := _cave_with("mirror")
	assert_false(got.is_empty(), "CONTROL: some dungeon carries a mirror lever")
	if got.is_empty():
		return
	var cave = got[0]
	var mirror_id: String = str(got[2]["id"])
	await get_tree().process_frame
	EncounterSystem.forced_encounter_next_step = false
	var mech = cave._mechanics_layer
	var was := bool(mech._mirror_state.get(mirror_id, false))
	var trigger := _trigger(mech, Mechanics.MirrorTrigger, "mirror_id", mirror_id)
	assert_not_null(trigger, "CONTROL: the mirror %s has its MirrorTrigger on this floor" % mirror_id)
	if trigger == null:
		return
	var before: Array = mech._container.get_children()
	trigger.interact(cave.player)
	assert_eq(_alive(before), before.size(), "the mirror rebuilt the floor inside interact(), which runs in the physics query flush")
	await get_tree().process_frame
	assert_ne(bool(mech._mirror_state.get(mirror_id, false)), was, "CONTROL: the deferred turn still turns the mirror")
	assert_eq(_alive(before), 0, "CONTROL: and still rebuilds the floor")


func test_a_brazier_lights_after_the_interact_query_returns() -> void:
	var layouts := {1: ["MMMMMMMM", "MF.N.llM", "MMMMMMMM"]}
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	cave.floor_layouts[1] = layouts[1]
	cave.brazier_effects = {}
	vp.add_child(cave)
	cave.current_floor = 1
	cave.tile_map.clear()
	cave._generate_map_for_floor(1)
	await get_tree().process_frame
	EncounterSystem.forced_encounter_next_step = false
	GameState.game_constants.erase("fire_dragon_cave_fire")
	var fire = cave._fire_layer
	var cold := ""
	for b in DungeonFire.scan_braziers(layouts):
		if not bool(b["eternal"]):
			cold = str(b["id"])
		else:
			fire.use_brazier(str(b["id"]))
	assert_true(fire.carrying_flame(), "CONTROL: the eternal brazier gave a flame to carry")
	var trigger := _trigger(fire, DungeonFire.BrazierTrigger, "brazier_id", cold)
	assert_not_null(trigger, "CONTROL: the cold brazier %s has its BrazierTrigger on this floor" % cold)
	if trigger == null:
		return
	var before: Array = fire._container.get_children()
	trigger.interact(cave.player)
	assert_eq(_alive(before), before.size(), "the brazier rebuilt the floor inside interact(), which runs in the physics query flush")
	await get_tree().process_frame
	assert_true(fire.lit_state().has(cold), "CONTROL: the deferred light still lights the brazier")
	assert_eq(_alive(before), 0, "CONTROL: and still rebuilds the floor")
