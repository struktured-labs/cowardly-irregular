extends GutTest

## struktured 2026-12-13: "rogues ability list had weird truncation or wrap around behavior". The field half: an
## AbilitiesMenu row placed the name with no width and put the MP cost after it, so a long name (a secondary job's
## kit reaches 24 characters) pushed the cost past the panel at large Text Size. Opens the REAL menu for a Rogue with
## and without each secondary job, at every Text Size, and pages through every row.

const MENU := "res://src/ui/AbilitiesMenu.gd"

var _saved_scale = null


func _presets() -> Array:
	var consts: Dictionary = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map()
	var p: Array = consts.get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve with >1 step: " + str(p))
	return p


func before_each() -> void:
	_saved_scale = GameState.text_size_scale if "text_size_scale" in GameState else null


func after_each() -> void:
	if _saved_scale != null:
		GameState.text_size_scale = _saved_scale


func _secondaries() -> Array:
	var out: Array = [""]
	for id in JobSystem.jobs.keys():
		if str(id) != "rogue":
			out.append(str(id))
	return out


func _rogue(secondary: String) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = "Rogue"
	c.job = JobSystem.get_job("rogue").duplicate(true)
	c.job_level = 99
	c.max_mp = 999
	c.current_mp = 999
	if secondary != "":
		c.secondary_job = JobSystem.get_job(secondary).duplicate(true)
		c.secondary_job_id = secondary
	autofree(c)
	return c


func _open(c: Combatant) -> Node:
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	add_child_autofree(sv)
	var m: Control = load(MENU).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	sv.add_child(m)
	m.setup(c, [c])
	await get_tree().process_frame
	return m


## A Label's drawn width: a clipping or trimming label draws inside its own width, a plain one draws its whole string.
func _ink_w(l: Label) -> float:
	var f: Font = l.get_theme_font("font")
	var w: float = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
	if l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
		w = minf(w, l.size.x)
	return w


func _row_labels(row: Node, name_text: String) -> Array:
	var name_l: Label = null
	var mp_l: Label = null
	for ch in row.get_children():
		if ch is Label:
			if (ch as Label).text == name_text:
				name_l = ch
			elif (ch as Label).text.ends_with(" MP"):
				mp_l = ch
	return [name_l, mp_l]


## Every row of every page, MEASURED AS BUILT (the next page frees these nodes): [name, name x, name ink, mp x, mp ink, row width].
## mp x is -1 for a row with no cost.
func _all_rows(m: Node) -> Array:
	var out: Array = []
	var seen := {}
	var n: int = m._abilities_list.size()
	var i := 0
	while i < n:
		m.selected_index = i
		m._build_ui()
		await get_tree().process_frame
		for row in m._ability_labels:
			var r: Control = row as Control
			if r == null or r.is_queued_for_deletion():
				continue
			for ab in m._abilities_list:
				var nm: String = str((ab["data"] as Dictionary).get("name", str(ab["id"]).replace("_", " ").capitalize()))
				if seen.has(nm):
					continue
				var pair: Array = _row_labels(r, nm)
				if pair[0] != null:
					seen[nm] = true
					var nl: Label = pair[0]
					var ml: Label = pair[1]
					out.append([nm, nl.position.x, _ink_w(nl), ml.position.x if ml else -1.0, _ink_w(ml) if ml else 0.0, r.size.x])
					break
		i += 1
	return out


func test_every_field_ability_row_fits_at_every_text_size() -> void:
	var checked := 0
	var longest := 0
	for scale in _presets():
		GameState.text_size_scale = float(scale)
		for sec in _secondaries():
			var m = await _open(_rogue(sec))
			var rows: Array = await _all_rows(m)
			assert_eq(rows.size(), (m._abilities_list as Array).size(),
				"CONTROL: every ability of a Rogue/%s must be reached as a row at %s" % [sec, scale])
			for rec in rows:
				var nm: String = rec[0]
				var row_w: float = rec[5]
				checked += 1
				longest = maxi(longest, nm.length())
				var name_right: float = float(rec[1]) + float(rec[2])
				assert_true(name_right <= row_w + 0.5,
					"Rogue/%s at %s: '%s' ends at %.0f, past its %.0f-wide row" % [sec, scale, nm, name_right, row_w])
				if float(rec[3]) >= 0.0:
					assert_true(name_right <= float(rec[3]) + 0.5,
						"Rogue/%s at %s: '%s' (ends %.0f) runs into its MP cost (starts %.0f)" % [sec, scale, nm, name_right, rec[3]])
					var mp_right: float = float(rec[3]) + float(rec[4])
					assert_true(mp_right <= row_w + 0.5,
						"Rogue/%s at %s: '%s''s cost ends at %.0f, past its %.0f-wide row" % [sec, scale, nm, mp_right, row_w])
	assert_gt(checked, 100, "FLOOR: the sweep must judge many rows, got %d" % checked)
	assert_gt(longest, 18, "CONTROL: the corpus must contain a long secondary-job name, longest was %d" % longest)
