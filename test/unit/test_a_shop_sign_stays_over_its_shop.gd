extends GutTest

## A shop, inn or fountain's name was a fixed centred box set before its font; a longer name grew it to the RIGHT.

const DIR := "res://src/exploration/"
## [script, name property, label property, authored box width]
const BUILDINGS := [
	["VillageShop.gd", "shop_name", "name_label", 100.0],
	["VillageInn.gd", "inn_name", "name_label", 80.0],
	["VillageFountain.gd", "fountain_name", "name_label", 100.0],
	["VillageBar.gd", "bar_name", "enter_label", 60.0],
	["VillageBar.gd", "bar_name", "name_label", 140.0],
]


func _authored(prop: String) -> Array[String]:
	var re := RegEx.new()
	re.compile(prop + "\\s*(?::\\s*String)?\\s*=\\s*\"([^\"]+)\"")
	var seen := {}
	var stack: Array[String] = ["res://src/"]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(d):
			stack.append(d + sub + "/")
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				for m in re.search_all(FileAccess.get_file_as_string(d + f)):
					seen[m.get_string(1)] = true
	var out: Array[String] = []
	for k in seen:
		out.append(k)
	out.sort()
	return out


func test_every_authored_building_name_is_centred_on_its_building() -> void:
	var checked := 0
	var wider := 0
	var off: Array[String] = []
	for b in BUILDINGS:
		var names := _authored(b[1])
		assert_gt(names.size(), 0, "SCOPE: the walk finds authored %s values" % b[1])
		for n in names:
			var node = load(DIR + b[0]).new()
			node.set(b[1], n)
			add_child_autofree(node)
			await get_tree().process_frame
			var l: Label = node.get(b[2])
			checked += 1
			if l.get_minimum_size().x > b[3]:
				wider += 1
			var c: float = l.position.x + l.size.x / 2.0
			if absf(c) > 1.0:
				off.append("%s '%s' (label '%s', w %.0f, centre %.1f)" % [b[0], n, l.text, l.size.x, c])
	gut.p("%d building labels, %d wider than their authored box" % [checked, wider])
	assert_gte(checked, 40, "SCOPE: shops, inns, fountains and bars were built")
	assert_gt(wider, 0, "CONTROL: some label is wider than its old box, so this arm can fail")
	assert_eq(off, [] as Array[String], "building labels drawn off their building: %s" % [off])
