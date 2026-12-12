extends GutTest

## A world prompt is a centre-aligned box at a fixed offset; text wider than the box grew it to the RIGHT, off its prop.

const DIR := "res://src/exploration/"


func _prompt_builders() -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(DIR)
	for f in d.get_files():
		if f.ends_with(".gd") and FileAccess.get_file_as_string(DIR + f).contains("_indicator = Label.new()"):
			out.append(f)
	return out


func test_every_world_prompt_stays_centred_on_its_prop() -> void:
	var checked := 0
	var off: Array[String] = []
	for f in _prompt_builders():
		var s = load(DIR + f).new()
		if not (s is Node):
			continue
		add_child_autofree(s)
		var l = s.get("_indicator")
		if not (l is Label):
			continue
		l.visible = true
		await get_tree().process_frame
		checked += 1
		var c: float = l.position.x + l.size.x / 2.0
		gut.p("%s: '%s' box x %.1f w %.1f centre %.1f" % [f, l.text, l.position.x, l.size.x, c])
		if absf(c) > 1.0:
			off.append("%s ('%s', centre %.1f)" % [f, l.text, c])
	assert_gte(checked, 11, "SCOPE: every derived interactable built its prompt")
	assert_eq(off, [] as Array[String], "prompts pushed off-centre by text wider than their box: %s" % [off])


func test_a_prompt_relabelled_wider_stays_centred() -> void:
	## A pad swap or SavePoint's relabel lengthens the text after build; the box must grow both ways, not right.
	var checked := 0
	var off: Array[String] = []
	for f in _prompt_builders():
		var s = load(DIR + f).new()
		if not (s is Node):
			continue
		add_child_autofree(s)
		var l = s.get("_indicator")
		if not (l is Label):
			continue
		l.visible = true
		await get_tree().process_frame
		var before: float = l.size.x
		l.text = l.text + " (a much longer label)"
		await get_tree().process_frame
		checked += 1
		var c: float = l.position.x + l.size.x / 2.0
		if l.size.x <= before:
			off.append("%s did not grow (w %.1f)" % [f, l.size.x])
		elif absf(c) > 1.0:
			off.append("%s ('%s', centre %.1f)" % [f, l.text, c])
	assert_gte(checked, 11, "SCOPE: every derived interactable built its prompt")
	assert_eq(off, [] as Array[String], "a relabelled prompt left its prop: %s" % [off])


func test_a_save_prompt_back_from_mode7_is_centred_and_outlined() -> void:
	## Leaving Mode 7 dropped the prompt left-anchored at its flat offset with no outline (cowir-adhoc on #647).
	var sp = load(DIR + "SavePoint.gd").new()
	add_child_autofree(sp)
	await get_tree().process_frame
	sp.set_process(false)
	var l: Label = sp._indicator
	assert_not_null(l, "SavePoint built its prompt")
	l.visible = true
	sp._prompt_layer = Mode7Prompt.lift(sp, l)
	Mode7Prompt.place(l, Vector2(640, 480), Mode7Prompt.ROW_ACTION)
	await get_tree().process_frame
	assert_eq(l.get_parent(), sp._prompt_layer, "CONTROL: the prompt was lifted onto the Mode 7 layer")
	sp._drive_save_prompt()
	await get_tree().process_frame
	assert_eq(l.get_parent(), sp, "CONTROL: the prompt dropped back into the world")
	var c: float = l.position.x + l.size.x / 2.0
	assert_almost_eq(c, 0.0, 1.0, "the dropped prompt's centre (box x %.1f w %.1f)" % [l.position.x, l.size.x])
	assert_eq(l.get_theme_constant("outline_size"), 3, "the dropped prompt keeps the interact outline")
