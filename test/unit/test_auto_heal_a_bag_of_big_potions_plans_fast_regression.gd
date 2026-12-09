extends GutTest

## #525: with a party-wide potion in a bag of big ones, plan_items weighed up to 64 party-wide mixes, each solving a
## per-member cover twice over an HP table the potions' amounts can't shrink. Five members missing ~9,000 HP took
## 0.9-1.1 s, a stall on the Auto-Heal key. The exact least-gold search answers the same question; the mix now runs
## only when that search runs out of room, and the plan comes back in ~13 ms with the same gold.

const BOUND_MS := 500


func _it(id: String, price: int, amt: int, mode: String, n: int, stock: int) -> Dictionary:
	var a: Array = []
	for i in range(n):
		a.append(amt)
	return {"id": id, "kind": "heal", "price": price, "stock": stock, "mode": mode, "amounts": a, "cures": [], "cure_all": false, "name": id}


func _bag(n: int, st: int) -> Array:
	return [_it("potion", 50, 200, "one", n, st), _it("hi_potion", 200, 500, "one", n, st),
		_it("x_potion", 600, 9999, "one", n, st), _it("mega_potion", 400, 300, "all", n, st)]


func _party(gap: int) -> Array:
	var out: Array = []
	for i in range(5):
		out.append({"hp": 9999 - gap - i * 50, "max_hp": 9999, "alive": true, "revivable": true, "ailments": []})
	return out


func test_a_deep_hurt_party_with_a_full_bag_is_planned_fast_and_cheap() -> void:
	var items := _bag(5, 99)
	var t0 := Time.get_ticks_usec()
	var p := AutoHeal.plan_items(_party(9000), items, ["heal"])
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(p["hp_after"], [9999, 9999, 9999, 9999, 9999])
	assert_eq(AutoHeal._uses_gold(p["uses"], items), 3000, "an X-Potion each")
	## Generous on purpose: ~13 ms now, 900+ ms before; only the old path comes near it, even on a loaded box.
	assert_lt(ms, float(BOUND_MS), "planning took %.0f ms" % ms)


## The mechanism: here the exact search finishes inside its cap, so the slow party-wide mix is never weighed.
func test_the_exact_search_finishes_for_that_party() -> void:
	var items := _bag(5, 99)
	var d: Array = []
	var stock := {}
	for m in _party(9000):
		d.append(int(m["max_hp"]) - int(m["hp"]))
	for it in items:
		stock[it["id"]] = int(it["stock"])
	var ex := AutoHeal._items_exact(items, d, stock, AutoHeal.INF)
	assert_false(ex.has("capped"), "the search ran out of room")
	assert_eq(int(ex.get("gold", -1)), 3000)


## CONTROL: when the search does run out of room, the party-wide mix is still weighed and the party is healed.
func test_a_capped_search_still_falls_back_to_the_mix() -> void:
	var items := _bag(5, 99)
	var d: Array = []
	var stock := {}
	for m in _party(3000):
		d.append(int(m["max_hp"]) - int(m["hp"]))
	for it in items:
		stock[it["id"]] = int(it["stock"])
	assert_true(AutoHeal._items_exact(items, d, stock, AutoHeal.INF).has("capped"), "PRECONDITION: this party outgrows the search")
	var p := AutoHeal.plan_items(_party(3000), items, ["heal"])
	assert_eq(p["hp_after"], [9999, 9999, 9999, 9999, 9999])
	assert_eq(AutoHeal._uses_gold(p["uses"], items), 3000)
