extends GutTest

## Seen in my own 200% victory frame (2026-11-12): "X: skip" was printed ON the hint bar's text. The prompt rested a
## fixed 58 px above the bottom while its font and the hint bar both grow with Text Size. It is now reserved before the
## cards are placed: at its resting line, lifted clear of the hint bar when the two would meet, and the card column's
## bottom limit follows it. Measured on a REAL BattleScene's built nodes with the overlay settled.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const OverlayScript := preload("res://src/battle/VictoryOverlay.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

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
	assert_gt(p.size(), 2, "CONTROL: the Text Size presets were read")
	return p


func _settled(scale: float, members: int) -> Array:
	GameState.text_size_scale = scale
	var scene = SCENE.instantiate()
	scene.encounter_enemies = ["goblin", "goblin", "goblin"]
	add_child_autofree(scene)
	await wait_frames(6)
	## The game retires the HUD (hint bar included) in _on_battle_ended before any results show; the fixture does the same.
	scene.retire_battle_hud()
	var cr: Array = []
	for i in members:
		cr.append({"name": "Scriptweaver", "job_name": "fighter", "is_alive": true, "exp_gained": 99999,
			"job_exp_before": 40, "exp_to_next": 200, "leveled_up": true, "job_level": 11, "job_exp": 30, "stat_gains": {"HP": 46}})
	var o: Control = OverlayScript.new()
	scene.add_child(o)
	o.build({"char_results": cr, "total_gold": 40, "item_drops": [], "bonuses": [], "injuries": []}, scene)
	o.complete_now()
	await wait_frames(4)
	return [scene, o]


func _cards(o: Node, out: Array) -> void:
	for c in o.get_children():
		if c is Control and (c as Control).find_child("TopLine", true, false) != null:
			out.append(c)
		else:
			_cards(c, out)


func test_the_prompt_and_the_cards_stay_off_the_hint_bar_and_each_other() -> void:
	for scale in _presets():
		var s: Array = await _settled(float(scale), 5)
		var o: Control = s[1]
		var hint := (s[0] as Node).get_node_or_null("UI/InputHintBar") as Control
		assert_not_null(hint, "CONTROL: the hint bar exists at %s" % scale)
		assert_false(hint != null and hint.is_visible_in_tree(), "CONTROL: as in the game, the results open with the hint bar retired (%s)" % scale)
		var prompt := o.get_node_or_null("ContinuePrompt") as Label
		assert_not_null(prompt, "CONTROL: the continue prompt was built at %s" % scale)
		if hint == null or prompt == null:
			continue
		var pr: Rect2 = prompt.get_global_rect()
		assert_gt(pr.size.y, 0.0, "CONTROL: the prompt has a height to judge (%s)" % scale)
		assert_gte(pr.position.y, 0.0, "Text Size %s: the prompt %s is on the screen" % [scale, pr])
		assert_lte(pr.end.y, o.get_viewport_rect().size.y, "Text Size %s: the prompt %s ends on the screen" % [scale, pr])
		var cards: Array = []
		_cards(o, cards)
		assert_eq(cards.size(), 5, "CONTROL: five cards at %s" % scale)
		for card in cards:
			var cr: Rect2 = (card as Control).get_global_rect()
			assert_false(cr.intersects(pr), "Text Size %s: a card %s is on the prompt %s" % [scale, cr, pr])


## At 200% a level-up card's content (89 px) outgrew the fit cap's card height, so each card drew taller than the column spaced it.
func test_no_card_draws_on_the_next_one_at_any_text_size() -> void:
	var judged := 0
	for scale in _presets():
		var s: Array = await _settled(float(scale), 5)
		var o: Control = s[1]
		var cards: Array = []
		_cards(o, cards)
		assert_eq(cards.size(), 5, "CONTROL: five cards at %s" % scale)
		cards.sort_custom(func(a, b): return (a as Control).global_position.y < (b as Control).global_position.y)
		var vp_y: float = o.get_viewport_rect().size.y
		gut.p("ts %s: compact %s ch %.1f (CARD_H*s %.1f, content %.1f) gap %.1f top %.1f bottom_margin %.1f vp %.0f cards %s" % [scale, o._compact, o._ch(),
			OverlayScript.CARD_H * o._cscale, o._card_min_h, o._gap, o._stack_top(), o._bottom_margin(vp_y), vp_y,
			str(cards.map(func(c): return "%.0f+%.0f" % [(c as Control).global_position.y, (c as Control).size.y]))])
		for i in range(cards.size() - 1):
			var a: Rect2 = (cards[i] as Control).get_global_rect()
			var b: Rect2 = (cards[i + 1] as Control).get_global_rect()
			judged += 1
			assert_lte(a.end.y, b.position.y, "Text Size %s: card %d (bottom %.1f) draws on card %d (top %.1f)" % [scale, i, a.end.y, i + 1, b.position.y])
		for c in cards:
			assert_gte((c as Control).size.y, o._ch() - 0.5, "CONTROL: a card is at least the height the column spaced it for (%s)" % scale)
	assert_gt(judged, 0, "card pairs were judged")


func test_at_100_percent_the_prompt_rests_clear_of_the_hint_bar() -> void:
	var s: Array = await _settled(1.0, 5)
	var o: Control = s[1]
	var vp: Vector2 = o.get_viewport_rect().size
	var prompt := o.get_node_or_null("ContinuePrompt") as Label
	assert_not_null(prompt, "CONTROL: the prompt was built")
	if prompt == null:
		return
	## It rests on .792's line unless the hint bar's top is closer, then sits exactly its gap above it. .792 pinned 662; the pixel face's taller line lifts it to 658 (struktured: the face ships at dial 9).
	var hint := (s[0] as Node).get_node_or_null("UI/InputHintBar") as Control
	var rest: float = vp.y - OverlayScript.PROMPT_REST
	if hint != null and hint.is_visible_in_tree():
		rest = minf(rest, hint.get_global_rect().position.y - OverlayScript.PROMPT_GAP - o.get_theme_default_font().get_height(TextScale.scaled(OverlayScript.PROMPT_FONT)))
	assert_almost_eq(prompt.position.y, rest, 1.0, "the prompt rests on .792's line, lifted only as far as the hint bar needs")
	var margin: float = maxf(OverlayScript.STRIP_BOTTOM_MARGIN, vp.y - rest + OverlayScript.PROMPT_GAP + 2.0)
	assert_almost_eq(o._bottom_margin(vp.y), margin, 0.5, "and the column stands clear of the prompt (.792's 64, or more where the prompt lifted)")
	# A default level-up now has three readable lines. The column still has to fit above the prompt.
	var room := vp.y - margin - o._stack_top()
	assert_lte(5.0 * o._ch() + 4.0 * o._gap, room + 0.5)
	var available_gap := (room - 5.0 * o._ch()) / 4.0
	assert_almost_eq(o._gap, minf(available_gap, OverlayScript.CARD_GAP), 0.01, "keep the full gap whenever it fits")
	assert_gte(o._gap, OverlayScript.MIN_CARD_GAP)
	if o._compact:
		assert_false((o.find_child("LvChip", true, false) as Label).visible, "compact cards fold the level into the top row")


func test_with_no_hint_bar_the_prompt_rests() -> void:
	GameState.text_size_scale = 2.0
	var scene = SCENE.instantiate()
	scene.encounter_enemies = ["goblin"]
	add_child_autofree(scene)
	await wait_frames(6)
	var hint := scene.get_node_or_null("UI/InputHintBar") as Control
	assert_not_null(hint, "CONTROL: the hint bar exists to be hidden")
	if hint != null:
		hint.visible = false
	var o: Control = OverlayScript.new()
	scene.add_child(o)
	o.build({"char_results": [], "total_gold": 0, "item_drops": [], "bonuses": [], "injuries": []}, scene)
	o.complete_now()
	await wait_frames(2)
	var prompt := o.get_node_or_null("ContinuePrompt") as Label
	assert_not_null(prompt, "CONTROL: the prompt was built")
	if prompt != null:
		assert_almost_eq(prompt.position.y, o.get_viewport_rect().size.y - OverlayScript.PROMPT_REST, 0.01, "a hidden hint bar lifts nothing")
