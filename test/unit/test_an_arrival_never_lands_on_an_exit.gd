extends GutTest

## The dungeon twin (#787) dropped a re-entering player onto stairs. A village or room arrival has the same shape:
## spawn_player_at teleports and AreaTransition has no arrival grace, so a spawn inside an auto exit fires it at once.
## Every spawn point of every village and interior is driven through the real spawn_player_at, and no exit may fire.

const INTERIORS := "res://src/maps/interiors"
const VILLAGES := "res://src/maps/villages"
## Keys that mark where an exit IS, not where anyone arrives. Each is checked: it must sit on an exit, and nothing may target it.
const ANCHORS := {"exit": "BaseVillage centres the Exit trigger on spawn_points[\"exit\"] (set in BaseVillage._build_derived_layers)"}

var _vp: SubViewport = null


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


func test_nothing_sends_the_player_to_an_exit_anchor() -> void:
	## The other half of the exemption: no source line names an anchor as the spawn a transition delivers to.
	var offenders: Array = []
	var scanned := 0
	for dir in ["res://src/exploration", "res://src/maps/villages", "res://src/maps/interiors", "res://src/maps/dungeons", "res://src"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			scanned += 1
			var lines := FileAccess.get_file_as_string(dir + "/" + f).split("\n")
			for i in lines.size():
				var line: String = lines[i]
				if not (line.contains("target_spawn") or line.contains("spawn_player_at(")):
					continue
				for a in ANCHORS:
					if line.contains('"%s"' % a):
						offenders.append("%s:%d %s" % [f, i + 1, line.strip_edges()])
	assert_gt(scanned, 50, "CONTROL: the source scan read the exploration and map scripts (%d)" % scanned)
	assert_eq(offenders, [], "a transition delivers the player to an exit anchor: %s" % "; ".join(offenders))
