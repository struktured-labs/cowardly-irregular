extends GutTest

## cowir-adhoc's 125%/200% sweep: a dragon's quip bubble drew over "SLIME A", the plate of the enemy above it,
## and the two lines of text read as one garble. A plate under a drawn bubble now hides, as one under a menu does.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const LONG := "Allocating this turn to thinking. Then heat. Then a little more heat, for the record."

var _guard
var _orig_scale := 1.0


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_orig_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _orig_scale
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


## adhoc's sweep fixture first (SLIME A covered at 125%/200%), then a big figure beside small ones.
const ENCOUNTERS := [["slime", "bat", "goblin", "slime", "bat"], ["slime", "goblin", "fire_dragon"]]


func _scene(scale: float, enemies: Array = ENCOUNTERS[0]) -> Node:
	GameState.text_size_scale = scale
	var scene = SCENE.instantiate()
	scene.encounter_enemies = enemies
	add_child_autofree(scene)
	await wait_frames(6)
	return scene


func _plates(scene: Node) -> Array:
	var out: Array = []
	for group in [scene.enemy_sprite_nodes, scene.party_sprite_nodes]:
		for sprite in group:
			if not is_instance_valid(sprite):
				continue
			for tag_name in ["NameLabel", "NamePlate"]:
				var tag := sprite.get_node_or_null(tag_name) as Control
				if tag != null and tag.is_visible_in_tree():
					out.append([sprite, tag])
	return out


func _bubbles(scene: Node) -> Array:
	var out: Array = []
	for c in scene.get_children():
		if c is BattleSpeechBubble and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _clear_bubbles(scene: Node) -> void:
	for b in _bubbles(scene):
		scene.remove_child(b)
		b.free()


func test_the_floor_names_what_this_file_drives() -> void:
	var scene: Node = await _scene(1.0)
	assert_true(scene.has_method("_spawn_quip_bubble"), "FLOOR: BattleScene._spawn_quip_bubble")
	assert_true(scene.has_method("_hide_name_plates_under_menus"), "FLOOR: BattleScene._hide_name_plates_under_menus")
	var probe := BattleSpeechBubble.new()
	assert_true(probe.has_method("drawn_rect"), "FLOOR: BattleSpeechBubble.drawn_rect")
	probe.free()
	assert_gt(scene.enemy_sprite_nodes.size(), 1, "FLOOR: the encounter built several enemies")
	assert_gt(_plates(scene).size(), 1, "FLOOR: the combatants carry name plates")


func test_no_plate_shows_under_a_drawn_bubble_at_any_text_size() -> void:
	var judged := 0
	var bad: Array = []
	for s in _presets():
		for enc in ENCOUNTERS:
			var r: Array = await _judge(float(s), enc)
			judged += int(r[0])
			bad.append_array(r[1])
	## CONTROL: a long line really does reach another combatant's plate somewhere, or this arm judged nothing.
	assert_gt(judged, 0, "CONTROL: some bubble covered some other combatant's plate")
	assert_eq(bad, [], "a plate under a drawn bubble is hidden:\n%s" % "\n".join(PackedStringArray(bad)))


## [plates judged, failures] for every enemy speaking LONG in this encounter at this scale.
func _judge(s: float, enc: Array) -> Array:
	var judged := 0
	var bad: Array = []
	var scene: Node = await _scene(s, enc)
	for speaker in scene.enemy_sprite_nodes + scene.party_sprite_nodes:
		if not is_instance_valid(speaker):
			continue
		_clear_bubbles(scene)
		scene._spawn_quip_bubble(speaker, "Speaker", LONG)
		await wait_frames(5)
		for b in _bubbles(scene):
			var r: Rect2 = (b as BattleSpeechBubble).drawn_rect()
			gut.p("@%s %s: %s bubble %s" % [s, enc, speaker.name, r])
			if not r.has_area():
				continue
			for pair in _plates(scene):
				if pair[0] == speaker:
					continue
				var tag: Control = pair[1]
				## The visible tag is the plate: the label's wide box is empty margin outside it (test_a_nearby_menu_does_not_blank_a_name).
				var seen: Control = (pair[0] as Node).get_node_or_null("NamePlate") as Control
				if seen == null:
					seen = tag
				var tr: Rect2 = seen.get_global_transform() * Rect2(Vector2.ZERO, seen.size)
				if not tr.intersects(r):
					continue
				judged += 1
				if tag.self_modulate.a > 0.0:
					bad.append("@%s %s: '%s' shows under a bubble %s" % [s, enc, (tag as Label).text if tag is Label else String(tag.name), r])
	_clear_bubbles(scene)
	return [judged, bad]


## CONTROL: the plate comes back once the bubble is gone, so hiding is never permanent.
func test_a_plate_returns_when_the_bubble_leaves() -> void:
	var scene: Node = await _scene(2.0)
	## Close the command menu: a plate under it stays hidden by design, and this arm judges only the bubble's cover.
	if is_instance_valid(scene.active_win98_menu):
		scene.active_win98_menu.free()
	scene.active_win98_menu = null
	for s in scene.enemy_sprite_nodes:
		scene._spawn_quip_bubble(s, "Speaker", LONG)
	await wait_frames(5)
	assert_true(_plates(scene).any(func(p): return (p[1] as Control).self_modulate.a == 0.0), "CONTROL: a bubble hid some plate, so its return is judged")
	_clear_bubbles(scene)
	await wait_frames(3)
	for pair in _plates(scene):
		assert_eq((pair[1] as Control).self_modulate.a, 1.0, "'%s' shows again once no bubble covers it" % (pair[1] as Control).name)
