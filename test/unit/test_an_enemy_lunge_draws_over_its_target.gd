extends GutTest
## Playtest 40647 "Bard over the mimic": EnemySprites draws before PartySprites, so a foe lunging into a hero slid under them.

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")

var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = Engine.time_scale
	Engine.time_scale = 1.0


func after_each() -> void:
	Engine.time_scale = _saved_scale


func _sprite(x: float) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = SpriteFrames.new()
	s.position = Vector2(x, 300)
	return s


## The z a CanvasItem is drawn at: its own, plus each relative parent's.
func _drawn_z(n: Node) -> int:
	var z := 0
	while n is CanvasItem:
		z += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return z


## True when a is drawn above b: a higher z, or the same z and later in tree order.
func _draws_over(a: CanvasItem, b: CanvasItem) -> bool:
	var za := _drawn_z(a)
	var zb := _drawn_z(b)
	return za > zb or (za == zb and b.is_greater_than(a) == false)


func test_a_foe_draws_over_the_hero_it_strikes_then_settles_back() -> void:
	var scene = Fixture.build()
	add_child_autofree(scene)
	var foe := _sprite(300)
	var hero := _sprite(800)
	scene.enemy_sprites.add_child(foe)
	scene.party_sprites.add_child(hero)
	assert_false(_draws_over(foe, hero), "CONTROL: at rest a foe is drawn under the party layer (EnemySprites comes first)")
	scene._animate_melee_attack(foe, hero, null, null)
	await wait_seconds(scene._last_contact_in + 0.03)
	assert_true(_draws_over(foe, hero), "at contact the lunging foe must be drawn OVER the hero it strikes (drawn z %d vs %d)" % [_drawn_z(foe), _drawn_z(hero)])
	## A hitstop PAUSES the lunge (not running, still valid), so wait for the tween to END, not to stop.
	var lunge: Tween = foe.get_meta("attack_tween")
	var t0 := Time.get_ticks_msec()
	while lunge.is_valid() and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
	assert_false(lunge.is_valid(), "CONTROL: the lunge ended (valid %s, running %s)" % [lunge.is_valid(), lunge.is_running()])
	assert_almost_eq(foe.position.x, 300.0, 0.5, "CONTROL: the foe is home")
	assert_eq(foe.z_index, 0, "home again, the foe settles back to its resting z")


func test_a_heros_lunge_keeps_its_own_z() -> void:
	var scene = Fixture.build()
	add_child_autofree(scene)
	var foe := _sprite(300)
	var hero := _sprite(800)
	scene.enemy_sprites.add_child(foe)
	scene.party_sprites.add_child(hero)
	scene._animate_melee_attack(hero, foe, null, null)
	await wait_seconds(scene._last_contact_in + 0.03)
	assert_eq(hero.z_index, 0, "a hero is already drawn over the foes; its lunge leaves z alone")
	assert_true(_draws_over(hero, foe), "a lunging hero is drawn over the foe it strikes")
