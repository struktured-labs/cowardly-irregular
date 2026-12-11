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
