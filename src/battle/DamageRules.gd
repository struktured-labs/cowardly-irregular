class_name DamageRules
extends RefCounted

## Damage rules BOTH engines read (BattleManager and HeadlessBattleResolver), so a dial moved here moves live play and a
## grind together (cowir-main 24136/24139, cowir-autogrind 24138). The static vars are the dials; the balance probes set
## them per run, and the shipped values are the defaults below.

## Each hero's share when an ENEMY ability lands on more than one of them: a breath is party-wide pressure, not five
## single-target nukes. 1.0 = every hero takes the full hit. 0.3 was picked from the LIVE table (cowir-main 24528,
## 2026-11-12): the only value at which a top kit beat all five W1 bosses 10/10 with 56-74% HP left and a mid kit
## still beat Mordaine; at 1.0 Voltharion fell 3/10 and Mordaine 2/10.
const ENEMY_SPREAD_SHIPPED := 0.3
static var enemy_spread: float = ENEMY_SPREAD_SHIPPED

## How speed becomes crit chance. "shipped" is speed x 0.01 (measured: Fighter 10-15%, Mage 15-20%, Bard 21-29%, Rogue at the 50% cap); "comment" is what
## that line's own comment says, each 10 speed = +1%; "level" compares speed with the attacker's level, capped lower.
static var crit_mode: String = "shipped"
const CRIT_BASE := 0.05
const CRIT_CAP := 0.50
const CRIT_LEVEL_CAP := 0.25
## Speed per level a combatant of average speed has; "level" mode pays for speed above it.
const CRIT_SPEED_PER_LEVEL := 10.0

## True (shipped since .794): a physical ability with no `crit_chance` of its own crits as its user's plain swing does, so a signature move
## beats a free swing; a row opts OUT with `"crit_chance": 0`. False was the rule through .793: an ability crit only if its row said so.
static var abilities_inherit_swing_crit: bool = true


## The multiplier on one target's damage when `caster_is_enemy` lands an ability on `target_count` targets.
static func spread_factor(target_count: int, caster_is_enemy: bool) -> float:
	return enemy_spread if caster_is_enemy and target_count > 1 else 1.0


## The share of crit chance that comes from speed, before passives, gear and buffs are added and the cap applied.
static func speed_crit_bonus(speed: float, level: int) -> float:
	match crit_mode:
		"comment":
			return speed * 0.001
		"level":
			var par: float = CRIT_SPEED_PER_LEVEL * float(maxi(1, level))
			return clampf((speed - par) / par * 0.25, 0.0, CRIT_LEVEL_CAP - CRIT_BASE)
		_:
			return speed * 0.01


## The cap total crit chance is held to in the current mode.
static func crit_cap() -> float:
	return CRIT_LEVEL_CAP if crit_mode == "level" else CRIT_CAP


## A physical ability's crit chance, given its user's plain-swing chance.
static func ability_crit_chance(ability: Dictionary, swing_chance: float) -> float:
	if ability.has("crit_chance"):
		return float(ability["crit_chance"])
	return swing_chance if abilities_inherit_swing_crit else 0.0


## Who an ability lands on: a `target_type: all_enemies` ability reaches every living member of the side its pick is on.
## The enemy ladder queued ONE target for such a move, so in live play a breath hit one hero (53 of 53 boss casts measured
## on v3.33.792, 2026-11-12). Idempotent on a list that is already the whole side; a single-target ability is unchanged.
## True when a living Cheese It! wall minion on `side` is covering `combatant`.
## The wall is tagged on the minions (meta cheese_wall / cheese_wall_for), not a back-row rule,
## so rat_swarm / royal_summon allies do not accidentally hide the Rat King.
## Godot 4: get_meta(name, null) still errors when the key is missing, because
## null is treated as "no default". Always has_meta first.
static func cheese_wall_owner(member: Variant) -> Variant:
	if member == null or not is_instance_valid(member):
		return null
	if not member.has_meta("cheese_wall_for"):
		return null
	return member.get_meta("cheese_wall_for")


static func is_cheese_wall_minion(member: Variant) -> bool:
	return member != null and is_instance_valid(member) and bool(member.get_meta("cheese_wall", false))


## Mid-battle summons (Cheese It! wall, Rat Swarm, Royal Summon) leave the enemy
## side panel when they die so recasts cannot stack defeated rows over the log
## (struktured 2026-11-29). Original encounter enemies can keep a DEFEATED row.
static func is_mid_battle_summon(member: Variant) -> bool:
	if member == null or not is_instance_valid(member):
		return false
	return bool(member.get_meta("summoned", false)) or bool(member.get_meta("cheese_wall", false))


static func covered_by_cheese_wall(combatant: Variant, side: Array) -> bool:
	if combatant == null or not is_instance_valid(combatant):
		return false
	if not bool(combatant.get("is_alive")):
		return false
	for member in side:
		if member == null or not is_instance_valid(member) or member == combatant:
			continue
		if not bool(member.get("is_alive")):
			continue
		if not is_cheese_wall_minion(member):
			continue
		if cheese_wall_owner(member) == combatant:
			return true
	return false


## Hostile targets the player, autobattle, and all-enemy hits may legally aim at.
static func legal_hostile_targets(candidates: Array, side: Array) -> Array:
	var out: Array = []
	for member in candidates:
		if member == null or not is_instance_valid(member):
			continue
		if not bool(member.get("is_alive")):
			continue
		if covered_by_cheese_wall(member, side):
			continue
		out.append(member)
	return out


static func landing_targets(ability: Dictionary, picked: Array, side_of_pick: Array) -> Array:
	if str(ability.get("target_type", "")) != "all_enemies" or picked.is_empty():
		return legal_hostile_targets(picked, side_of_pick)
	var out: Array = []
	for member in side_of_pick:
		if member != null and is_instance_valid(member) and bool(member.get("is_alive")):
			out.append(member)
	var legal: Array = legal_hostile_targets(out, side_of_pick)
	return legal if not legal.is_empty() else legal_hostile_targets(picked, side_of_pick)
