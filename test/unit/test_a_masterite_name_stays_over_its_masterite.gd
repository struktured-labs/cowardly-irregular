extends GutTest

## A masterite's title and the "Game Saved!" float were fixed centred boxes set before their font; longer text grew right.


func _authored_masterite_names() -> Array[String]:
	var re := RegEx.new()
	re.compile("\\.display_name\\s*=\\s*\"([^\"]+)\"")
	var seen := {}
	var stack: Array[String] = ["res://src/maps/"]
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


func _label_reading(owner: Node, text: String) -> Label:
	for c in owner.get_children():
		if c is Label and (c as Label).text == text:
			return c
	return null


func test_every_authored_masterite_title_is_centred_on_its_masterite() -> void:
	var names := _authored_masterite_names()
	assert_gt(names.size(), 10, "SCOPE: the walk finds the villages' masterite titles")
	var built := 0
	var wider := 0
	var off: Array[String] = []
	for n in names:
		var m = load("res://src/exploration/MasteriteEncounter.gd").new()
		m.display_name = n
		add_child_autofree(m)
		await get_tree().process_frame
		var l := _label_reading(m, n)
		if l == null:
			continue
		built += 1
		if l.get_minimum_size().x > 128.0:
			wider += 1
		var c: float = l.position.x + l.size.x / 2.0
		if absf(c) > 1.0:
			off.append("'%s' (w %.0f, centre %.1f)" % [n, l.size.x, c])
	assert_eq(built, names.size(), "CONTROL: every masterite built its title")
	gut.p("%d titles, %d wider than the old 128 px box" % [built, wider])
	assert_eq(off, [] as Array[String], "masterite titles drawn off their masterite: %s" % [off])


func test_the_game_saved_float_is_centred_on_the_crystal() -> void:
	var sp = load("res://src/exploration/SavePoint.gd").new()
	add_child_autofree(sp)
	await get_tree().process_frame
	sp._show_save_confirmation()
	await get_tree().process_frame
	var l := _label_reading(sp, "Game Saved!")
	assert_not_null(l, "CONTROL: the save built its confirmation in world space")
	if l == null:
		return
	assert_almost_eq(l.position.x + l.size.x / 2.0, 0.0, 1.0, "'Game Saved!' (w %.0f)" % l.size.x)
