extends GutTest
## The Autogrind Monitor was laid out in fixed pixels for the old face: a 38 px header, 52 px metric
## cells with the value at y 16, a 42 px CSI strip with values at hand-typed x (76, 210, 360), 22 px
## rule rows and a 28 px footer. The pixel face's 14 px line is 24 px tall and wider, so at the
## DEFAULT 100% (rendered on .874, 6bcbe1142) the strip printed "Corrup0.35" and "Adaptat0.00", every
## metric value sat on its own label, the panel titles were cut by their first row and the footer
## text ran off the bottom of the screen. At 200% the rule rows piled onto each other and the footer
## left the screen, while the title, the values and the trend arrows stayed at a fixed 14/16 px.
##
## ⛔ THE EXISTING WALK (test_no_autogrind_screen_draws_past_its_panel) IS WIDTH-ONLY. It compares
## each label's right edge with its bound and never looks down, so all of the above passed it. These
## arms measure the INK a label draws, in both axes, against its panel and against every other label.
##
## ⛔ INK, NOT RECT. A no-wrap Label's rect can be narrower than its text (a size assigned before
## add_child, or a trimmed label) and its drawn line is the face's height, not the rect's. The ink
## box below is the text's own measured width (capped at the rect when the label trims or clips)
## and the face's line height, placed by the label's alignment.
##
## ⛔ THE FIXTURE IS POPULATED AND WIDE: a ten-hour clock, five-figure rates, the widest CSI values
## the formatters emit, four rules (one long enough to trim) and four log lines. An empty screen
## ("0", "0.000", "Lv.0") is the shortest case and hid the strip's collisions in narrower faces.
const MonitorScript := preload("res://src/ui/autogrind/AutogrindMonitor.gd")
const SettingsMenuScript = preload("res://src/ui/SettingsMenu.gd")
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const SCREEN := Vector2(1280, 720)

var _ag: Dictionary
var _scale_was: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	_scale_was = float(GameState.text_size_scale) if "text_size_scale" in GameState else 1.0


func after_each() -> void:
	if "text_size_scale" in GameState:
		GameState.text_size_scale = _scale_was
	AutogrindState.restore(_ag)


func _screen(scale: float) -> Control:
	if "text_size_scale" in GameState:
		GameState.text_size_scale = scale
	AutogrindSystem.meta_corruption_level = 4.49
	AutogrindSystem.monster_adaptation_level = 3.5
	var m: Control = MonitorScript.new()
	m.size = SCREEN
	add_child_autofree(m)
	await wait_frames(3)
	m.refresh({"elapsed_seconds": 35999.0, "corruption": 4.49, "efficiency": 12.75}, "")
	## The real formatter, at the widest rates a long grind shows, twice so each trend arrow is set.
	for v in [88888.0, 99999.0]:
		for key in ["exp_per_min", "jp_per_min", "gold_per_min", "encounters_per_min", "stability", "yield_pct"]:
			m._update_metric(key, v if key != "stability" and key != "yield_pct" else 100.0)
	m.update_rule_triggers({"HP < 30% -> Cure on lowest": 41, "Enemy is undead -> Fire": 17,
		"MP < 20% -> Ether": 6, "Boss present -> Defend and wait for the whole party to recover": 2})
	m.add_highlight("Victory! +412 EXP, +38 JP, +96 gold from the Cave Bat pack", "success")
	m.add_highlight("Bram fell to 12% HP before the Cure rule fired", "warning")
	m.add_highlight("Corruption rose to 35% - the region's yield is dropping", "danger")
	m.add_highlight("Rule 'Enemy is undead -> Fire' triggered 3 times this battle", "info")
	await wait_frames(4)
	return m


func _labels(n: Node, acc: Array) -> Array:
	if n is Label and (n as Label).is_visible_in_tree() and str(n.text).strip_edges() != "":
		acc.append(n)
	for c in n.get_children():
		_labels(c, acc)
	return acc


## The box a label's text is drawn in, in global coordinates. Inside a ScrollContainer only the part in
## its window is drawn (it clips), so the ink is cut to the window: a log line scrolled past the edge is
## not drawn over the strip below it. A line scrolled wholly out of view has no ink.
func _ink(l: Label) -> Rect2:
	var ink: Rect2 = _ink_unclipped(l)
	var p: Node = l.get_parent()
	while p != null:
		if p is ScrollContainer and (p as Control).clip_contents:
			return ink.intersection((p as Control).get_global_rect())
		p = p.get_parent()
	return ink


func _ink_unclipped(l: Label) -> Rect2:
	var r: Rect2 = l.get_global_rect()
	if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
		return r
	var f: Font = l.get_theme_font("font")
	var px: int = l.get_theme_font_size("font_size")
	var w: float = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
		w = minf(w, r.size.x)
	var h: float = f.get_height(px)
	var x: float = r.position.x
	if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x += (r.size.x - w) / 2.0
	elif l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x += r.size.x - w
	var y: float = r.position.y
	if l.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
		y += (r.size.y - h) / 2.0
	elif l.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		y += r.size.y - h
	return Rect2(x, y, w, h)


## The panel a label belongs to: its nearest sized ancestor below the monitor (a cell, a row, a strip,
## a scroll window). A label added straight to the monitor is in whichever top-level bar holds it.
func _panel(l: Label, m: Control) -> Rect2:
	var p: Node = l.get_parent()
	while p != null and p != m:
		if p is ScrollContainer:
			return (p as Control).get_global_rect()
		if p is Control and not (p is BoxContainer) and (p as Control).size.x > 0.0 and (p as Control).size.y > 0.0:
			return (p as Control).get_global_rect()
		p = p.get_parent()
	var at: Vector2 = l.get_global_rect().position
	for c in m.get_children():
		if c is ColorRect and not (c as Control).get_global_rect().is_equal_approx(m.get_global_rect()) \
				and (c as Control).get_global_rect().has_point(at):
			return (c as Control).get_global_rect()
	return Rect2()


func _tag(l: Label) -> String:
	return "'%s' (%d px)" % [str(l.text).substr(0, 28), l.get_theme_font_size("font_size")]


func test_no_label_draws_on_another_at_any_text_size() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var m: Control = await _screen(scale)
		var ls: Array = _labels(m, [])
		assert_gt(ls.size(), 40, "FLOOR at %.2fx: the monitor built only %d labels" % [scale, ls.size()])
		var bad: Array = []
		for i in ls.size():
			for j in range(i + 1, ls.size()):
				var x: Rect2 = _ink(ls[i]).intersection(_ink(ls[j]))
				if x.size.x > 1.0 and x.size.y > 1.0:
					bad.append("%s %s on %s %s (%dx%d)" % [_tag(ls[i]), _ink(ls[i]), _tag(ls[j]), _ink(ls[j]), x.size.x, x.size.y])
		assert_eq(bad.size(), 0, "at %.2fx %d label pairs draw on each other: %s" % [scale, bad.size(), "; ".join(bad.slice(0, 6))])
		m.queue_free()
		await wait_frames(1)


func test_every_label_stays_in_its_panel_and_on_screen_at_any_text_size() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var m: Control = await _screen(scale)
		var bad: Array = []
		var judged: int = 0
		var ls: Array = _labels(m, [])
		for l in ls:
			var ink: Rect2 = _ink(l)
			var box: Rect2 = _panel(l, m)
			if ink.size.x <= 0.0 or ink.size.y <= 0.0:
				judged += 1  # scrolled wholly out of its window: nothing drawn, nothing to overflow
				continue
			if box.size == Vector2.ZERO:
				bad.append("%s has no panel" % _tag(l))
				continue
			judged += 1
			if not Rect2(Vector2.ZERO, SCREEN).grow(0.5).encloses(ink):
				bad.append("%s off screen at %s" % [_tag(l), ink])
			elif not box.grow(0.5).encloses(ink):
				bad.append("%s leaves its %dx%d panel by %dpx down/%dpx right" % [_tag(l), box.size.x, box.size.y,
					maxf(0.0, ink.end.y - box.end.y), maxf(0.0, ink.end.x - box.end.x)])
		assert_eq(judged, ls.size(), "FLOOR at %.2fx: judged %d of %d labels" % [scale, judged, ls.size()])
		assert_eq(bad.size(), 0, "at %.2fx %d labels leave their panel or the screen: %s" % [scale, bad.size(), "; ".join(bad.slice(0, 6))])
		m.queue_free()
		await wait_frames(1)


## ⛔ A CLIPPED LABEL CAN PASS EVERY ARM ABOVE BY SHOWING NOTHING. The rule text clips and trims; given no
## width it sits at its 1 px minimum, so it overlaps nothing and leaves nothing (measured: deleting the
## width assignment stayed green). Each such label must show its whole text, or at least its first eight
## characters and the ellipsis.
func test_a_trimmed_label_still_shows_its_text_at_any_text_size() -> void:
	for scale in SettingsMenuScript.TEXT_SIZE_PRESETS:
		var m: Control = await _screen(scale)
		var cut: Array = []
		var trimmed: int = 0
		for l in _labels(m, []):
			if not (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				continue
			trimmed += 1
			var f: Font = l.get_theme_font("font")
			var px: int = l.get_theme_font_size("font_size")
			var full: float = f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var least: float = minf(full, f.get_string_size(str(l.text).left(8) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
			if l.size.x + 0.5 < least:
				cut.append("%s is %d px wide, needs %d" % [_tag(l), l.size.x, least])
		assert_gt(trimmed, 3, "FLOOR at %.2fx: only %d trimming labels (the four rule rows trim)" % [scale, trimmed])
		assert_eq(cut.size(), 0, "at %.2fx %d trimmed labels show too little: %s" % [scale, cut.size(), "; ".join(cut)])
		m.queue_free()
		await wait_frames(1)


## Pairs labels by their order in the tree walk: the builds are identical but for Text Size, and Godot's
## auto-generated node names (@Label@123) differ between them, so a path would match almost nothing.
## A pair whose text differs is skipped and counted, so a reordering cannot pass silently.
func _sizes(m: Control) -> Array:
	var out: Array = []
	for l in _labels(m, []):
		out.append([l.get_theme_font_size("font_size"), str(l.text).substr(0, 20)])
	return out


func test_every_font_on_the_monitor_grows_with_text_size() -> void:
	var small: Array = _sizes(await _screen(1.0))
	var big: Array = _sizes(await _screen(2.0))
	assert_eq(big.size(), small.size(), "FLOOR: the two builds made %d and %d labels" % [small.size(), big.size()])
	var compared: int = 0
	var fixed: Array = []
	for i in mini(small.size(), big.size()):
		## The log lines carry a clock stamp, so compare past it.
		if small[i][1].substr(10) != big[i][1].substr(10):
			continue
		compared += 1
		if float(big[i][0]) < float(small[i][0]) * 1.5:
			fixed.append("'%s' %d px at 1.0x, %d px at 2.0x" % [small[i][1], small[i][0], big[i][0]])
	assert_gt(compared, 40, "FLOOR: only %d of %d labels paired between the two builds" % [compared, small.size()])
	assert_eq(fixed.size(), 0, "%d labels ignore Text Size: %s" % [fixed.size(), "; ".join(fixed)])
