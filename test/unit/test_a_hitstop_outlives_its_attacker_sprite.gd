extends GutTest

## His .922 log: 113 "Lambda capture at index 3 was freed" errors. The hitstop's restore timer captured the attacker sprite, and a sprite freed mid-stop made each call log one.
## The timer now holds a WeakRef. The log count is the evidence; this file reproduces it (arm 2) and pins the shape (arm 3).

const STOP := 0.18
const FIXTURE := preload("res://test/unit/helpers/battle_scene_fixture.gd")

var _saved_scale := 1.0
var _saved_flags: Dictionary = {}


func before_each() -> void:
	_saved_scale = Engine.time_scale
	Engine.time_scale = 1.0
	_saved_flags = (GameState.battle_fx_flags as Dictionary).duplicate()
	GameState.battle_fx_flags["hit_stop"] = true


func after_each() -> void:
	Engine.time_scale = _saved_scale
	GameState.battle_fx_flags = _saved_flags


func _sprite(x: float) -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = SpriteFrames.new()
	s.position = Vector2(x, 0)
	return s


## A heavy stop on a lunging attacker: [scene, attacker, target, the held lunge].
func _stopped() -> Array:
	var scene = FIXTURE.build()
	add_child_autofree(scene)
	var attacker := _sprite(400)
	var target := _sprite(100)
	scene.add_child(attacker)
	scene.add_child(target)
	var lunge := attacker.create_tween()
	lunge.tween_interval(2.0)
	attacker.set_meta("attack_tween", lunge)
	scene._hitstop_seconds = STOP
	scene._apply_hitstop(attacker, target)
	return [scene, attacker, target, lunge]


func test_a_live_attacker_gets_its_lunge_back() -> void:
	var r := _stopped()
	var lunge: Tween = r[3]
	assert_true(lunge.is_valid() and not lunge.is_running(), "CONTROL: the stop held the lunge")
	await wait_seconds(STOP + 0.1)
	assert_true(lunge.is_running(), "the stop ends and the attacker's own lunge resumes")
	assert_eq((r[1] as AnimatedSprite2D).speed_scale, 1.0, "and its animation runs again")


func test_an_attacker_freed_mid_stop_leaves_the_timer_harmless() -> void:
	var r := _stopped()
	var target: AnimatedSprite2D = r[2]
	assert_almost_eq(target.speed_scale, 0.05, 0.001, "CONTROL: the target is frozen by the stop")
	(r[1] as Node).free()
	await wait_seconds(STOP + 0.1)
	assert_eq(target.speed_scale, 1.0, "the timer still ran and thawed the surviving target")


func test_the_restore_timer_captures_no_sprite_parameter() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	var i := src.find("func _apply_hitstop(")
	assert_gt(i, -1, "_apply_hitstop exists")
	var head_end := src.find("\n", i)
	var params: Array = []
	for m in RegEx.create_from_string("(\\w+)\\s*:\\s*Node2D").search_all(src.substr(i, head_end - i)):
		params.append(m.get_string(1))
	assert_eq(params.size(), 2, "CONTROL: the two sprite parameters were read off the signature: %s" % str(params))
	var t := src.find(".timeout.connect(func", i)
	var end := src.find("CONNECT_ONE_SHOT)", t)
	assert_gt(t, -1, "the restore timer is still a lambda")
	assert_gt(end, t, "and ends where it did")
	var body := src.substr(t, end - t)
	for p in params:
		assert_false(RegEx.create_from_string("\\b%s\\b" % p).search(body) != null,
			"the restore timer names `%s`: a sprite freed mid-stop makes every call log 'Lambda capture ... was freed'" % p)
