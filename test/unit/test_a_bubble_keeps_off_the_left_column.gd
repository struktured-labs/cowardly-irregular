extends GutTest

## cowir-adhoc's 100% sweep: the Fighter's bubble drew over the ENEMIES panel and covered "+0 · Healthy".
## The left column (Enemies, log, turn order) now holds bubbles off the way the party panel always has.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const LONG := "Allocating this turn to thinking. Then heat. Then a little more heat, for the record."

var _guard
var _orig_scale := 1.0
var _orig_time := 1.0


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_orig_scale = float(GameState.text_size_scale)
	_orig_time = Engine.time_scale
	## Bubbles are suppressed at engine 1.0 and up (the 4x rule); speak at the 1x rung.
	Engine.time_scale = 0.25
	BattleSpeechBubble._live.clear()


func after_each() -> void:
	Engine.time_scale = _orig_time
	GameState.text_size_scale = _orig_scale
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _column_right() -> float:
	return float((load("res://src/battle/BattleUIManager.gd") as GDScript).get_script_constant_map().get("LEFT_COLUMN_RIGHT", -1.0))


## The panel's screen rect once laid out and drawn, or an empty rect.
func _drawn(b: BattleSpeechBubble) -> Rect2:
	if not is_instance_valid(b) or b._panel == null or not is_instance_valid(b._panel) or not b._panel.visible:
		return Rect2()
	return Rect2(b._panel.global_position, b._panel.size)


func test_the_floor_names_what_this_file_drives() -> void:
	assert_gt(_column_right(), 0.0, "FLOOR: BattleUIManager.LEFT_COLUMN_RIGHT")
	var probe := BattleSpeechBubble.new()
	assert_true(probe.has_method("_clamped_x"), "FLOOR: BattleSpeechBubble._clamped_x")
	probe.free()
	var scene = SCENE.instantiate()
	assert_true(scene.has_method("_spawn_quip_bubble"), "FLOOR: BattleScene._spawn_quip_bubble")
	scene.free()


## The real battle: every combatant speaks a long line at every Text Size; no drawn bubble enters the column.
func test_no_drawn_bubble_enters_the_left_column_at_any_text_size() -> void:
	var col := _column_right()
	var drawn := 0
	var bad: Array = []
	for s in _presets():
		GameState.text_size_scale = float(s)
		var scene = SCENE.instantiate()
		scene.encounter_enemies = ["slime", "bat", "goblin", "slime", "bat"]
		add_child_autofree(scene)
		await wait_frames(6)
		for speaker in scene.enemy_sprite_nodes + scene.party_sprite_nodes:
			if not is_instance_valid(speaker):
				continue
			BattleSpeechBubble._live.clear()
			for c in scene.get_children():
				if c is BattleSpeechBubble:
					scene.remove_child(c)
					c.free()
			scene._spawn_quip_bubble(speaker, "Speaker", LONG)
			await wait_frames(4)
			for c in scene.get_children():
				if not (c is BattleSpeechBubble) or c.is_queued_for_deletion():
					continue
				var r := _drawn(c)
				if not r.has_area():
					continue
				drawn += 1
				if r.position.x < col - 0.5:
					bad.append("@%s %s: bubble %s starts left of the column edge %d" % [s, speaker.name, r, int(col)])
		scene.queue_free()
		await wait_frames(1)
	assert_gt(drawn, 0, "CONTROL: bubbles were drawn and judged")
	assert_eq(bad, [], "no bubble draws over the left column:\n%s" % "\n".join(PackedStringArray(bad)))


## adhoc's shape: a party speaker whose bubble slides left past the open command menu still stops at the column, and is DRAWN.
func test_a_bubble_sliding_past_the_menu_stops_at_the_column_and_is_drawn() -> void:
	var col := _column_right()
	var host := Control.new()
	add_child_autofree(host)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	host.size = vp
	## The menu sits just left of the speaker, as the battle command menu does, so the slide goes left.
	var band := Rect2(vp.x * 0.45, vp.y * 0.35, vp.x * 0.3, vp.y * 0.4)
	var anchor := Vector2(vp.x * 0.8, vp.y * 0.5)
	var b := BattleSpeechBubble.spawn(host, anchor, "Fighter", LONG, Color.WHITE, 30.0, "", false, 0.0,
		BattleSpeechBubble.TOP_MARGIN, func() -> Array: return [band])
	assert_not_null(b, "CONTROL: the bubble spawned")
	if b == null:
		return
	await wait_frames(4)
	var r := _drawn(b)
	assert_true(r.has_area(), "the bubble is drawn, not left waiting: the column narrows its room, it never swallows a line")
	assert_gte(r.position.x, col - 0.5, "the bubble %s stops at the column edge %d" % [str(r), int(col)])
	assert_false(r.intersects(band), "and it still keeps off the menu %s" % str(band))
