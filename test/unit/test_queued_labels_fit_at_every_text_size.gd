extends GutTest

## cowir-ai and cowir-main, .941 pictures at 200%: "Attack → G..." twice, one label over the other and both over the party panel. The words grew with Text Size; the card, the step and the edge did not.

const FIXTURE := preload("res://test/unit/helpers/battle_scene_fixture.gd")
var _saved_scale = null
var _saved_pp: Array = []
var _saved_ep: Array = []


func before_each() -> void:
	_saved_scale = GameState.text_size_scale
	_saved_pp = BattleManager.player_party.duplicate()
	_saved_ep = BattleManager.enemy_party.duplicate()


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	Engine.time_scale = 1.0
	BattleManager.player_party.assign(_saved_pp.filter(func(x): return is_instance_valid(x)))
	BattleManager.enemy_party.assign(_saved_ep.filter(func(x): return is_instance_valid(x)))


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _c(n: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 100, "max_mp": 50, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(c)
	return c


## [scene, the live menu, the party panel] with a panel where the game puts it at a large Text Size.
func _rig(menu_at: Vector2) -> Array:
	var scene = FIXTURE.build()
	add_child_autofree(scene)
	scene.test_enemies.assign([_c("Goblin A"), _c("Cave Rat King")] as Array[Combatant])
	scene.party_members.assign([_c("Fighter"), _c("Cleric")] as Array[Combatant])
	Engine.time_scale = 8.0  # no motion: the arms read resting places
	var panel := scene.get_node_or_null("UI/PartyStatusPanel") as Control
	assert_not_null(panel, "CONTROL: the scene has a party panel")
	panel.visible = true
	panel.global_position = Vector2(948, 42)
	panel.size = Vector2(324, 580)
	var menu := Win98Menu.new()
	menu.is_root_menu = true
	scene.add_child(menu)
	menu.position = menu_at
	menu.size = Vector2(500, 240)
	menu.set_max_queue_size(5)
	scene.active_win98_menu = menu
	menu.queue_changed.connect(scene._on_advance_queue_changed)
	return [scene, menu, panel]


const ENTRIES := [
	{"id": "a0", "data": {"target_idx": 0, "action": "attack"}, "label": "Goblin A"},
	{"id": "a1", "data": {"target_idx": 1, "action": "attack"}, "label": "Cave Rat King"},
	{"id": "f1", "data": {"ability_id": "fire", "target_idx": 1, "target_type": "enemy"}, "label": "Cave Rat King"},
	{"id": "fa", "data": {"ability_id": "fire", "target_all": true, "target_type": "enemy"}, "label": "All enemies"},
	{"id": "p1", "data": {"item_id": "potion", "target_idx": 1, "target_type": "ally"}, "label": "Cleric"},
]


## What is wrong with a set of cards: cut words, words covered by the next card, or a card over `edge` or off the screen.
func _faults(cards: AdvanceQueueCards, edge: float) -> Array:
	var bad: Array = []
	var boxes: Array = []
	for c in cards._cards:
		if not c.visible:
			continue
		var l: Label = c.find_child("Text", true, false)
		var px: int = l.get_theme_font_size("font_size")
		var font: Font = l.get_theme_font("font")
		var words := Vector2(font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, font.get_ascent(px))
		var at: Rect2 = l.get_global_rect()
		if words.x > at.size.x + 0.5:
			bad.append("'%s' needs %d px, has %d" % [l.text, words.x, at.size.x])
		boxes.append([l.text, c.get_global_rect(), Rect2(at.position + Vector2(0, (at.size.y - words.y) * 0.5), words)])
	for i in boxes.size():
		var r: Rect2 = boxes[i][1]
		if r.end.x > edge + 0.5 or r.position.x < 0.0 or r.end.y > 720.0 or r.position.y < 0.0:
			bad.append("'%s' leaves the field: %s, edge %d" % [boxes[i][0], r, edge])
		for j in range(i + 1, boxes.size()):
			var over: Vector2 = (boxes[j][1] as Rect2).intersection(boxes[i][2]).size
			if over.y > 1.0 and over.x > 1.0:
				bad.append("'%s' lies %d px over the words '%s'" % [boxes[j][0], over.y, boxes[i][0]])
	return bad


func test_queued_labels_are_whole_and_clear_of_the_party_panel() -> void:
	var seen := {}
	var folded := 0
	var bad: Array = []
	for s in _presets():
		for menu_at in [Vector2(430, 34), Vector2(430, 246), Vector2(430, 440)]:  # a high menu, the Fighter's at 200% with little room below, and a low one that cascades up
			GameState.text_size_scale = float(s)
			var r := _rig(menu_at)
			for e in ENTRIES:
				r[1]._queue_current_action(e)
			for f in 2:
				await get_tree().process_frame
			var cards := r[0].get_node_or_null("AdvanceQueueCards") as AdvanceQueueCards
			assert_eq(cards.card_count(), 5, "CONTROL: five actions, five cards")
			var l: Label = cards._cards[0].find_child("Text", true, false)
			seen[l.get_theme_font_size("font_size")] = true
			for why in _faults(cards, (r[2] as Control).get_global_rect().position.x):
				bad.append("@%s menu at %s: %s" % [s, menu_at, why])
			var shown: Array = cards._cards.filter(func(c): return c.visible)
			var away: int = 5 - shown.size()
			var first: String = (shown[0].find_child("Badge", true, false) as Label).text
			folded += 1 if away > 0 else 0
			if (away > 0) != first.begins_with("+%d" % maxi(1, away)):
				bad.append("@%s menu at %s: %d away, but the first label says '%s'" % [s, menu_at, away, first])
			if shown.size() < 2 or not cards._cards[4].visible:
				bad.append("@%s menu at %s: the newest two do not both show" % [s, menu_at])
			if away == 0 and menu_at.y < 300.0 and (shown[-1] as Control).get_global_rect().end.y > r[0].menu_floor_y() + 0.5:
				bad.append("@%s: the last label covers the hint bar and none folded away" % s)
			r[0].queue_free()
			await get_tree().process_frame
	assert_gt(folded, 0, "CONTROL: a queue too long for the field was seen")
	assert_gt(seen.size(), 2, "the words really grew with Text Size: %s" % [seen.keys()])
	assert_eq(bad, [], "\n".join(PackedStringArray(bad)))


func test_a_running_advance_reads_whole_even_when_it_is_retargeted() -> void:
	var bad: Array = []
	for s in _presets():
		GameState.text_size_scale = float(s)
		var r := _rig(Vector2(430, 34))
		var foes: Array = r[0].test_enemies
		var cards := AdvanceQueueCards.new()
		r[0].add_child(cards)
		var plan: Array = []
		for i in 4:
			plan.append({"type": "attack", "target": foes[0]})
		cards.run_begin(plan, Rect2(860, 480, 80, 120), false)
		await get_tree().process_frame
		for why in _faults(cards, (r[2] as Control).get_global_rect().position.x):
			bad.append("@%s planned: %s" % [s, why])
		var card: PanelContainer = cards._cards[0]
		cards.run_step([foes[1]], true, plan[0])
		await get_tree().process_frame
		var l: Label = card.find_child("Text", true, false)
		assert_string_contains(l.text, "(retarget)", "CONTROL: the step says it was re-aimed")
		var need: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if need > l.size.x + 0.5:
			bad.append("@%s '%s' needs %d px, has %d" % [s, l.text, need, l.size.x])
		r[0].queue_free()
		await get_tree().process_frame
	assert_eq(bad, [], "\n".join(PackedStringArray(bad)))


func test_a_spell_on_everyone_says_so() -> void:
	assert_eq(str(AdvanceQueueCards.describe(ENTRIES[3]["data"], null)["target"]), "All enemies")
	assert_eq(str(AdvanceQueueCards.describe({"ability_id": "cure", "target_all": true, "target_type": "ally"}, null)["target"]), "All allies")
