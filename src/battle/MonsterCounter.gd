extends RefCounted
class_name MonsterCounter

## A monster's authored counter, shared by the live battle and the headless resolver so the two roll the same odds.

const CHANCE: float = 0.4


## Shared by live and grind: clamp((CHANCE + miss bonus) * counter_decay^n, 0, 1),
## where n is counters already this round. cave_rat_king authors counter_miss_bonus 0.1 so
## each failed roll adds +10 percentage points; a successful counter resets the bonus.
static func counter_chance(decay: float, monster: Object, round_no: int) -> float:
	var n := int(monster.get_meta("counters_this_round", 0)) if int(monster.get_meta("counter_round", -1)) == round_no else 0
	var bonus := float(monster.get_meta("counter_miss_bonus", 0.0))
	return clampf((CHANCE + bonus) * pow(clampf(decay, 0.0, 1.0), n), 0.0, 1.0)


## Records one fired counter against the round it fired in (counter_chance reads it back).
## A successful counter clears the miss bonus, so the next check starts from the 40% base again.
static func note_counter(monster: Object, round_no: int) -> void:
	var n := int(monster.get_meta("counters_this_round", 0)) if int(monster.get_meta("counter_round", -1)) == round_no else 0
	monster.set_meta("counter_round", round_no)
	monster.set_meta("counters_this_round", n + 1)
	monster.set_meta("counter_miss_bonus", 0.0)


## Adds the authored counter_miss_bonus (0 for monsters that omit the field) after a failed roll.
## The bonus lives on the combatant, so it persists across rounds until a counter fires.
static func note_counter_miss(monster: Object, increment: float) -> void:
	if monster == null or increment <= 0.0:
		return
	var bonus := float(monster.get_meta("counter_miss_bonus", 0.0)) + increment
	monster.set_meta("counter_miss_bonus", bonus)
