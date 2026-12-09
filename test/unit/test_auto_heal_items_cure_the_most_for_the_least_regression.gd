extends GutTest

## #525: the item fallback cured member by member in party order, each taking the cheapest items for their own
## ailments from a shared bag. Against an exhaustive search over 800 small parties it lifted fewer ailments than
## the bag allowed in 35 (the one Remedy went to a member with one ailment, ahead of one with two) and spent more
## gold for as many in 74. An exact search (most ailments lifted, then least gold; capped) now wins when it does better.

const SINGLE := {"poison": "antidote", "blind": "eye_drops", "silence": "echo_herbs"}
const PRICE := {"antidote": 80, "eye_drops": 80, "echo_herbs": 100, "remedy": 300}


func _items(stock: Dictionary) -> Array:
	var out: Array = []
	for id in ["antidote", "eye_drops", "echo_herbs", "remedy"]:
		if int(stock.get(id, 0)) <= 0:
			continue
		var cures: Array = []
		for s in SINGLE:
			if SINGLE[s] == id:
				cures.append(s)
		out.append({"id": id, "kind": "cure", "price": PRICE[id], "stock": int(stock[id]), "mode": "one", "amounts": [],
			"cures": cures, "cure_all": id == "remedy", "name": id})
	return out


## [ailments cured, -gold] best over every per-member choice: a Remedy, or singles for some subset, or nothing.
func _best(ails: Array, i: int, stock: Dictionary) -> Array:
	if i >= ails.size():
		return [0, 0]
	var best := _best(ails, i + 1, stock)
	var a: Array = ails[i]
	if a.is_empty():
		return best
	if int(stock.get("remedy", 0)) > 0:
		var s2 := stock.duplicate()
		s2["remedy"] = int(s2["remedy"]) - 1
		var sub := _best(ails, i + 1, s2)
		var cand := [int(sub[0]) + a.size(), int(sub[1]) - PRICE["remedy"]]
		if cand[0] > best[0] or (cand[0] == best[0] and cand[1] > best[1]):
			best = cand
	for mask in range(1, 1 << a.size()):
		var s3 := stock.duplicate()
		var ok := true
		var g := 0
		var k := 0
		for j in range(a.size()):
			if mask & (1 << j):
				var id: String = SINGLE[a[j]]
				if int(s3.get(id, 0)) <= 0:
					ok = false
					break
				s3[id] = int(s3[id]) - 1
				g += int(PRICE[id])
				k += 1
		if not ok:
			continue
		var sub := _best(ails, i + 1, s3)
		var cand := [int(sub[0]) + k, int(sub[1]) - g]
		if cand[0] > best[0] or (cand[0] == best[0] and cand[1] > best[1]):
			best = cand
	return best




func _m(ails: Array) -> Dictionary:
	return {"hp": 100, "max_hp": 100, "alive": true, "revivable": true, "ailments": ails}


func _lifted(p: Dictionary, ails: Array) -> int:
	var got := {}
	for u in p["uses"]:
		var t := int(u["targets"][0])
		for s in ails[t]:
			if u["item"] == "remedy" or SINGLE[s] == u["item"]:
				got["%d:%s" % [t, s]] = true
	return got.size()


func _gold(p: Dictionary) -> int:
	var g := 0
	for u in p["uses"]:
		g += int(PRICE[u["item"]])
	return g


func test_the_one_remedy_goes_where_it_lifts_the_most() -> void:
	var ails := [["poison"], [], ["poison", "blind"], ["blind"]]
	var stock := {"antidote": 0, "eye_drops": 1, "echo_herbs": 1, "remedy": 1}
	var p := AutoHeal.plan_items(ails.map(func(a): return _m(a)), _items(stock), ["cure"])
	assert_eq(_lifted(p, ails), 3, "Remedy on the member with two, Eye Drops on the blind one: three of four lifted")
	assert_eq(_gold(p), 380)


func test_as_many_lifted_for_less_gold() -> void:
	var ails := [["poison"], [], ["blind", "silence"], []]
	var stock := {"antidote": 0, "eye_drops": 0, "echo_herbs": 1, "remedy": 1}
	var p := AutoHeal.plan_items(ails.map(func(a): return _m(a)), _items(stock), ["cure"])
	assert_eq(_lifted(p, ails), 2)
	assert_eq(_gold(p), 300, "either way two lift; the Remedy alone costs 300, not 400")


## CONTROL: one poisoned member and Antidotes in the bag: an Antidote, as before.
func test_one_poison_one_antidote() -> void:
	var ails := [[], ["poison"]]
	var stock := {"antidote": 2, "eye_drops": 0, "echo_herbs": 0, "remedy": 1}
	var p := AutoHeal.plan_items(ails.map(func(a): return _m(a)), _items(stock), ["cure"])
	assert_eq(p["uses"], [{"item": "antidote", "targets": [1]}])


func test_against_an_exhaustive_search() -> void:
	var rng := RandomNumberGenerator.new()
	var fewer := 0
	var over := 0
	var contested := 0
	for case in range(800):
		rng.seed = 4400 + case
		var n := rng.randi_range(2, 4)
		var members: Array = []
		var ails: Array = []
		for i in range(n):
			var a: Array = []
			for s in SINGLE:
				if rng.randf() < 0.4:
					a.append(s)
			ails.append(a)
			members.append({"hp": 100, "max_hp": 100, "alive": true, "revivable": true, "ailments": a})
		var stock := {}
		for id in PRICE:
			stock[id] = rng.randi_range(0, 2)
		var items := _items(stock)
		var opt := _best(ails, 0, stock)
		var poisoned := 0
		for a in ails:
			if not (a as Array).is_empty():
				poisoned += 1
		if int(stock["remedy"]) > 0 and poisoned > int(stock["remedy"]):
			contested += 1
		var p := AutoHeal.plan_items(members, items, ["cure"])
		var gold := 0
		var cured := 0
		for u in p["uses"]:
			gold += int(PRICE[u["item"]])
		## What the plan lifts, member by member, given the items it chose.
		var lifted := {}
		for u in p["uses"]:
			var t := int(u["targets"][0])
			for s in ails[t]:
				if u["item"] == "remedy" or SINGLE[s] == u["item"]:
					lifted["%d:%s" % [t, s]] = true
		cured = lifted.size()
		if cured < int(opt[0]):
			fewer += 1
		elif gold > -int(opt[1]):
			over += 1
	assert_eq(fewer, 0, "the bag could lift more ailments than the plan did, in %d of 800 cases" % fewer)
	assert_eq(over, 0, "the plan lifted as many but spent more gold than it had to, in %d of 800 cases" % over)
	## The corpus must contain plans where the order matters, or a green says nothing about them.
	assert_gt(contested, 100, "PRECONDITION: cases where one Remedy could go to more than one member (%d of 800)" % contested)
