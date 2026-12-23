class_name StealRules
extends RefCounted
## What a landed Steal or Mug takes, for the live battle and the grind alike (struktured 2026-12-23: "stealing items is essential to steal skill").

const RARE_CHANCE := 1.0 / 8.0


## The item id a landed steal takes from this monsters.json row, or "" when it has nothing to take and gold is taken instead.
## An authored `steal` {common, rare} wins. Without one it is the enemy's own drops by their chances, never a certain drop; a boss without one keeps his treasures.
static func pick(row: Dictionary, steal_bonus: float, rare_roll: float, pick_roll: float) -> String:
	var authored: Variant = row.get("steal", null)
	if authored is Dictionary:
		var rare := str((authored as Dictionary).get("rare", ""))
		if rare != "" and rare_roll < rare_chance(steal_bonus):
			return rare
		return str((authored as Dictionary).get("common", ""))
	if bool(row.get("boss", false)):
		return ""
	var total := 0.0
	for d in _loose_drops(row):
		total += float(d["chance"])
	var at := pick_roll * total
	for d in _loose_drops(row):
		at -= float(d["chance"])
		if at < 0.0:
			return str(d["item"])
	return ""


## 1 in 8, and a Thief's Glove (+0.5) makes it 1 in 4.
static func rare_chance(steal_bonus: float) -> float:
	return clampf(RARE_CHANCE * (1.0 + 2.0 * maxf(steal_bonus, 0.0)), 0.0, 1.0)


## What an autogrind keeps of any steal's success chance: abilities.json steal `grind_success_share`, 1.0 everywhere else (cowir-main 2026-12-23: playing by hand gets the better loot).
static func grind_share() -> float:
	var root: Node = (Engine.get_main_loop() as SceneTree).root
	var grind: Node = root.get_node_or_null("AutogrindSystem")
	var jobs: Node = root.get_node_or_null("JobSystem")
	if grind == null or jobs == null or not grind.is_grinding:
		return 1.0
	return clampf(float(jobs.get_ability("steal").get("grind_success_share", 1.0)), 0.0, 1.0)


static func _loose_drops(row: Dictionary) -> Array:
	return (row.get("drop_table", []) as Array).filter(func(d): return d is Dictionary and str(d.get("item", "")) != "" and float(d.get("chance", 0.0)) > 0.0 and float(d["chance"]) < 1.0)
