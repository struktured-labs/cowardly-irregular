extends RefCounted
class_name AutoHeal

## Auto-Heal (#525, struktured 2026-12-05): one tap tops the party off from the healers' MP, spending
## as little MP as it can. Field only — the menu row and the overworld hotkey call run(); battle never does.
##
## Two halves, so the arithmetic is testable without a scene:
##  - plan()  — PURE. Plain numbers in, a list of casts out. No Combatant, no autoload.
##  - run()   — reads the real party into plan()'s shape, then casts each step through FieldCast.cast,
##              so the MP spent and HP added are exactly what casting by hand from Abilities would do.
## Uses the authored costs and heal formulas as they are (no balance change): only FieldCast's "heal"
## kind is planned — a revival, MP restore, cleanse or regen is never chosen. KO'd members are skipped.

const INF := 1 << 40
## A group heal is never cast more times than this in one plan (keeps the search bounded).
const MAX_GROUP_CASTS := 12


## members: [{"hp": int, "max_hp": int, "alive": bool}, ...]
## healers: [{"member": int, "mp": int, "spells": [{"id": String, "cost": int, "mode": "one"|"self"|"all",
##            "amounts": [int per member — what one cast adds to that member, 0 = can't reach]}]}]
## Returns {"casts": [{"healer": int, "spell": String, "targets": [int], "cost": int}], "mp_spent": int,
##          "full": bool, "hp_after": [int], "mp_after": [int per healer]}
## Healers are drawn on in order of most MP first. A healer who can afford to finish the party alone
## does so at the exact minimum MP; one who can't spends what they have on the lowest HP% first.
static func plan(members: Array, healers: Array) -> Dictionary:
	var n := members.size()
	var hp: Array = []
	var deficit: Array = []
	for m in members:
		var alive: bool = bool(m.get("alive", true))
		var h := int(m.get("hp", 0))
		var mx := int(m.get("max_hp", 0))
		hp.append(h)
		deficit.append(max(0, mx - h) if alive and h > 0 else 0)
	var mp_after: Array = []
	for hl in healers:
		mp_after.append(int(hl.get("mp", 0)))
	var order: Array = range(healers.size())
	order.sort_custom(func(a, b): return mp_after[a] > mp_after[b] if mp_after[a] != mp_after[b] else a < b)
	var casts: Array = []
	var spent := 0
	for hi in order:
		if _sum(deficit) == 0:
			break
		var healer: Dictionary = healers[hi]
		## A downed healer casts nothing.
		var hm := int(healer.get("member", -1))
		if hm >= 0 and hm < n and not (bool(members[hm].get("alive", true)) and int(members[hm].get("hp", 0)) > 0):
			continue
		var spells := _usable_spells(healer, n)
		if spells.is_empty():
			continue
		## The exact search is skipped when even a perfect-ratio plan is more than this healer's MP.
		var full := {"cost": INF, "casts": []}
		if _cost_floor(spells, hm, deficit) <= int(mp_after[hi]):
			full = _min_cost_full(spells, hm, deficit)
		var step_casts: Array
		if int(full["cost"]) <= int(mp_after[hi]):
			step_casts = full["casts"]
		else:
			step_casts = _budget_casts(spells, hm, deficit, int(mp_after[hi]), members)
		for c in step_casts:
			var sp: Dictionary = c["spell"]
			var amounts: Array = sp["amounts"]
			for t in c["targets"]:
				var add: int = min(int(amounts[t]), int(deficit[t]))
				deficit[t] = int(deficit[t]) - add
				hp[t] = int(hp[t]) + add
			mp_after[hi] = int(mp_after[hi]) - int(sp["cost"])
			spent += int(sp["cost"])
			casts.append({"healer": hi, "spell": str(sp["id"]), "targets": c["targets"], "cost": int(sp["cost"])})
	return {"casts": casts, "mp_spent": spent, "full": _sum(deficit) == 0, "hp_after": hp, "mp_after": mp_after}


## A lower bound on _min_cost_full's cost: every HP this healer can reach, at the best MP-per-HP any spell offers.
static func _cost_floor(spells: Array, healer_member: int, deficit: Array) -> int:
	var reachable := 0
	for i in range(deficit.size()):
		for sp in spells:
			if int(deficit[i]) > 0 and _reach(sp, healer_member, i):
				reachable += int(deficit[i])
				break
	var best_ratio := INF * 1.0
	for sp in spells:
		## Most HP one cast can usefully add: a group heal's sum over the injured, a single's best target.
		var group: bool = str(sp.get("mode", "one")) == "all"
		var total := 0
		for i in range(deficit.size()):
			if int(deficit[i]) > 0 and _reach(sp, healer_member, i):
				var a := int(sp["amounts"][i])
				total = total + a if group else max(total, a)
		if total > 0:
			best_ratio = min(best_ratio, float(sp["cost"]) / float(total))
	if reachable == 0 or best_ratio >= INF:
		return 0
	return int(floor(float(reachable) * best_ratio))


static func _sum(a: Array) -> int:
	var s := 0
	for v in a:
		s += int(v)
	return s


static func _usable_spells(healer: Dictionary, n: int) -> Array:
	var out: Array = []
	for sp in healer.get("spells", []):
		var amounts: Array = sp.get("amounts", [])
		if amounts.size() < n or int(sp.get("cost", 0)) < 0:
			continue
		var any := false
		for a in amounts:
			if int(a) > 0:
				any = true
		if any:
			out.append(sp)
	return out


## Which members one cast of `sp` reaches, given the healer's own index.
static func _reach(sp: Dictionary, healer_member: int, i: int) -> bool:
	if int(sp["amounts"][i]) <= 0:
		return false
	match str(sp.get("mode", "one")):
		"self":
			return i == healer_member
		"all", "one":
			return true
	return false


## Exact minimum MP to clear every deficit with one healer's spells, unlimited MP.
## Group heals: every count combination up to MAX_GROUP_CASTS; what's left per member is an
## unbounded "cover at least d" knapsack over the single-target spells that reach them.
## Ties break on less overheal, then fewer casts.
static func _min_cost_full(spells: Array, healer_member: int, deficit: Array) -> Dictionary:
	var n := deficit.size()
	var groups: Array = []
	var singles_for: Array = []
	for i in range(n):
		singles_for.append([])
	for sp in spells:
		if str(sp.get("mode", "one")) == "all":
			groups.append(sp)
		else:
			for i in range(n):
				if _reach(sp, healer_member, i):
					singles_for[i].append(sp)
	## A member none of these spells reaches is left for the next healer, not a reason to fall back to the greedy.
	var d: Array = deficit.duplicate()
	for i in range(n):
		var reached: bool = not (singles_for[i] as Array).is_empty()
		for g in groups:
			reached = reached or int(g["amounts"][i]) > 0
		if not reached:
			d[i] = 0
	var tables: Array = []
	for i in range(n):
		tables.append(_cover_table(singles_for[i], i, int(d[i])))
	var best := {"cost": INF, "waste": INF, "count": INF, "casts": []}
	_search_groups(groups, 0, [], d, tables, singles_for, best)
	return best


static func _search_groups(groups: Array, gi: int, counts: Array, deficit: Array, tables: Array, singles_for: Array, best: Dictionary) -> void:
	if gi == groups.size():
		_score(groups, counts, deficit, tables, singles_for, best)
		return
	var sp: Dictionary = groups[gi]
	var cap := 0
	for i in range(deficit.size()):
		if int(deficit[i]) > 0 and int(sp["amounts"][i]) > 0:
			cap = max(cap, int(ceil(float(deficit[i]) / float(sp["amounts"][i]))))
	cap = min(cap, MAX_GROUP_CASTS)
	for k in range(cap + 1):
		_search_groups(groups, gi + 1, counts + [k], deficit, tables, singles_for, best)


static func _score(groups: Array, counts: Array, deficit: Array, tables: Array, singles_for: Array, best: Dictionary) -> void:
	var cost := 0
	var waste := 0
	var count := 0
	var casts: Array = []
	var n := deficit.size()
	var all_targets: Array = []
	for i in range(n):
		if int(deficit[i]) > 0:
			all_targets.append(i)
	var given: Array = []
	given.resize(n)
	given.fill(0)
	for g in range(groups.size()):
		var k: int = counts[g]
		if k == 0:
			continue
		var sp: Dictionary = groups[g]
		cost += k * int(sp["cost"])
		count += k
		for _c in range(k):
			casts.append({"spell": sp, "targets": all_targets.duplicate()})
		for i in range(n):
			given[i] = int(given[i]) + k * int(sp["amounts"][i])
	if cost > int(best["cost"]):
		return
	for i in range(n):
		var d := int(deficit[i])
		if d <= 0:
			continue
		var left: int = max(0, d - int(given[i]))
		var tb: Dictionary = tables[i]
		if int(tb["cost"][left]) >= INF:
			return
		cost += int(tb["cost"][left])
		count += int(tb["count"][left])
		waste += int(given[i]) + int(tb["amount"][left]) - d
		for sp in _unwind(tb, left):
			casts.append({"spell": sp, "targets": [i]})
	if cost < int(best["cost"]) or (cost == int(best["cost"]) and (waste < int(best["waste"]) or (waste == int(best["waste"]) and count < int(best["count"])))):
		best["cost"] = cost
		best["waste"] = waste
		best["count"] = count
		best["casts"] = casts


## Cheapest way to add AT LEAST h HP to member i, for every h in 0..d. Packed columns indexed by h:
## "cost", "amount" (HP the casts add), "count", "pick" (spell index, -1 = none), "prev" (h before that cast).
## Packed rather than a Dictionary per h: a late-game deficit is thousands of rows per member.
static func _cover_table(spells: Array, i: int, d: int) -> Dictionary:
	var cost := PackedInt64Array()
	var amount := PackedInt64Array()
	var count := PackedInt64Array()
	var pick := PackedInt32Array()
	var prev := PackedInt32Array()
	for col in [cost, amount, count]:
		col.resize(d + 1)
	pick.resize(d + 1)
	prev.resize(d + 1)
	cost[0] = 0
	amount[0] = 0
	count[0] = 0
	pick[0] = -1
	prev[0] = 0
	var amts := PackedInt64Array()
	var costs := PackedInt64Array()
	for sp in spells:
		amts.append(int(sp["amounts"][i]))
		costs.append(int(sp["cost"]))
	var ns := spells.size()
	for h in range(1, d + 1):
		var bc: int = INF
		var ba: int = INF
		var bn: int = INF
		var bp := -1
		var bprev := 0
		for s in range(ns):
			var pv: int = h - amts[s]
			if pv < 0:
				pv = 0
			var base: int = cost[pv]
			if base >= INF:
				continue
			var c: int = base + costs[s]
			var amt: int = amount[pv] + amts[s]
			var cnt: int = count[pv] + 1
			if c < bc or (c == bc and (amt < ba or (amt == ba and cnt < bn))):
				bc = c
				ba = amt
				bn = cnt
				bp = s
				bprev = pv
		cost[h] = bc
		amount[h] = ba
		count[h] = bn
		pick[h] = bp
		prev[h] = bprev
	return {"cost": cost, "amount": amount, "count": count, "pick": pick, "prev": prev, "spells": spells}


static func _unwind(table: Dictionary, h: int) -> Array:
	var out: Array = []
	var cur := h
	var spells: Array = table["spells"]
	while cur > 0 and int(table["pick"][cur]) >= 0:
		out.append(spells[int(table["pick"][cur])])
		cur = int(table["prev"][cur])
	return out


## MP short of a full heal: lowest HP% first, each step the affordable cast that does the most
## useful healing per MP (a cheap spell that already covers the gap wins outright). Never below 0 MP.
static func _budget_casts(spells: Array, healer_member: int, deficit: Array, mp: int, members: Array) -> Array:
	var d: Array = deficit.duplicate()
	var out: Array = []
	var budget := mp
	var guard := 0
	while guard < 512:
		guard += 1
		var picked := false
		for t in _by_hp_pct(members, d):
			var choice := _best_for(spells, healer_member, d, t, budget)
			if choice.is_empty():
				continue
			var sp: Dictionary = choice["spell"]
			for i in choice["targets"]:
				d[i] = max(0, int(d[i]) - int(sp["amounts"][i]))
			budget -= int(sp["cost"])
			out.append(choice)
			picked = true
			break
		if not picked:
			break
	return out


## Injured, living members, lowest current HP% first (HP% read from what this plan has already added).
static func _by_hp_pct(members: Array, d: Array) -> Array:
	var idx: Array = []
	for i in range(members.size()):
		if int(d[i]) > 0:
			idx.append(i)
	var pct := func(i: int) -> float:
		var mx := float(max(1, int(members[i].get("max_hp", 1))))
		return (mx - float(d[i])) / mx
	idx.sort_custom(func(a, b): return pct.call(a) < pct.call(b) if pct.call(a) != pct.call(b) else a < b)
	return idx


static func _best_for(spells: Array, healer_member: int, d: Array, t: int, budget: int) -> Dictionary:
	var cover_best: Dictionary = {}
	var ratio_best: Dictionary = {}
	var ratio_val := -1.0
	for sp in spells:
		var cost := int(sp["cost"])
		if cost > budget or not _reach(sp, healer_member, t):
			continue
		var targets: Array = []
		var useful := 0
		if str(sp.get("mode", "one")) == "all":
			for i in range(d.size()):
				if int(d[i]) > 0 and int(sp["amounts"][i]) > 0:
					targets.append(i)
					useful += min(int(sp["amounts"][i]), int(d[i]))
		else:
			targets = [t]
			useful = min(int(sp["amounts"][t]), int(d[t]))
		if useful <= 0:
			continue
		## Single-target spell that closes t's gap by itself: the cheapest such is the answer for t.
		if str(sp.get("mode", "one")) != "all" and int(sp["amounts"][t]) >= int(d[t]):
			if cover_best.is_empty() or cost < int(cover_best["spell"]["cost"]):
				cover_best = {"spell": sp, "targets": targets}
		var r: float = float(useful) / float(max(cost, 1)) * (1000.0 if cost == 0 else 1.0)
		if r > ratio_val or (r == ratio_val and cost < int(ratio_best["spell"]["cost"])):
			ratio_val = r
			ratio_best = {"spell": sp, "targets": targets}
	if not cover_best.is_empty():
		## ...unless a group heal does strictly more useful HP per MP for the party as a whole.
		if not ratio_best.is_empty() and str(ratio_best["spell"].get("mode", "one")) == "all":
			var cov_r: float = float(min(int(cover_best["spell"]["amounts"][t]), int(d[t]))) / float(max(int(cover_best["spell"]["cost"]), 1))
			if ratio_val > cov_r:
				return ratio_best
		return cover_best
	return ratio_best


## Whether any living healer has a spell that reaches an injured, living member (MP aside).
static func _any_reach(members: Array, healers: Array) -> bool:
	for hl in healers:
		var hm := int(hl.get("member", -1))
		for sp in _usable_spells(hl, members.size()):
			for i in range(members.size()):
				var m: Dictionary = members[i]
				if bool(m["alive"]) and int(m["hp"]) > 0 and int(m["hp"]) < int(m["max_hp"]) and _reach(sp, hm, i):
					return true
	return false


# ---------------------------------------------------------------- the real party

## Every alive member who knows a field "heal" spell, in plan()'s shape. Amounts are what the cast
## will really add to each target (BattleManager.heal_cast_amount through the target's heal_preview),
## costs are JobSystem's (passive discounts included) — so the plan is priced like a hand cast.
static func gather(party: Array) -> Dictionary:
	var members: Array = []
	for m in party:
		var ok: bool = m is Combatant and is_instance_valid(m)
		members.append({
			"hp": int(m.current_hp) if ok else 0,
			"max_hp": int(m.max_hp) if ok else 0,
			"alive": bool(m.is_alive) if ok else false,
		})
	var healers: Array = []
	for hi in range(party.size()):
		var c = party[hi]
		if not (c is Combatant and is_instance_valid(c) and c.is_alive):
			continue
		## Silence stays on between fights and blocks casting (JobSystem.can_use_ability): no heals from them.
		if c.has_status("silence"):
			continue
		var spells: Array = []
		for id in c.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			if ability.is_empty() or FieldCast.kind(ability) != "heal":
				continue
			var raw := int(BattleManager.heal_cast_amount(c, ability))
			var amounts: Array = []
			for t in party:
				amounts.append(int(t.heal_preview(raw)) if t is Combatant and is_instance_valid(t) and t.is_alive else 0)
			spells.append({
				"id": str(id),
				"cost": int(JobSystem.get_ability_mp_cost(c, str(id))),
				"mode": FieldCast.target_mode(ability),
				"amounts": amounts,
			})
		if not spells.is_empty():
			healers.append({"member": hi, "mp": int(c.current_mp), "spells": spells})
	return {"members": members, "healers": healers}


## Plan, then cast each step for real. Returns {"ok", "text", "mp_spent", "healed": {name: hp}}.
## Never called in battle: the callers are the field menu row and the overworld hotkey.
static func run(party: Array) -> Dictionary:
	var input := gather(party)
	var healers: Array = input["healers"]
	var injured := 0
	for m in input["members"]:
		if bool(m["alive"]) and int(m["hp"]) < int(m["max_hp"]):
			injured += 1
	if injured == 0:
		return {"ok": false, "text": "Everyone is already at full HP.", "mp_spent": 0, "healed": {}}
	if healers.is_empty():
		return {"ok": false, "text": "No one in the party can cast a healing spell.", "mp_spent": 0, "healed": {}}
	var p := plan(input["members"], healers)
	if (p["casts"] as Array).is_empty():
		var why := "Not enough MP to heal anyone." if _any_reach(input["members"], healers) else "No one's healing spell reaches who is hurt."
		return {"ok": false, "text": why, "mp_spent": 0, "healed": {}}
	var before_hp: Array = []
	var before_mp: Dictionary = {}
	for m in party:
		before_hp.append(int(m.current_hp) if m is Combatant else 0)
	for h in healers:
		var c: Combatant = party[int(h["member"])]
		before_mp[c] = int(c.current_mp)
	var spell_counts: Dictionary = {}
	for step in p["casts"]:
		var caster: Combatant = party[int(healers[int(step["healer"])]["member"])]
		var targets: Array = []
		for t in step["targets"]:
			targets.append(party[int(t)])
		var r: Dictionary = FieldCast.cast(caster, str(step["spell"]), targets)
		if not bool(r.get("ok", false)):
			continue
		var key := "%s|%s" % [caster.combatant_name, str(JobSystem.get_ability(str(step["spell"])).get("name", step["spell"]))]
		spell_counts[key] = int(spell_counts.get(key, 0)) + 1
	var spent := 0
	for c in before_mp:
		spent += int(before_mp[c]) - int(c.current_mp)
	var healed: Dictionary = {}
	var parts: Array[String] = []
	for i in range(party.size()):
		var m = party[i]
		if m is Combatant and int(m.current_hp) > int(before_hp[i]):
			healed[str(m.combatant_name)] = int(m.current_hp) - int(before_hp[i])
			parts.append("%s +%d" % [m.combatant_name, int(m.current_hp) - int(before_hp[i])])
	if parts.is_empty():
		return {"ok": false, "text": "No one needed healing.", "mp_spent": spent, "healed": {}}
	var cast_parts: Array[String] = []
	for key in spell_counts:
		var bits: PackedStringArray = str(key).split("|")
		cast_parts.append("%s: %s x%d" % [bits[0], bits[1], int(spell_counts[key])])
	## The toast stays one short line (who, how much, what it cost); the spell breakdown goes to the log.
	var text := "Auto-Heal (%d MP): %s." % [spent, ", ".join(parts)]
	print("[AutoHeal] %s | casts: %s" % [text, "; ".join(cast_parts)])
	var still := 0
	for m in party:
		if m is Combatant and m.is_alive and int(m.current_hp) < int(m.max_hp):
			still += 1
	if still > 0:
		text += " Out of MP, %d still hurt." % still
	return {"ok": true, "text": text, "mp_spent": spent, "healed": healed, "casts": cast_parts}
