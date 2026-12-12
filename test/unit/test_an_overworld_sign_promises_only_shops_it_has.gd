extends GutTest

## A field signpost that says "shop" must stand on a map that has one: a VillageShop or a door into a shop room.
## 2026-12-11 cowir-story: W2's "→ Strip Mall  Shops here" stood over five storefronts no one can enter; the shops are in Maple Heights.

const DIR := "res://src/exploration/"


func _overworlds() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gd") and (f.ends_with("Overworld.gd") or f == "OverworldScene.gd"):
			out.append(DIR + f)
	return out


func _signs(src: String) -> Array:
	var out: Array = []
	for m in RegEx.create_from_string("\\{\"pos\": Vector2\\([^)]*\\), \"text\": \"([^\"]+)\"").search_all(src):
		out.append(m.get_string(1))
	return out


func _has_a_shop(src: String) -> bool:
	return src.contains("VillageShop") or RegEx.create_from_string("target_map = \"[^\"]*shop").search(src) != null


## One message per sign that promises a shop on a map with none.
func _false_promises(sources: Dictionary) -> Array:
	var out: Array = []
	var word := RegEx.create_from_string("(?i)\\bshops?\\b")
	for path in sources:
		var src := str(sources[path])
		if _has_a_shop(src):
			continue
		for s in _signs(src):
			if word.search(s) != null:
				out.append("%s: '%s' promises a shop this map does not have" % [str(path).get_file(), s])
	return out


func test_no_field_sign_promises_a_shop_its_map_lacks() -> void:
	var sources := {}
	var signs := 0
	for p in _overworlds():
		sources[p] = FileAccess.get_file_as_string(p)
		signs += _signs(sources[p]).size()
	assert_gte(sources.size(), 6, "FLOOR: the six world overworlds are read (%d)" % sources.size())
	assert_gte(signs, 40, "FLOOR: their signposts are parsed (%d)" % signs)
	assert_eq(_false_promises(sources), [], "a field sign promises only the shops its map has")


func test_the_rule_sees_an_empty_promise() -> void:
	var sign := "\t\t{\"pos\": Vector2(22, 17), \"text\": \"→ Strip Mall  Shops here\"},\n"
	assert_eq(_false_promises({"a.gd": sign}).size(), 1, "a shop sign on a map with no shop is caught")
	assert_eq(_false_promises({"a.gd": sign + "\tvar s = VillageShop.new()\n"}).size(), 0, "a map with a VillageShop may say so")
	assert_eq(_false_promises({"a.gd": sign + "\tt.target_map = \"shop_interior_item\"\n"}).size(), 0, "a door into a shop room counts")
	var window := "\t\t{\"pos\": Vector2(22, 17), \"text\": \"→ Strip Mall · window shopping only\"},\n"
	assert_eq(_false_promises({"a.gd": window}).size(), 0, "window shopping promises nothing")
