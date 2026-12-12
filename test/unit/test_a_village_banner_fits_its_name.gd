extends GutTest

## The overworld village banner guessed its backdrop as length*8+16 and set the label's box before its font.

const DIR := "res://src/exploration/"


func _authored_banner_names() -> Array[String]:
	var direct := RegEx.new()
	direct.compile("village_name\\s*=\\s*\"([^\"]+)\"")
	var tabled := RegEx.new()
	tabled.compile("\"key\"\\s*:\\s*\"\\w+_entrance\"\\s*,\\s*\"name\"\\s*:\\s*\"([^\"]+)\"")
	var seen := {}
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".gd") or f == "VillageMarker.gd":
			continue
		var src := FileAccess.get_file_as_string(DIR + f)
		if not src.contains("VillageMarker.new()"):
			continue
		for m in direct.search_all(src):
			seen[m.get_string(1)] = true
		## A builder that sets village_name from a table row names its villages in that table, keyed by their entrance.
		if src.contains("village_name = v[\"name\"]"):
			for m in tabled.search_all(src):
				seen[m.get_string(1)] = true
	var out: Array[String] = []
	for k in seen:
		out.append(k)
	out.sort()
	return out


func test_every_village_banner_is_centred_and_holds_its_name() -> void:
	var names := _authored_banner_names()
	assert_gte(names.size(), 10, "SCOPE: the walk finds every world's village names")
	var bad: Array[String] = []
	for n in names:
		var vm = load(DIR + "VillageMarker.gd").new()
		vm.village_name = n
		add_child_autofree(vm)
		await get_tree().process_frame
		await get_tree().process_frame
		var l: Label = vm._label
		var bg: ColorRect = vm._banner_bg
		var text_w: float = l.get_minimum_size().x
		var lc: float = l.position.x + l.size.x / 2.0
		var bc: float = bg.position.x + bg.size.x / 2.0
		gut.p("%s: text %.0f, label centre %.1f, backdrop w %.0f centre %.1f" % [n, text_w, lc, bg.size.x, bc])
		if absf(lc) > 1.0:
			bad.append("%s: name centre %.1f" % [n, lc])
		if absf(bc) > 1.0:
			bad.append("%s: backdrop centre %.1f" % [n, bc])
		if text_w > bg.size.x - 4.0:
			bad.append("%s: %.0f px of text on a %.0f px backdrop" % [n, text_w, bg.size.x])
	assert_eq(bad, [] as Array[String], "village banners that misplace or spill their name: %s" % [bad])
