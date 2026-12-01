extends GutTest

## Primary job abilities stay on the Ability list. Every other equipped job
## becomes a folder row inside that list. A custom loadout is a list of
## {name, ability_ids} folders, so a third job later is just one more folder.

const MenuClass = preload("res://src/battle/BattleCommandMenu.gd")


var _saved_enemy: Array = []
var _saved_player: Array = []


func before_each() -> void:
	_saved_enemy = BattleManager.enemy_party.duplicate()
	_saved_player = BattleManager.player_party.duplicate()
	var live_e: Array = []
	for e in BattleManager.enemy_party:
		if is_instance_valid(e):
			live_e.append(e)
	var live_p: Array = []
	for p in BattleManager.player_party:
		if is_instance_valid(p):
			live_p.append(p)
	BattleManager.enemy_party.assign(live_e)
	BattleManager.player_party.assign(live_p)


func after_each() -> void:
	BattleManager.enemy_party.assign(_saved_enemy)
	BattleManager.player_party.assign(_saved_player)


func _dual() -> Combatant:
	var c := Combatant.new()
	add_child_autofree(c)
	c.combatant_name = "Probe"
	c.job = {"id": "fighter_probe", "name": "Fighter", "abilities": ["power_strike"],
		"abilities_at_level": {"3": ["guard_break"]}}
	c.secondary_job = {"id": "mage_probe", "name": "Mage", "abilities": ["fire", "blizzard"]}
	c.secondary_job_id = "mage_probe"
	c.job_level = 1
	c.current_mp = 100
	return c


func _scene_with_enemies(n: int = 2) -> Node:
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	await get_tree().process_frame
	var enemies: Array = []
	for i in n:
		var e := Combatant.new()
		add_child_autofree(e)
		e.combatant_name = "Dummy%d" % i
		e.max_hp = 10
		e.current_hp = 10
		enemies.append(e)
	scene.test_enemies.assign(enemies)
	return scene


func _pc(job_id: String, secondary_id: String = "") -> Combatant:
	var c := Combatant.new()
	add_child_autofree(c)
	c.combatant_name = job_id.capitalize()
	c.max_hp = 30
	c.current_hp = 30
	c.max_mp = 40
	c.current_mp = 40
	assert_true(JobSystem.assign_job(c, job_id), "setup primary %s failed" % job_id)
	if secondary_id != "":
		assert_true(JobSystem.assign_secondary_job(c, secondary_id), "setup secondary %s failed" % secondary_id)
	c.current_hp = c.max_hp
	c.current_mp = c.max_mp
	return c


func _rows(c: Combatant) -> Array:
	var scene = await _scene_with_enemies()
	var menu = MenuClass.new(scene)
	return menu.build_command_menu_items_with_targets(c)


func _ability_submenu(rows: Array) -> Array:
	for r in rows:
		if r is Dictionary and str(r.get("id", "")) == "ability_menu":
			return r.get("submenu", [])
	return []


func _ids(rows: Array) -> Array:
	var out: Array = []
	for r in rows:
		if r is Dictionary:
			out.append(str(r.get("id", "")))
	return out


func _folder_ids(folders: Array) -> Array:
	var out: Array = []
	for f in folders:
		out.append(str((f as Dictionary).get("id", "")))
	return out


func _collect_ability_ids(rows: Array) -> Array[String]:
	var out: Array[String] = []
	for r in rows:
		if not (r is Dictionary):
			continue
		var id := str((r as Dictionary).get("id", ""))
		if id.begins_with("ability_folder_"):
			out.append_array(_collect_ability_ids((r as Dictionary).get("submenu", [])))
			continue
		if id.begins_with("ability_menu_"):
			out.append(id.trim_prefix("ability_menu_"))
	return out


func test_default_folders_keep_primary_inline_and_secondary_in_a_named_folder() -> void:
	var c := _dual()
	var folders: Array = c.get_ability_folders()
	assert_eq(folders.size(), 2, "primary + secondary should be two folders")
	assert_true(bool(folders[0].get("inline", false)), "the primary job stays on the main Ability list")
	assert_false(bool(folders[1].get("inline", true)), "the secondary job is a folder row")
	assert_eq(str(folders[0].get("id", "")), "fighter_probe")
	assert_eq(str(folders[1].get("id", "")), "mage_probe")
	assert_eq(folders[0]["ability_ids"], ["power_strike"] as Array[String],
		"primary kit only on the inline folder at level 1")
	assert_eq(folders[1]["ability_ids"], ["fire", "blizzard"] as Array[String],
		"secondary kit lives in its own folder")
	assert_eq(c.get_known_abilities(), ["power_strike", "fire", "blizzard"] as Array[String],
		"CONTROL: known list is still the flat union")


func test_a_third_folder_just_works() -> void:
	var c := _dual()
	c.set_ability_folders([
		{"id": "fighter_probe", "name": "Fighter", "ability_ids": ["power_strike"], "inline": true},
		{"id": "mage_probe", "name": "Mage", "ability_ids": ["fire"], "inline": false},
		{"id": "song", "name": "Bard", "ability_ids": ["blizzard"], "inline": false},
	])
	var folders: Array = c.get_ability_folders()
	assert_eq(folders.size(), 3, "a custom loadout can carry a third job folder")
	assert_eq(_folder_ids(folders), ["fighter_probe", "mage_probe", "song"])
	assert_true(bool(folders[0].get("inline", false)))
	assert_false(bool(folders[1].get("inline", true)))
	assert_false(bool(folders[2].get("inline", true)))
	assert_eq(folders[2]["ability_ids"], ["blizzard"] as Array[String])


func test_custom_loadout_can_place_any_known_ability_in_any_folder() -> void:
	var c := _dual()
	c.set_ability_folders([
		{"name": "Favorites", "ability_ids": ["fire"], "inline": true},
		{"name": "Fighter", "ability_ids": ["power_strike", "blizzard"], "inline": false},
	])
	var folders: Array = c.get_ability_folders()
	assert_eq(str(folders[0].get("name", "")), "Favorites")
	assert_eq(folders[0]["ability_ids"], ["fire"] as Array[String],
		"a secondary spell can sit on the main list")
	assert_eq(folders[1]["ability_ids"], ["power_strike", "blizzard"] as Array[String],
		"a primary ability can sit in a named folder")


func test_unknown_or_duplicate_ids_are_dropped_and_empty_custom_falls_back() -> void:
	var c := _dual()
	c.set_ability_folders([
		{"name": "Main", "ability_ids": ["power_strike", "power_strike", "cure"], "inline": true},
		{"name": "Empty", "ability_ids": ["cure"], "inline": false},
	])
	var folders: Array = c.get_ability_folders()
	assert_eq(folders.size(), 1, "a folder with only unknown abilities is omitted")
	assert_eq(folders[0]["ability_ids"], ["power_strike"] as Array[String],
		"duplicates and unknown ids (cure is in neither kit) are dropped")
	c.set_ability_folders([])
	var restored: Array = c.get_ability_folders()
	assert_eq(restored.size(), 2, "clearing the custom loadout restores the job default")
	assert_eq(str(restored[1].get("id", "")), "mage_probe")


func test_learned_leftovers_stay_on_the_main_list() -> void:
	var c := _dual()
	c.learn_ability("cure")
	var folders: Array = c.get_ability_folders()
	assert_true((folders[0]["ability_ids"] as Array).has("cure"),
		"a learned ability that is in no equipped job kit stays on the inline list")
	assert_false((folders[1]["ability_ids"] as Array).has("cure"))


func test_an_ability_shared_by_both_jobs_is_not_duplicated() -> void:
	var c := _dual()
	c.job["abilities"] = ["power_strike", "fire"]
	var folders: Array = c.get_ability_folders()
	assert_true((folders[0]["ability_ids"] as Array).has("fire"),
		"the primary keeps a shared ability")
	assert_false((folders[1]["ability_ids"] as Array).has("fire"),
		"the secondary folder must not repeat it")
	var seen: Dictionary = {}
	for f in folders:
		for id in f["ability_ids"]:
			assert_false(seen.has(str(id)), "ability %s appeared in two folders" % id)
			seen[str(id)] = true


func test_save_and_load_keep_a_custom_loadout() -> void:
	var c := _dual()
	c.set_ability_folders([
		{"id": "fav", "name": "Favorites", "ability_ids": ["blizzard"], "inline": true},
		{"id": "mage_probe", "name": "Mage", "ability_ids": ["fire"], "inline": false},
	])
	var data: Dictionary = c.to_dict()
	assert_true(data.has("ability_folders"), "the loadout must be serialized")
	var loaded := Combatant.new()
	add_child_autofree(loaded)
	loaded.from_dict(data)
	# from_dict restores job ids, not the live job dicts; reattach the kits this test uses.
	loaded.job = c.job
	loaded.secondary_job = c.secondary_job
	loaded.secondary_job_id = c.secondary_job_id
	var folders: Array = loaded.get_ability_folders()
	assert_eq(str(folders[0].get("name", "")), "Favorites")
	assert_eq(folders[0]["ability_ids"], ["blizzard"] as Array[String])
	assert_eq(folders[1]["ability_ids"], ["fire"] as Array[String])


func test_ability_menu_shows_primary_rows_and_a_job_folder() -> void:
	var c := _pc("mage", "cleric")
	c.job_level = 1
	var rows: Array = await _rows(c)
	var sub: Array = _ability_submenu(rows)
	assert_gt(sub.size(), 0, "CONTROL: Ability listed rows")
	var direct: Array = _ids(sub)
	assert_true("ability_folder_cleric" in direct, "the secondary job is a folder row inside Ability")
	var cleric_row: Dictionary = {}
	for r in sub:
		if str(r.get("id", "")) == "ability_folder_cleric":
			cleric_row = r
			break
	assert_eq(str(cleric_row.get("label", "")), Combatant.job_display_name_for_id("cleric"))
	assert_true(cleric_row.has("submenu"), "the folder opens a submenu")
	var folder_ids: Array[String] = _collect_ability_ids(cleric_row.get("submenu", []))
	assert_true("cure" in folder_ids or folder_ids.size() > 0, "the Cleric folder holds its kit")
	assert_false("ability_menu_cure" in direct, "secondary abilities must not sit loose on the Ability list")
	# Primary spells stay as direct rows (Ignis is the mage starter).
	assert_true("ability_menu_fire" in direct, "the primary job's abilities stay on the Ability list")
	assert_false("ability_folder_mage" in direct, "the primary job is not buried in a folder")


func test_a_single_job_ability_list_stays_flat() -> void:
	var c := _pc("mage")
	var rows: Array = await _rows(c)
	var sub: Array = _ability_submenu(rows)
	for id in _ids(sub):
		assert_false(str(id).begins_with("ability_folder_"),
			"with no secondary job the Ability list must stay flat, found %s" % id)
	var listed: Array[String] = _collect_ability_ids(sub)
	var known: Array[String] = c.get_known_abilities()
	listed.sort()
	known.sort()
	assert_eq(listed, known, "a single-job Ability list is still the known kit")


func test_command_memory_lands_in_the_job_folder() -> void:
	var c := _pc("mage", "cleric")
	c.current_mp = c.max_mp
	c.last_ability_selection = "ability_menu_cure"
	var menu = MenuClass.new(preload("res://test/unit/helpers/battle_scene_fixture.gd").build())
	var memory: Dictionary = menu._ability_submenu_memory(c)
	assert_eq(str(memory.get("ability_menu", "")), "ability_folder_cleric",
		"remembering a secondary ability should highlight its folder")
	assert_eq(str(memory.get("ability_folder_cleric", "")), "ability_menu_cure",
		"opening the folder should land on the remembered ability")


func test_command_memory_keeps_an_inline_ability_on_the_ability_list() -> void:
	var c := _pc("mage", "cleric")
	c.current_mp = c.max_mp
	c.last_ability_selection = "ability_menu_fire"
	var menu = MenuClass.new(preload("res://test/unit/helpers/battle_scene_fixture.gd").build())
	var memory: Dictionary = menu._ability_submenu_memory(c)
	assert_eq(str(memory.get("ability_menu", "")), "ability_menu_fire")
	assert_false(memory.has("ability_folder_cleric"))
