extends SceneTree

## Capture the real Ability list after job-folder work: Mage 16 with Cleric
## secondary, in-memory party (no saves). Private Xvfb only; see the .sh wrapper.

const OUT := "res://tmp/battle-menu-folders"
const OUT_ABS := "tmp/battle-menu-folders"


func _init() -> void:
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs and "debug_log_enabled" in gs:
		gs.debug_log_enabled = false
	var hints = load("res://src/ui/TutorialHints.gd")
	if gs and hints and ("HINTS" in hints):
		for id in hints.HINTS.keys():
			gs.game_constants["tutorial_" + str(id)] = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))

	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	_prep_dual_job(gl)
	await gl._start_battle_async(["goblin", "goblin"], true)

	var scene := _find_battle(root)
	var dbg = root.get_node_or_null("DebugLogOverlay")
	if dbg and dbg.has_method("set_enabled"):
		dbg.set_enabled(false)

	var menu = null
	for i in 400:
		await process_frame
		if scene:
			menu = scene.get("active_win98_menu")
		if menu and is_instance_valid(menu) and menu.visible:
			break
	if menu == null or not is_instance_valid(menu):
		print("[SHOT] FAIL: no command menu")
		quit(1)
		return

	await create_timer(0.7).timeout
	_dismiss_toasts()

	var ab_idx := _find_id(menu.menu_items, "ability_menu")
	if ab_idx < 0:
		print("[SHOT] FAIL: no ability_menu row; ids=%s" % [_ids(menu.menu_items)])
		quit(1)
		return
	menu.selected_index = ab_idx
	menu._update_selection()
	menu._do_open_submenu(ab_idx, menu.menu_items[ab_idx])
	await create_timer(0.45).timeout
	if menu.submenu and is_instance_valid(menu.submenu):
		menu.submenu.modulate.a = 1.0
		# Make sure the job folder row is on screen if the list scrolls.
		_reveal_folder(menu.submenu)

	var ability_rows: Array = []
	if menu.submenu and is_instance_valid(menu.submenu):
		ability_rows = menu.submenu.menu_items.duplicate()
	print("[SHOT] ability ids=%s" % [_ids(ability_rows)])
	var folder_id := _first_folder_id(ability_rows)
	if folder_id == "":
		print("[SHOT] FAIL: no job folder row on the Ability list")
		quit(1)
		return

	await _save(OUT_ABS + "/built-ability-list.png")
	print("[SHOT] SCREEN list folder=%s count=%d" % [folder_id, ability_rows.size()])

	await _open_child(menu.submenu, folder_id)
	await create_timer(0.45).timeout
	await _save(OUT_ABS + "/built-job-folder.png")
	print("[SHOT] SCREEN folder open id=%s" % folder_id)

	print("[SHOT] done")
	quit(0)


func _prep_dual_job(gl: Node) -> void:
	## Late-game Mage with Cleric secondary: the same in-memory party the
	## design mockups used. Does not touch any save.
	if gl.party.is_empty():
		push_error("no party")
		return
	var hero = gl.party[0]
	hero.combatant_name = "Mage"
	hero.job_level = 16
	var js = root.get_node_or_null("JobSystem")
	if js:
		js.assign_job(hero, "mage")
		js.assign_secondary_job(hero, "cleric")
	hero.job_level = 16
	hero.current_hp = hero.max_hp
	hero.current_mp = hero.max_mp
	if hero.has_method("record_ability_use"):
		hero.record_ability_use("protect")
		hero.record_ability_use("fire")
	print("[SHOT] hero job=%s secondary=%s folders=%s known=%s" % [
		hero.job.get("id", "") if hero.job else "",
		hero.secondary_job_id,
		hero.get_ability_folders() if hero.has_method("get_ability_folders") else [],
		hero.get_known_abilities() if hero.has_method("get_known_abilities") else [],
	])


func _reveal_folder(submenu: Node) -> void:
	if submenu == null or not is_instance_valid(submenu):
		return
	var idx := -1
	for i in submenu.menu_items.size():
		if str(submenu.menu_items[i].get("id", "")).begins_with("ability_folder_"):
			idx = i
	if idx < 0:
		return
	submenu.selected_index = idx
	if submenu.has_method("_update_selection"):
		submenu._update_selection()
	if submenu.has_method("_scroll_selection_into_view"):
		var container = submenu._get_items_container() if submenu.has_method("_get_items_container") else null
		if container:
			submenu._scroll_selection_into_view(container)


func _open_child(parent_menu: Node, id: String) -> void:
	if parent_menu == null or not is_instance_valid(parent_menu):
		print("[SHOT] WARN: parent died before opening %s" % id)
		return
	var idx := _find_id(parent_menu.menu_items, id)
	if idx < 0:
		print("[SHOT] WARN: no row %s in %s" % [id, _ids(parent_menu.menu_items)])
		return
	parent_menu.selected_index = idx
	parent_menu._update_selection()
	var item: Dictionary = parent_menu.menu_items[idx]
	if item.has("submenu"):
		parent_menu._do_open_submenu(idx, item)
		await process_frame
		await process_frame
		if parent_menu.submenu and is_instance_valid(parent_menu.submenu):
			parent_menu.submenu.modulate.a = 1.0
		await create_timer(0.2).timeout


func _first_folder_id(items: Array) -> String:
	for it in items:
		var id := str(it.get("id", ""))
		if id.begins_with("ability_folder_"):
			return id
	return ""


func _dismiss_toasts() -> void:
	var toast = load("res://src/ui/Toast.gd")
	if toast == null:
		return
	var layers: Array = toast._active_layers if "_active_layers" in toast else []
	for layer in layers:
		if is_instance_valid(layer):
			layer.visible = false
			layer.queue_free()
	toast._active_layers = []


func _ids(items: Array) -> Array:
	var out: Array = []
	for it in items:
		out.append(str(it.get("id", "?")))
	return out


func _find_id(items: Array, id: String) -> int:
	for i in items.size():
		if str(items[i].get("id", "")) == id:
			return i
	return -1


func _save(path: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] SCREEN %s %dx%d" % [path, img.get_width(), img.get_height()])


func _find_battle(node: Node) -> Node:
	if node.has_method("_on_advance_queue_changed") or node.has_method("show_win98_command_menu"):
		return node
	for child in node.get_children():
		var hit := _find_battle(child)
		if hit:
			return hit
	return null
