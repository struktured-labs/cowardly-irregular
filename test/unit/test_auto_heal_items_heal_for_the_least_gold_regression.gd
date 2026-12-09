extends GutTest

## #525: the item fallback's heal stage picked a cover member by member, lowest HP% first. Against an exhaustive
## search over 500 small bags it spent more gold than the least in 45 of the 350 it could fully heal (600 gold where
## 400 did it), and in 8 left someone hurt though the bag could cover everyone. An exact least-gold cover within
## stock (branch and bound, capped) now wins when it is cheaper or the only full cover.

var _memo := {}


func _it(id: String, price: int, amt: int, mode: String, n: int, stock: int) -> Dictionary:
	var a: Array = []
	for i in range(n):
		a.append(amt)
	return {"id": id, "kind": "heal", "price": price, "stock": stock, "mode": mode, "amounts": a, "cures": [], "cure_all": false, "name": id}


## Least gold to clear every deficit from this bag; INF when it can't.
func _best(d: Array, stock: Array, items: Array) -> int:
	var t := -1
	for i in range(d.size()):
		if int(d[i]) > 0:
			t = i
			break
	if t < 0:
		return 0
	var key := str(d) + str(stock)
	if _memo.has(key):
		return _memo[key]
	var best := AutoHeal.INF
	for k in range(items.size()):
		if int(stock[k]) <= 0:
			continue
		var it: Dictionary = items[k]
		var nd: Array = d.duplicate()
		for i in range(nd.size()):
			if i == t or it["mode"] == "all":
				nd[i] = max(0, int(nd[i]) - int(it["amounts"][i]))
		var ns: Array = stock.duplicate()
		ns[k] = int(ns[k]) - 1
		var sub := _best(nd, ns, items)
		if sub < AutoHeal.INF:
			best = min(best, sub + int(it["price"]))
	_memo[key] = best
	return best




func _m(d: int) -> Dictionary:
	return {"hp": 1000 - d, "max_hp": 1000, "alive": true, "revivable": true, "ailments": []}


func _gold(p: Dictionary, items: Array) -> int:
	var price := {}
	for it in items:
		price[it["id"]] = int(it["price"])
	var g := 0
	for u in p["uses"]:
		g += int(price[u["item"]])
	return g


func test_four_hurt_members_cost_the_least_gold() -> void:
	var items := [_it("potion", 50, 200, "one", 4, 4), _it("hi_potion", 200, 500, "one", 4, 3)]
	var p := AutoHeal.plan_items([_m(150), _m(100), _m(250), _m(500)], items, ["heal"])
	assert_eq(p["hp_after"], [1000, 1000, 1000, 1000])
	assert_eq(_gold(p, items), 400, "four Potions and a Hi-Potion, not 600 gold of them")


func test_a_bag_that_covers_everyone_heals_everyone() -> void:
	var items := [_it("potion", 50, 200, "one", 4, 1), _it("hi_potion", 200, 500, "one", 4, 2), _it("x_potion", 600, 1000, "one", 4, 1)]
	var p := AutoHeal.plan_items([_m(200), _m(100), _m(600), _m(500)], items, ["heal"])
	assert_eq(p["hp_after"], [1000, 1000, 1000, 1000], "the X-Potion goes where only it closes the gap")
	assert_eq(_gold(p, items), 1050)
	var spent := {}
	for u in p["uses"]:
		spent[u["item"]] = int(spent.get(u["item"], 0)) + 1
	for it in items:
		assert_lte(int(spent.get(it["id"], 0)), int(it["stock"]), "never more %s than the bag holds" % it["id"])


## CONTROL: one hurt member and one Potion that closes it: that Potion, as before.
func test_one_gap_one_potion() -> void:
	var items := [_it("potion", 50, 200, "one", 2, 3), _it("hi_potion", 200, 500, "one", 2, 1)]
	var p := AutoHeal.plan_items([_m(150), _m(0)], items, ["heal"])
	assert_eq(p["uses"], [{"item": "potion", "targets": [0]}])


func test_against_an_exhaustive_search() -> void:
	var rng := RandomNumberGenerator.new()
	var miss := 0
	var over := 0
	var fulls := 0
	for case in range(500):
		rng.seed = 3100 + case
		var n := rng.randi_range(2, 4)
		var members: Array = []
		var d: Array = []
		for i in range(n):
			var x := rng.randi_range(0, 12) * 50
			members.append({"hp": 1000 - x, "max_hp": 1000, "alive": true, "revivable": true, "ailments": []})
			d.append(x)
		var items: Array = []
		if rng.randf() < 0.8:
			items.append(_it("potion", 50, 200, "one", n, rng.randi_range(1, 4)))
		if rng.randf() < 0.6:
			items.append(_it("hi_potion", 200, 500, "one", n, rng.randi_range(1, 3)))
		if rng.randf() < 0.4:
			items.append(_it("mega_potion", 400, 300, "all", n, rng.randi_range(1, 2)))
		if rng.randf() < 0.3:
			items.append(_it("x_potion", 600, 1000, "one", n, rng.randi_range(1, 2)))
		if items.is_empty():
			continue
		var stock: Array = []
		for it in items:
			stock.append(int(it["stock"]))
		_memo.clear()
		var opt := _best(d, stock, items)
		var p := AutoHeal.plan_items(members, items, ["heal"])
		var gold := 0
		var price := {}
		for it in items:
			price[it["id"]] = int(it["price"])
		for u in p["uses"]:
			gold += int(price[u["item"]])
		var full := true
		for i in range(n):
			full = full and int(p["hp_after"][i]) >= 1000
		if opt < AutoHeal.INF:
			fulls += 1
			if not full:
				miss += 1
			elif gold > opt:
				over += 1
	assert_eq(miss, 0, "the bag could heal everyone, and the plan left someone hurt, in %d of %d cases" % [miss, fulls])
	assert_eq(over, 0, "the plan spent more gold than the least that heals everyone, in %d of %d cases" % [over, fulls])
	## The corpus must reach full covers, or a green says nothing about them.
	assert_gt(fulls, 200, "PRECONDITION: random bags that can heal everyone (%d of 500)" % fulls)
