extends GutTest

## struktured 2026-11-30: "maybe we need a cheese animation to pop up on the screen"
## when the Rat King yells Cheese It!. The wedge appears only when the wall can
## actually spawn — a refused recast still gets the title card, not the cheese —
## and the node frees itself after the pop. Turbo and autogrind skip the splash
## so a grind is not waiting on a 1s tween.

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const AURA := preload("res://src/battle/AdvanceAura.gd")

var _guard
var _scene: Node = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()


func after_each() -> void:
	_guard.restore()


func _king() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat King"
	c.max_mp = 99
	c.current_mp = 99
	c.max_hp = 1250
	c.current_hp = 1250
	c.is_alive = true
	c.job = {"id": "cave_rat_king", "abilities": ["cheese_it"]}
	c.set_meta("monster_type", "cave_rat_king")
	return c


func _make_scene() -> Node:
	_scene = Fixture.build()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.turbo_mode = false
	_scene.autogrind_console_mode = false
	return _scene


func _fire(scene: Node, king: Combatant) -> void:
	BattleManager.enemy_party = [king]
	BattleManager.player_party = []
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it"})


func test_the_wedge_pops_when_cheese_it_fires() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	_fire(scene, king)
	await get_tree().process_frame
	var popup := scene.get_node_or_null("UI/CheeseItPopup")
	assert_not_null(popup, "Cheese It! that is allowed raises the cheese wedge")
	if popup:
		assert_not_null(popup.get_node_or_null("Wedge"), "the splash holds the wedge sprite")


func test_a_refused_recast_does_not_raise_the_wedge() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	# Cap is 2; spending it is a refused recast (standing wall / cooldown are the other gates).
	king.set_meta("cheese_it_uses", 2)
	_fire(scene, king)
	await get_tree().process_frame
	assert_null(scene.get_node_or_null("UI/CheeseItPopup"),
		"a refused Cheese It! must not raise the wedge")


func test_the_wedge_frees_itself() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	_fire(scene, king)
	await get_tree().process_frame
	var popup := scene.get_node_or_null("UI/CheeseItPopup")
	assert_not_null(popup, "CONTROL: the wedge spawned so a missing free is about the tween, not a missed spawn")
	if popup != null:
		await wait_for_signal(popup.tree_exited, float(scene.CHEESE_POPUP_SECS) + 1.0)
	assert_false(is_instance_valid(popup), "the wedge frees itself after the pop")


func test_turbo_and_autogrind_skip_the_wedge() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	BattleManager.enemy_party = [king]
	BattleManager.player_party = []
	scene.turbo_mode = true
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it"})
	await get_tree().process_frame
	assert_null(scene.get_node_or_null("UI/CheeseItPopup"), "turbo skips the cheese splash")
	scene.turbo_mode = false
	scene.autogrind_console_mode = true
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it"})
	await get_tree().process_frame
	assert_null(scene.get_node_or_null("UI/CheeseItPopup"), "autogrind skips the cheese splash")


## Playtest 2026-12-26: the wedge stood on the Rat King's head and chest for its whole second.
func test_the_wedge_never_covers_the_king() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = HybridSpriteLoader.load_monster_sprite_frames("cave_rat_king")
	assert_not_null(sprite.sprite_frames, "CONTROL: his sheet loads")
	sprite.position = Vector2(450, 365)
	sprite.set_meta("home_position", sprite.position)
	scene.add_child(sprite)
	scene.enemy_sprite_nodes.clear()
	scene.enemy_sprite_nodes.append(sprite)
	scene._enemy_base_positions.clear()
	scene._enemy_base_positions.append(sprite.position)
	_fire(scene, king)
	var figure: Rect2 = AURA.figure_rect_in_sprite(sprite, &"idle")
	assert_gt(figure.size.y, 100.0, "CONTROL: his figure was measured")
	var home: Vector2 = sprite.get_meta("home_position")
	assert_lt(home.x, 450.0, "CONTROL: he steps back as the wall comes in")
	figure.position += home
	var popup := scene.get_node_or_null("UI/CheeseItPopup") as Node2D
	assert_not_null(popup, "CONTROL: the wedge is up")
	if popup == null:
		return
	var wedge := popup.get_node("Wedge") as Sprite2D
	var drawn: Rect2i = wedge.texture.get_image().get_used_rect()
	assert_eq(float(drawn.end.y) - 32.0, float(scene.CHEESE_WEDGE_FOOT), "the foot the anchor uses is the wedge's own")
	var worst: float = 0.0
	for i in 74:
		scene._cheese_wedge_pose(wedge, scene.CHEESE_POPUP_SCALE, i / 100.0)
		var box: Rect2 = wedge.get_global_transform_with_canvas() * Rect2(Vector2(drawn.position) - Vector2(32, 32), Vector2(drawn.size))
		worst = maxf(worst, box.intersection(figure).size.y)
		assert_gt(box.position.y, 0.0, "the wedge stays on the screen")
	assert_lte(worst, 4.0, "the wedge stays above his crown (%d px into him)" % int(worst))
	assert_almost_eq(popup.get_global_transform_with_canvas().origin.x, figure.get_center().x, 2.0, "and over him, not beside him")
	assert_lt(popup.z_index, 90, "the title card stays readable over it")
