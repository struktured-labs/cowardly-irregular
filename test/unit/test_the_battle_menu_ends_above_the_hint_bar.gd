extends GutTest

## struktured's 200% frame (cowir-main 26648/26666, measured on .812): the battle command menu was 512x386 at y 324, so it
## ended at 710 with the hint bar at 670, and enemy name tags read through its face. The menu chain now ends above the hint
## bar at every Text Size, and a name tag under an open menu is not drawn.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const BCM := preload("res://src/battle/BattleCommandMenu.gd")
const MENU_WAIT_FRAMES := 240
var _guard
var _saved_scale = null


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	_guard.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _party(n: int) -> Array[Combatant]:
	var out: Array[Combatant] = []
	for nm in ["Hero", "Mira", "Zack", "Vex", "Lyra"].slice(0, n):
		var c := Combatant.new()
		c.initialize({"name": nm, "max_hp": 1948, "max_mp": 132, "attack": 25, "defense": 15, "magic": 12, "speed": 12})
		autofree(c)
		out.append(c)
	return out


## A live battle at `scale`, waited until a command menu is up (bounded); [scene, menu or null].
func _battle_with_menu(scale: float) -> Array:
	GameState.text_size_scale = scale
	var party := _party(5)
	BattleManager.player_party.assign(party)
	var scene = SCENE.instantiate()
	scene.set_party(party)
	add_child_autofree(scene)
	var menu = null
	for f in MENU_WAIT_FRAMES:
		await get_tree().process_frame
		menu = scene.get("active_win98_menu")
		if is_instance_valid(menu) and (menu as Control).size.y > 0.0:
			break
	for f in 4:
		await get_tree().process_frame
	return [scene, menu if is_instance_valid(menu) else null]


func test_the_floor_names_what_this_file_drives() -> void:
	var scene = SCENE.instantiate()
	add_child_autofree(scene)
	assert_true(scene.has_method("menu_floor_y"), "FLOOR: BattleScene.menu_floor_y")
	assert_true(scene.has_method("_hide_name_plates_under_menus"), "FLOOR: BattleScene._hide_name_plates_under_menus")
	var m := Win98Menu.new()
	autofree(m)
	assert_true("screen_floor_y" in m, "FLOOR: Win98Menu.screen_floor_y")


func test_a_menu_y_ends_above_the_floor_and_never_passes_the_top() -> void:
	assert_eq(BCM.menu_y_above_floor(324.0, 386.0, 666.0), 280.0, "his frame: a 386 px menu at 324 rises to end at 666")
	assert_eq(BCM.menu_y_above_floor(161.0, 218.0, 682.0), 161.0, "CONTROL: a menu that already fits is not moved")
	assert_eq(BCM.menu_y_above_floor(400.0, 700.0, 666.0), 30.0, "a menu taller than the band keeps its top row on screen")


## THE DEFECT, on the menu itself: with a floor it ends above it; without one the same menu ends below (the shipped clamp).
func test_a_menu_with_a_floor_ends_above_it() -> void:
	var rows: Array = []
	for i in 7:
		rows.append({"label": "Row %d" % i, "id": "r%d" % i})
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var floor_y: float = vp.y - 60.0
	var loose := Win98Menu.new()
	add_child_autofree(loose)
	loose.setup("Hero", rows, Vector2(300, vp.y - 40.0), "fighter")
	await get_tree().process_frame
	assert_gt(loose.position.y + loose.size.y, floor_y, "CONTROL: with no floor the menu ends at %d, below %d" % [int(loose.position.y + loose.size.y), int(floor_y)])
	var held := Win98Menu.new()
	held.screen_floor_y = floor_y
	add_child_autofree(held)
	held.setup("Hero", rows, Vector2(300, vp.y - 40.0), "fighter")
	await get_tree().process_frame
	assert_lte(held.position.y + held.size.y, floor_y + 0.5, "with a floor the menu ends at %d, above %d" % [int(held.position.y + held.size.y), int(floor_y)])
	assert_eq(held.size, loose.size, "the menu is moved, not shrunk")


## The live battle: at every Text Size the command menu ends above the hint bar.
func test_the_live_command_menu_ends_above_the_hint_bar_at_every_text_size() -> void:
	var bad: Array = []
	var judged := 0
	for s in _presets():
		var b: Array = await _battle_with_menu(float(s))
		assert_not_null(b[1], "CONTROL @%s: a command menu opened" % s)
		if b[1] != null:
			judged += 1
			var m := b[1] as Control
			## Read off the hint bar itself, so a floor that ignores the bar cannot agree with its own mistake.
			var hint := b[0].get_node_or_null("UI/InputHintBar") as Control
			assert_true(hint != null and hint.is_visible_in_tree(), "CONTROL @%s: the hint bar shows" % s)
			var floor_y: float = hint.get_global_rect().position.y - 4.0 if hint else 0.0
			var end_y: float = m.get_global_rect().end.y
			gut.p("    @%s menu %s ends %d, floor %d" % [s, str(m.get_global_rect().size), int(end_y), int(floor_y)])
			assert_eq(float(m.get("screen_floor_y")), floor_y, "@%s the menu carries the battle's floor" % s)
			if end_y > floor_y + 0.5:
				bad.append("@%s the menu ends %d vs the hint bar's floor %d" % [s, int(end_y), int(floor_y)])
		b[0].queue_free()
		await get_tree().process_frame
	assert_gt(judged, 0, "CONTROL: menus were judged")
	assert_eq(bad, [], "the command menu ends above the hint bar:\n%s" % "\n".join(PackedStringArray(bad)))


## A name tag under an open menu is not drawn; it comes back when the menu moves off it.
func test_a_name_tag_under_an_open_menu_is_not_drawn() -> void:
	var b: Array = await _battle_with_menu(1.0)
	assert_not_null(b[1], "CONTROL: a command menu opened")
	if b[1] == null:
		return
	var tag: Control = null
	for sprite in b[0].enemy_sprite_nodes:
		if is_instance_valid(sprite) and sprite.get_node_or_null("NameLabel") != null:
			tag = sprite.get_node("NameLabel")
			break
	assert_not_null(tag, "CONTROL: an enemy carries a name tag")
	if tag == null:
		return
	var menu := b[1] as Control
	var rect: Rect2 = tag.get_global_transform() * Rect2(Vector2.ZERO, tag.size)
	## The tooltip (a sibling, so it stays put when the menu moves) and any start-of-battle bubble also cover a tag; this arm judges the menu alone.
	var tip = menu.get("_tooltip_label")
	if is_instance_valid(tip):
		(tip as Control).visible = false
	for c in b[0].get_children():
		if c is BattleSpeechBubble:
			b[0].remove_child(c)
			c.free()
	menu.global_position = Vector2(-4000, -4000)
	b[0]._hide_name_plates_under_menus()
	assert_eq(tag.self_modulate.a, 1.0, "CONTROL: with the menu away the tag %s is drawn; still covering it: %s" % [str(rect), str(b[0]._bubble_keep_out_rects().filter(func(r): return r is Rect2 and (r as Rect2).intersects(rect)))])
	menu.global_position = rect.position - Vector2(10, 10)
	b[0]._hide_name_plates_under_menus()
	assert_eq(tag.self_modulate.a, 0.0, "under the menu %s the tag %s is not drawn" % [str(menu.get_global_rect()), str(rect)])
	menu.global_position = Vector2(-4000, -4000)
	b[0]._hide_name_plates_under_menus()
	assert_eq(tag.self_modulate.a, 1.0, "and it comes back when the menu moves off it")
