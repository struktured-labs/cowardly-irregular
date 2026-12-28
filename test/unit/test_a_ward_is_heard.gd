extends GutTest

## A boss's ward changes which spells work for two rounds, and only a log line and a small badge said so.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const CUE := "beat_boss_ward_rise"

var _guard: RefCounted = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	SoundManager._sfx_cooldowns.clear()
	SoundManager._beat_frame_keys.clear()


func after_each() -> void:
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _boss(resists: String = "") -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": "Probe", "max_hp": 5000, "max_mp": 200, "attack": 40, "defense": 30, "magic": 40, "speed": 12})
	if resists != "":
		c.elemental_resistances.append(resists)
	add_child_autofree(c)
	return c


func test_a_ward_going_up_is_heard() -> void:
	assert_true(SoundManager._sfx_manifest.has(CUE), "the cue must be authored")
	var boss := _boss()
	BattleManager._raise_posture_ward(boss, "fire_resist", false)
	assert_true(boss.has_status("fire_ward"), "CONTROL: the ward stands")
	assert_true(SoundManager._sfx_cooldowns.has(CUE), "it went up in silence")


func test_nothing_is_heard_when_nothing_goes_up() -> void:
	BattleManager._raise_posture_ward(_boss("fire"), "fire_resist", false)
	BattleManager._raise_posture_ward(_boss(), "aggress", false)
	assert_false(SoundManager._sfx_cooldowns.has(CUE), "no ward went up")


func test_the_grind_stays_quiet() -> void:
	var boss := _boss()
	BattleManager._raise_posture_ward(boss, "fire_resist", true)
	assert_true(boss.has_status("fire_ward"), "CONTROL: the grind's boss wards too")
	assert_false(SoundManager._sfx_cooldowns.has(CUE), "a grind battle nobody watches must not chime")
