extends GutTest

## #525 potion fallback: the cheapest-gold cover was solved as if the bag held unlimited copies, so when it
## needed more of an item than the bag had, it fell to a one-potion-at-a-time greedy that rebuilt an O(gap)
## table on every pick (a long stall at late-game gaps) and could spend more gold than the bag's real cheapest
## cover. plan_items is pure, so this checks it against a brute force over what the bag actually holds.


func _item(id: String, amount: int, price: int, stock: int) -> Dictionary:
	return {"id": id, "kind": "heal", "price": price, "stock": stock, "mode": "one", "amounts": [amount]}


func _gold(p: Dictionary, items: Array) -> int:
	var price := {}
	for it in items:
		price[str(it["id"])] = int(it["price"])
	var g := 0
	for u in p["uses"]:
		g += int(price[str(u["item"])])
	return g


func _used(p: Dictionary, id: String) -> int:
	var n := 0
	for u in p["uses"]:
		if str(u["item"]) == id:
			n += 1
	return n


## Least gold over every count combination the bag allows that closes `gap`; -1 when none does.
func _brute(items: Array, gap: int, i: int = 0, healed: int = 0, gold: int = 0) -> int:
	if healed >= gap:
		return gold
	if i == items.size():
		return -1
	var best := -1
	var it: Dictionary = items[i]
	for k in range(int(it["stock"]) + 1):
		var r := _brute(items, gap, i + 1, healed + k * int(it["amounts"][0]), gold + k * int(it["price"]))
		if r >= 0 and (best < 0 or r < best):
			best = r
	return best


func test_a_cheap_sip_first_is_not_the_cheapest_way_to_close_the_gap() -> void:
	## 500 missing; the bag holds ONE Tonic (100 HP, 50g) and two Draughts (300 HP, 170g). Unlimited, five Tonics
	## (250g) would be cheapest, so that cover didn't fit and the old fallback drank the Tonic for its HP-per-gold,
	## then still needed both Draughts: 390g. The two Draughts alone close it for 340g.
	var items := [_item("tonic", 100, 50, 1), _item("draught", 300, 170, 2)]
	assert_eq(_brute(items, 500), 340, "CONTROL: the brute force agrees what the bag's cheapest cover is")
	var p := AutoHeal.plan_items([{"hp": 1500, "max_hp": 2000, "alive": true}], items, ["heal"])
	assert_eq(int(p["hp_after"][0]), 2000)
	assert_eq(_gold(p, items), 340)
	assert_eq(_used(p, "tonic"), 0, "the Tonic buys nothing here and stays in the bag")


func test_every_single_target_bag_spends_its_brute_force_cheapest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 525
	var checked := 0
	var bad: Array = []
	for case_i in range(300):
		var items: Array = []
		for k in range(rng.randi_range(1, 3)):
			items.append(_item("i%d" % k, rng.randi_range(1, 12) * 50, rng.randi_range(1, 20) * 10, rng.randi_range(0, 4)))
		var gap := rng.randi_range(1, 40) * 50
		var p := AutoHeal.plan_items([{"hp": 3000 - gap, "max_hp": 3000, "alive": true}], items, ["heal"])
		for it in items:
			if _used(p, str(it["id"])) > int(it["stock"]):
				bad.append("case %d spent %d of %s, bag held %d" % [case_i, _used(p, str(it["id"])), it["id"], it["stock"]])
		var want := _brute(items, gap)
		if want < 0:
			continue
		checked += 1
		if int(p["hp_after"][0]) != 3000 or _gold(p, items) != want:
			bad.append("case %d gap %d: %dg to %d HP, cheapest is %dg %s" % [case_i, gap, _gold(p, items), int(p["hp_after"][0]), want, str(items)])
	assert_gt(checked, 100, "CONTROL: most random bags can close their gap, or this checked little")
	assert_eq(bad, [], "plan_items must spend the bag's cheapest cover and never more than it holds")


func test_a_gap_the_whole_bag_cannot_close_uses_everything_that_helps() -> void:
	## 9000 missing, 3 Potions + 2 Hi-Potions: 5500 HP in the bag. All of it goes in.
	var items := [_item("potion", 500, 50, 3), _item("hi_potion", 2000, 200, 2)]
	assert_eq(_brute(items, 9000), -1, "PRECONDITION: the bag can't close this gap")
	var p := AutoHeal.plan_items([{"hp": 999, "max_hp": 9999, "alive": true}], items, ["heal"])
	assert_eq(_used(p, "potion"), 3)
	assert_eq(_used(p, "hi_potion"), 2)
	assert_eq(int(p["hp_after"][0]), 999 + 5500)
