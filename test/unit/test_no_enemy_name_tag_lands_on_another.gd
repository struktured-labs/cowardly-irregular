extends GutTest
## 200% slime/bat/goblin frame (cowir-battle, 2027-01-01): SLIME's tag, lifted off the log strip, lay over BAT's tag and HP bar.
## Enemy tags settle lowest first; one that overlaps a tag below rises clear, taking its HP bar along.

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const FRAME := 64

var _guard: RefCounted = null


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()
	BattleManager.enemy_party = []


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func _sprite(at: Vector2) -> AnimatedSprite2D:
	var img := Image.create(FRAME, FRAME, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.add_frame(&"idle", ImageTexture.create_from_image(img))
	var s := AnimatedSprite2D.new()
	s.sprite_frames = frames
	s.animation = &"idle"
	s.position = at
	add_child_autofree(s)
	return s


func _foe(name_text: String) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = name_text
	c.max_hp = 100
	c.current_hp = 100
	autofree(c)
	return c


func _rect(c: Control) -> Rect2:
	return c.get_global_transform() * Rect2(Vector2.ZERO, c.size)


## The tag and its HP bar, as one footprint.
func _foot(scene: Node, spr: Node2D, foe: Combatant) -> Rect2:
	var r := _rect(spr.get_node("NamePlate") as Control)
	for key in ["bar_bg", "bar_fill"]:
		r = r.merge(_rect(scene._enemy_hp_bars[foe][key] as Control))
	return r


func test_a_tag_on_the_one_below_rises_clear_with_its_bar() -> void:
	var scene = load(SCENE).instantiate()
	add_child_autofree(scene)
	var bat := _sprite(Vector2(400, 300))
	var slime := _sprite(Vector2(412, 318))
	var foes := [_foe("BAT"), _foe("SLIME")]
	for pair in [[bat, foes[0]], [slime, foes[1]]]:
		scene._add_sprite_label(pair[0], (pair[1] as Combatant).combatant_name, 40.0)
		scene._create_enemy_hp_bar(pair[1], pair[0])
	scene.enemy_sprite_nodes.assign([bat, slime])
	scene.test_enemies.assign(foes)
	assert_true(_foot(scene, bat, foes[0]).intersects(_foot(scene, slime, foes[1])), "CONTROL: the two tags start overlapping")
	var slime_was := _foot(scene, slime, foes[1])
	var bar_gap := _rect(scene._enemy_hp_bars[foes[0]]["bar_bg"]).position.y - _rect(bat.get_node("NamePlate")).position.y
	scene._settle_enemy_names()
	var bat_foot := _foot(scene, bat, foes[0])
	var slime_foot := _foot(scene, slime, foes[1])
	assert_false(bat_foot.intersects(slime_foot), "BAT's tag and bar %s must clear SLIME's %s" % [bat_foot, slime_foot])
	assert_eq(slime_foot, slime_was, "the lowest tag stays put")
	assert_almost_eq(_rect(scene._enemy_hp_bars[foes[0]]["bar_bg"]).position.y - _rect(bat.get_node("NamePlate")).position.y, bar_gap, 0.5,
		"BAT's HP bar rises with its tag")
	scene._settle_enemy_names()
	assert_eq(_foot(scene, bat, foes[0]), bat_foot, "settling again moves nothing: the lift is idempotent")


func test_tags_apart_are_left_alone() -> void:
	var scene = load(SCENE).instantiate()
	add_child_autofree(scene)
	var a := _sprite(Vector2(300, 300))
	var b := _sprite(Vector2(700, 300))
	var foes := [_foe("GOBLIN"), _foe("SLIME")]
	for pair in [[a, foes[0]], [b, foes[1]]]:
		scene._add_sprite_label(pair[0], (pair[1] as Combatant).combatant_name, 40.0)
		scene._create_enemy_hp_bar(pair[1], pair[0])
	scene.enemy_sprite_nodes.assign([a, b])
	scene.test_enemies.assign(foes)
	var was := [_foot(scene, a, foes[0]), _foot(scene, b, foes[1])]
	scene._settle_enemy_names()
	assert_eq([_foot(scene, a, foes[0]), _foot(scene, b, foes[1])], was, "tags that do not touch do not move")


## cowir-main 41646: a name is read while choosing, so a tag never rises under the open menu; it goes sideways or below instead.
func test_a_tag_never_moves_under_an_open_menu() -> void:
	var scene = load(SCENE).instantiate()
	add_child_autofree(scene)
	var bat := _sprite(Vector2(400, 300))
	var slime := _sprite(Vector2(412, 318))
	var foes := [_foe("BAT"), _foe("SLIME")]
	for pair in [[bat, foes[0]], [slime, foes[1]]]:
		scene._add_sprite_label(pair[0], (pair[1] as Combatant).combatant_name, 40.0)
		scene._create_enemy_hp_bar(pair[1], pair[0])
	scene.enemy_sprite_nodes.assign([bat, slime])
	scene.test_enemies.assign(foes)
	var start := _foot(scene, bat, foes[0])
	## The menu covers everything above BAT's tag and reaches its right: rising or going right would land under it.
	var menu := Rect2(start.position.x + 10.0, 0.0, 800.0, start.position.y)
	assert_false(menu.intersects(start), "CONTROL: the tag starts clear of the menu")
	scene._settle_enemy_names([menu])
	var bat_foot := _foot(scene, bat, foes[0])
	assert_false(bat_foot.intersects(menu), "BAT's tag %s must not move under the menu %s" % [bat_foot, menu])
	assert_false(bat_foot.intersects(_foot(scene, slime, foes[1])), "BAT's tag still clears SLIME's")
	assert_ne(bat_foot.position, start.position, "CONTROL: the tag did move")


func test_with_no_clear_spot_a_tag_stays() -> void:
	var scene = load(SCENE).instantiate()
	add_child_autofree(scene)
	var bat := _sprite(Vector2(400, 300))
	var slime := _sprite(Vector2(412, 318))
	var foes := [_foe("BAT"), _foe("SLIME")]
	for pair in [[bat, foes[0]], [slime, foes[1]]]:
		scene._add_sprite_label(pair[0], (pair[1] as Combatant).combatant_name, 40.0)
		scene._create_enemy_hp_bar(pair[1], pair[0])
	scene.enemy_sprite_nodes.assign([bat, slime])
	scene.test_enemies.assign(foes)
	var start := _foot(scene, bat, foes[0])
	var ring := [Rect2(0, 0, 1280, start.position.y - 1.0), Rect2(0, start.end.y + 60.0, 1280, 400), Rect2(0, 0, start.position.x - 1.0, 720),
		Rect2(start.end.x + 1.0, 0, 800, 720)]
	scene._settle_enemy_names(ring)
	assert_eq(_foot(scene, bat, foes[0]), start, "boxed in by covers, the tag stays rather than hide under one")
