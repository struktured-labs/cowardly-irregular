extends RefCounted
class_name AutoHeal

## Auto-Heal (#525, struktured 2026-12-05): one tap tops the party off from the healers' MP, spending
## as little MP as it can. Field only — the menu row and the overworld hotkey call run(); battle never does.
##
## Two halves, so the arithmetic is testable without a scene:
##  - plan()  — PURE. Plain numbers in, a list of casts out. No Combatant, no autoload.
##  - run()   — reads the real party into plan()'s shape, then casts each step through FieldCast.cast,
##              so the MP spent and HP added are exactly what casting by hand from Abilities would do.
## Uses the authored costs and heal formulas as they are (no balance change).
##
## struktured 2026-12-05 (design answers on PR #528): one tap does, in this order, REVIVE the fallen,
## CURE the ailments that outlast a battle, then HEAL the hurt — each by spell first (the cheapest, from the
## most MP-economic healer), then by consumable when MP can't cover it (cheapest first, NEVER an elixir
## or any item that restores MP). Healer choice is deterministic: lowest cost wins; costs within 10% of
## the cheapest are a tie, and the tie goes to the healer with the higher MP fraction, so the drain balances.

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
	var casts: Array = []
	var spent := 0
	var used := {}
	## Phase 1: while some unused healer can afford to finish what they can reach ALONE, the most
	## MP-economic one does it (ties within TIE_BAND go to the higher MP fraction). Only healers who reach
	## the same most members are compared, so a self-only heal's tiny bill never "beats" a party heal.
	while _sum(deficit) > 0:
		var cands: Array = []
		for hi in range(healers.size()):
			if used.has(hi) or not _can_cast(members, healers[hi]):
				continue
			var spells := _usable_spells(healers[hi], n)
			var hm := int(healers[hi].get("member", -1))
			var reach := _reach_count(spells, hm, deficit)
			if spells.is_empty() or reach == 0 or _cost_floor(spells, hm, deficit) > int(mp_after[hi]):
				continue
			var full := _min_cost_full(spells, hm, deficit)
			if (full["casts"] as Array).is_empty() or int(full["cost"]) > int(mp_after[hi]):
				continue
			cands.append({"idx": hi, "cost": int(full["cost"]), "mp": int(mp_after[hi]),
				"max_mp": int(healers[hi].get("max_mp", mp_after[hi])), "casts": full["casts"], "reach": reach})
		if cands.is_empty():
			break
		var best_reach := 0
		for c in cands:
			best_reach = max(best_reach, int(c["reach"]))
		var pool: Array = cands.filter(func(c): return int(c["reach"]) == best_reach)
		var chosen: Dictionary = pool[choose_healer(pool)]
		var pick_hi: int = chosen["idx"]
		used[pick_hi] = true
		_apply_casts(chosen["casts"], pick_hi, deficit, hp, mp_after, casts)
		spent += int(chosen["cost"])
	## Phase 1.5, no one can finish alone: the least MP that clears it all with the healers pooling casts, each
	## paying from their own MP. Phase 2, deciding who casts what one cast at a time, overspent or fell short.
	if _sum(deficit) > 0:
		var g_d: Array = deficit.duplicate()
		var g_spent := _greedy_rest(members, healers, g_d, hp.duplicate(), mp_after.duplicate(), used, [])
		for c in _together_full(members, healers, deficit, mp_after, used, g_spent if _sum(g_d) == 0 else INF):
			var before := int(mp_after[int(c["hi"])])
			_apply_casts([c], int(c["hi"]), deficit, hp, mp_after, casts)
			spent += before - int(mp_after[int(c["hi"])])
	## Phase 2, MP is short: the rest spend what they have, most MP first, lowest HP% first, never below 0.
	if _sum(deficit) > 0:
		spent += _greedy_rest(members, healers, deficit, hp, mp_after, used, casts)
	return {"casts": casts, "mp_spent": spent, "full": _sum(deficit) == 0, "hp_after": hp, "mp_after": mp_after}


## Phase 2 on these arrays: each unused healer, most MP first, spends what they have on the lowest HP% first. The MP spent.
static func _greedy_rest(members: Array, healers: Array, deficit: Array, hp: Array, mp_after: Array, used: Dictionary, casts: Array) -> int:
	var spent := 0
	var order: Array = range(healers.size())
	order.sort_custom(func(a, b): return mp_after[a] > mp_after[b] if mp_after[a] != mp_after[b] else a < b)
	for hi in order:
		if _sum(deficit) == 0:
			break
		if used.has(hi) or not _can_cast(members, healers[hi]):
			continue
		var spells2 := _usable_spells(healers[hi], members.size())
		if spells2.is_empty():
			continue
		var step_casts := _budget_casts(spells2, int(healers[hi].get("member", -1)), deficit, int(mp_after[hi]), members)
		var before_mp := int(mp_after[hi])
		_apply_casts(step_casts, hi, deficit, hp, mp_after, casts)
		spent += before_mp - int(mp_after[hi])
	return spent


## Search states phase 1.5 may visit before it gives the party to the greedy phase 2.
const TOGETHER_STATES := 1000


## The casts, across every healer phase 1 left unused, that clear every deficit they can reach for the least MP; []
## when that cannot be done within each healer's own MP, or the search grows past TOGETHER_STATES.
static func _together_full(members: Array, healers: Array, deficit: Array, mp_after: Array, used: Dictionary, to_beat: int = INF) -> Array:
	var who: Array = []
	for hi in range(healers.size()):
		if not used.has(hi) and _can_cast(members, healers[hi]) and not _usable_spells(healers[hi], members.size()).is_empty():
			who.append(hi)
	if who.size() < 2:
		return []
	var d: Array = deficit.duplicate()
	for i in range(d.size()):
		var reached := false
		for hi in who:
			for sp in _usable_spells(healers[hi], members.size()):
				reached = reached or _reach(sp, int(healers[hi].get("member", -1)), i)
		if not reached:
			d[i] = 0
	if _sum(d) == 0:
		return []
	var mp: Array = []
	for hi in who:
		mp.append(int(mp_after[hi]))
	## Every (healer, spell), most HP per MP first, so a good plan is found early and bounds the rest.
	var moves: Array = []
	var ratio := INF * 1.0
	for k in range(who.size()):
		for sp in _usable_spells(healers[who[k]], members.size()):
			var most := 0
			for a in sp["amounts"]:
				most = most + int(a) if str(sp.get("mode", "one")) == "all" else max(most, int(a))
			if most <= 0:
				continue
			var r := float(max(int(sp["cost"]), 1)) / float(most)
			ratio = min(ratio, r)
			moves.append({"k": k, "hi": who[k], "spell": sp, "r": r})
	moves.sort_custom(func(a, b): return float(a["r"]) < float(b["r"]))
	## Only a plan cheaper than phase 2's own full plan (when it has one) is worth taking: that bounds the search.
	var ctx := {"seen": {}, "states": 0, "best": to_beat, "plan": [], "ratio": ratio}
	_together(d, mp, healers, moves, 0, [], ctx)
	if int(ctx["states"]) > TOGETHER_STATES or (ctx["plan"] as Array).is_empty():
		return []
	return ctx["plan"]


## Branch and bound: some cast must reach the first hurt member (casts commute), so branch on that; prune a branch
## that cannot beat the best full plan found (HP left x the best MP per HP any spell offers) or a state reached cheaper.
static func _together(d: Array, mp: Array, healers: Array, moves: Array, cost: int, path: Array, ctx: Dictionary) -> void:
	var t := -1
	for i in range(d.size()):
		if int(d[i]) > 0:
			t = i
			break
	if t < 0:
		if cost < int(ctx["best"]):
			ctx["best"] = cost
			ctx["plan"] = path.duplicate()
		return
	if cost + int(ceil(float(_sum(d)) * float(ctx["ratio"]))) >= int(ctx["best"]):
		return
	var key := str(d) + str(mp)
	if (ctx["seen"] as Dictionary).has(key) and int(ctx["seen"][key]) <= cost:
		return
	ctx["seen"][key] = cost
	ctx["states"] = int(ctx["states"]) + 1
	if int(ctx["states"]) > TOGETHER_STATES:
		return
	for mv in moves:
		var sp: Dictionary = mv["spell"]
		var k: int = mv["k"]
		var hm := int(healers[int(mv["hi"])].get("member", -1))
		if int(sp["cost"]) > int(mp[k]) or not _reach(sp, hm, t):
			continue
		var nd: Array = d.duplicate()
		var targets: Array = []
		for i in range(nd.size()):
			if (i == t or str(sp.get("mode", "one")) == "all") and int(nd[i]) > 0 and _reach(sp, hm, i):
				nd[i] = max(0, int(nd[i]) - int(sp["amounts"][i]))
				targets.append(i)
		var nm: Array = mp.duplicate()
		nm[k] = int(nm[k]) - int(sp["cost"])
		path.append({"hi": int(mv["hi"]), "spell": sp, "targets": targets})
		_together(nd, nm, healers, moves, cost + int(sp["cost"]), path, ctx)
		path.pop_back()


## Within this share of the cheapest bill, two healers cost "the same" and the MP fraction decides.
const TIE_BAND_PERCENT := 10


## candidates: [{"cost": int, "mp": int, "max_mp": int}, ...] -> the index of the healer who should cast.
## The cheapest wins; anyone within TIE_BAND_PERCENT of the cheapest is tied with it and the tie goes to the
## higher remaining MP fraction (balancing the drain), then more MP, then the lower cost, then list order.
## Deterministic on purpose: the same party and the same tap always pick the same healer.
static func choose_healer(candidates: Array) -> int:
	if candidates.is_empty():
		return -1
	var cheapest := INF
	for c in candidates:
		cheapest = min(cheapest, int(c["cost"]))
	var pick := -1
	var pick_frac := -1.0
	for i in range(candidates.size()):
		var c: Dictionary = candidates[i]
		if int(c["cost"]) * 100 > int(cheapest) * (100 + TIE_BAND_PERCENT):
			continue
		var frac := float(int(c["mp"])) / float(max(1, int(c.get("max_mp", c["mp"]))))
		var better := pick < 0
		if not better:
			var p: Dictionary = candidates[pick]
			if frac > pick_frac + 1e-9:
				better = true
			elif absf(frac - pick_frac) <= 1e-9:
				if int(c["mp"]) > int(p["mp"]) or (int(c["mp"]) == int(p["mp"]) and int(c["cost"]) < int(p["cost"])):
					better = true
		if better:
			pick = i
			pick_frac = frac
	return pick


static func _can_cast(members: Array, healer: Dictionary) -> bool:
	## A downed healer casts nothing.
	var hm := int(healer.get("member", -1))
	if hm >= 0 and hm < members.size():
		return bool(members[hm].get("alive", true)) and int(members[hm].get("hp", 0)) > 0
	return true


static func _reach_count(spells: Array, healer_member: int, deficit: Array) -> int:
	var k := 0
	for i in range(deficit.size()):
		if int(deficit[i]) <= 0:
			continue
		for sp in spells:
			if _reach(sp, healer_member, i):
				k += 1
				break
	return k


static func _apply_casts(step_casts: Array, hi: int, deficit: Array, hp: Array, mp_after: Array, out: Array) -> void:
	for c in step_casts:
		var sp: Dictionary = c["spell"]
		var amounts: Array = sp["amounts"]
		for t in c["targets"]:
			var add: int = min(int(amounts[t]), int(deficit[t]))
			deficit[t] = int(deficit[t]) - add
			hp[t] = int(hp[t]) + add
		mp_after[hi] = int(mp_after[hi]) - int(sp["cost"])
		out.append({"healer": hi, "spell": str(sp["id"]), "targets": c["targets"], "cost": int(sp["cost"])})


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
			healers.append({"member": hi, "mp": int(c.current_mp), "max_mp": int(c.max_mp), "spells": spells})
	return {"members": members, "healers": healers}


# ------------------------------------------------------------ consumables (the fallback when MP runs short)

## Items the fallback may EVER use. Whitelisted by what an item DOES, so a new restorative potion is picked up
## the day it is authored and anything that touches MP can never be: an item qualifies only if every effect it
## carries is one of these. Elixirs (heal_mp_percent), Ethers (heal_mp), Tents (save_point_only), the party-wide
## Elixir Communis (all_party) and every buff or bomb fall outside it by construction.
const ITEM_EFFECTS_ALLOWED := ["heal_hp", "heal_hp_percent", "revive", "cure_status", "cure_all_status"]
## ...and belt and braces, by id: struktured 2026-12-05 "don't use elixirs tho". Matched as a substring so
## elixir / megalixir and any future "*elixir*" stay out even if one were authored without an MP effect.
const ITEM_ID_NEVER := ["elixir"]


## "heal" / "revive" / "cure" when auto-heal may spend this item, "" when it never may.
static func item_kind(item_id: String, item: Dictionary) -> String:
	for bad in ITEM_ID_NEVER:
		if item_id.to_lower().contains(bad):
			return ""
	if item.is_empty():
		return ""
	## Consumables and curatives only (ItemSystem.ItemCategory: 0 CONSUMABLE, 2 CURATIVE).
	var cat := int(item.get("category", 0))
	if cat != 0 and cat != 2:
		return ""
	var fx = item.get("effects", {})
	if typeof(fx) != TYPE_DICTIONARY or (fx as Dictionary).is_empty():
		return ""
	for k in (fx as Dictionary).keys():
		if not ITEM_EFFECTS_ALLOWED.has(str(k)):
			return ""
	var revives := bool((fx as Dictionary).get("revive", false))
	var heals: bool = (fx as Dictionary).has("heal_hp") or (fx as Dictionary).has("heal_hp_percent")
	var cures: bool = (fx as Dictionary).has("cure_status") or bool((fx as Dictionary).get("cure_all_status", false))
	if revives:
		return "revive" if not cures else ""
	if heals and not cures:
		return "heal"
	if cures and not heals:
		return "cure"
	return ""


## PURE. Which consumables to spend, cheapest first. members: [{"hp","max_hp","alive","revivable","ailments":[ids]}].
## items: [{"id","kind":"heal"|"revive"|"cure","price":int,"stock":int,"mode":"one"|"all",
##          "amounts":[int per member — HP a heal adds / the HP a revive stands them up with, 0 = can't],
##          "cures":[status ids], "cure_all":bool}].
## kinds picks which stages run, in the fixed order revive -> heal -> cure.
## Returns {"uses": [{"item": id, "targets": [member idx]}], "hp_after": [int], "alive_after": [bool]}.
static func plan_items(members: Array, items: Array, kinds: Array = ["revive", "cure", "heal"]) -> Dictionary:
	var n := members.size()
	var stock := {}
	for it in items:
		stock[str(it["id"])] = int(it.get("stock", 0))
	var hp: Array = []
	var alive: Array = []
	for m in members:
		hp.append(int(m.get("hp", 0)))
		alive.append(bool(m.get("alive", true)) and int(m.get("hp", 0)) > 0)
	var uses: Array = []
	if kinds.has("revive"):
		for i in range(n):
			if alive[i] or not bool(members[i].get("revivable", true)):
				continue
			var best: Dictionary = {}
			for it in items:
				if str(it["kind"]) != "revive" or int(stock[str(it["id"])]) <= 0 or int((it["amounts"] as Array)[i]) <= 0:
					continue
				if best.is_empty() or int(it["price"]) < int(best["price"]) or (int(it["price"]) == int(best["price"]) and str(it["id"]) < str(best["id"])):
					best = it
			if best.is_empty():
				continue
			stock[str(best["id"])] = int(stock[str(best["id"])]) - 1
			alive[i] = true
			hp[i] = min(int(members[i]["max_hp"]), int((best["amounts"] as Array)[i]))
			uses.append({"item": str(best["id"]), "targets": [i]})
	if kinds.has("heal"):
		var d: Array = []
		for i in range(n):
			d.append(max(0, int(members[i]["max_hp"]) - int(hp[i])) if alive[i] else 0)
		## Two candidates, the cheaper full cover wins: the pick-by-pick loop, run on copies, and (when a party-wide
		## item could help two or more of the hurt) the best mix of party-wide counts and per-member covers.
		var g_hp: Array = hp.duplicate()
		var g_d: Array = d.duplicate()
		var g_stock: Dictionary = stock.duplicate()
		var g_uses := _heal_items_loop(members, items, g_hp, g_d, g_stock)
		## The exact least-gold cover within stock; only when that search runs out of room is the party-wide mix
		## (slow on a bag of big potions) weighed. The pick-by-pick plan keeps any tie, as it always has.
		var g_gold := _uses_gold(g_uses, items)
		var exact := _items_exact(items, d, stock, g_gold if _sum(g_d) == 0 else INF)
		var mix: Dictionary = exact if exact.has("gold") else {}
		if exact.has("capped"):
			mix = _group_mix(items, d, stock)
		var use_mix: bool = not mix.is_empty() and (_sum(g_d) > 0 or int(mix["gold"]) < g_gold)
		if use_mix:
			for u in mix["uses"]:
				uses.append(u)
			for i in range(n):
				hp[i] = int(hp[i]) + int(d[i])
			stock = mix["stock"]
		else:
			uses.append_array(g_uses)
			for i in range(n):
				hp[i] = g_hp[i]
			stock = g_stock
	if kinds.has("cure"):
		## The member-by-member pick, then the exact best (most ailments lifted, then least gold) when it does better.
		var greedy_stock: Dictionary = stock.duplicate()
		var greedy := _cure_items_greedy(members, items, alive, greedy_stock)
		var exact := _cure_items_exact(members, items, alive, stock, _cure_score(members, items, greedy))
		if exact.is_empty():
			uses.append_array(greedy)
			stock = greedy_stock
		else:
			uses.append_array(exact["uses"])
			stock = exact["stock"]
	return {"uses": uses, "hp_after": hp, "alive_after": alive}


## Search states _items_exact may visit before the other covers stand.
const ITEMS_EXACT_STATES := 1000


## The least-gold set of heal items, within stock, that closes every gap, if it costs less than `to_beat`:
## {"gold", "uses", "stock"}; {"capped": true} when the search grew past ITEMS_EXACT_STATES; else {} (none cheaper).
static func _items_exact(items: Array, d: Array, stock: Dictionary, to_beat: int) -> Dictionary:
	var heals: Array = []
	var ratio := INF * 1.0
	for it in items:
		if str(it["kind"]) != "heal" or int(stock.get(str(it["id"]), 0)) <= 0:
			continue
		var most := 0
		for a in it["amounts"]:
			most = most + int(a) if str(it.get("mode", "one")) == "all" else max(most, int(a))
		if most <= 0:
			continue
		heals.append({"it": it, "r": float(max(int(it["price"]), 1)) / float(most)})
		ratio = min(ratio, float(max(int(it["price"]), 1)) / float(most))
	if heals.is_empty() or _sum(d) == 0:
		return {}
	heals.sort_custom(func(a, b): return float(a["r"]) < float(b["r"]))
	var ctx := {"seen": {}, "states": 0, "best": to_beat, "plan": [], "ratio": ratio}
	_items_bnb(d.duplicate(), stock.duplicate(), heals, 0, [], ctx)
	if int(ctx["states"]) > ITEMS_EXACT_STATES:
		return {"capped": true}
	if (ctx["plan"] as Array).is_empty():
		return {}
	var st: Dictionary = stock.duplicate()
	for u in ctx["plan"]:
		st[str(u["item"])] = int(st[str(u["item"])]) - 1
	return {"gold": int(ctx["best"]), "uses": ctx["plan"], "stock": st}


## Branch and bound, as phase 1.5 does for spells: some item must reach the first hurt member, so branch on that.
static func _items_bnb(d: Array, stock: Dictionary, heals: Array, gold: int, path: Array, ctx: Dictionary) -> void:
	var t := -1
	for i in range(d.size()):
		if int(d[i]) > 0:
			t = i
			break
	if t < 0:
		if gold < int(ctx["best"]):
			ctx["best"] = gold
			ctx["plan"] = path.duplicate(true)
		return
	if gold + int(ceil(float(_sum(d)) * float(ctx["ratio"]))) >= int(ctx["best"]):
		return
	var key := str(d) + str(stock)
	if (ctx["seen"] as Dictionary).has(key) and int(ctx["seen"][key]) <= gold:
		return
	ctx["seen"][key] = gold
	ctx["states"] = int(ctx["states"]) + 1
	if int(ctx["states"]) > ITEMS_EXACT_STATES:
		return
	for h in heals:
		var it: Dictionary = h["it"]
		var id := str(it["id"])
		if int(stock[id]) <= 0 or int(it["amounts"][t]) <= 0:
			continue
		var nd: Array = d.duplicate()
		var targets: Array = []
		for i in range(nd.size()):
			if (i == t or str(it.get("mode", "one")) == "all") and int(nd[i]) > 0 and int(it["amounts"][i]) > 0:
				nd[i] = max(0, int(nd[i]) - int(it["amounts"][i]))
				targets.append(i)
		var ns: Dictionary = stock.duplicate()
		ns[id] = int(ns[id]) - 1
		path.append({"item": id, "targets": targets})
		_items_bnb(nd, ns, heals, gold + int(it["price"]), path, ctx)
		path.pop_back()


## The cure stage pick by pick (mutates stock), returning the uses: each living member in turn, the cheapest single
## item per ailment, or the cheapest cure-all when singles can't cover it or it costs no more.
static func _cure_items_greedy(members: Array, items: Array, alive: Array, stock: Dictionary) -> Array:
	var uses: Array = []
	var n := members.size()
	for i in range(n):
		if not alive[i]:
			continue
		var remaining: Array = []
		for s2 in members[i].get("ailments", []):
			remaining.append(str(s2))
		var guard2 := 0
		while not remaining.is_empty() and guard2 < 16:
			guard2 += 1
			## Cheapest single item per remaining ailment, and the cheapest cure-all.
			var singles_total := 0
			var all_single := true
			var single_pick := {}
			for st in remaining:
				var b: Dictionary = {}
				for it in items:
					if str(it["kind"]) == "cure" and int(stock[str(it["id"])]) > 0 and (it.get("cures", []) as Array).has(st):
						if b.is_empty() or int(it["price"]) < int(b["price"]) or (int(it["price"]) == int(b["price"]) and str(it["id"]) < str(b["id"])):
							b = it
				if b.is_empty():
					all_single = false
				else:
					single_pick[st] = b
			var picked_set := {}
			for st in single_pick:
				picked_set[str(single_pick[st]["id"])] = single_pick[st]
			for k in picked_set:
				singles_total += int(picked_set[k]["price"])
			var cure_all: Dictionary = {}
			for it in items:
				if str(it["kind"]) == "cure" and bool(it.get("cure_all", false)) and int(stock[str(it["id"])]) > 0:
					if cure_all.is_empty() or int(it["price"]) < int(cure_all["price"]):
						cure_all = it
			var use_all := not cure_all.is_empty() and (not all_single or (int(cure_all["price"]) <= singles_total and remaining.size() > 1))
			if use_all:
				stock[str(cure_all["id"])] = int(stock[str(cure_all["id"])]) - 1
				uses.append({"item": str(cure_all["id"]), "targets": [i]})
				remaining.clear()
			elif not single_pick.is_empty():
				for k in picked_set:
					if int(stock[k]) <= 0:
						continue
					stock[k] = int(stock[k]) - 1
					uses.append({"item": str(k), "targets": [i]})
					var cured: Array = picked_set[k].get("cures", [])
					remaining = remaining.filter(func(x): return not cured.has(x))
				## Anything no item can lift stays as it is.
				remaining.clear()
			else:
				break
	return uses


## [ailments these uses lift, -gold]: what the cure stage is scored on, most lifted first, then least gold.
static func _cure_score(members: Array, items: Array, uses: Array) -> Array:
	var by_id := {}
	for it in items:
		by_id[str(it["id"])] = it
	var lifted := {}
	var gold := 0
	for u in uses:
		var it: Dictionary = by_id.get(str(u["item"]), {})
		gold += int(it.get("price", 0))
		var t := int(u["targets"][0])
		for s in members[t].get("ailments", []):
			if bool(it.get("cure_all", false)) or (it.get("cures", []) as Array).has(str(s)):
				lifted["%d:%s" % [t, s]] = true
	return [lifted.size(), -gold]


## Search states _cure_items_exact may visit before the pick-by-pick stands.
const CURE_EXACT_STATES := 2000


## The best cure plan over every member's choice (a cure-all, single items for any of their ailments, or nothing),
## within stock: {"uses", "stock"} when it lifts more than `to_beat` or as much for less gold; else {} (the
## pick-by-pick stands: no better, or the search grew past CURE_EXACT_STATES).
static func _cure_items_exact(members: Array, items: Array, alive: Array, stock: Dictionary, to_beat: Array) -> Dictionary:
	var cures: Array = []
	for it in items:
		if str(it["kind"]) == "cure" and int(stock.get(str(it["id"]), 0)) > 0:
			cures.append(it)
	cures.sort_custom(func(a, b): return int(a["price"]) < int(b["price"]) if int(a["price"]) != int(b["price"]) else str(a["id"]) < str(b["id"]))
	var who: Array = []
	for i in range(members.size()):
		if alive[i] and not (members[i].get("ailments", []) as Array).is_empty():
			who.append(i)
	if who.is_empty() or cures.is_empty():
		return {}
	var ctx := {"states": 0, "best": to_beat, "plan": null, "seen": {}}
	_cure_dfs(members, cures, who, 0, stock.duplicate(), [], 0, 0, ctx)
	if int(ctx["states"]) > CURE_EXACT_STATES or ctx["plan"] == null:
		return {}
	var st: Dictionary = stock.duplicate()
	var out: Array = []
	for u in ctx["plan"]:
		st[str(u["item"])] = int(st[str(u["item"])]) - 1
		out.append({"item": str(u["item"]), "targets": u["targets"]})
	return {"uses": out, "stock": st}


static func _cure_dfs(members: Array, cures: Array, who: Array, wi: int, stock: Dictionary, path: Array, lifted: int, gold: int, ctx: Dictionary) -> void:
	ctx["states"] = int(ctx["states"]) + 1
	if int(ctx["states"]) > CURE_EXACT_STATES:
		return
	var key := "%d|%s" % [wi, str(stock)]
	var mine := [lifted, -gold]
	if (ctx["seen"] as Dictionary).has(key):
		var was: Array = ctx["seen"][key]
		if int(was[0]) > lifted or (int(was[0]) == lifted and int(was[1]) >= -gold):
			return
	ctx["seen"][key] = mine
	if wi >= who.size():
		var b: Array = ctx["best"]
		if lifted > int(b[0]) or (lifted == int(b[0]) and -gold > int(b[1])):
			ctx["best"] = mine
			ctx["plan"] = path.duplicate(true)
		return
	var i: int = who[wi]
	var ails: Array = members[i].get("ailments", [])
	## This member's options: every set of cure items (at most one of each) from what is left, cheapest first.
	var options: Array = [[]]
	for it in cures:
		if int(stock[str(it["id"])]) <= 0:
			continue
		var helps := bool(it.get("cure_all", false))
		for s in ails:
			helps = helps or (it.get("cures", []) as Array).has(str(s))
		if not helps:
			continue
		var more: Array = []
		for o in options:
			var o2: Array = (o as Array).duplicate()
			o2.append(it)
			more.append(o2)
		options.append_array(more)
		if options.size() > 64:
			break
	for o in options:
		var got := {}
		var g := 0
		var st: Dictionary = stock.duplicate()
		var step: Array = []
		for it in o:
			g += int(it["price"])
			st[str(it["id"])] = int(st[str(it["id"])]) - 1
			step.append({"item": str(it["id"]), "targets": [i], "price": int(it["price"]), "cures": it.get("cures", []), "cure_all": bool(it.get("cure_all", false))})
			for s in ails:
				if bool(it.get("cure_all", false)) or (it.get("cures", []) as Array).has(str(s)):
					got[str(s)] = true
		var p2: Array = path.duplicate()
		p2.append_array(step)
		_cure_dfs(members, cures, who, wi + 1, st, p2, lifted + got.size(), gold + g, ctx)


## Heal with consumables pick by pick (mutates hp, d and stock), returning the uses. Lowest HP% first; the exact
## stock-aware cover per member where no party-wide item is in play, else the best HP-per-gold pick.
static func _heal_items_loop(members: Array, items: Array, hp: Array, d: Array, stock: Dictionary) -> Array:
	var uses: Array = []
	var guard := 0
	var no_cover := {}
	while guard < 256 and _sum(d) > 0:
		guard += 1
		var live_items: Array = []
		for it in items:
			if str(it["kind"]) == "heal" and int(stock[str(it["id"])]) > 0:
				## Priced in gold, not MP: _best_for reads "cost", and "cheapest first" is the item's own price.
				var priced: Dictionary = it.duplicate()
				priced["cost"] = int(it["price"])
				live_items.append(priced)
		if live_items.is_empty():
			break
		var picked := false
		var has_group := false
		for it in live_items:
			if str(it["mode"]) == "all":
				has_group = true
		## With one member hurt, a party-wide item heals only them: it is one more single-target item at its price.
		var hurt := 0
		for v in d:
			if int(v) > 0:
				hurt += 1
		for t in _by_hp_pct(state_with_hp(members, hp, d), d):
			## No party-wide choice to weigh: the cheapest-gold way to cover this member's gap from what the
			## bag actually HOLDS (two small potions beat one big one when they cost less). A gap the whole bag
			## can't close stays uncloseable as items are spent, so it is solved once, never per pick.
			if (not has_group or hurt == 1) and not no_cover.has(t):
				var seq: Array = _bounded_cover(live_items, t, int(d[t]), stock)
				if seq.is_empty():
					no_cover[t] = true
				else:
					for sp2 in seq:
						uses.append({"item": str(sp2["id"]), "targets": [t]})
						stock[str(sp2["id"])] = int(stock[str(sp2["id"])]) - 1
					hp[t] = int(hp[t]) + min(int(d[t]), _sum_amounts(seq, t))
					d[t] = 0
					picked = true
					break
			var choice := _best_for(live_items, -1, d, t, INF)
			if choice.is_empty():
				continue
			var sp: Dictionary = choice["spell"]
			for i in choice["targets"]:
				var add: int = min(int((sp["amounts"] as Array)[i]), int(d[i]))
				d[i] = int(d[i]) - add
				hp[i] = int(hp[i]) + add
			stock[str(sp["id"])] = int(stock[str(sp["id"])]) - 1
			uses.append({"item": str(sp["id"]), "targets": choice["targets"]})
			picked = true
			break
		if not picked:
			break
	return uses


## Gold the uses cost, at each item's price.
static func _uses_gold(uses: Array, items: Array) -> int:
	var price := {}
	for it in items:
		price[str(it["id"])] = int(it["price"])
	var g := 0
	for u in uses:
		g += int(price.get(str(u["item"]), 0))
	return g


## Party-wide count combinations _group_mix will try before leaving it to the pick-by-pick loop.
const MAX_GROUP_MIXES := 64


## Cheapest way to close EVERY gap when party-wide items are in the bag and two or more members are hurt:
## each count of the party-wide items, then each member's stock-aware cover from what is left, members taken
## smallest gap first and again largest first. {} when that doesn't apply or nothing closes every gap.
## Returns {"gold", "uses", "stock"}.
static func _group_mix(items: Array, d: Array, stock: Dictionary) -> Dictionary:
	var hurt: Array = []
	for i in range(d.size()):
		if int(d[i]) > 0:
			hurt.append(i)
	if hurt.size() < 2:
		return {}
	var groups: Array = []
	var singles: Array = []
	for it in items:
		if str(it["kind"]) != "heal" or int(stock.get(str(it["id"]), 0)) <= 0:
			continue
		if str(it["mode"]) == "all":
			groups.append(it)
		else:
			singles.append(it)
	if groups.is_empty():
		return {}
	## Count ranges per party-wide item: never more than its stock or than it takes to close the biggest gap alone.
	var caps: Array = []
	var combos := 1
	for g in groups:
		var need := 0
		for i in hurt:
			var a := int((g["amounts"] as Array)[i])
			if a > 0:
				need = max(need, int(ceil(float(d[i]) / float(a))))
		var cap: int = min(int(stock[str(g["id"])]), need)
		caps.append(cap)
		combos *= cap + 1
	if combos > MAX_GROUP_MIXES:
		return {}
	var best: Dictionary = {}
	for c in range(combos):
		var counts: Array = []
		var rest := c
		for cap in caps:
			counts.append(rest % (int(cap) + 1))
			rest = (rest - rest % (int(cap) + 1)) / (int(cap) + 1)
		var rem: Array = d.duplicate()
		var base_stock: Dictionary = stock.duplicate()
		var gold := 0
		var base_uses: Array = []
		for gi in range(groups.size()):
			var g: Dictionary = groups[gi]
			for _k in range(int(counts[gi])):
				base_uses.append({"item": str(g["id"]), "targets": hurt.duplicate()})
				gold += int(g["price"])
				base_stock[str(g["id"])] = int(base_stock[str(g["id"])]) - 1
				for i in hurt:
					rem[i] = max(0, int(rem[i]) - int((g["amounts"] as Array)[i]))
		for smallest_first in [true, false]:
			var order: Array = hurt.filter(func(i): return int(rem[i]) > 0)
			order.sort_custom(func(x, y): return (int(rem[x]) < int(rem[y]) if smallest_first else int(rem[x]) > int(rem[y])) if int(rem[x]) != int(rem[y]) else x < y)
			var st: Dictionary = base_stock.duplicate()
			var u: Array = base_uses.duplicate()
			var total := gold
			var ok := true
			for i in order:
				var seq: Array = _bounded_cover(singles, i, int(rem[i]), st)
				if seq.is_empty():
					ok = false
					break
				for it in seq:
					u.append({"item": str(it["id"]), "targets": [i]})
					total += int(it["price"])
					st[str(it["id"])] = int(st[str(it["id"])]) - 1
			if ok and (best.is_empty() or total < int(best["gold"])):
				best = {"gold": total, "uses": u, "stock": st}
	return best


## Cheapest-gold set of items, within `stock`, adding AT LEAST d HP to member t; [] when the bag can't.
## Ties go to less overheal. Bounded 0/1 cover knapsack: each item's useful copies split into 1,2,4,... bundles.
static func _bounded_cover(items: Array, t: int, d: int, stock: Dictionary) -> Array:
	if d <= 0:
		return []
	var amt := PackedInt64Array()
	var cost := PackedInt64Array()
	var src := PackedInt32Array()
	var cnt := PackedInt32Array()
	for ii in range(items.size()):
		var a := int((items[ii]["amounts"] as Array)[t])
		if a <= 0:
			continue
		## More copies than it takes to close the gap alone can never be part of a cheapest cover.
		var s: int = min(int(stock.get(str(items[ii]["id"]), 0)), int(ceil(float(d) / float(a))))
		var k := 1
		while s > 0:
			var take: int = min(k, s)
			amt.append(a * take)
			cost.append(int(items[ii]["price"]) * take)
			src.append(ii)
			cnt.append(take)
			s -= take
			k *= 2
	## Sized in steps of the amounts' gcd (500 for the shop's potions), not single HP: every reachable sum is a multiple
	## of it, so covering d is covering ceil(d / g) steps, and the cost and overheal order are unchanged.
	var step := 0
	for a in amt:
		step = _gcd(step, int(a))
	if step > 1:
		d = int(ceil(float(d) / float(step)))
		for j in range(amt.size()):
			amt[j] = int(amt[j]) / step
	var m := amt.size()
	var w := d + 1
	var best := PackedInt64Array()
	var got := PackedInt64Array()
	best.resize(w)
	got.resize(w)
	best.fill(INF)
	got.fill(0)
	best[0] = 0
	var took := PackedByteArray()
	took.resize(m * w)
	took.fill(0)
	for j in range(m):
		var aj: int = amt[j]
		var cj: int = cost[j]
		for h in range(d, 0, -1):
			var pv: int = h - aj
			if pv < 0:
				pv = 0
			if best[pv] >= INF:
				continue
			var c: int = best[pv] + cj
			var g: int = got[pv] + aj
			if c < best[h] or (c == best[h] and g < got[h]):
				best[h] = c
				got[h] = g
				took[j * w + h] = 1
	if best[d] >= INF:
		return []
	var out: Array = []
	var h := d
	for j in range(m - 1, -1, -1):
		if h > 0 and took[j * w + h] == 1:
			for _c in range(cnt[j]):
				out.append(items[src[j]])
			h = max(0, h - int(amt[j]))
	return out


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var r := a % b
		a = b
		b = r
	return absi(a)


static func _sum_amounts(seq: Array, t: int) -> int:
	var total := 0
	for sp in seq:
		total += int((sp["amounts"] as Array)[t])
	return total


static func state_with_hp(members: Array, hp: Array, d: Array) -> Array:
	var out: Array = []
	for i in range(members.size()):
		out.append({"max_hp": int(members[i]["max_hp"]), "hp": int(hp[i])})
	return out


# ------------------------------------------------------------ the real party

static func _alive(c) -> bool:
	return c is Combatant and is_instance_valid(c) and c.is_alive


static func _can_use_magic(c) -> bool:
	## Silence stays on between fights and blocks casting (JobSystem.can_use_ability): no casts from them.
	return _alive(c) and not c.has_status("silence")


## Ailments an item can lift out of battle: FieldCast's own list minus doom (only a cleanse spell zeroes the counter).
static func _item_ailments(c: Combatant) -> Array[String]:
	var out: Array[String] = []
	for s in FieldCast._ailments(c):
		if str(s) != "doom":
			out.append(str(s))
	return out


## The cheapest known spell of this FieldCast kind that `healer` can pay for and aim at `target` -> {"id","cost"} or {}.
static func _cheapest_spell(healer: Combatant, kind: String, target: Combatant) -> Dictionary:
	if not _can_use_magic(healer):
		return {}
	var best: Dictionary = {}
	for id in healer.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or FieldCast.kind(ability) != kind:
			continue
		var mode := FieldCast.target_mode(ability)
		if mode == "self" and healer != target:
			continue
		var cost := int(JobSystem.get_ability_mp_cost(healer, str(id)))
		if cost > int(healer.current_mp):
			continue
		if FieldCast.refusal(ability, target) != "":
			continue
		if best.is_empty() or cost < int(best["cost"]) or (cost == int(best["cost"]) and str(id) < str(best["id"])):
			best = {"id": str(id), "cost": cost, "mode": mode}
	return best


## Revive or cure ONE member with the most MP-economic healer's cheapest spell. Returns the caster's name or "".
static func _cast_for(party: Array, kind: String, target: Combatant) -> Dictionary:
	var cands: Array = []
	var picks: Array = []
	for c in party:
		var sp := _cheapest_spell(c, kind, target)
		if sp.is_empty():
			continue
		cands.append({"cost": int(sp["cost"]), "mp": int(c.current_mp), "max_mp": int(c.max_mp)})
		picks.append({"caster": c, "spell": sp})
	if cands.is_empty():
		return {}
	## A revival (the raised stand up hurt), or a cleanse while anyone is hurt: whoever cannot heal casts it, so a
	## healer's MP is left for the wounds. A Raise also spares whoever could cleanse the ailing.
	if kind == "revive" or (kind == "cleanse" and _anyone_hurt(party)):
		var ailing: Array = []
		if kind == "revive":
			for t in party:
				if _alive(t) and not FieldCast._ailments(t).is_empty():
					ailing.append(t)
		## The fallen keep their ailments: the one being raised may need the Esuna next.
		var raised_ails: bool = kind == "revive" and not FieldCast._ailments(target).is_empty()
		var spare_c: Array = []
		var spare_p: Array = []
		for i in range(picks.size()):
			var m: Combatant = picks[i]["caster"]
			if not _could_heal_another(m) and not _could_cleanse_another(m, ailing) and not (raised_ails and _knows_cleanse_for_others(m)):
				spare_c.append(cands[i])
				spare_p.append(picks[i])
		if not spare_p.is_empty():
			cands = spare_c
			picks = spare_p
	var w: Dictionary = picks[choose_healer(cands)]
	var caster: Combatant = w["caster"]
	var spell_id: String = w["spell"]["id"]
	var targets: Array = party if str(w["spell"]["mode"]) == "all" else [target]
	var r: Dictionary = FieldCast.cast(caster, spell_id, targets)
	if not bool(r.get("ok", false)):
		return {}
	return {"caster": str(caster.combatant_name), "spell": str(JobSystem.get_ability(spell_id).get("name", spell_id))}


## Whether a living member is below full HP.
static func _anyone_hurt(party: Array) -> bool:
	for t in party:
		if _alive(t) and int(t.current_hp) < int(t.max_hp):
			return true
	return false


## Item inputs for plan_items, read from the party's shared bag through ItemSystem's own estimates.
static func _gather_items(party: Array, members: Array) -> Array:
	var out: Array = []
	var bag: Dictionary = ItemSystem.party_inventory(party)
	var ids: Array = bag.keys()
	ids.sort()
	for id in ids:
		var item: Dictionary = ItemSystem.get_item(str(id))
		var kind := item_kind(str(id), item)
		if kind == "":
			continue
		var fx: Dictionary = item.get("effects", {})
		var mode := "all" if int(item.get("target_type", 0)) == ItemSystem.TargetType.ALL_ALLIES else "one"
		if mode == "all" and kind != "heal":
			continue
		var amounts: Array = []
		for t in party:
			var amt := 0
			if t is Combatant and is_instance_valid(t):
				amt = int(ItemSystem.estimate_item_revive(str(id), t)) if kind == "revive" else (int(ItemSystem.estimate_item_heal(str(id), t)) if kind == "heal" else 1)
			amounts.append(amt)
		var cures: Array = []
		for s in fx.get("cure_status", []):
			cures.append(str(s))
		out.append({"id": str(id), "kind": kind, "price": int(item.get("cost", 0)), "stock": int(bag[id]), "mode": mode,
			"amounts": amounts, "cures": cures, "cure_all": bool(fx.get("cure_all_status", false)), "name": str(item.get("name", id))})
	return out


static func _member_states(party: Array) -> Array:
	var out: Array = []
	for m in party:
		var ok: bool = m is Combatant and is_instance_valid(m)
		out.append({
			"hp": int(m.current_hp) if ok else 0,
			"max_hp": int(m.max_hp) if ok else 0,
			"alive": bool(m.is_alive) if ok else false,
			"revivable": ok and not m.is_alive and m.can_be_revived(),
			"ailments": _item_ailments(m) if ok and m.is_alive else [],
		})
	return out


## When someone is down and nobody can cast a revival spell, but a living member who knows one (with the MP for it)
## is only silenced: lift their silence (cleanse spell, else a curative item) so step 1 can use their MP.
static func _unsilence_a_reviver(party: Array, ctx: Dictionary, cured: Array) -> void:
	var fallen: Array = []
	for m in party:
		if m is Combatant and is_instance_valid(m) and not m.is_alive and m.can_be_revived():
			fallen.append(m)
	if fallen.is_empty():
		return
	for c in party:
		if c is Combatant and is_instance_valid(c) and not _cheapest_spell(c, "revive", fallen[0]).is_empty():
			return
	for m in party:
		if not (m is Combatant and is_instance_valid(m) and m.is_alive and m.has_status("silence")):
			continue
		var raises := false
		for id in m.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			if not ability.is_empty() and FieldCast.kind(ability) == "revive" and FieldCast.target_mode(ability) != "self" \
					and int(JobSystem.get_ability_mp_cost(m, str(id))) <= int(m.current_mp) and FieldCast.refusal(ability, fallen[0]) == "":
				raises = true
				break
		if not raises:
			continue
		var had := FieldCast._ailments(m)
		var cr := _cast_for(party, "cleanse", m)
		if not cr.is_empty():
			ctx["casts"]["%s: %s" % [cr["caster"], cr["spell"]]] = 1 + int(ctx["casts"].get("%s: %s" % [cr["caster"], cr["spell"]], 0))
		else:
			_use_items(party, "cure", ctx, m, ["silence"])
		var now := FieldCast._ailments(m)
		var lifted: Array = had.filter(func(s): return not now.has(s))
		if not lifted.is_empty():
			_note_cured(cured, str(m.combatant_name), lifted)
		if not m.has_status("silence"):
			return


## When someone is ailing and nobody can cast a cleanse spell, but a living member who knows one (with the MP for it)
## is only silenced: lift just their silence with an item, so step 2's spells cure the rest for MP instead of items.
static func _unsilence_a_cleanser(party: Array, ctx: Dictionary, cured: Array) -> void:
	var ailing: Array = []
	for t in party:
		if _alive(t) and not FieldCast._ailments(t).is_empty():
			ailing.append(t)
	for c in party:
		for t in ailing:
			if not _cheapest_spell(c, "cleanse", t).is_empty():
				return
	for m in party:
		if not (_alive(m) and m.has_status("silence")):
			continue
		var useful := false
		for id in m.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			if ability.is_empty() or FieldCast.kind(ability) != "cleanse" or int(JobSystem.get_ability_mp_cost(m, str(id))) > int(m.current_mp):
				continue
			for t in ailing:
				if (t == m and FieldCast._ailments(m).size() > 1) or (t != m and FieldCast.target_mode(ability) != "self"):
					useful = true
		if not useful:
			continue
		## A Remedy lifts everything it touches, not only the silence: report what actually came off.
		var had := FieldCast._ailments(m)
		_use_items(party, "cure", ctx, m, ["silence"])
		var now := FieldCast._ailments(m)
		var lifted: Array = had.filter(func(s): return not now.has(s))
		if not lifted.is_empty():
			_note_cured(cured, str(m.combatant_name), lifted)
		if not m.has_status("silence"):
			return


## The living ailing (struktured 2026-12-10): the doomed first, then silenced members who could cleanse or heal another, then the rest.
static func _cleansers_first(party: Array) -> Array:
	var ailing: Array = []
	var anyone_hurt := false
	for t in party:
		if _alive(t) and not FieldCast._ailments(t).is_empty():
			ailing.append(t)
		if _alive(t) and int(t.current_hp) < int(t.max_hp):
			anyone_hurt = true
	var first: Array = []
	var healers: Array = []
	var doomed: Array = []
	var rest: Array = []
	for m in ailing:
		if int(m.doom_counter) > 0:
			## No item lifts doom, and it kills: a short-MP Esuna goes there, the bag takes the rest.
			doomed.append(m)
		elif m.has_status("silence") and _could_cleanse_another(m, ailing):
			first.append(m)
		elif m.has_status("silence") and anyone_hurt and _could_heal_another(m):
			healers.append(m)
		else:
			rest.append(m)
	return doomed + first + healers + rest


## Whether `m` knows a heal spell that reaches beyond themselves and holds the MP for it. Silence aside.
static func _could_heal_another(m: Combatant) -> bool:
	for id in m.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or FieldCast.kind(ability) != "heal" or FieldCast.target_mode(ability) == "self":
			continue
		if int(JobSystem.get_ability_mp_cost(m, str(id))) <= int(m.current_mp):
			return true
	return false


## Whether `m` knows a cleanse spell that reaches beyond themselves and holds the MP for it. Silence aside.
static func _knows_cleanse_for_others(m: Combatant) -> bool:
	for id in m.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or FieldCast.kind(ability) != "cleanse" or FieldCast.target_mode(ability) == "self":
			continue
		if int(JobSystem.get_ability_mp_cost(m, str(id))) <= int(m.current_mp):
			return true
	return false


## Whether `m` knows a cleanse spell for someone else in `ailing` and holds the MP for it. Silence aside.
static func _could_cleanse_another(m: Combatant, ailing: Array) -> bool:
	for id in m.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or FieldCast.kind(ability) != "cleanse" or FieldCast.target_mode(ability) == "self":
			continue
		if int(JobSystem.get_ability_mp_cost(m, str(id))) > int(m.current_mp):
			continue
		for o in ailing:
			if o != m and FieldCast.refusal(ability, o) == "":
				return true
	return false


## A fallen member worth one revive item first: stood up, they could cast a revival spell they know, with the MP
## they still hold, on another of the fallen. null when nobody is.
static func _fallen_reviver(party: Array):
	var fallen: Array = []
	for m in party:
		if m is Combatant and is_instance_valid(m) and not m.is_alive and m.can_be_revived():
			fallen.append(m)
	if fallen.size() < 2:
		return null
	## Silence survives death and revive; a silenced reviver still goes first, since _unsilence_a_reviver lifts it on the
	## next round and they needed the item anyway.
	for m in fallen:
		if _could_raise_another(m, fallen):
			return m
	return null


## Whether `m`, once standing, knows a revival spell for someone else in `fallen` and holds the MP for it. Silence aside.
static func _could_raise_another(m: Combatant, fallen: Array) -> bool:
	for id in m.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or FieldCast.kind(ability) != "revive" or FieldCast.target_mode(ability) == "self":
			continue
		if int(JobSystem.get_ability_mp_cost(m, str(id))) > int(m.current_mp):
			continue
		for o in fallen:
			if o != m and FieldCast.refusal(ability, o) == "":
				return true
	return false


## The revivable fallen: those who could raise another once standing first, then those who could heal or cleanse another.
static func _revivers_first(party: Array) -> Array:
	var fallen: Array = []
	for m in party:
		if m is Combatant and is_instance_valid(m) and not m.is_alive and m.can_be_revived():
			fallen.append(m)
	var first: Array = []
	var helpers: Array = []
	var rest: Array = []
	for m in fallen:
		if _could_raise_another(m, fallen):
			first.append(m)
		elif _could_tend_another(m):
			helpers.append(m)
		else:
			rest.append(m)
	return first + helpers + rest


## Whether `m`, once standing, knows a heal or cleanse spell for someone else and holds the MP for it. Silence aside.
static func _could_tend_another(m: Combatant) -> bool:
	for id in m.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or not (FieldCast.kind(ability) in ["heal", "cleanse"]) or FieldCast.target_mode(ability) == "self":
			continue
		if int(JobSystem.get_ability_mp_cost(m, str(id))) <= int(m.current_mp):
			return true
	return false


## The free MP restores `c` knows, the job's free move included (Pray, Channel): an "mp" spell that costs nothing.
static func _free_mp_spells(c: Combatant) -> Array:
	var ids: Array = c.get_known_abilities().duplicate()
	var fm: Variant = (c.job as Dictionary).get("free_move", {}) if c.job is Dictionary else {}
	if fm is Dictionary and str((fm as Dictionary).get("ability_id", "")) != "" and not ids.has(str(fm["ability_id"])):
		ids.append(str(fm["ability_id"]))
	var out: Array = []
	for id in ids:
		var ability: Dictionary = JobSystem.get_ability(str(id))
		if ability.is_empty() or FieldCast.kind(ability) != "mp" or int(JobSystem.get_ability_mp_cost(c, str(id))) > 0:
			continue
		out.append({"id": str(id), "mode": FieldCast.target_mode(ability)})
	return out


## Whether some living, unsilenced member's free Pray or Channel can refill `t`'s MP.
static func _free_mp_reaches(party: Array, t: Combatant) -> bool:
	for c in party:
		if not _can_use_magic(c):
			continue
		for sp in _free_mp_spells(c):
			if str(sp["mode"]) != "self" or c == t:
				return true
	return false


## Whether `m` knows a spell Auto-Heal pays MP for (heal, revive, cleanse or regen) that has someone to land on right
## now and `m` can cast (not silenced): only then is their MP worth topping up, so a refill never happens with nothing in the readout to show for it.
static func _has_paid_work(m: Combatant, party: Array) -> bool:
	if not _can_use_magic(m):
		return false
	var regen_ok := _nothing_urgent(party)
	for id in m.get_known_abilities():
		var ability: Dictionary = JobSystem.get_ability(str(id))
		var kind := FieldCast.kind(ability)
		if ability.is_empty() or not (kind in ["heal", "revive", "cleanse", "regen"]) or int(JobSystem.get_ability_mp_cost(m, str(id))) <= 0:
			continue
		if kind == "regen" and not regen_ok:
			continue
		for t in party:
			if not (t is Combatant and is_instance_valid(t)) or (FieldCast.target_mode(ability) == "self" and t != m):
				continue
			if kind == "regen" and int(t.current_hp) * 100 >= int(t.max_hp) * REGEN_BELOW_PERCENT:
				continue
			if FieldCast.refusal(ability, t) == "":
				return true
	return false


## struktured 2026-12-10: Pray and Channel stay free out of battle, so they are the cheapest MP there is. Before a stage
## spends MP, every living caster is topped up with them; ctx["restored"] counts the MP they gave, ctx["free"] the casts.
static func _top_up_mp(party: Array, ctx: Dictionary) -> void:
	for t in party:
		if not _alive(t) or int(t.current_mp) >= int(t.max_mp) or not _has_paid_work(t, party):
			continue
		for _i in range(int(t.max_mp) - int(t.current_mp) + 1):
			if int(t.current_mp) >= int(t.max_mp):
				break
			var gave := 0
			for c in party:
				if not _can_use_magic(c):
					continue
				for sp in _free_mp_spells(c):
					if str(sp["mode"]) == "self" and c != t:
						continue
					var before := 0
					for m in party:
						before += int(m.current_mp) if _alive(m) else 0
					var r: Dictionary = FieldCast.cast(c, str(sp["id"]), party if str(sp["mode"]) == "all" else [t])
					var after := 0
					for m in party:
						after += int(m.current_mp) if _alive(m) else 0
					if bool(r.get("ok", false)) and after > before:
						gave = after - before
						var key := "%s: %s" % [c.combatant_name, str(JobSystem.get_ability(str(sp["id"])).get("name", sp["id"]))]
						ctx["free"][key] = 1 + int(ctx["free"].get(key, 0))
						break
				if gave > 0:
					break
			if gave <= 0:
				break
			ctx["restored"] = int(ctx["restored"]) + gave


## Heal rounds per run: each needs HP to rise, so this only bounds a party whose free refills never run dry.
const MAX_HEAL_ROUNDS := 64


static func _party_hp(party: Array) -> int:
	var n := 0
	for m in party:
		n += int(m.current_hp) if _alive(m) else 0
	return n


## Below this share of max HP a member is worth a Regen (struktured 2026-12-10).
const REGEN_BELOW_PERCENT := 70


static func _regen_held() -> String:
	return "Regen is kept for anyone below %d%% HP, and no one is that low." % REGEN_BELOW_PERCENT


## Whether the only healing anyone knows is Regen and every hurt member is at or above REGEN_BELOW_PERCENT.
static func _regen_holds_back(party: Array) -> bool:
	if _anyone_knows(party, "heal") or not _anyone_knows(party, "regen"):
		return false
	for t in party:
		if _alive(t) and int(t.current_hp) < int(t.max_hp) and int(t.current_hp) * 100 < int(t.max_hp) * REGEN_BELOW_PERCENT:
			return false
	return true


static func _regen_unreached() -> String:
	return "Regen is kept for anyone below %d%% HP, and no one's Regen reaches who is." % REGEN_BELOW_PERCENT


## Whether the only healing anyone knows is Regen, someone is below REGEN_BELOW_PERCENT, and no one's Regen reaches
## them (Recreatio is self-only): reach, not MP or a missing spell, is why they are left. Silence and MP aside.
static func _regen_misses_the_low(party: Array) -> bool:
	if _anyone_knows(party, "heal") or not _anyone_knows(party, "regen"):
		return false
	var low := false
	for t in party:
		if not _alive(t) or int(t.current_hp) * 100 >= int(t.max_hp) * REGEN_BELOW_PERCENT:
			continue
		low = true
		for c in party:
			if not _alive(c):
				continue
			for id in c.get_known_abilities():
				var ability: Dictionary = JobSystem.get_ability(str(id))
				if FieldCast.kind(ability) == "regen" and (FieldCast.target_mode(ability) != "self" or c == t):
					return false
	return low


## No one is down who can be raised, and no one carries an ailment: what Regen waits for.
static func _nothing_urgent(party: Array) -> bool:
	for t in party:
		if t is Combatant and is_instance_valid(t) and not t.is_alive and t.can_be_revived():
			return false
		if _alive(t) and not FieldCast._ailments(t).is_empty():
			return false
	return true


## struktured 2026-12-10: Regen only when nothing more urgent is pending (no one down who can be raised, no ailment
## left) and only on whoever is below REGEN_BELOW_PERCENT of max HP, lowest HP share first.
static func _regen_the_low(party: Array, ctx: Dictionary) -> void:
	if not _nothing_urgent(party):
		return
	## Whoever no one's Regen reaches is passed over, not the end of the stage: a self-only Regen still lands on its caster.
	var out_of_reach := {}
	for _i in range(party.size() * 8):
		var low = null
		for t in party:
			if not _alive(t) or out_of_reach.has(t) or int(t.current_hp) * 100 >= int(t.max_hp) * REGEN_BELOW_PERCENT:
				continue
			if low == null or int(t.current_hp) * int(low.max_hp) < int(low.current_hp) * int(t.max_hp):
				low = t
		if low == null:
			return
		_top_up_mp(party, ctx)
		var r := _cast_for(party, "regen", low)
		if r.is_empty():
			out_of_reach[low] = true
			continue
		var key := "%s: %s" % [r["caster"], r["spell"]]
		ctx["casts"][key] = 1 + int(ctx["casts"].get(key, 0))


## Spend consumables for ONE stage (revive, heal or cure). Every use is re-checked by ItemSystem's own
## no-op guard first, so the bag is never spent on something that would do nothing.
static func _use_items(party: Array, kind: String, ctx: Dictionary, only = null, ailments_only: Array = []) -> void:
	if party.is_empty():
		return
	var members := _member_states(party)
	if only != null:
		for i in range(party.size()):
			if party[i] != only:
				members[i]["revivable"] = false
				members[i]["ailments"] = []
			elif not ailments_only.is_empty():
				members[i]["ailments"] = (members[i]["ailments"] as Array).filter(func(s): return ailments_only.has(s))
	var items := _gather_items(party, members)
	if items.is_empty():
		return
	var p := plan_items(members, items, [kind])
	var by_id := {}
	for it in items:
		by_id[str(it["id"])] = it
	var user = party[0]
	for u in p["uses"]:
		var id := str(u["item"])
		var targets: Array[Combatant] = []
		for t in u["targets"]:
			targets.append(party[int(t)])
		if ItemSystem.party_item_count(party, id) <= 0:
			continue
		if str(ItemSystem.ineffective_use_reason(id, targets)) != "":
			continue
		if ItemSystem.use_item(user, id, targets):
			ItemSystem.take_party_item(user, party, id)
			var nm := str(by_id[id]["name"])
			ctx["items"][nm] = int(ctx["items"].get(nm, 0)) + 1


## One tap: revive, heal, cure — spells first, consumables when MP can't cover it. Field only: the callers are
## the field menu row and the overworld hotkey, never battle.
## Returns {"ok", "text", "lines": [readout lines, headline first], "mp_spent", "healed": {name: hp},
##          "revived": [names], "cured": [names], "items": {item name: count}}.
static func run(party: Array) -> Dictionary:
	var down0 := 0
	var hurt0 := 0
	var ailing0 := 0
	var gone: Array[String] = []
	for m in party:
		if not (m is Combatant and is_instance_valid(m)):
			continue
		if not m.is_alive:
			if m.can_be_revived():
				down0 += 1
			else:
				gone.append(str(m.combatant_name))
		else:
			if m.current_hp < m.max_hp:
				hurt0 += 1
			if not FieldCast._ailments(m).is_empty():
				ailing0 += 1
	if down0 + hurt0 + ailing0 == 0:
		## Someone permanently dead is not "up": say who is beyond reach instead of claiming the whole party is fine.
		if not gone.is_empty():
			return _result(false, "Nothing to do: %s can't be brought back; everyone else is at full HP and clear of ailments." % ", ".join(gone), [], 0, {}, [], [], {}, "idle")
		return _result(false, "Everyone is already at full HP, up and clear of ailments.", [], 0, {}, [], [], {}, "idle")
	var before_hp: Array = []
	var before_mp: Dictionary = {}
	for m in party:
		before_hp.append(int(m.current_hp) if m is Combatant else 0)
		if m is Combatant:
			before_mp[m] = int(m.current_mp)
	var ctx := {"items": {}, "casts": {}, "free": {}, "restored": 0}
	var revived: Array[String] = []
	var cured: Array[String] = []

	## Who is down before any revival: a party-wide spell stands up more than the one it was aimed at.
	var down_names := {}
	for t in party:
		if t is Combatant and not t.is_alive:
			down_names[str(t.combatant_name)] = true
	## 1. REVIVE the fallen: the cheapest revival spell from the most economic healer, else a revive item. When the
	## only ones who know a revival spell are down too, one item stands a reviver up and their MP raises the rest.
	## A reviver kept quiet by silence is cured first, each round: that cure is spent in step 2 anyway, and it saves items.
	for _round in range(party.size() + 1):
		_top_up_mp(party, ctx)
		_unsilence_a_reviver(party, ctx, cured)
		var raised := false
		for t in _revivers_first(party):
			var r := _cast_for(party, "revive", t)
			if not r.is_empty() and t.is_alive:
				raised = true
				revived.append(str(t.combatant_name))
				ctx["casts"]["%s: %s" % [r["caster"], r["spell"]]] = 1 + int(ctx["casts"].get("%s: %s" % [r["caster"], r["spell"]], 0))
		var reviver = _fallen_reviver(party)
		if reviver == null:
			## A raised reviver kept quiet by silence is cured next round, and their MP may raise the rest.
			if raised:
				continue
			break
		_use_items(party, "revive", ctx, reviver)
		if not reviver.is_alive:
			break
		revived.append(str(reviver.combatant_name))
	## Revive items in the spell's order: whoever, standing, can raise, heal or cleanse another gets the first one.
	## (struktured 2026-12-10: Raise goes before heal when a member is down; this whole stage runs before step 3.)
	for t in _revivers_first(party):
		_use_items(party, "revive", ctx, t)
	for t in party:
		if t is Combatant and t.is_alive and down_names.has(str(t.combatant_name)) and not revived.has(str(t.combatant_name)):
			revived.append(str(t.combatant_name))

	## 2. CURE what outlasts a battle (before heal when MP is short; struktured 2026-12-05): the cheapest cleanse spell, else a curative item.
	## A silenced Esuna caster gets the item first, so their spell (not the bag) covers everyone else.
	## Free Pray/Channel refill before every Esuna, as between heal rounds, so a small bar is not spent after one cast.
	_top_up_mp(party, ctx)
	_unsilence_a_cleanser(party, ctx, cured)
	for t in _cleansers_first(party):
		if not FieldCast._ailments(t).is_empty():
			var had := FieldCast._ailments(t)
			_top_up_mp(party, ctx)
			var cr := _cast_for(party, "cleanse", t)
			if not cr.is_empty():
				_note_cured(cured, str(t.combatant_name), had)
				ctx["casts"]["%s: %s" % [cr["caster"], cr["spell"]]] = 1 + int(ctx["casts"].get("%s: %s" % [cr["caster"], cr["spell"]], 0))
	var ail_before := {}
	for t in party:
		if t is Combatant and t.is_alive:
			ail_before[str(t.combatant_name)] = _item_ailments(t)
	## Cure items first to the silenced who, speaking again, can heal or cleanse another; then everyone else.
	for t in party:
		if _alive(t) and t.has_status("silence") and _could_tend_another(t):
			_use_items(party, "cure", ctx, t)
	_use_items(party, "cure", ctx)
	for t in party:
		if t is Combatant and t.is_alive and ail_before.has(str(t.combatant_name)):
			var was: Array = ail_before[str(t.combatant_name)]
			var now := _item_ailments(t)
			var lifted: Array = was.filter(func(s): return not now.has(s))
			if not lifted.is_empty():
				_note_cured(cured, str(t.combatant_name), lifted)

	## 3. HEAL the hurt with the planner, then consumables for what MP couldn't cover. Free Pray/Channel refill between
	## rounds, so the planner runs again while a round still raises someone's HP.
	for _heal_round in range(MAX_HEAL_ROUNDS):
		_top_up_mp(party, ctx)
		var hp_before := _party_hp(party)
		var input := gather(party)
		if (input["healers"] as Array).is_empty():
			break
		var p := plan(input["members"], input["healers"])
		for step in p["casts"]:
			var caster: Combatant = party[int(input["healers"][int(step["healer"])]["member"])]
			var targets: Array = []
			for t in step["targets"]:
				targets.append(party[int(t)])
			var rr: Dictionary = FieldCast.cast(caster, str(step["spell"]), targets)
			if bool(rr.get("ok", false)):
				var key := "%s: %s" % [caster.combatant_name, str(JobSystem.get_ability(str(step["spell"])).get("name", step["spell"]))]
				ctx["casts"][key] = 1 + int(ctx["casts"].get(key, 0))
		if _party_hp(party) <= hp_before:
			break
	## 4. REGEN whoever is still low, once nothing more urgent is pending; spells before the bag, as everywhere.
	_regen_the_low(party, ctx)
	_use_items(party, "heal", ctx)

	## MP spent on spells: Pray and Channel put some back for free, so what they gave is added back in.
	var spent := int(ctx["restored"])
	for c in before_mp:
		spent += int(before_mp[c]) - int(c.current_mp)
	var healed: Dictionary = {}
	var heal_parts: Array[String] = []
	for i in range(party.size()):
		var m = party[i]
		if m is Combatant and m.is_alive and not revived.has(str(m.combatant_name)) and int(m.current_hp) > int(before_hp[i]):
			healed[str(m.combatant_name)] = int(m.current_hp) - int(before_hp[i])
			heal_parts.append("%s +%d" % [m.combatant_name, int(m.current_hp) - int(before_hp[i])])
	var changed: bool = not heal_parts.is_empty() or not revived.is_empty() or not cured.is_empty() or not (ctx["items"] as Dictionary).is_empty()
	if not changed:
		var injured_only: bool = down0 == 0 and ailing0 == 0
		var why := "Not enough MP, and no usable items, to help anyone."
		var gi := gather(party)
		## An Antidote or a Tent in the bag heals no one: "no healing items" is about what heals, not about an empty bag.
		if (gi["healers"] as Array).is_empty() and not _bag_has(party, "heal"):
			why = "No one in the party can cast a healing spell, and there are no healing items."
		elif injured_only and not (gi["healers"] as Array).is_empty() and not _any_reach(gi["members"], gi["healers"]):
			why = "No one's healing spell reaches who is hurt."
		elif injured_only:
			why = "Not enough MP to heal anyone."
		## Only Regen is known and no one is low enough for it: that threshold, not a missing spell, is why.
		if injured_only and _regen_holds_back(party):
			why = _regen_held()
		elif injured_only and _regen_misses_the_low(party):
			why = _regen_unreached()
		var fallen: Array[String] = []
		for m in party:
			if m is Combatant and is_instance_valid(m) and not m.is_alive and m.can_be_revived():
				fallen.append(str(m.combatant_name))
		## Only the fallen or only the ailing need help and the spell is known: say who MP leaves as they are.
		if hurt0 == 0 and ailing0 == 0 and not fallen.is_empty() and _anyone_knows_a_revive(party):
			why = "Not enough MP to revive %s." % ", ".join(fallen)
		if hurt0 == 0 and fallen.is_empty() and ailing0 > 0 and _anyone_knows(party, "cleanse"):
			why = "Not enough MP to cure %s." % _ailing_list(party) if _cleanse_reaches(party) else "No one's cleansing spell reaches %s." % _ailing_list(party)
		## The fallen and the ailing both need help and no one is hurt: MP for the spell known, the other spell named.
		if hurt0 == 0 and not fallen.is_empty() and ailing0 > 0:
			var rv := _anyone_knows_a_revive(party)
			var cl := _anyone_knows(party, "cleanse")
			## The cleansing spells known are self-only on someone else: reach first, then the revival.
			if cl and not _cleanse_reaches(party):
				why = "No one's cleansing spell reaches %s; %s" % [_ailing_list(party), ("not enough MP to revive %s." if rv else "nobody knows a revival spell for %s.") % ", ".join(fallen)]
			elif rv and cl:
				why = "Not enough MP to revive %s or cure %s." % [", ".join(fallen), _ailing_list(party)]
			elif rv:
				why = "Not enough MP to revive %s, and nobody knows a cleansing spell to cure %s." % [", ".join(fallen), _ailing_list(party)]
			elif cl:
				why = "Not enough MP to cure %s, and nobody knows a revival spell for %s." % [_ailing_list(party), ", ".join(fallen)]
		if hurt0 == 0 and ailing0 == 0 and not fallen.is_empty() and not _anyone_knows_a_revive(party):
			why = "Nobody knows a revival spell, and there's nothing in the bag to revive %s." % ", ".join(fallen)
		if hurt0 == 0 and down0 == 0 and ailing0 > 0 and not _anyone_knows(party, "cleanse"):
			why = "Nobody knows a cleansing spell, and there's nothing in the bag to cure %s." % _ailing_list(party)
		if hurt0 == 0 and not fallen.is_empty() and ailing0 > 0 and not _anyone_knows(party, "revive") and not _anyone_knows(party, "cleanse"):
			why = "Nobody knows a revival or cleansing spell, and there's nothing in the bag to revive %s or cure %s." % [", ".join(fallen), _ailing_list(party)]
		var unknown0 := _every_spell_unknown(party, hurt0, fallen.size(), ailing0)
		if unknown0 != "":
			why = "Nobody knows a %s spell, and there's nothing in the bag that helps." % unknown0
		elif hurt0 > 0 and (not fallen.is_empty() or ailing0 > 0) and not (_anyone_knows(party, "heal") and not (gi["healers"] as Array).is_empty() and not _any_reach(gi["members"], gi["healers"])):
			why = _mp_short_and_unknown(party, fallen)
		## Wounds and more, and the healing spells known are self-only on someone else: reach first, then the rest.
		elif hurt0 > 0 and (not fallen.is_empty() or ailing0 > 0):
			var rest := _mp_short_and_unknown(party, fallen, false)
			## Both reaches lead: joined by "and", so the semicolon is left to separate MP or a missing spell.
			var join := ", and " if rest.begins_with("No one's cleansing spell reaches") else "; "
			why = "No one's healing spell reaches who is hurt%s%s" % [join, rest.left(1).to_lower() + rest.substr(1)]
		var hushed := _silenced_who_could_help(party)
		if not hushed.is_empty():
			## Curing the silence would still leave a need no one has the spell for: name that spell too.
			var unknown: Array[String] = []
			if hurt0 > 0 and not _anyone_knows(party, "heal"):
				unknown.append("a healing spell")
			if not fallen.is_empty() and not _anyone_knows(party, "revive"):
				unknown.append("a revival spell for %s" % ", ".join(fallen))
			var ailing_too := _ailing_beyond_the_hush(party, hushed)
			if not ailing_too.is_empty() and not _anyone_knows(party, "cleanse"):
				unknown.append("a cleansing spell for %s" % ", ".join(ailing_too))
			var tail := "" if unknown.is_empty() else "; nobody knows %s" % _or_list(unknown)
			why = "%s %s silenced, and there's nothing to cure it with%s." % [", ".join(hushed), "is" if hushed.size() == 1 else "are", tail]
		## Someone permanently dead is not left for want of MP: say so, as the nothing-to-do refusal does.
		if not gone.is_empty():
			why += " %s can't be brought back." % ", ".join(gone)
		why = _standing_wording(party, why)
		return _result(false, why, [], spent, {}, [], [], {}, "short")
	var item_parts: Array[String] = []
	for nm in ctx["items"]:
		item_parts.append("%s x%d" % [nm, int(ctx["items"][nm])])
	var detail: Array[String] = []
	if not revived.is_empty():
		var rv: Array[String] = []
		for m in party:
			if m is Combatant and revived.has(str(m.combatant_name)):
				rv.append("%s (%d/%d HP)" % [m.combatant_name, m.current_hp, m.max_hp])
		detail.append("revived %s" % ", ".join(rv))
	if not heal_parts.is_empty():
		detail.append(", ".join(heal_parts))
	if not cured.is_empty():
		detail.append("cured %s" % ", ".join(cured))
	if not item_parts.is_empty():
		detail.append("used %s" % ", ".join(item_parts))
	if int(ctx["restored"]) > 0:
		var free_parts: Array[String] = []
		for k in ctx["free"]:
			free_parts.append("%s x%d" % [k, int(ctx["free"][k])])
		detail.append("restored %d MP free (%s)" % [int(ctx["restored"]), ", ".join(free_parts)])
	var left: Array[String] = []
	var still_hurt := 0
	var still_down := 0
	var still_ailing := 0
	for m in party:
		if not (m is Combatant and is_instance_valid(m)):
			continue
		if not m.is_alive:
			if m.can_be_revived():
				still_down += 1
		else:
			if m.current_hp < m.max_hp:
				still_hurt += 1
			## Doom counts: no item lifts it, but it is still left, and it kills.
			if not FieldCast._ailments(m).is_empty():
				still_ailing += 1
	if still_down > 0:
		left.append("%d still down" % still_down)
	if still_hurt > 0:
		left.append("%d still hurt" % still_hurt)
	if still_ailing > 0:
		left.append("%d still ailing" % still_ailing)
	var text := "Auto-Heal (%d MP): %s." % [spent, "; ".join(detail)]
	## A silenced healer with the MP for a spell is why the rest is left, not MP: name them, as the refusal does.
	var hushed_left: Array[String] = []
	if not left.is_empty():
		hushed_left = _silenced_who_could_help(party)
	var stuck := "Out of MP and items" if hushed_left.is_empty() else "%s %s silenced and nothing cures it" % [", ".join(hushed_left), "is" if hushed_left.size() == 1 else "are"]
	## Curing the silence would still leave a need no one has the spell for: name that spell too, as the refusal does.
	if not hushed_left.is_empty():
		var unknown_hushed: Array[String] = []
		if still_hurt > 0 and not _anyone_knows(party, "heal"):
			unknown_hushed.append("healing")
		if still_down > 0 and not _anyone_knows(party, "revive"):
			unknown_hushed.append("revival")
		if not _ailing_beyond_the_hush(party, hushed_left).is_empty() and not _anyone_knows(party, "cleanse"):
			unknown_hushed.append("cleansing")
		if not unknown_hushed.is_empty():
			stuck += ", and nobody knows a %s spell" % _or_list(unknown_hushed)
	## Only the fallen are left and nobody knows a revival spell: that, not MP, is why.
	if hushed_left.is_empty() and still_down > 0 and still_hurt == 0 and still_ailing == 0 and not _anyone_knows_a_revive(party):
		stuck = "Nobody knows a revival spell, and no item revives"
	## Only ailments are left and nobody knows a cleansing spell: that, not MP, is why.
	if hushed_left.is_empty() and still_ailing > 0 and still_hurt == 0 and still_down == 0 and not _anyone_knows(party, "cleanse"):
		stuck = "Nobody knows a cleansing spell, and no item cures it"
	## Only ailments are left and the cleansing spells known are self-only on someone else: reach, not MP, is why.
	if hushed_left.is_empty() and still_ailing > 0 and still_hurt == 0 and still_down == 0 and _anyone_knows(party, "cleanse") and not _cleanse_reaches(party):
		stuck = "No one's cleansing spell reaches who is ailing"
	## The fallen and ailments are left and the cleansing spells known cannot reach: reach first, then the fallen.
	if hushed_left.is_empty() and still_ailing > 0 and still_down > 0 and still_hurt == 0 and _anyone_knows(party, "cleanse") and not _cleanse_reaches(party):
		stuck = "No one's cleansing spell reaches who is ailing" + _rest_after_reach(party, still_down, 0)
	if hushed_left.is_empty() and still_down > 0 and still_ailing > 0 and still_hurt == 0 and not _anyone_knows(party, "revive") and not _anyone_knows(party, "cleanse"):
		stuck = "Nobody knows a revival or cleansing spell, and no item helps"
	## Only wounds are left and nobody knows a healing spell: that, not MP, is why.
	if hushed_left.is_empty() and still_hurt > 0 and still_down == 0 and still_ailing == 0 and _regen_holds_back(party):
		stuck = _regen_held().trim_suffix(".")
	elif hushed_left.is_empty() and still_hurt > 0 and still_down == 0 and still_ailing == 0 and _regen_misses_the_low(party):
		stuck = _regen_unreached().trim_suffix(".")
	elif hushed_left.is_empty() and still_hurt > 0 and still_down == 0 and still_ailing == 0 and not _anyone_knows(party, "heal"):
		stuck = "Nobody knows a healing spell, and no item heals"
	## Wounds are left and the healing spells known are self-only on someone else: reach, not MP, is why; then the rest.
	elif hushed_left.is_empty() and still_hurt > 0:
		var gl := gather(party)
		if not (gl["healers"] as Array).is_empty() and not _any_reach(gl["members"], gl["healers"]):
			stuck = "No one's healing spell reaches who is hurt" + _rest_after_reach(party, still_down, still_ailing)
	## Wounds are left beside ailments the cleansing spells known cannot reach: reach for the ailing, then MP or the missing spells.
	if hushed_left.is_empty() and still_hurt > 0 and still_ailing > 0 and stuck == "Out of MP and items" and _anyone_knows(party, "cleanse") and not _cleanse_reaches(party):
		stuck = "No one's cleansing spell reaches who is ailing" + _rest_after_reach(party, still_down, 0, still_hurt)
	## Wounds and something else are left, and nobody knows a spell for any of it: name every missing spell.
	var unknown_left := _every_spell_unknown(party, still_hurt, still_down, still_ailing)
	if hushed_left.is_empty() and unknown_left != "":
		stuck = "Nobody knows a %s spell, and no item helps" % unknown_left
	## Two or more needs are left, some spell is known and some is not: MP is short for one, the other spell is named.
	elif hushed_left.is_empty() and stuck == "Out of MP and items":
		var missing := _missing_spells_left(party, still_hurt, still_down, still_ailing)
		if missing != "":
			stuck = "Out of MP and items, and nobody knows a %s spell" % missing
	var sep := "," if stuck == "Out of MP and items" else ";"
	stuck = _standing_wording(party, stuck)
	if not left.is_empty():
		text += " %s%s %s." % [stuck, sep, ", ".join(left)]
	var lines: Array[String] = ["Auto-Heal: %d MP spent" % spent]
	for d in detail:
		lines.append(d.substr(0, 1).to_upper() + d.substr(1))
	## Someone permanently dead was never on the list: name them, so the summary does not read as if they were missed.
	if not gone.is_empty():
		text += " %s can't be brought back." % ", ".join(gone)
		lines.append("%s can't be brought back" % ", ".join(gone))
	if not left.is_empty():
		lines.append("%s: %s" % [stuck, ", ".join(left)])
	var casts: Array[String] = []
	for k in ctx["casts"]:
		casts.append("%s x%d" % [k, int(ctx["casts"][k])])
	print("[AutoHeal] %s | casts: %s" % [text, "; ".join(casts)])
	var res := _result(true, text, lines, spent, healed, revived, cured, ctx["items"], "ok")
	## Who can't be brought back and what is still left both close the readout: the hotkey's toasts keep them all.
	res["tail"] = max(1, int(not gone.is_empty()) + int(not left.is_empty()))
	return res


## Whether any living member knows a field revival spell, MP and silence aside.
static func _anyone_knows_a_revive(party: Array) -> bool:
	return _anyone_knows(party, "revive")


const SPELL_WORDS := {"heal": "healing", "revive": "revival", "cleanse": "cleansing"}

## "Nobody knows a revival spell" counts only who is standing: when a fallen member knows a spell of a kind the
## sentence names, it says "no one standing knows" instead, which is true either way.
static func _standing_wording(party: Array, s: String) -> String:
	var at := s.to_lower().find("nobody knows")
	if at < 0:
		return s
	var named := s.to_lower().substr(at)
	for c in party:
		if not (c is Combatant and is_instance_valid(c)) or c.is_alive:
			continue
		for id in c.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			var k := FieldCast.kind(ability) if not ability.is_empty() else ""
			if SPELL_WORDS.has(k) and named.contains(SPELL_WORDS[k]):
				return s.replace("Nobody knows", "No one standing knows").replace("nobody knows", "no one standing knows")
	return s


## Whether any living member knows a field spell of this FieldCast kind, MP and silence aside.
static func _anyone_knows(party: Array, spell_kind: String) -> bool:
	for c in party:
		if not _alive(c):
			continue
		for id in c.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			if not ability.is_empty() and FieldCast.kind(ability) == spell_kind:
				return true
	return false


## "healing or cleansing" when wounds and at least one other need are left and nobody knows a spell for any of
## them, MP and silence aside; "" otherwise (one missing spell has its own wording).
static func _every_spell_unknown(party: Array, hurt: int, down: int, ailing: int) -> String:
	var unknown: Array[String] = []
	var needs := 0
	for need in [[hurt, "heal", "healing"], [down, "revive", "revival"], [ailing, "cleanse", "cleansing"]]:
		if int(need[0]) > 0:
			needs += 1
			if not _anyone_knows(party, str(need[1])):
				unknown.append(str(need[2]))
	if hurt == 0 or needs < 2 or unknown.size() != needs:
		return ""
	return "%s or %s" % [", ".join(unknown.slice(0, unknown.size() - 1)), unknown.back()]


## Whether the party's bag holds an item Auto-Heal may spend of this item_kind ("heal" / "revive" / "cure").
## Wounds and more need help, one spell at least is known: "Not enough MP to heal anyone or revive X, and nobody
## knows a cleansing spell to cure Y."
static func _mp_short_and_unknown(party: Array, fallen: Array[String], with_heal: bool = true) -> String:
	var can: Array[String] = []
	var cannot: Array[String] = []
	if with_heal and _anyone_knows(party, "heal"):
		can.append("heal anyone")
	elif with_heal:
		cannot.append("a healing spell")
	if not fallen.is_empty():
		if _anyone_knows(party, "revive"):
			can.append("revive %s" % ", ".join(fallen))
		else:
			cannot.append("a revival spell for %s" % ", ".join(fallen))
	## A cleansing spell known but self-only on someone else: reach, not MP, is why the ailing are left.
	var unreached := ""
	if _ailing_list(party) != "":
		if _anyone_knows(party, "cleanse") and _cleanse_reaches(party):
			can.append("cure %s" % _ailing_list(party))
		elif _anyone_knows(party, "cleanse"):
			unreached = "No one's cleansing spell reaches %s" % _ailing_list(party)
		else:
			cannot.append("a cleansing spell to cure %s" % _ailing_list(party))
	var why := ""
	if can.is_empty() and not cannot.is_empty():
		why = "Nobody knows %s." % _or_list(cannot)
	elif not can.is_empty():
		why = "Not enough MP to %s" % _or_list(can)
		if not cannot.is_empty():
			why += ", and nobody knows %s" % _or_list(cannot)
		why += "."
	if unreached == "":
		return why
	return unreached + "." if why == "" else "%s; %s" % [unreached, why.left(1).to_lower() + why.substr(1)]


## "revival" when two or more needs are left and at least one, not all, has no known spell; "" otherwise.
static func _missing_spells_left(party: Array, hurt: int, down: int, ailing: int) -> String:
	var missing: Array[String] = []
	var needs := 0
	for need in [[hurt, "heal", "healing"], [down, "revive", "revival"], [ailing, "cleanse", "cleansing"]]:
		if int(need[0]) > 0:
			needs += 1
			if not _anyone_knows(party, str(need[1])):
				missing.append(str(need[2]))
	if needs < 2 or missing.is_empty() or missing.size() == needs:
		return ""
	return _or_list(missing)


## ", out of MP and items for the rest, and nobody knows a cleansing spell" for what is left beside the wounds.
static func _rest_after_reach(party: Array, down: int, ailing: int, hurt: int = 0) -> String:
	var known := false
	var missing: Array[String] = []
	## A cleansing spell known but self-only on someone else: reach, not MP, is why the ailing are left.
	var unreached := ailing > 0 and _anyone_knows(party, "cleanse") and not _cleanse_reaches(party)
	for need in [[hurt, "heal", "healing"], [down, "revive", "revival"], [ailing, "cleanse", "cleansing"]]:
		if int(need[0]) > 0:
			if _anyone_knows(party, str(need[1])):
				known = known or not (unreached and str(need[1]) == "cleanse")
			else:
				missing.append(str(need[2]))
	var clauses: Array[String] = []
	if unreached:
		clauses.append("no one's cleansing spell reaches who is ailing")
	if known:
		clauses.append("out of MP and items for the rest")
	if not missing.is_empty():
		clauses.append("nobody knows a %s spell" % _or_list(missing))
	if clauses.is_empty():
		return ""
	clauses[-1] = "and " + clauses[-1]
	return ", " + ", ".join(clauses)


## Whether a living member knows a cleansing spell that lands on a living ailing member (self-only on themselves), MP and silence aside.
static func _cleanse_reaches(party: Array) -> bool:
	for c in party:
		if not _alive(c):
			continue
		for id in c.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			if ability.is_empty() or FieldCast.kind(ability) != "cleanse":
				continue
			for t in party:
				if _alive(t) and not FieldCast._ailments(t).is_empty() and (FieldCast.target_mode(ability) != "self" or t == c):
					return true
	return false


## Who is ailing with more than a hushed healer's own silence, which the silenced line already names.
static func _ailing_beyond_the_hush(party: Array, hushed: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for c in party:
		if not _alive(c):
			continue
		var left: Array = FieldCast._ailments(c).duplicate()
		if hushed.has(str(c.combatant_name)):
			left.erase("silence")
		if not left.is_empty():
			out.append(str(c.combatant_name))
	return out


## One "Name (a, b)" entry per member: a silence lifted first and a poison cured later read as one cure, not two.
static func _note_cured(cured: Array, who: String, lifted: Array) -> void:
	var head := who + " ("
	for i in range(cured.size()):
		var e := str(cured[i])
		if e.begins_with(head) and e.ends_with(")"):
			var had: Array = Array(e.substr(head.length(), e.length() - head.length() - 1).split(", "))
			for s in lifted:
				if not had.has(str(s)):
					had.append(str(s))
			cured[i] = "%s%s)" % [head, ", ".join(had)]
			return
	cured.append("%s%s)" % [head, ", ".join(lifted)])


static func _or_list(parts: Array[String]) -> String:
	if parts.size() < 2:
		return "".join(parts)
	return "%s or %s" % [", ".join(parts.slice(0, parts.size() - 1)), parts.back()]


static func _bag_has(party: Array, kind: String) -> bool:
	var bag: Dictionary = ItemSystem.party_inventory(party)
	for id in bag:
		if item_kind(str(id), ItemSystem.get_item(str(id))) == kind:
			return true
	return false


## "Fighter (poison), Mage (blind)": every living member with an ailment, and what it is.
static func _ailing_list(party: Array) -> String:
	var parts: Array[String] = []
	for m in party:
		if _alive(m) and not FieldCast._ailments(m).is_empty():
			parts.append("%s (%s)" % [m.combatant_name, ", ".join(FieldCast._ailments(m))])
	return ", ".join(parts)


## Living silenced members holding a field spell, and the MP for it, that would help someone right now: the
## real blocker when Auto-Heal does nothing, so the refusal names them rather than MP.
static func _silenced_who_could_help(party: Array) -> Array[String]:
	var out: Array[String] = []
	for c in party:
		if not (_alive(c) and c.has_status("silence")):
			continue
		var helps := false
		for id in c.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			var k := FieldCast.kind(ability) if not ability.is_empty() else ""
			if not (k in ["heal", "revive", "cleanse"]) or int(JobSystem.get_ability_mp_cost(c, str(id))) > int(c.current_mp):
				continue
			for t in party:
				if t is Combatant and is_instance_valid(t) and (FieldCast.target_mode(ability) != "self" or t == c) \
						and FieldCast.refusal(ability, t) == "" and not (k == "cleanse" and t == c and FieldCast._ailments(c).size() == 1):
					helps = true
		if helps:
			out.append(str(c.combatant_name))
	return out


static func _result(ok: bool, text: String, lines: Array, spent: int, healed: Dictionary, revived: Array, cured: Array, items: Dictionary, reason: String = "short") -> Dictionary:
	var out_lines: Array = lines if not lines.is_empty() else [text]
	return {"ok": ok, "text": text, "lines": out_lines, "mp_spent": spent, "healed": healed, "revived": revived, "cured": cured, "items": items, "reason": reason}


## The overworld hotkey's feedback: no menu is open, so the lines go up as a short stack of toasts
## (headline green, one line per thing that happened) — each one short enough to read at a glance.
## True when someone is hurt, down (and revivable), or carrying an ailment that outlasts a battle.
static func needed(party: Array) -> bool:
	for m in party:
		if not (m is Combatant and is_instance_valid(m)):
			continue
		if not m.is_alive:
			if m.can_be_revived():
				return true
		elif int(m.current_hp) < int(m.max_hp) or not FieldCast._ailments(m).is_empty():
			return true
	return false


## True when run() can actually help: there is something to do, and a payable heal/revive/cleanse
## spell or an eligible item (never an elixir) can do it.
static func can_act(party: Array) -> bool:
	if not needed(party):
		return false
	## Regen counts only where run() would cast it: nothing more urgent pending, and its target below the line.
	var regen_ok := _nothing_urgent(party)
	for c in party:
		if not _can_use_magic(c):
			continue
		for id in c.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(id))
			var kind := FieldCast.kind(ability)
			if kind != "heal" and kind != "revive" and kind != "cleanse" and not (kind == "regen" and regen_ok):
				continue
			var cost := int(JobSystem.get_ability_mp_cost(c, str(id)))
			## A free Pray or Channel tops the caster up first (struktured 2026-12-10), so the cap is their max MP.
			if cost > int(c.current_mp) and not (cost <= int(c.max_mp) and _free_mp_reaches(party, c)):
				continue
			var mode := FieldCast.target_mode(ability)
			for t in party:
				if not (t is Combatant and is_instance_valid(t)):
					continue
				if mode == "self" and t != c:
					continue
				if kind == "regen" and int(t.current_hp) * 100 >= int(t.max_hp) * REGEN_BELOW_PERCENT:
					continue
				if FieldCast.refusal(ability, t) == "":
					return true
	var bag: Dictionary = ItemSystem.party_inventory(party)
	for id in bag:
		if int(bag[id]) <= 0:
			continue
		var item: Dictionary = ItemSystem.get_item(str(id))
		if item_kind(str(id), item) == "":
			continue
		var all_allies: bool = int(item.get("target_type", 0)) == ItemSystem.TargetType.ALL_ALLIES
		if all_allies:
			var group: Array = []
			for t in party:
				if t is Combatant:
					group.append(t)
			if str(ItemSystem.ineffective_use_reason(str(id), group)) == "":
				return true
		else:
			for t in party:
				if t is Combatant and str(ItemSystem.ineffective_use_reason(str(id), [t])) == "":
					return true
	return false


## Field feedback. Battle Cure plays ability_heal (play_ability maps cure/cura/curaga there);
## play_ui looks up the same world variant. A short soft_chime layers on top when two or more
## members were healed or revived. Nothing to do is a soft menu_cancel; no MP and no items is the
## existing cast_fizzle "Not enough MP" cue — never the harsh menu_error blip.
static func play_feedback(r: Dictionary) -> void:
	if bool(r.get("ok", false)):
		SoundManager.play_ui("ability_heal")
		var n: int = (r.get("healed", {}) as Dictionary).size() + (r.get("revived", []) as Array).size()
		if n >= 2:
			SoundManager.play_ui_payoff("soft_chime")
		return
	if str(r.get("reason", "")) == "idle":
		SoundManager.play_ui("menu_cancel")
	else:
		SoundManager.play_ui("cast_fizzle")


static func announce(parent: Node, r: Dictionary) -> void:
	var lines: Array = r.get("lines", [str(r.get("text", ""))])
	if not bool(r.get("ok", false)):
		## The refusal is the whole explanation, often a long sentence: held at least as long as a detail line, longer to read.
		var why := str(lines[0]) if not lines.is_empty() else ""
		Toast.show(parent, why, Toast.WARNING_COLOR, refusal_hold(why))
		return
	lines = toast_lines(lines, int(r.get("tail", 1)))
	Toast.show_success(parent, str(lines[0]))
	for i in range(1, lines.size()):
		Toast.show(parent, str(lines[i]), Toast.DEFAULT_COLOR, 4.0)


## Seconds a refusal toast stays up: the 4 s a detail line gets, plus time to read a long sentence (~15 chars/s), at most 10.
static func refusal_hold(text: String) -> float:
	return clampf(float(text.length()) / 15.0, 4.0, 10.0)


## At most Toast.MAX_STACK lines, since one more hides the oldest (the headline) at once: the headline and the last
## `tail` lines (who can't be brought back, who is still hurt) always, the detail between in order. The full result is
## in the [AutoHeal] log line.
static func toast_lines(lines: Array, tail: int = 1) -> Array:
	if lines.size() <= Toast.MAX_STACK:
		return lines
	var keep_tail: int = clampi(tail, 1, Toast.MAX_STACK - 1)
	var out: Array = lines.slice(0, Toast.MAX_STACK - keep_tail)
	out.append_array(lines.slice(lines.size() - keep_tail))
	return out
