extends SceneTree

## Each party member's battle Ability list, opened by real input in a real battle, then walked past both ends.
## Run through tools/ability_list_slot_shots.sh. Args: [--order=job,job,...] [--label=X]. Writes tmp/ability_slots/.

const OUT := "res://tmp/ability_slots"


func _init() -> void:
	await process_frame
	await process_frame
	var order: Array = []
	var label := "default"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--order="):
			order = a.get_slice("=", 1).split(",")
		elif a.begins_with("--label="):
			label = a.get_slice("=", 1)
	var gs = root.get_node_or_null("GameState")
	gs.debug_log_enabled = false
	gs.debug_all_pcs_unlocked = true
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in hints.HINTS.keys():
		gs.game_constants["tutorial_" + str(id)] = true
	DirAccess.make_dir_recursive_absolute(OUT)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	root.get_node("JobSystem").set_dev_full_kits(true, gl.party)
	if not order.is_empty():
		var by_job := {}
		for c in gl.party:
			by_job[str(c.job.get("id", ""))] = c
		var sorted: Array = []
		for j in order:
			sorted.append(by_job[j])
		gl.party.assign(sorted)
	print("[SLOTS] order %s" % [gl.party.map(func(c): return str(c.job.get("id", "")))])
	await gl._start_battle_async(["goblin", "goblin"], true)
	var scene := _find(root)
	var dbg = root.get_node_or_null("DebugLogOverlay")
	if dbg and dbg.has_method("set_enabled"):
		dbg.set_enabled(false)
	var bm = root.get_node("BattleManager")
	## set_dev_full_kits fires a "learned" toast per unlock; they are setup noise and drew over the list being shot.
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.queue_free()
	Toast._active_layers.clear()
	for turn in gl.party.size():
		var menu = null
		for i in 600:
			await process_frame
			menu = scene.get("active_win98_menu")
			if menu and is_instance_valid(menu) and menu.visible and bm.current_combatant != null:
				break
		if menu == null or not is_instance_valid(menu):
			print("[SLOTS] FAIL: no command menu on turn %d" % turn)
			quit(1)
			return
		await create_timer(0.5).timeout
		var actor = bm.current_combatant
		var slot: int = gl.party.find(actor)
		var job := str(actor.job.get("id", ""))
		var tag := "%s_s%d_%s" % [label, slot + 1, job]
		var idx := -1
		for i in menu.menu_items.size():
			if str(menu.menu_items[i].get("id", "")) == "ability_menu":
				idx = i
		while menu.selected_index != idx:
			await _press("ui_down")
		await _press("ui_accept")
		await create_timer(0.5).timeout
		var sub = menu.submenu
		if sub == null or not is_instance_valid(sub):
			print("[SLOTS] FAIL: %s no ability list" % tag)
			quit(1)
			return
		var r: Rect2 = sub.get_global_rect()
		print("[SLOTS] %s root_x=%.0f text_left=%.0f list_x=%.0f list_w=%.0f list_h=%.0f rows=%d visible=%d lines=%s" % [
			tag, menu.global_position.x, menu._text_left(), r.position.x, r.size.x, r.size.y, sub.menu_items.size(),
			sub._max_visible_rows, str(sub._row_line_counts)])
		await _save("%s/%s_0_open.png" % [OUT, tag])
		var n: int = sub.menu_items.size()
		var trail: Array = []
		for k in n + 2:
			await _press("ui_down")
			trail.append("%d@%d" % [sub.selected_index, sub._scroll_offset])
			if k == n - 2 or k == n - 1 or k == n:
				await _save("%s/%s_d%02d.png" % [OUT, tag, k + 1])
		print("[SLOTS] %s down sel@scroll %s" % [tag, " ".join(trail)])
		trail.clear()
		for k in n + 2:
			await _press("ui_up")
			trail.append("%d@%d" % [sub.selected_index, sub._scroll_offset])
			if k == n - 1 or k == n or k == n + 1:
				await _save("%s/%s_u%02d.png" % [OUT, tag, k + 1])
		print("[SLOTS] %s up sel@scroll %s" % [tag, " ".join(trail)])
		await _press("ui_cancel")
		await create_timer(0.3).timeout
		await _press("battle_defer")
		await create_timer(0.5).timeout
	print("[SLOTS] done %s" % label)
	quit(0)


func _press(action: String) -> void:
	for pressed in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame
	await create_timer(0.12).timeout


func _save(path: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)


func _find(node: Node) -> Node:
	if node.has_method("_on_advance_queue_changed"):
		return node
	for child in node.get_children():
		var hit := _find(child)
		if hit:
			return hit
	return null
