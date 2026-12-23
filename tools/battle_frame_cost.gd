extends SceneTree

## What ONE battle frame costs, in numbers that do not depend on this box: canvas draw calls, the screens of fill each big rect or
## sprite asks for, and which scripts spend the frame (the TCL ran a grind battle at ~11 fps, cowir-main 37853).
##   tools/battle_frame_cost.sh [--grind | --field | --starts] [--ids=a,b,c]
## Microseconds are THIS box's; read them as shares, not as the TV's.

const SAMPLE_FRAMES := 600
const CALLS := 60


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var ids: Array = ["slime", "bat", "goblin"]
	for a in args:
		if a.begins_with("--ids="):
			ids = Array(a.get_slice("=", 1).split(",", false))
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs == null:
		print("[COST] FAIL: no GameState")
		quit(1)
		return
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in hints.HINTS.keys():
		gs.game_constants["tutorial_" + str(id)] = true
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	gl._close_title_screen()
	await process_frame
	gl._create_party()
	## Uncapped, so the time between two frames is the work one frame takes.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if "--starts" in args:
		await _starts(gl, ids)
		quit(0)
		return
	if "--field" in args:
		gl._start_exploration()
		await create_timer(4.0, true, false, true).timeout
		await _sample("field, standing")
		_fill()
		_scripts()
		quit(0)
		return
	if "--grind" in args:
		root.get_node("AutogrindSystem")._test_disable_persistence = true
		root.get_node("AutobattleSystem")._test_disable_persistence = true
		root.get_node("EncounterSystem").set_enemy_pool(Array(ids, TYPE_STRING, "", null))
		for m in gl.party:  # a party that cannot lose, so the grind is still on when it is sampled
			m.job_level = 99
			m.max_hp = 999999
			m.current_hp = 999999
			m.defense = 99999
			m.magic_defense = 99999
			m.attack = 25  # a few hits an enemy, so there are rounds to watch
			m.magic = 25
		## The same grind every time: no random meta-boss, no stop rule, a fixed seed. Two runs that fought 8 and 23 battles could not be compared.
		seed(193764)
		var ag = root.get_node("AutogrindSystem")
		ag.meta_bosses_enabled = false
		ag.interrupt_rules["hp_threshold"] = 0.0
		ag.interrupt_rules["party_death"] = false
		ag.interrupt_rules["item_depleted"] = false
		ag.interrupt_rules["max_battles"] = 100000
		gl._start_autogrind({"ludicrous_speed": false, "auto_advance": false})
	else:
		await gl._start_battle_async(ids, true)
	var scene: Node = null
	var deadline := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < deadline:
		scene = _find(root)
		if scene != null and root.get_node("BattleManager").enemy_party.size() > 0:
			break
		await process_frame
	if scene == null:
		print("[COST] FAIL: no BattleScene")
		quit(1)
		return
	await create_timer(3.0, true, false, true).timeout
	if "--grind" in args:
		await _watch_actions()
	for k in (4 if "--grind" in args else 1):
		await _sample("grind %d" % (k + 1) if "--grind" in args else "battle at the menu")
	_fill()
	_scripts()
	quit(0)


## Real frame time (uncapped), the renderer's own share, draw calls and nodes; the fill is averaged over the same frames.
func _sample(label: String) -> void:
	var vp := root.get_viewport_rid()
	var gaps: Array[float] = []
	var cpu := 0.0
	var gpu := 0.0
	var calls := 0
	var fill := 0.0
	var fills := 0
	var last := Time.get_ticks_usec()
	for i in SAMPLE_FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		gaps.append(float(now - last) / 1000.0)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		calls += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		if i % 20 == 0:
			var by: Dictionary = {}
			_walk_fill(root, Rect2(Vector2.ZERO, root.get_visible_rect().size), by)
			for k in by:
				fill += by[k][0]
			fills += 1
		last = Time.get_ticks_usec()
	gaps.sort()
	var n := float(SAMPLE_FRAMES)
	print("[COST] %s: frame %.2f ms median, %.2f p95, %.2f worst; render cpu %.2f gpu %.2f; canvas draw calls %d; fill %.2f screens; nodes %d; time_scale %.2f; battle state %s" % [
		label, gaps[SAMPLE_FRAMES / 2], gaps[int(n * 0.95)], gaps[-1], cpu / n, gpu / n, int(calls / n), fill / maxi(fills, 1),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), Engine.time_scale, str(root.get_node("BattleManager").current_state)])


## Five battles built one after another, as a grind builds them, each part timed; then the loader and the figure cache alone.
func _starts(gl: Node, ids: Array) -> void:
	var packed: PackedScene = load("res://src/battle/BattleScene.tscn")
	var enemies: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	for n in 5:
		var t0 := Time.get_ticks_usec()
		var scene = packed.instantiate()
		var made := float(Time.get_ticks_usec() - t0) / 1000.0
		scene.set_script(load("res://tools/battle_start_timed.gd"))
		scene.managed_by_game_loop = true
		scene.set_party(gl.party)
		var rows: Array = []
		for id in ids:
			rows.append((enemies[id] as Dictionary).duplicate(true))
		scene.autogrind_enemy_data = rows
		scene.set_backdrop_source("overworld")
		scene.set_terrain("plains")
		scene.turbo_mode = true
		gl.add_child(scene)
		var f0 := Time.get_ticks_usec()
		await process_frame
		await process_frame
		print("[COST] START %d: instantiate %.1f ms; next two frames %.1f ms" % [n + 1, made, float(Time.get_ticks_usec() - f0) / 1000.0])
		for k in scene.spent:
			print("[COST]   %7.1f ms  %s" % [scene.spent[k], k])
		scene.queue_free()
		for i in 5:
			await process_frame
	var loader = load("res://src/battle/sprites/HybridSpriteLoader.gd")
	var aura = load("res://src/battle/AdvanceAura.gd")
	for pass_n in 2:
		var t := Time.get_ticks_usec()
		var sheets: Array = []
		for m in gl.party:
			sheets.append(loader.load_sprite_frames(null, str(m.job.get("id", "fighter"))))
		var party_ms := float(Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		for id in ids:
			sheets.append(loader.load_monster_sprite_frames(id))
		var monster_ms := float(Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		for f in sheets:
			if f != null and f.has_animation(&"idle"):
				aura.figure_rect_of(f.get_frame_texture(&"idle", 0))
		print("[COST] LOADER pass %d: party sheets %.1f ms, monster sheets %.1f ms, figure_rect_of on their idle frames %.1f ms" % [
			pass_n + 1, party_ms, monster_ms, float(Time.get_ticks_usec() - t) / 1000.0])
		sheets.clear()
		await process_frame


const SLOW_MS := 40.0
const WATCH_BATTLES := 12
const WATCH_MS_MAX := 90000


## A grind as it plays: the fill averaged over frames where an action is executing, and a marker line in the log after every frame
## over SLOW_MS, so the game's own prints just above it name what ran.
func _watch_actions() -> void:
	var bm = root.get_node("BattleManager")
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var sum: Dictionary = {}
	var taken := 0
	var peak := 0.0
	var peak_by: Dictionary = {}
	var slow := 0
	var slow_ms := 0.0
	var all_ms := 0.0
	var last := Time.get_ticks_usec()
	var prev_nodes := 0
	var battles := [0]
	var on_end := func(_victory): battles[0] += 1
	bm.battle_ended.connect(on_end)
	var began := Time.get_ticks_msec()
	var i := -1
	while battles[0] < WATCH_BATTLES and Time.get_ticks_msec() - began < WATCH_MS_MAX:
		i += 1
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) / 1000.0
		all_ms += ms
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if ms > SLOW_MS:
			slow += 1
			slow_ms += ms
			print("[SLOW] frame %d: %.0f ms, state %s, nodes %d (%+d)" % [i, ms, str(bm.current_state), nodes, nodes - prev_nodes])
		prev_nodes = nodes
		if i % 12 == 0 and _find(root) != null and bm.current_state in [bm.BattleState.EXECUTION_PHASE, bm.BattleState.PROCESSING_ACTION]:
			var by: Dictionary = {}
			_walk_fill(root, screen, by)
			var total := 0.0
			for k in by:
				total += by[k][0]
				var row: Array = sum.get(k, [0.0, 0])
				sum[k] = [row[0] + by[k][0], row[1] + by[k][1]]
			taken += 1
			if total > peak:
				peak = total
				peak_by = by
		last = Time.get_ticks_usec()
	bm.battle_ended.disconnect(on_end)
	if battles[0] < WATCH_BATTLES:
		print("[COST] FAIL: only %d of %d battles inside %d s; do not compare this run" % [battles[0], WATCH_BATTLES, WATCH_MS_MAX / 1000])
	print("[COST] ACTIONS: %d battles in %.1f s, %d frames; %d frames over %d ms, %.0f ms of them a battle" % [
		battles[0], all_ms / 1000.0, i + 1, slow, int(SLOW_MS), slow_ms / maxf(float(battles[0]), 1.0)])
	for k in sum:
		sum[k] = [sum[k][0] / maxi(taken, 1), sum[k][1] / maxi(taken, 1)]
	_print_fill("FILL during actions (average of %d frames)" % taken, sum)
	_print_fill("FILL at its peak", peak_by)


## Every visible canvas item's on-screen area in screens, grouped by what draws it, biggest first.
func _fill() -> void:
	var by: Dictionary = {}
	_walk_fill(root, Rect2(Vector2.ZERO, root.get_visible_rect().size), by)
	_print_fill("FILL", by)


func _print_fill(label: String, by: Dictionary) -> void:
	var rows: Array = by.keys()
	rows.sort_custom(func(a, b): return by[a][0] > by[b][0])
	var total := 0.0
	for r in rows:
		total += by[r][0]
	print("[COST] %s: %.2f screens per frame" % [label, total])
	for r in rows.slice(0, 24):
		if by[r][0] >= 0.02:
			print("[COST]   %5.2f screens  x%-3d %s" % [by[r][0], by[r][1], r])


func _walk_fill(n: Node, screen: Rect2, by: Dictionary) -> void:
	for c in n.get_children():
		if c is CanvasLayer and not (c as CanvasLayer).visible:
			continue
		if c is CanvasItem:
			var ci := c as CanvasItem
			if not ci.visible or ci.modulate.a <= 0.0:
				continue
			var local := Rect2()
			if c is Sprite2D and c.texture:
				local = c.get_rect()
			elif c is AnimatedSprite2D and c.sprite_frames and c.sprite_frames.has_animation(c.animation):
				var t: Texture2D = c.sprite_frames.get_frame_texture(c.animation, c.frame)
				if t:
					local = Rect2(-t.get_size() * 0.5 if c.centered else Vector2.ZERO, t.get_size())
			elif c is ColorRect or c is TextureRect or c is NinePatchRect or c is Label or c is RichTextLabel \
					or (c is Panel) or (c is PanelContainer) or c is ProgressBar:
				local = Rect2(Vector2.ZERO, (c as Control).size)
			if local.has_area() and ci.self_modulate.a > 0.0:
				var on: Rect2 = (ci.get_global_transform_with_canvas() * local).intersection(screen)
				if on.has_area():
					var key := "%s %s%s" % [c.get_class(), _named(c), "  [material]" if ci.material != null else ""]
					var row: Array = by.get(key, [0.0, 0])
					by[key] = [row[0] + on.get_area() / screen.get_area(), row[1] + 1]
		_walk_fill(c, screen, by)


## The node's name without its instance numbers, under its nearest scripted owner.
func _named(n: Node) -> String:
	var who := n
	while who != null and who.get_script() == null:
		who = who.get_parent()
	var owner_name := str(who.get_script().resource_path).get_file() if who != null else "?"
	return "%s in %s" % [RegEx.create_from_string("[@0-9]+").sub(str(n.name), "#", true), owner_name]


## Microseconds per call of each script's _process with a zero delta, times how many nodes run it.
func _scripts() -> void:
	var by: Dictionary = {}
	_walk_process(root, by)
	var rows: Array = by.keys()
	rows.sort_custom(func(a, b): return by[a][0] > by[b][0])
	var total := 0.0
	for r in rows:
		total += by[r][0]
	print("[COST] SCRIPT _process: %.0f us per frame in all" % total)
	for r in rows.slice(0, 20):
		print("[COST]   %7.1f us  x%-3d %s" % [by[r][0], by[r][1], r])


func _walk_process(n: Node, by: Dictionary) -> void:
	for c in n.get_children():
		if c.get_script() != null and c.is_processing() and c.can_process() and c.has_method("_process"):
			var t0 := Time.get_ticks_usec()
			for i in CALLS:
				if is_instance_valid(c):
					c._process(0.0)
			var us := float(Time.get_ticks_usec() - t0) / CALLS
			var key := str(c.get_script().resource_path).get_file()
			var row: Array = by.get(key, [0.0, 0])
			by[key] = [row[0] + us, row[1] + 1]
		if is_instance_valid(c):
			_walk_process(c, by)


func _find(n: Node) -> Node:
	if n.get_script() and str(n.get_script().resource_path).ends_with("BattleScene.gd"):
		return n
	for c in n.get_children():
		var f := _find(c)
		if f:
			return f
	return null
