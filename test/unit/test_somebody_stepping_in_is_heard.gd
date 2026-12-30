extends GutTest

## A blow caught by a friend landed on the wrong hero in silence; Diamond names it once a fight, the cover passive only in the log.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const CUE := "beat_steps_in"

var _guard: RefCounted = null
var _formation: int = 0
var _tank: Combatant = null
var _friend: Combatant = null
var _foe: Combatant = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_formation = BattleFormation.current
	_tank = _fighter("Tank", "fighter")
	_friend = _fighter("Friend", "mage")
	_foe = _fighter("Foe", "")
	BattleManager.player_party.assign([_friend, _tank])
	BattleManager.enemy_party.assign([_foe])
	BattleManager.turbo_mode = false


func after_each() -> void:
	BattleFormation.current = _formation
	BattleManager.turbo_mode = false
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _fighter(named: String, job: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": named, "max_hp": 100, "max_mp": 50, "attack": 10, "defense": 5, "magic": 10, "speed": 10})
	if job != "":
		c.job = {"id": job}
	add_child_autofree(c)
	return c


## [who took it, whether the step was heard], for one blow.
func _blow() -> Array:
	SoundManager._sfx_cooldowns.erase(CUE)
	SoundManager._beat_frame_keys.erase(CUE)
	var took: Combatant = BattleManager._maybe_cover_ally(_foe, _friend)
	return [took, SoundManager._sfx_cooldowns.has(CUE)]


func test_it_is_heard_exactly_when_the_tank_steps_in() -> void:
	assert_true(SoundManager._sfx_manifest.has(CUE), "the cue must be authored")
	BattleFormation.current = BattleFormation.DIAMOND
	var stepped := 0
	for i in 120:
		var r := _blow()
		var moved: bool = r[0] == _tank
		stepped += 1 if moved else 0
		assert_eq(r[1], moved, "blow %d: heard %s, stepped in %s" % [i, r[1], moved])
	assert_between(stepped, 10, 90, "CONTROL: about one in three (%d of 120)" % stepped)


func test_a_blow_that_lands_where_it_was_aimed_is_silent() -> void:
	BattleFormation.current = 0
	for i in 20:
		assert_eq(_blow(), [_friend, false], "nobody stepped in")


func test_turbo_stays_quiet() -> void:
	BattleFormation.current = BattleFormation.DIAMOND
	BattleManager.turbo_mode = true
	for i in 60:
		assert_false(_blow()[1], "turbo plays no step")


## The cover passive's own path: it returns before the formation is asked, so it needs its own call.
func test_the_cover_passive_is_heard_too() -> void:
	BattleFormation.current = 0
	_tank.equipped_passives.append("cover_ally")
	_friend.current_hp = 5
	var r := _blow()
	assert_eq(r[0], _tank, "CONTROL: the passive covers a friend near death")
	assert_true(r[1], "and it is heard")
