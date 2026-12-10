extends SceneTree

## The Autogrind Monitor at a Text Size, filled with a mid-session's numbers, one PNG plus a fit report.
## Run via tools/autogrind_monitor_shots.sh (sandboxed):  -- --out=res://tmp/gmon/s100 --text-scale=1.0
## The report prints, for every visible Label with text: OFFSCREEN if it runs past the viewport, CLIPS-BOX if it
## runs past the box it is drawn in (the nearest ancestor with a nonzero size, or for the header row the header
## bar), and OVERLAP for each pair of labels whose drawn rects intersect. "FIT n labels, k findings" ends it.

func _init() -> void:
	var out_dir := "res://tmp/gmon/shots"
	var text_scale := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
		if a.begins_with("--text-scale="):
			text_scale = float(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs != null:
		gs.text_size_scale = text_scale
	print("[GMON] text_scale=%.2f scaled(14)=%d" % [text_scale, TextScale.scaled(14)])

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.05, 0.09)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var m = load("res://src/ui/autogrind/AutogrindMonitor.gd").new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(m)
	for _i in 4:
		await process_frame
	var stats := {"elapsed_seconds": 3723.0, "battles_won": 148, "corruption": 0.35, "efficiency": 1.4}
	m.refresh(stats, "")
	m.refresh(stats, "")
	m.update_rule_triggers({"HP < 30% -> Cure on lowest": 41, "Enemy is undead -> Fire": 17,
		"MP < 20% -> Ether": 6, "Boss present -> Defend and wait for the party": 2})
	m.add_highlight("Victory! +412 EXP, +38 JP, +96 gold from the Cave Bat pack", "success")
	m.add_highlight("Bram fell to 12% HP before the Cure rule fired", "warning")
	m.add_highlight("Corruption rose to 35% — the region's yield is dropping", "danger")
	m.add_highlight("Rule 'Enemy is undead -> Fire' triggered 3 times this battle", "info")
	for _i in 12:
		await process_frame

	var img := root.get_viewport().get_texture().get_image()
	var path := out_dir + "/autogrind_monitor.png"
	print("SCREEN saved %s (%dx%d) err=%d" % [path, img.get_width(), img.get_height(), img.save_png(path)])
	_report(m)
	quit()


func _labels(n: Node, acc: Array) -> void:
	for c in n.get_children():
		if c is Label and c.is_visible_in_tree() and c.text.strip_edges() != "":
			acc.append(c)
		_labels(c, acc)


## The box a label is drawn in: the nearest Control ancestor with a real size that is not the full-screen root.
## Labels added straight to the monitor root (the header row) are boxed by the header bar, which spans y 6..44.
func _box(l: Label, mon: Control) -> Rect2:
	var p = l.get_parent()
	while p != null and p is Control and p != mon:
		if p.size.x > 0 and p.size.y > 0 and not (p is ScrollContainer or p is VBoxContainer or p is HBoxContainer):
			return p.get_global_rect()
		if p is ScrollContainer:
			return p.get_global_rect()
		p = p.get_parent()
	return Rect2(8, 6, mon.size.x - 16, 38)


func _report(mon: Control) -> void:
	var ls: Array = []
	_labels(mon, ls)
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var finds := 0
	var rects: Array = []
	for l in ls:
		var f: Font = l.get_theme_font("font")
		var px: int = l.get_theme_font_size("font_size")
		var r: Rect2 = l.get_global_rect()
		## The ink a no-wrap label draws, which can exceed a size the code assigned (the footer sets 16 px tall).
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var ink := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
			var x0 := r.position.x
			if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
				x0 = r.position.x + (r.size.x - ink.x) / 2.0
			r = Rect2(Vector2(x0, r.position.y), Vector2(ink.x, maxf(ink.y, f.get_height(px))))
		rects.append(r)
		var box := _box(l, mon)
		var tag := "%-34s px=%-2d rect=(%d,%d %dx%d)" % ['"' + l.text.left(32) + '"', px, r.position.x, r.position.y, r.size.x, r.size.y]
		if not vp.encloses(r):
			print("OFFSCREEN %s" % tag); finds += 1
		elif not box.grow(0.5).encloses(r):
			print("CLIPS-BOX %s box=(%d,%d %dx%d)" % [tag, box.position.x, box.position.y, box.size.x, box.size.y]); finds += 1
	for i in ls.size():
		for j in range(i + 1, ls.size()):
			var a: Rect2 = rects[i]; var b: Rect2 = rects[j]
			var x := a.intersection(b)
			if x.size.x > 1.0 and x.size.y > 1.0:
				print("OVERLAP \"%s\" x \"%s\" (%dx%d px)" % [ls[i].text.left(24), ls[j].text.left(24), x.size.x, x.size.y]); finds += 1
	print("FIT %d labels, %d findings" % [ls.size(), finds])
