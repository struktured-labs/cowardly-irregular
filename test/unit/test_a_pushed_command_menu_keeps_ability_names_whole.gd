extends GutTest

## CM-97 reopened (struktured 2026-12-16, .910): "the rogue ability menu is still wrapping around strangely, it's just his",
## "maybe because he is furthest left". The front-rank actor's command menu is pushed left off them (menu_clear_of), which left the
## Ability list 113 px beside the enemy panel; floored at 210 it broke names mid-word ("Glacie / s", 8-line rows). Measured in a
## real battle by tools/ability_list_slot_shots.sh. Fix: when the room beside the enemy panel would break a name mid-word, the list covers it.

const MenuScript = preload("res://src/battle/BattleCommandMenu.gd")
const SceneScript = preload("res://src/battle/BattleScene.gd")
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
## Where the probe saw each root: pushed left off the front rank, and at its usual column (the enemy panel ends near 205).
const PUSHED_GAP := 96.0
const USUAL_GAP := 330.0

var _battle_state: RefCounted = null
var _saved_scale = null


func before_each() -> void:
	_battle_state = BattleStateHelper.new()
	_battle_state.snapshot()
	_saved_scale = GameState.text_size_scale
	GameState.text_size_scale = 1.0


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	if _battle_state != null:
		_battle_state.restore()


func _kit_ids(job: String) -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/jobs.json"))
	var jobs: Dictionary = (d as Dictionary).get("jobs", d) if d is Dictionary else {}
	var row: Dictionary = jobs.get(job, {})
	var ids: Array = []
	ids.append_array(row.get("abilities", []))
	for lv in (row.get("abilities_at_level", {}) as Dictionary).values():
		ids.append_array(lv)
	return ids


func _pc(job_id: String, abilities: Array) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = job_id.capitalize() if job_id != "" else "Goblin"
	c.job = {"id": job_id, "abilities": abilities}
	c.max_hp = 500
	c.current_hp = 500
	c.max_mp = 999
	c.current_mp = 999
	c.is_alive = true
	c.current_ap = 2
	return c


## The Ability submenu's rows exactly as BattleCommandMenu builds them for `job` with its whole kit.
func _real_rows(job: String) -> Array:
	var actor := _pc(job, _kit_ids(job))
	var party: Array[Combatant] = [actor]
	BattleManager.player_party.assign(party)
	BattleManager.selection_order.assign(party)
	BattleManager.selection_index = 0
	BattleManager.current_combatant = actor
	BattleManager.enemy_party.assign([_pc("", [])])
	var scene = autofree(SceneScript.new())
	scene.party_members.assign(party)
	scene.test_enemies.assign(BattleManager.enemy_party)
	for n in 2:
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


## `job`'s real Ability list opened from a root `gap` px right of the enemy panel, settled: [root, list, enemy panel].
func _open(job: String, gap: float) -> Array:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var enemies := Control.new()
	enemies.name = "EnemyStatusPanel"
	enemies.position = Vector2(8, 60)
	enemies.size = Vector2(197, 220)
	add_child_autofree(enemies)
	var party := Control.new()
	party.name = "PartyStatusPanel"
	party.position = Vector2(vp.x - 200.0, 40)
	party.size = Vector2(192, 600)
	add_child_autofree(party)
	await get_tree().process_frame
	var rows := _real_rows(job)
	assert_gt(rows.size(), 3, "CONTROL: %s's real Ability list has rows" % job)
	var item := {"label": "Ability", "id": "ability_menu", "submenu": rows}
	var root := Win98Menu.new()
	add_child_autofree(root)
	root.setup(job.capitalize(), [item, {"label": "Defer", "id": "defer"}], Vector2(enemies.get_global_rect().end.x + gap, 300), job)
	await get_tree().process_frame
	await get_tree().process_frame
	root._open_submenu(0, item)
	await get_tree().process_frame
	var sub: Win98Menu = root.submenu
	assert_not_null(sub, "CONTROL: the Ability list opened")
	if sub == null:
		return []
	var last := Vector2.INF
	var still := 0
	for i in 240:
		await get_tree().process_frame
		still = still + 1 if sub.position == last else 0
		last = sub.position
		if still >= 6:
			break
	assert_gte(still, 6, "CONTROL: the list came to rest")
	return [root, sub, enemies]


## Every word of every built name that is wider than its name column, i.e. a name broken mid-word.
func _broken_words(sub: Win98Menu) -> Array:
	var out: Array = []
	for n in sub.find_children("Label", "Label", true, false):
		if (n as Node).get_parent() == null or (n as Node).get_parent().name != "LabelClip":
			continue
		var l := n as Label
		var f: Font = l.get_theme_font("font")
		var px: int = l.get_theme_font_size("font_size")
		for w in l.text.split(" ", false):
			if f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > l.size.x + 0.5:
				out.append("'%s' in '%s' (column %d px)" % [w, l.text, int(l.size.x)])
	return out


func _judge_pushed(job: String) -> void:
	var opened: Array = await _open(job, PUSHED_GAP)
	if opened.is_empty():
		return
	var root: Win98Menu = opened[0]
	var sub: Win98Menu = opened[1]
	var r: Rect2 = sub.get_global_rect()
	gut.p("    %s pushed: root text at %d, list %d..%d, lines %s" % [job, int(root._text_left()), int(r.position.x), int(r.end.x), str(sub._row_line_counts)])
	assert_lt(r.position.x, (opened[2] as Control).get_global_rect().end.x, "%s: with the root pushed left, the list covers the enemy panel" % job)
	## Checked at run time so the file still runs on a tree without the method, and its arms red by name.
	assert_true(root.has_method("_whole_word_width"), "FLOOR: Win98Menu._whole_word_width must exist")
	if root.has_method("_whole_word_width"):
		assert_gte(r.size.x, float(root.call("_whole_word_width", sub.menu_items)), "%s: and is wide enough to keep every word whole (%d)" % [job, int(r.size.x)])
	assert_eq(_broken_words(sub), [], "%s: no name breaks mid-word" % job)
	root.force_close()


func test_the_rogues_list_stays_whole_when_its_menu_is_pushed_left() -> void:
	await _judge_pushed("rogue")


func test_the_mages_list_stays_whole_when_its_menu_is_pushed_left() -> void:
	## The probe's worst case: Catena Fulminis took 8 lines at 210 px.
	await _judge_pushed("mage")


## A push just past the raw threshold: room about 272 px, which holds names at 100% but not necessarily when they scale (cowir-adhoc 35340).
const MILD_GAP := 250.0


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step (%s)" % [p])
	return p


func test_a_pushed_list_keeps_names_whole_at_every_text_size() -> void:
	## Names grow with Text Size, so the room a list needs grows with them: judged at every preset, hard and mild pushes.
	var judged := 0
	var no_room: Array = []
	var presets := _presets()
	for scale in presets:
		GameState.text_size_scale = float(scale)
		for job in ["rogue", "mage"]:
			for gap in [PUSHED_GAP, MILD_GAP]:
				var opened: Array = await _open(job, gap)
				if opened.is_empty():
					continue
				judged += 1
				var root: Win98Menu = opened[0]
				var sub: Win98Menu = opened[1]
				var cell := "%s at %d%%, root %d px right of the enemy panel" % [job, int(float(scale) * 100.0), int(gap)]
				## Option (d) keeps the list off the root's text; where even the whole width left of it cannot hold a word, it must take all of it.
				var legal := minf(root._text_left() - 6.0, root._submenu_right_wall()) - float(root.MENU_SCREEN_MARGIN)
				if root.has_method("_whole_word_width") and float(root.call("_whole_word_width", sub.menu_items)) > legal:
					no_room.append(cell)
					assert_lte(sub.get_global_rect().position.x, float(root.MENU_SCREEN_MARGIN) + 1.0, "%s: no legal room for a whole word, so the list takes all of it" % cell)
				else:
					assert_eq(_broken_words(sub), [], "%s: no name breaks mid-word" % cell)
				(opened[0] as Win98Menu).force_close()
				await get_tree().process_frame
	assert_eq(judged, presets.size() * 4, "CONTROL: every preset was judged for both jobs and both pushes")
	gut.p("    no legal room for a whole word (held for struktured, option d): %s" % str(no_room))
	assert_lt(no_room.size(), judged / 2, "CONTROL: most cells are judged on whole words, not excused (%s)" % str(no_room))


func test_at_the_usual_column_the_list_keeps_off_the_enemy_panel() -> void:
	## CONTROL: the shipped layout at 100% is unchanged; the panel is covered only when the gap is too narrow.
	var opened: Array = await _open("mage", USUAL_GAP)
	if opened.is_empty():
		return
	var r: Rect2 = (opened[1] as Win98Menu).get_global_rect()
	assert_gte(r.position.x, (opened[2] as Control).get_global_rect().end.x + 8.0 - 0.5, "beside a wide gap the list starts right of the enemy panel (starts %d)" % int(r.position.x))
	assert_eq(_broken_words(opened[1]), [], "CONTROL: and its names are whole there too")
	(opened[0] as Win98Menu).force_close()
