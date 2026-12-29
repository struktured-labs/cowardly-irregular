extends GutTest

## A boss's ward stands two rounds and hides a weakness. It ended with nothing but a small badge going out, so nobody knew to strike again.

const SCENE := preload("res://src/battle/BattleScene.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _battle = preload("res://test/unit/helpers/battle_state.gd").new()
var _fx_before: Array = []
var _scene: Node = null
var _boss: Combatant = null


func before_each() -> void:
	_battle.snapshot()
	_fx_before = EffectSystem._effects_container.get_children()
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	_scene = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(_scene)
	_boss = Combatant.new()
	_boss.initialize({"name": "Probe", "max_hp": 5000, "max_mp": 200, "attack": 40, "defense": 30, "magic": 40, "speed": 12})
	_boss.elemental_weaknesses.append("fire")
	autofree(_boss)
	var sprite := AnimatedSprite2D.new()
	sprite.position = Vector2(300, 200)
	_scene.add_child(sprite)
	_scene.test_enemies.append(_boss)
	_scene.enemy_sprite_nodes.append(sprite)
	BattleManager.enemy_party.append(_boss)
	_boss.status_removed.connect(_scene._on_status_lapsed.bind(_boss))
	_scene._last_acting_combatant = null


func after_each() -> void:
	for child in EffectSystem._effects_container.get_children():
		if not (child in _fx_before):
			child.free()
	_battle.restore()


func after_all() -> void:
	SoundState.restore()


func _beats() -> Array:
	await get_tree().process_frame
	await get_tree().process_frame
	return _scene._last_change_plan.map(func(p): return str(p["seq"]))


func test_a_ward_that_runs_out_plays_the_wore_off() -> void:
	BattleManager._raise_posture_ward(_boss, "fire_resist", true)
	assert_true(_boss.has_status("fire_ward"), "CONTROL: the ward stands")
	_boss.end_turn()
	assert_eq(await _beats(), [], "it still stands in its second round")
	_boss.end_turn()
	assert_true(_boss.is_weak_to("fire"), "CONTROL: the weakness is open again")
	assert_eq(await _beats(), [SCENE.WORE_OFF_BEAT], "the ward came down unseen and unheard")


func test_a_ward_dispelled_by_a_hero_leaves_the_read_to_the_dispel() -> void:
	BattleManager._raise_posture_ward(_boss, "fire_resist", true)
	_scene._last_acting_combatant = _boss
	_boss.dispel()
	assert_false(_boss.has_status("fire_ward"), "CONTROL: the dispel took it down")
	assert_eq(await _beats(), [], "a dispel already has its own effect")


func test_the_wore_off_has_a_sound() -> void:
	var cues: Array = []
	for phase in FractalFX.load_sequence(SCENE.WORE_OFF_BEAT).get("phases", []):
		cues.append(str((phase as Dictionary).get("sfx", "")))
	assert_true(cues.any(func(c): return c != "" and SoundManager._sfx_manifest.has(c)), "the wore-off is silent: %s" % [cues])
