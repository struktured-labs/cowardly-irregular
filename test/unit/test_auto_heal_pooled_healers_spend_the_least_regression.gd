extends GutTest

## #525: when no single healer can finish the party alone, plan()'s phase 2 decided who casts what one cast at a
## time, most MP first. Against an exhaustive search over 500 small parties it spent more than the least in 11 of
## the 37 that needed pooled MP, and twice left someone hurt though the MP was there. Phase 1.5 now finds the
## cheapest pooled plan (branch and bound, capped), and phase 2 is what it beats or falls back to.

var _memo := {}


func _spell(id: String, cost: int, amt: int, mode: String, n: int) -> Dictionary:
	var a: Array = []
	for i in range(n):
		a.append(amt)
	return {"id": id, "cost": cost, "mode": mode, "amounts": a}


## Least total MP to clear every deficit, each healer bounded by their own MP; INF when impossible.
func _best(d: Array, mp: Array, healers: Array) -> int:
	var key := str(d) + str(mp)
	if _memo.has(key):
		return _memo[key]
	var done := true
	for v in d:
		if int(v) > 0:
			done = false
	if done:
		return 0
	var best := AutoHeal.INF
	## Always fix the first hurt member: some cast must reach them, so branching on it loses nothing.
	var t := -1
	for i in range(d.size()):
		if int(d[i]) > 0:
			t = i
			break
	for hi in range(healers.size()):
		for sp in healers[hi]["spells"]:
			var cost := int(sp["cost"])
			if cost > int(mp[hi]):
				continue
			var nd: Array = d.duplicate()
			if sp["mode"] == "all":
				for i in range(nd.size()):
					nd[i] = max(0, int(nd[i]) - int(sp["amounts"][i]))
			else:
				nd[t] = max(0, int(nd[t]) - int(sp["amounts"][t]))
			var nm: Array = mp.duplicate()
			nm[hi] = int(nm[hi]) - cost
			var sub := _best(nd, nm, healers)
			if sub < AutoHeal.INF:
				best = min(best, sub + cost)
	_memo[key] = best
	return best




func _m(d: int) -> Dictionary:
	return {"hp": 1000 - d, "max_hp": 1000, "alive": true}


func test_two_healers_finish_what_the_greedy_left_hurt() -> void:
	var n := 3
	var both := [_spell("cure", 6, 80, "one", n), _spell("curaga", 20, 100, "all", n)]
	var healers := [{"member": 0, "mp": 20, "max_mp": 60, "spells": both}, {"member": 1, "mp": 55, "max_mp": 60, "spells": both}]
	var members := [_m(360), _m(320), _m(300)]
	_memo.clear()
	assert_eq(_best([360, 320, 300], [20, 55], healers), 72, "PRECONDITION: 72 MP between them heals everyone")
	var p := AutoHeal.plan(members, healers)
	assert_true(p["full"], "the party ends at full HP: %s" % str(p["hp_after"]))
	assert_eq(int(p["mp_spent"]), 72)


func test_the_cura_goes_to_whoever_holds_it_cheapest() -> void:
	var n := 2
	var healers := [{"member": 0, "mp": 15, "max_mp": 60, "spells": [_spell("cura", 12, 180, "one", n)]},
		{"member": 1, "mp": 20, "max_mp": 60, "spells": [_spell("cure", 6, 80, "one", n), _spell("cura", 12, 180, "one", n)]}]
	var p := AutoHeal.plan([_m(260), _m(80)], healers)
	assert_true(p["full"])
	assert_eq(int(p["mp_spent"]), 24, "one Cura and two Cures, not two Curas and a Cure")
	var spent_by := [0, 0]
	for c in p["casts"]:
		spent_by[int(c["healer"])] += int(c["cost"])
	assert_lte(spent_by[0], 15, "nobody spends MP they do not have")
	assert_lte(spent_by[1], 20, "nobody spends MP they do not have")


## CONTROL: one healer who can finish alone still does it all (phase 1), as before.
func test_a_healer_who_can_finish_alone_still_does() -> void:
	var n := 2
	var healers := [{"member": 0, "mp": 60, "max_mp": 60, "spells": [_spell("cure", 6, 80, "one", n)]},
		{"member": 1, "mp": 60, "max_mp": 60, "spells": [_spell("cure", 6, 80, "one", n)]}]
	var p := AutoHeal.plan([_m(160), _m(80)], healers)
	assert_true(p["full"])
	var who := {}
	for c in p["casts"]:
		who[int(c["healer"])] = true
	assert_eq(who.size(), 1, "one healer casts it all")


func test_against_an_exhaustive_search() -> void:
	var rng := RandomNumberGenerator.new()
	var miss_full := 0
	var over_cost := 0
	var fulls := 0
	var together_only := 0
	for case in range(500):
		rng.seed = 7700 + case
		var n := rng.randi_range(2, 3)
		var members: Array = []
		for i in range(n):
			var mx := 1000
			members.append({"hp": mx - rng.randi_range(0, 20) * 20, "max_hp": mx, "alive": true})
		var healers: Array = []
		for h in range(rng.randi_range(1, 2)):
			var spells: Array = []
			if rng.randf() < 0.8:
				spells.append(_spell("cure", 6, 80, "one", n))
			if rng.randf() < 0.5:
				spells.append(_spell("cura", 12, 180, "one", n))
			if rng.randf() < 0.3:
				spells.append(_spell("curaga", 20, 100, "all", n))
			if spells.is_empty():
				spells.append(_spell("cure", 6, 80, "one", n))
			healers.append({"member": h, "mp": rng.randi_range(0, 12) * 5, "max_mp": 60, "spells": spells})
		var d: Array = []
		var mp: Array = []
		for m in members:
			d.append(int(m["max_hp"]) - int(m["hp"]))
		for hl in healers:
			mp.append(int(hl["mp"]))
		_memo.clear()
		var opt := _best(d, mp, healers)
		var p := AutoHeal.plan(members, healers)
		var alone := false
		for hi in range(healers.size()):
			_memo.clear()
			var mp1: Array = []
			for k in range(healers.size()):
				mp1.append(int(mp[k]) if k == hi else 0)
			alone = alone or _best(d, mp1, healers) < AutoHeal.INF
		if opt < AutoHeal.INF:
			fulls += 1
			together_only += int(not alone)
			if not bool(p["full"]):
				miss_full += 1
			elif int(p["mp_spent"]) > opt and not alone:
				over_cost += 1
	assert_eq(miss_full, 0, "MP enough for a full heal, and the plan left someone hurt, in %d of %d cases" % [miss_full, fulls])
	assert_eq(over_cost, 0, "the healers had to pool their MP and the plan spent more than the least, in %d of %d cases" % [over_cost, together_only])
	## The corpus must reach the pooled case, or a green says nothing about it.
	assert_gt(together_only, 20, "PRECONDITION: random parties where no single healer can finish alone (%d)" % together_only)
	assert_gt(fulls, 150, "PRECONDITION: random parties a full heal is possible for (%d)" % fulls)
