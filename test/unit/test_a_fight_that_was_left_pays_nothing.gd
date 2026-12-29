extends GutTest

## cowir-controller 40212: Back during a running autogrind frees the fight's scene, and the fight's own continuation then met freed foes. "Nobody alive" read as a win: three script errors, and a stop that was paid as a victory.
## cowir-main 40213: the unfinished fight gives nothing.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
var _guard
var _hero: Combatant
var _foes: Array = []
var _ends: Array = []
var _gold := 0


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_gold = GameState.party_gold
	_hero = _c("Hero")
	_hero.job = {"id": "fighter", "abilities": []}
	_foes = []
	for i in 2:
		var f := Combatant.new()
		f.initialize({"name": "Goblin %d" % i, "max_hp": 30, "max_mp": 5, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
		f.set_meta("monster_type", "goblin")
		add_child(f)
		_foes.append(f)
	BattleManager.player_party.assign([_hero])
	BattleManager.enemy_party.assign(_foes)
	BattleManager.all_combatants.assign([_hero] + _foes)
	BattleManager.current_state = BattleManager.BattleState.PROCESSING_ACTION
	BattleManager.current_round = 1
	BattleManager._win_condition = {}
	BattleManager._first_damage_phase = 1
	BattleManager._execution_phase_count = 1
	BattleManager.turbo_mode = true
	_ends = []
	BattleManager.battle_ended.connect(_ended)


func after_each() -> void:
	BattleManager.battle_ended.disconnect(_ended)
	for f in _foes:
		if is_instance_valid(f):
			f.free()
	GameState.party_gold = _gold
	_guard.restore()


func _ended(won: bool) -> void:
	_ends.append(won)


func _c(n: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 100, "max_mp": 20, "attack": 20, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(c)
	return c


func test_a_fight_whose_foes_were_freed_is_left_not_won() -> void:
	var exp: int = _hero.job_exp
	var bag: Dictionary = _hero.inventory.duplicate(true)
	for f in _foes:
		f.free()
	assert_true(BattleManager._check_victory_conditions(), "the fight's own loop stops here")
	assert_eq(_ends, [], "nobody is told it ended, so nothing is settled for it")
	assert_eq(BattleManager.current_state, BattleManager.BattleState.INACTIVE, "and no battle is left running")
	assert_eq(GameState.party_gold, _gold, "no gold")
	assert_eq(_hero.job_exp, exp, "no EXP")
	assert_eq(_hero.inventory, bag, "no items")
	assert_false(BattleManager._one_shot_achieved, "and no one-shot")


func test_a_fight_that_was_really_won_still_pays() -> void:
	for f in _foes:
		f.current_hp = 0
		f.is_alive = false
	assert_true(BattleManager._check_victory_conditions())
	assert_eq(_ends, [true], "CONTROL: beaten foes are a win")
	assert_gt(GameState.party_gold, _gold, "CONTROL: and goblins pay gold")


func test_one_freed_foe_among_beaten_ones_does_not_break_the_win() -> void:
	_foes[0].free()
	_foes[1].current_hp = 0
	_foes[1].is_alive = false
	assert_true(BattleManager._check_victory_conditions())
	assert_eq(_ends, [true], "the foe still on the roster was beaten")
	assert_gt(GameState.party_gold, _gold, "the end ran to its rewards, not into an error")


func test_a_foe_still_standing_keeps_the_fight_going() -> void:
	_foes[0].free()
	assert_false(BattleManager._check_victory_conditions(), "one goblin left")
	assert_eq(_ends, [])
