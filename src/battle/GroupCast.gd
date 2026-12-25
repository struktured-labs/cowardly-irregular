class_name GroupCast
extends RefCounted

## One-or-all spells (struktured 2026-10-03 and 2026-12-25): a row with `one_or_all` in abilities.json may be cast on one target or on its whole side.
## Hand play, Advance, Repeat, autobattle and the grind all pass a target list; two or more names on it mean "everyone".

## Each target's share when the cast is spread. MP never changes, and one target left takes the full effect.
const ATTACK_SHARE := 0.6
const HEAL_SHARE := 0.6
const WARD_SHARE := 0.6
const REGEN_SHARE := 0.6
## How many ailments a spread cleanse lifts from each ally; alone it lifts them all.
const AILMENTS_EACH := 1

## THE RULE CHOICE, awaiting struktured: true lets an autobattle rule aimed at everyone keep full power on each target.
const RULES_KEEP_FULL_POWER := false


static func can_be_either(ability: Dictionary) -> bool:
	return bool(ability.get("one_or_all", false))


## What the cast is when it lands: {"ability", "targets"}. `allies` and `foes` are the sides as the caster sees them.
static func land(ability: Dictionary, targets: Array, allies: Array, foes: Array, by_rule: bool = false) -> Dictionary:
	if targets.size() < 2 or not can_be_either(ability):
		return {"ability": ability, "targets": targets}
	var side: Array = foes if str(ability.get("target_type", "")) == "single_enemy" else allies
	var living: Array = side.filter(func(m): return m != null and is_instance_valid(m) and m.is_alive)
	if living.size() < 2:
		return {"ability": ability, "targets": living if not living.is_empty() else [targets[0]]}
	return {"ability": spread(ability, by_rule and RULES_KEEP_FULL_POWER), "targets": living}


## The same spell aimed at everyone. `spread_cast` marks it, so nothing has to guess from a target count.
static func spread(ability: Dictionary, full_power: bool = false) -> Dictionary:
	var out: Dictionary = ability.duplicate(true)
	out["spread_cast"] = true
	out["target_type"] = "all_enemies" if str(ability.get("target_type", "")) == "single_enemy" else "all_allies"
	if full_power:
		return out
	if ability.has("damage_multiplier"):
		out["damage_multiplier"] = float(ability["damage_multiplier"]) * ATTACK_SHARE
	if ability.has("heal_amount"):
		out["heal_amount"] = float(ability["heal_amount"]) * HEAL_SHARE
	if ability.has("stat_modifier"):
		out["stat_modifier"] = 1.0 + (float(ability["stat_modifier"]) - 1.0) * WARD_SHARE
	if str(ability.get("effect", "")) == "regen":
		out["regen_share"] = REGEN_SHARE
	if str(ability.get("effect", "")) == "cleanse":
		out["ailments_each"] = AILMENTS_EACH
	return out


static func is_spread(ability: Dictionary) -> bool:
	return bool(ability.get("spread_cast", false))


## What spreading costs, in the words the menu and the ability panel show.
static func terms(ability: Dictionary) -> String:
	if str(ability.get("effect", "")) == "cleanse":
		return "Everyone at once: %d ailment lifted from each" % AILMENTS_EACH
	var share := ATTACK_SHARE
	if ability.has("heal_amount"):
		share = HEAL_SHARE
	elif str(ability.get("effect", "")) == "regen":
		share = REGEN_SHARE
	elif ability.has("stat_modifier"):
		share = WARD_SHARE
	return "Everyone at once: %d%% strength on each" % roundi(share * 100.0)


## The flat regen a cast stamps on `target`; 0 leaves Combatant's own 5% of max HP.
static func regen_per_turn(ability: Dictionary, target) -> int:
	if ability.has("regen_share"):
		return maxi(1, int(target.max_hp * 0.05 * float(ability["regen_share"])))
	return int(ability.get("regen_per_turn", 0))


## Which of `ailments` this cast lifts from `target`. A doom count goes first when only some may be lifted.
static func ailments_lifted(ability: Dictionary, target, ailments: Array) -> Array[String]:
	var worn: Array[String] = []
	for a in ailments:
		if target.has_status(str(a)):
			worn.append(str(a))
	if target.doom_counter > 0 and not worn.has("doom"):
		worn.append("doom")
	var most: int = int(ability.get("ailments_each", 0))
	if most <= 0:
		return worn
	if worn.has("doom"):
		worn.erase("doom")
		worn.push_front("doom")
	return worn.slice(0, most)
