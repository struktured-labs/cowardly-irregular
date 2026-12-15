extends GutTest

## The dungeon twin (#787) dropped a re-entering player onto stairs. A village or room arrival has the same shape:
## spawn_player_at teleports and AreaTransition has no arrival grace, so a spawn inside an auto exit fires it at once.
## Every spawn point of every village and interior is driven through the real spawn_player_at, and no exit may fire.

const INTERIORS := "res://src/maps/interiors"
const VILLAGES := "res://src/maps/villages"
## Keys that mark where an exit IS, not where anyone arrives. Each is checked: it must sit on an exit, and nothing may target it.
const ANCHORS := {"exit": "BaseVillage centres the Exit trigger on spawn_points[\"exit\"] (set in BaseVillage._build_derived_layers)"}

var _vp: SubViewport = null
var _anchor_res := {}


func before_each() -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)


func after_each() -> void:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame


func _scripts(dir: String, suffix: String, skip: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(suffix) and f != skip:
			out.append(dir + "/" + f)
	out.sort()
	return out


func _exits(scene: Node) -> Array:
	var out: Array = []
	for n in scene.find_children("*", "Area2D", true, false):
		if n is AreaTransition:
			out.append(n)
	return out


## Fired exits per spawn key: {key: [exit names]}; also how many keys were driven.
func _drive_arrivals(scene: Node) -> Dictionary:
	var fired: Array = []
	for t in _exits(scene):
		(t as AreaTransition).transition_triggered.connect(func(_m: String, _s: String): fired.append(str(t.name)))
	var player := scene.get("player") as Node2D
	var keys: Array = (scene.get("spawn_points") as Dictionary).keys()
	keys.sort()
	var hits := {}
	var anchors_off: Array = []
	for key in keys:
		if ANCHORS.has(str(key)):
			var p: Vector2 = scene.get("spawn_points")[key]
			var on_exit := false
			for t in _exits(scene):
				on_exit = on_exit or (t as Node2D).global_position.distance_to(p) < 1.0
			if not on_exit:
				anchors_off.append(str(key))
			continue
		player.global_position = Vector2(-4000, -4000)  ## off every zone, so each exit re-arms between arrivals
		for _i in range(3):
			await get_tree().physics_frame
		fired.clear()
		scene.spawn_player_at(str(key))
		for _i in range(4):
			await get_tree().physics_frame
		if not fired.is_empty():
			hits[str(key)] = fired.duplicate()
	return {"hits": hits, "keys": keys.size(), "anchors_off": anchors_off}


func _sweep(paths: Array) -> Dictionary:
	var bad: Array = []
	var keys := 0
	var exits := 0
	for path in paths:
		var scene: Node = load(path).new()
		_vp.add_child(scene)
		await get_tree().process_frame
		if scene.get("player") == null or not scene.has_method("spawn_player_at"):
			scene.free()
			continue
		exits += _exits(scene).size()
		var r: Dictionary = await _drive_arrivals(scene)
		keys += int(r["keys"])
		for k in r["anchors_off"]:
			bad.append("%s: '%s' is exempt as an exit anchor but no exit sits there" % [path.get_file(), k])
		for k in r["hits"]:
			bad.append("%s arriving at '%s' fires %s" % [path.get_file(), k, str(r["hits"][k])])
		scene.free()
		await get_tree().process_frame
	return {"bad": bad, "keys": keys, "exits": exits}


func test_the_detector_hears_an_exit_the_body_is_placed_on() -> void:
	var scene: Node = load(VILLAGES + "/HarmoniaVillage.gd").new()
	_vp.add_child(scene)
	await get_tree().process_frame
	var auto: AreaTransition = null
	for t in _exits(scene):
		if not (t as AreaTransition).require_interaction:
			auto = t
			break
	assert_not_null(auto, "CONTROL: Harmonia has an exit that fires on contact")
	if auto == null:
		return
	var fired: Array = []
	auto.transition_triggered.connect(func(_m: String, _s: String): fired.append(true))
	var player := scene.get("player") as Node2D
	player.global_position = Vector2(-4000, -4000)
	for _i in range(3):
		await get_tree().physics_frame
	player.global_position = auto.global_position
	for _i in range(4):
		await get_tree().physics_frame
	assert_false(fired.is_empty(), "CONTROL: a body placed on %s fires it within four physics frames" % auto.name)


func test_no_village_arrival_fires_an_exit() -> void:
	var r: Dictionary = await _sweep(_scripts(VILLAGES, "Village.gd", "BaseVillage.gd"))
	gut.p("  villages: spawn keys %d, exits %d" % [r["keys"], r["exits"]])
	assert_gt(int(r["keys"]), 10, "CONTROL: village spawn points were driven")
	assert_eq(r["bad"], [], "a village arrival lands on an exit: %s" % "; ".join(r["bad"]))


func test_no_room_arrival_fires_an_exit() -> void:
	var r: Dictionary = await _sweep(_scripts(INTERIORS, "Interior.gd", "BaseInterior.gd"))
	gut.p("  rooms: spawn keys %d, exits %d" % [r["keys"], r["exits"]])
	assert_gt(int(r["keys"]), 10, "CONTROL: room spawn points were driven")
	assert_eq(r["bad"], [], "a room arrival lands on an exit: %s" % "; ".join(r["bad"]))


## A line that sets or calls something named *spawn* with anchor `a`; spawn_points["exit"] / .get / .has only read the anchor.
func _targets_anchor(line: String, a: String) -> bool:
	if not _anchor_res.has(a):
		_anchor_res[a] = RegEx.create_from_string('\\w*spawn\\w*"?\\s*[:=(]\\s*"%s"' % a)
	return (_anchor_res[a] as RegEx).search(line) != null


func _walk(dir: String, exts: Array, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in exts:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(d), exts, out)


func test_the_anchor_scan_tells_a_delivery_from_the_anchor_itself() -> void:
	assert_true(_targets_anchor('\texit_trans.target_spawn = "exit"', "exit"), "CONTROL: a .gd target_spawn line is a delivery")
	assert_true(_targets_anchor('target_spawn = "exit"', "exit"), "CONTROL: a .tscn property line is a delivery")
	assert_true(_targets_anchor('{"target_map": "harmonia_village", "spawn": "exit"}', "exit"), "CONTROL: a JSON spawn field is a delivery")
	assert_true(_targets_anchor('\tscene.spawn_player_at("exit")', "exit"), "CONTROL: a spawn_player_at call is a delivery")
	assert_false(_targets_anchor('\tif char == "X" and not spawn_points.has("exit"):', "exit"), "CONTROL: asking whether the anchor exists is not a delivery")
	assert_false(_targets_anchor('\texit_trans.position = spawn_points.get("exit", Vector2(384, 608))', "exit"), "CONTROL: placing the Exit on the anchor is not a delivery")
	assert_false(_targets_anchor('\t\tspawn_points["exit"] = exit_at', "exit"), "CONTROL: the anchor's own assignment is not a delivery")


func test_nothing_sends_the_player_to_an_exit_anchor() -> void:
	## The other half of the exemption: no script, scene, resource or data file names an anchor as a spawn to deliver to.
	var files: Array = []
	_walk("res://src", ["gd", "tscn", "tres"], files)
	_walk("res://data", ["json"], files)
	var kinds := {}
	for f in files:
		kinds[(f as String).get_extension()] = int(kinds.get((f as String).get_extension(), 0)) + 1
	var offenders: Array = []
	for f in files:
		var lines := FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			for a in ANCHORS:
				if _targets_anchor(lines[i], a):
					offenders.append("%s:%d %s" % [f, i + 1, (lines[i] as String).strip_edges().left(120)])
	gut.p("  anchor scan read %s" % str(kinds))
	assert_gt(int(kinds.get("gd", 0)), 300, "CONTROL: the scan walked src recursively (%d .gd)" % int(kinds.get("gd", 0)))
	assert_gt(int(kinds.get("json", 0)), 20, "CONTROL: the scan read data's JSON (%d)" % int(kinds.get("json", 0)))
	assert_eq(offenders, [], "a transition delivers the player to an exit anchor: %s" % "; ".join(offenders))
