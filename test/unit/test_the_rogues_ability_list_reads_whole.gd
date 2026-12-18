extends GutTest

## struktured 2026-12-13: "rogues ability list had weird truncation or wrap around behavior". The battle half: the real Rogue Ability list and its target lists, every Text Size, with each secondary kit.

const MenuScript = preload("res://src/battle/BattleCommandMenu.gd")
const SceneScript = preload("res://src/battle/BattleScene.gd")
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")

var _battle_state: RefCounted = null
var _saved_scale = null


func before_each() -> void:
	_battle_state = BattleStateHelper.new()
	_battle_state.snapshot()
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	if _battle_state != null:
		_battle_state.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step (%s)" % [p])
	return p


## "" and every job whose base kit a Rogue can borrow as its secondary.
func _secondaries() -> Array:
	var out: Array = [""]
	for id in JobSystem.jobs.keys():
		if str(id) != "rogue" and not ((JobSystem.jobs[id] as Dictionary).get("abilities", []) as Array).is_empty():
			out.append(str(id))
	return out


## A level-99 Rogue, so every level unlock is in the list, borrowing `secondary`'s kit when one is named.
func _rogue(secondary: String) -> Combatant:
	return _actor("rogue", secondary)


## A level-99 `job`, so every one of its own level unlocks is in its list.
func _actor(job_id: String, secondary: String = "") -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = job_id.capitalize()
	c.job = (JobSystem.jobs[job_id] as Dictionary).duplicate(true)
	c.job_level = 99
	if secondary != "":
		c.secondary_job = JobSystem.jobs[secondary]
		c.secondary_job_id = secondary
	c.max_hp = 500
	c.current_hp = 500
	c.max_mp = 999
	c.current_mp = 999
	c.is_alive = true
	c.current_ap = 2
	return c


func _foe(cname: String) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = cname
	c.max_hp = 9999
	c.current_hp = 9999
	c.is_alive = true
	return c


## The Ability submenu's rows exactly as BattleCommandMenu builds them for `actor`.
func _real_rows(actor: Combatant) -> Array:
	var party: Array[Combatant] = [actor]
	BattleManager.player_party.assign(party)
	BattleManager.selection_order.assign(party)
	BattleManager.selection_index = 0
	BattleManager.current_combatant = actor
	BattleManager.enemy_party.assign([_foe("Goblin"), _foe("Glacius, the Frozen Sovereign")])
	var scene = autofree(SceneScript.new())
	scene.party_members.assign(party)
	scene.test_enemies.assign(BattleManager.enemy_party)
	for n in 3:
		var sprite := AnimatedSprite2D.new()
		add_child_autofree(sprite)
		if n == 0:
			scene.party_sprite_nodes.append(sprite)
		else:
			scene.enemy_sprite_nodes.append(sprite)
	add_child_autofree(scene)
	for item in MenuScript.new(scene).build_command_menu_items_with_targets(actor):
		if str((item as Dictionary).get("label", "")).begins_with("Ability") and (item as Dictionary).has("submenu"):
			return (item as Dictionary).get("submenu", [])
	return []


func _name_labels(m: Win98Menu) -> Array:
	var out: Array = []
	for n in m.find_children("Label", "Label", true, false):
		if (n as Node).get_parent() != null and (n as Node).get_parent().name == "LabelClip":
			out.append(n)
	return out


func _one_line_px(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


## What is wrong with one built name label, or "" when the whole label shows.
func _cut(m: Win98Menu, l: Label) -> String:
	## A Label grows to its text, so the room is its LabelClip's when that is narrower.
	var room: float = minf(l.size.x, (l.get_parent() as Control).size.x - l.position.x)
	if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
		return "" if _one_line_px(l) <= room + 0.5 else "'%s' needs %d px on one line, has %d" % [l.text, int(_one_line_px(l)), int(room)]
	if l.get_line_count() > m._row_lines:
		return "'%s' wraps to %d lines, the row holds %d" % [l.text, l.get_line_count(), m._row_lines]
	var f: Font = l.get_theme_font("font")
	var px: int = l.get_theme_font_size("font_size")
	for w in l.text.split(" ", false):
		if f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room + 0.5:
			return "'%s': the word '%s' is wider than the name column (%d)" % [l.text, w, int(room)]
	return ""


func _settle(m: Control) -> void:
	var last := Vector2.INF
	var still := 0
	for i in 240:
		await get_tree().process_frame
		still = still + 1 if m.position == last else 0
		last = m.position
		if still >= 6:
			return


## The Rogue's real command menu where BattleCommandMenu puts it (x = 42%), between BattleScene.tscn's two panels, its Ability list open: [root, list].
func _open(actor: Combatant, scale: float) -> Array:
	GameState.text_size_scale = scale
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var enemies := Control.new()
	enemies.name = "EnemyStatusPanel"
	enemies.position = Vector2(5, 60)
	enemies.size = Vector2(200, 220)
	add_child_autofree(enemies)
	var party := Control.new()
	party.name = "PartyStatusPanel"
	party.position = Vector2(vp.x - 205.0, 40)
	party.size = Vector2(195, 420)
	add_child_autofree(party)
	await get_tree().process_frame
	var item := {"label": "Ability", "id": "ability_menu", "submenu": _real_rows(actor)}
	var root := Win98Menu.new()
	add_child_autofree(root)
	root.setup("Rogue", [item, {"label": "Defer", "id": "defer"}], Vector2(vp.x * 0.42, 300), "rogue")
	await get_tree().process_frame
	await get_tree().process_frame
	root._open_submenu(0, item)
	await get_tree().process_frame
	var sub: Win98Menu = root.submenu
	if sub == null:
		return []
	await _settle(sub)
	return [root, sub]


## Every way the open Rogue list is wrong, as lines naming the size and the kit.
func _faults(root: Win98Menu, sub: Win98Menu, tag: String) -> Array:
	var out: Array = []
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var r: Rect2 = sub.get_global_rect()
	if r.position.x < -0.5 or r.end.x > vp.x + 0.5:
		out.append("%s: the list runs off the screen (%d..%d of %d)" % [tag, int(r.position.x), int(r.end.x), int(vp.x)])
	## Ruling 8 (struktured 2026-12-18): it may cover the command menu's text to keep "Backstab" on one line, never the party panel.
	var party := root.get_tree().root.find_child("PartyStatusPanel", true, false) as Control
	if party and r.end.x > party.get_global_rect().position.x - 8.0 + 0.5:
		out.append("%s: the list runs onto the party panel (ends %d)" % [tag, int(r.end.x)])
	for i in sub._row_line_counts.size():
		if int(sub._row_line_counts[i]) > 1:
			out.append("%s: '%s' takes a second line" % [tag, str(sub.menu_items[i].get("label", ""))])
	for l in _name_labels(sub):
		var why: String = _cut(sub, l as Label)
		if why != "":
			out.append("%s: %s" % [tag, why])
	return out


func test_the_floor_names_every_member_this_file_drives() -> void:
	var m := Win98Menu.new()
	autofree(m)
	for p in ["_row_lines", "_names_whole", "_panel_fill", "style", "submenu", "selected_index", "_scroll_offset", "_max_visible_rows", "menu_items", "_row_line_counts"]:
		assert_true(p in m, "FLOOR: Win98Menu.%s" % p)
	for f in ["setup", "_open_submenu", "_text_left", "_nav_step", "_get_items_container", "_row_top", "force_close"]:
		assert_true(m.has_method(f), "FLOOR: Win98Menu.%s()" % f)
	assert_gt(_secondaries().size(), 5, "FLOOR: a Rogue can borrow several kits (%d)" % _secondaries().size())
	assert_gt(_real_rows(_rogue("")).size(), 5, "FLOOR: BattleCommandMenu builds the Rogue an Ability list to judge")


func test_the_rogues_battle_list_reads_whole_with_any_secondary_at_any_size() -> void:
	var faults: Array = []
	var judged := 0
	for s in _presets():
		for sec in _secondaries():
			var opened: Array = await _open(_rogue(sec), float(s))
			assert_eq(opened.size(), 2, "CONTROL: the list opened at %s with %s" % [s, sec])
			if opened.size() != 2:
				continue
			judged += 1
			faults.append_array(_faults(opened[0], opened[1], "%d%% rogue+%s" % [int(roundf(float(s) * 100.0)), sec if sec != "" else "none"]))
			(opened[0] as Win98Menu).force_close()
			await get_tree().process_frame
	assert_eq(judged, _presets().size() * _secondaries().size(), "CONTROL: every size and kit was judged")
	assert_eq(faults, [], "the Rogue's Ability list:\n%s" % "\n".join(PackedStringArray(faults)))


## adhoc 36047: a borrowed secondary is only that job's BASE kit; its own level unlocks (Summoner's "Summon Surge Protector") are its
## primary's. Ruling 8 is "names fit", so every job's own level-99 list is judged too, at every size.
func test_every_jobs_own_list_reads_whole_at_any_size() -> void:
	var faults: Array = []
	var judged := 0
	var longest := ""
	for s in _presets():
		for job_id in _secondaries():
			if job_id == "":
				continue
			var actor := _actor(job_id)
			var opened: Array = await _open(actor, float(s))
			if opened.size() != 2:
				faults.append("%s at %s: the list did not open" % [job_id, s])
				continue
			judged += 1
			for item in (opened[1] as Win98Menu).menu_items:
				var l := str((item as Dictionary).get("label", ""))
				if l.length() > longest.length():
					longest = l
			faults.append_array(_faults(opened[0], opened[1], "%d%% %s" % [int(roundf(float(s) * 100.0)), job_id]))
			(opened[0] as Win98Menu).force_close()
	assert_eq(judged, _presets().size() * (_secondaries().size() - 1), "CONTROL: every job's own list was judged at every size")
	assert_gt(longest.length(), 30, "CONTROL: the corpus holds a long name (%s)" % longest)
	assert_eq(faults, [], "every job's own Ability list:\n%s" % "\n".join(PackedStringArray(faults)))


## Each ability's target list opens beside the Ability list, on screen and clear of it.
func test_each_target_list_opens_on_screen_beside_the_ability_list() -> void:
	var faults: Array = []
	var opened_lists := 0
	var vp: Vector2 = get_viewport().get_visible_rect().size
	for s in _presets():
		for sec in ["", "scriptweaver"]:
			var opened: Array = await _open(_rogue(sec), float(s))
			if opened.size() != 2:
				continue
			var sub: Win98Menu = opened[1]
			for i in sub.menu_items.size():
				var item: Dictionary = sub.menu_items[i]
				if not item.has("submenu") or bool(item.get("disabled", false)):
					continue
				sub.selected_index = i
				sub._open_submenu(i, item)
				await get_tree().process_frame
				var tl: Win98Menu = sub.submenu
				if tl == null:
					faults.append("%s%%+%s '%s': no target list opened" % [s, sec, item.get("label", "")])
					continue
				await _settle(tl)
				opened_lists += 1
				var t: Rect2 = tl.get_global_rect()
				var a: Rect2 = sub.get_global_rect()
				var tag := "%d%% rogue+%s '%s'" % [int(roundf(float(s) * 100.0)), sec if sec != "" else "none", item.get("label", "")]
				if t.position.x < -0.5 or t.end.x > vp.x + 0.5 or t.position.y < -0.5 or t.end.y > vp.y + 0.5:
					faults.append("%s: the target list runs off the screen (%s)" % [tag, t])
				## A third-level list may rest on its dimmed parent (6e0dea31a), but opaque, so the names under it do not read through.
				if t.intersects(a.grow(-1.0)) and tl._panel_fill.color.a < tl.style.bg.a:
					faults.append("%s: the target list lies over the Ability list see-through (%.2f of %.2f)" % [tag, tl._panel_fill.color.a, tl.style.bg.a])
				tl.queue_free()
				sub.submenu = null
				await get_tree().process_frame
			(opened[0] as Win98Menu).force_close()
			await get_tree().process_frame
	assert_gt(opened_lists, 4, "CONTROL: target lists were opened (%d)" % opened_lists)
	assert_eq(faults, [], "the Rogue's target lists:\n%s" % "\n".join(PackedStringArray(faults)))


## Wrapping the cursor past either end lands on the other end, and that row is in the window.
func test_the_cursor_wraps_onto_a_shown_row() -> void:
	var faults: Array = []
	for s in _presets():
		var opened: Array = await _open(_rogue("scriptweaver"), float(s))
		if opened.size() != 2:
			continue
		var sub: Win98Menu = opened[1]
		var n: int = sub.menu_items.size()
		for start_dir in [[0, -1], [n - 1, 1]]:
			sub.selected_index = int(start_dir[0])
			sub._nav_step(int(start_dir[1]))
			await get_tree().process_frame
			await get_tree().process_frame
			var want: int = n - 1 if int(start_dir[1]) < 0 else 0
			if sub.selected_index != want:
				faults.append("%s%%: from row %d, %+d went to %d, not %d" % [s, start_dir[0], start_dir[1], sub.selected_index, want])
			if sub._max_visible_rows > 0 and (sub.selected_index < sub._scroll_offset or sub.selected_index >= sub._scroll_offset + sub._max_visible_rows + 1):
				faults.append("%s%%: row %d is selected but the window starts at %d" % [s, sub.selected_index, sub._scroll_offset])
		(opened[0] as Win98Menu).force_close()
		await get_tree().process_frame
	assert_eq(faults, [], "cursor wrap:\n%s" % "\n".join(PackedStringArray(faults)))



## CONTROL: the cut check sees a name its LabelClip hides, though the Label itself grew to hold it.
func test_control_a_name_its_clip_hides_is_reported_cut() -> void:
	var opened: Array = await _open(_rogue("scriptweaver"), 1.0)
	assert_eq(opened.size(), 2, "CONTROL: the list opened")
	if opened.size() != 2:
		return
	var sub: Win98Menu = opened[1]
	var l: Label = _name_labels(sub)[0]
	assert_eq(_cut(sub, l), "", "CONTROL: '%s' reads whole before the clip shrinks" % l.text)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	(l.get_parent() as Control).size.x = l.position.x + _one_line_px(l) * 0.5
	assert_gte(l.size.x, _one_line_px(l) - 0.5, "CONTROL: the Label still holds its whole text (%d of %d)" % [int(l.size.x), int(_one_line_px(l))])
	assert_ne(_cut(sub, l), "", "a clip half the name's width is reported as a cut")
	(opened[0] as Win98Menu).force_close()
