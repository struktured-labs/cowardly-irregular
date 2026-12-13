extends GutTest

## Mode7Prompt.drop put a label back at its flat offset with width 0, left-anchored: off its owner after the first Mode 7 trip.

const DIR := "res://src/exploration/"
## [script, label property, drive method (called with the scene out of Mode 7), args]
const CALLERS := [
	["AreaTransition.gd", "_indicator_label", "_return_prompt_to_the_world", []],
	["OverworldNPC.gd", "name_label", "_drive_name_prompt", []],
	["ReadableProp.gd", "_label", "_process", [0.0]],
	["SavePoint.gd", "_indicator", "_drive_save_prompt", []],
	["Signpost.gd", "_label", "_process", [0.0]],
	["TreasureChest.gd", "name_label", "_process", [0.0]],
	["WanderingNPC.gd", "_label", "_drive_line_prompt", []],
]


func _drop_callers() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gd") and FileAccess.get_file_as_string(DIR + f).contains("Mode7Prompt.drop("):
			out.append(f)
	out.sort()
	return out


func test_every_drop_caller_is_in_the_table() -> void:
	var tabled: Array[String] = []
	for c in CALLERS:
		tabled.append(c[0])
	tabled.sort()
	assert_gte(_drop_callers().size(), 7, "SCOPE: the walk finds the drop callers")
	assert_eq(_drop_callers(), tabled, "a new Mode7Prompt.drop caller needs a row here")


func test_a_label_dropped_out_of_mode7_is_centred_on_its_owner() -> void:
	var checked := 0
	var off: Array[String] = []
	for c in CALLERS:
		var s = load(DIR + c[0]).new()
		if "npc_name" in s:
			s.npc_name = "Elder Theron of the Long Road"
		add_child_autofree(s)
		await get_tree().process_frame
		s.set_process(false)
		var l = s.get(c[1])
		if not (l is Label):
			off.append("%s: no %s" % [c[0], c[1]])
			continue
		l.visible = true
		s._prompt_layer = Mode7Prompt.lift(s, l)
		Mode7Prompt.place(l, Vector2(640, 480), Mode7Prompt.ROW_INFO)
		await get_tree().process_frame
		if l.get_parent() == s:
			off.append("%s: CONTROL, the label never left the world" % c[0])
			continue
		s.callv(c[2], c[3])
		await get_tree().process_frame
		await get_tree().process_frame
		if l.get_parent() != s:
			off.append("%s: CONTROL, the label never came back" % c[0])
			continue
		checked += 1
		var centre: float = l.position.x + l.size.x / 2.0
		gut.p("%s: '%s' box x %.1f w %.1f centre %.1f" % [c[0], l.text, l.position.x, l.size.x, centre])
		if absf(centre) > 1.0:
			off.append("%s ('%s', centre %.1f)" % [c[0], l.text, centre])
	assert_eq(checked, CALLERS.size(), "SCOPE: every caller dropped its label: %s" % [off])
	assert_eq(off, [] as Array[String], "labels left off their owner after Mode 7: %s" % [off])
