extends RefCounted
class_name RecipeInstaller

## Puts an earned autobattle recipe card onto a character's rules, and lists the cards for the
## recipe book. Pure data: no UI, no autoload writes. The grid editor owns the rules array and
## saves it; this decides WHAT goes in and WHERE.
##
## Where: rules are first-match-wins, so a rule placed under a catch-all ("always") row would
## never fire. A card goes in just above the first catch-all, or at the bottom when there is none.

const DEFAULT_MAX_RULES := 32


## The card's rule as the editor stores it: a deep copy, enabled.
static func rule_of(recipe_id: String) -> Dictionary:
	var rec := RecipeCatalog.find(recipe_id)
	var rule = rec.get("rule", {})
	if not (rule is Dictionary) or (rule as Dictionary).is_empty():
		return {}
	var out: Dictionary = (rule as Dictionary).duplicate(true)
	out["enabled"] = true
	return out


## True when `rules` already holds a rule with this card's conditions and actions (enabled or not).
static func is_installed(rules: Array, recipe_id: String) -> bool:
	return installed_row(rules, recipe_id) >= 0


static func installed_row(rules: Array, recipe_id: String) -> int:
	var want := rule_of(recipe_id)
	if want.is_empty():
		return -1
	var key := _identity(want)
	for i in rules.size():
		if rules[i] is Dictionary and _identity(rules[i]) == key:
			return i
	return -1


## Ability ids the card's actions use that `known_ability_ids` lacks. A null list means "unknown
## kit" (no combatant to ask) and reports nothing.
static func missing_abilities(recipe_id: String, known_ability_ids) -> Array[String]:
	var out: Array[String] = []
	if not (known_ability_ids is Array):
		return out
	for a in rule_of(recipe_id).get("actions", []):
		if a is Dictionary and str(a.get("type", "")) == "ability":
			var aid := str(a.get("id", ""))
			if aid != "" and not (known_ability_ids as Array).has(aid) and not out.has(aid):
				out.append(aid)
	return out


## Index a new card goes in at: just above the first catch-all row, else the end.
static func insertion_row(rules: Array) -> int:
	for i in rules.size():
		if rules[i] is Dictionary and _is_catch_all(rules[i]):
			return i
	return rules.size()


## Install an EARNED card. Returns {ok, reason, rules, row}. `rules` is a new array (the input is
## untouched); on refusal it is the input unchanged and `reason` is a sentence for the player.
static func install(ledger: RecipeLedger, actor_id: String, rules: Array, recipe_id: String,
		known_ability_ids = null, max_rules: int = DEFAULT_MAX_RULES) -> Dictionary:
	var refuse := func(why: String) -> Dictionary:
		return {"ok": false, "reason": why, "rules": rules, "row": -1}
	var rec := RecipeCatalog.find(recipe_id)
	if rec.is_empty():
		return refuse.call("No such card.")
	if ledger == null or not ledger.is_earned(actor_id, recipe_id):
		return refuse.call("Not earned yet.")
	var rule := rule_of(recipe_id)
	if rule.is_empty():
		return refuse.call("This card has no rule.")
	var have := installed_row(rules, recipe_id)
	if have >= 0:
		return refuse.call("Already installed (rule %d)." % (have + 1))
	if rules.size() >= max_rules:
		return refuse.call("The rule grid is full (%d rules). Delete one first." % max_rules)
	var missing := missing_abilities(recipe_id, known_ability_ids)
	if not missing.is_empty():
		return refuse.call("Needs %s, which this character has not learned." % ", ".join(missing))
	## An autoload named inside a static func aborts, so it is fetched from the tree (as TextScale does).
	var tree := Engine.get_main_loop() as SceneTree
	var abs_sys: Node = tree.root.get_node_or_null("AutobattleSystem") if tree and tree.root else null
	var errors: Array = abs_sys.validate_rule(rule) if abs_sys != null else []
	if not errors.is_empty():
		return refuse.call("This card's rule does not validate: %s" % str(errors[0]))
	var out: Array = rules.duplicate(true)
	var row := insertion_row(out)
	out.insert(row, rule)
	return {"ok": true, "reason": "", "rules": out, "row": row}


## One entry per catalog card for this character, catalog order.
## {id, name, line, flavour, rarity, progress, threshold, earned, installed, installed_row, missing, rule}
static func entries(ledger: RecipeLedger, actor_id: String, rules: Array, known_ability_ids = null) -> Array:
	var out: Array = []
	for rid in RecipeCatalog.ids():
		var rec := RecipeCatalog.find(rid)
		var earned: bool = ledger != null and ledger.is_earned(actor_id, rid)
		var row := installed_row(rules, rid)
		out.append({
			"id": rid,
			"name": str(rec.get("name", rid)),
			"line": str(rec.get("line", "")),
			"flavour": str(rec.get("flavour", "")),
			"rarity": str(rec.get("rarity", RecipeCatalog.DEFAULT_RARITY)),
			"progress": ledger.count(actor_id, rid) if ledger != null else 0,
			"threshold": int(rec.get("threshold", 0)),
			"earned": earned,
			"installed": row >= 0,
			"installed_row": row,
			"missing": missing_abilities(rid, known_ability_ids),
			"rule": rule_of(rid),
		})
	return out


static func earned_count(entries_list: Array) -> int:
	var n := 0
	for e in entries_list:
		if bool(e.get("earned", false)):
			n += 1
	return n


static func _is_catch_all(rule: Dictionary) -> bool:
	var conds: Array = rule.get("conditions", [])
	if conds.is_empty():
		return true
	for c in conds:
		if not (c is Dictionary) or str(c.get("type", "")) != "always":
			return false
	return true


## Conditions + actions with every number as a float and keys sorted, so a rule that went through a
## JSON save (ints come back as floats) still matches the catalog's.
static func _identity(rule: Dictionary) -> String:
	return JSON.stringify(_canon({"c": rule.get("conditions", []), "a": rule.get("actions", [])}), "", true)


static func _canon(v):
	if v is Dictionary:
		var d := {}
		for k in v:
			d[str(k)] = _canon(v[k])
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_canon(x))
		return a
	if v is int:
		return float(v)
	return v
