extends GutTest

## An NPC's name was a fixed 80 px centred box; 45 of 163 authored names are wider, and the extra grew to the RIGHT.

const AUTHORED_BOX: float = 80.0


func _authored_npc_names() -> Array[String]:
	var re := RegEx.new()
	re.compile("_create_npc\\(\\s*\"([^\"]+)\"")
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


func _centre(l: Label) -> float:
	return l.position.x + l.size.x / 2.0


func test_every_authored_npc_name_is_centred_on_its_npc() -> void:
	var names := _authored_npc_names()
	assert_gt(names.size(), 100, "SCOPE: the walk finds the villages' NPC names")
	var widest := 0.0
	var off: Array[String] = []
	for n in names:
		var npc = load("res://src/exploration/OverworldNPC.gd").new()
		npc.npc_name = n
		add_child_autofree(npc)
		await get_tree().process_frame
		var l: Label = npc.name_label
		widest = maxf(widest, l.get_minimum_size().x)
		if absf(_centre(l)) > 1.0:
			off.append("%s (w %.0f, centre %.1f)" % [n, l.size.x, _centre(l)])
	gut.p("widest authored name: %.0f px against the old %.0f px box" % [widest, AUTHORED_BOX])
	assert_gt(widest, AUTHORED_BOX, "CONTROL: some name is wider than the old box, so this arm can fail")
	assert_eq(off, [] as Array[String], "NPC names drawn off their NPC: %s" % [off])


func test_a_long_wanderer_line_and_the_chest_name_are_centred() -> void:
	var w = load("res://src/exploration/WanderingNPC.gd").new()
	w.npc_name = "Caravan Leader Dune"
	w.dialogue = "The road east is longer than it looks, and the inn at the end of it is shut."
	add_child_autofree(w)
	var c = load("res://src/exploration/TreasureChest.gd").new()
	add_child_autofree(c)
	await get_tree().process_frame
	await get_tree().process_frame
	var wl: Label = w._label
	assert_gt(wl.get_minimum_size().x, 200.0, "CONTROL: the line is wider than the wanderer's old 200 px box")
	assert_almost_eq(_centre(wl), 0.0, 1.0, "the wanderer's line (w %.0f)" % wl.size.x)
	assert_almost_eq(_centre(c.name_label), 0.0, 1.0, "the chest's name (w %.0f)" % c.name_label.size.x)
