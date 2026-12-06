extends GutTest

## The save slots placed every row at a fixed y: slot name and story at y 4, location at 20, play time 4 and date 22,
## party cards at 44, and inside a card the name at 0, "Lv.N Job" at 14, the HP bar at 30 and its numbers at 40.
## The pixel face draws a 14 px line 24 tall at 100% (36 at 200%), so on main 9e231f2c1 / a69d53bca, measured by
## adhoc's text-fit sweep at 100%: every member's HP numbers ran below the bottom of its slot (25 of 25), the name's
## descender touched the job line (5 slots), the job line sat under the HP bar, and "Quick Save" / "Autosave" ran
## 36 / 26 px into the story line. 32 letter-level defects at 100%, 125 at 200%.
##
## Now each row is placed from the measured line: lines are pitched by the face's ink (20 px apart at 100%), the
## header takes one line when the slot's text fits across (else two), the story starts clear of the widest slot
## name, the HP bar sits on the third line beside its numbers, cards wrap to a second row before they leave the
## slot, and the list scrolls (keeping the picked slot on screen) once the slots outgrow the screen. At 100% the
## slots keep their rects: five rows of 1216 x 96 at y 60 / 168 / 276 / 404 / 532, no scroll bar.
##
## INK, not line boxes: the pixel face inks rows 4..22 of a 24 px line (capitals 4..18, descenders to 22), and that
## proportion holds at every whole-multiple size. Two lines whose BOXES share 4 px draw nothing on each other.

const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]
const LABELS: Array = ["80%", "100%", "125%", "150%", "200%"]


## Five filled slots with a full five-member party, through SaveScreen's own read, never a file (a write would
## land on his real save under RUN_TESTS_REAL_PROFILE=1). Long names and the widest numbers a slot shows.
class FixtureSaveScreen extends "res://src/ui/SaveScreen.gd":
	func _save_info_for(_slot: int) -> Dictionary:
		return {
			"chapter": 9, "chapter_title": "The Throne", "location_name": "Overworld",
			"play_time_formatted": "05:42:24", "save_date": "2026-09-07T20:32:11", "world": 1, "world_name": "Medieval",
			"party_summary": [
				{"hp": 2433, "job": "Fighter", "job_id": "fighter", "level": 10, "max_hp": 2433, "name": "Fighter"},
				{"hp": 900, "job": "Cleric", "job_id": "cleric", "level": 10, "max_hp": 1500, "name": "Sister Ilse"},
				{"hp": 700, "job": "Mage", "job_id": "mage", "level": 9, "max_hp": 1200, "name": "Quill"},
				{"hp": 0, "job": "Rogue", "job_id": "rogue", "level": 9, "max_hp": 1300, "name": "Nettle"},
				{"hp": 9999, "job": "Bard", "job_id": "bard", "level": 99, "max_hp": 9999, "name": "Fen"},
			],
		}


var _screen: Control = null
var _orig_scale: float = 1.0


func before_each() -> void:
	_orig_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _orig_scale
	_screen = null


func _build_at(scale: float) -> void:
	GameState.text_size_scale = scale
	_screen = FixtureSaveScreen.new()
	_screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_screen.position = Vector2.ZERO
	_screen.size = Vector2(1280, 720)
	add_child_autofree(_screen)
	await wait_frames(4)


func _panels() -> Array:
	return (_screen._slot_panels as Array).filter(func(p): return is_instance_valid(p))


func _labels_in(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Label and (c as Label).visible and (c as Label).text.strip_edges() != "":
			out.append(c)
		_labels_in(c, out)


func _bars_in(n: Node, out: Array) -> void:
	for c in n.get_children():
		## An HP bar is the 8 px band (its background and its fill, which is 0 wide for a KO); borders are 2 px.
		if c is ColorRect and is_equal_approx((c as ColorRect).size.y, 8.0):
			out.append(c)
		_bars_in(c, out)


func _font_px(l: Label) -> int:
	var fs: int = l.get_theme_font_size("font_size")
	return 12 if fs <= 0 else fs


## The letters' own box: the text's width (its box where it clips), rows 4..22 of its line height.
func _ink(l: Label) -> Rect2:
	var r := l.get_global_rect()
	var w: float = r.size.x
	if not l.clip_text:
		w = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_px(l)).x
	var lh: float = l.get_minimum_size().y
	return Rect2(r.position + Vector2(0, lh * 4.0 / 24.0), Vector2(w, lh * 18.0 / 24.0))


func test_control_the_pixel_face_draws_the_slots_and_its_line_grows_at_200() -> void:
	## The premise: these numbers are the pixel face's. Under another face the ink rule above is not the measure.
	assert_true(UiFont.is_installed(), "CONTROL: the pixel face is installed")
	await _build_at(1.0)
	var small: float = (_screen as Object).call("_line_size", TextScale.scaled(14)).y
	await _build_at(2.0)
	var big: float = (_screen as Object).call("_line_size", TextScale.scaled(14)).y
	assert_eq(small, 24.0, "CONTROL: a 14 px line is 24 tall at 100% in the pixel face")
	assert_gt(big, small, "CONTROL: and taller at 200%% (%.0f)" % big)


func test_no_two_lines_of_a_slot_draw_on_each_other_at_any_size() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		var pairs := 0
		for p in _panels():
			var ls: Array = []
			_labels_in(p, ls)
			assert_gte(ls.size(), 5 + 5 * 3, "CONTROL: a filled slot shows its header and five cards at %s" % LABELS[i])
			for a in ls.size():
				for b in range(a + 1, ls.size()):
					pairs += 1
					var x: Rect2 = _ink(ls[a]).intersection(_ink(ls[b]))
					assert_false(x.size.x > 0.5 and x.size.y > 0.5,
						"Text Size %s: '%s' %s and '%s' %s draw on each other" % [
							LABELS[i], ls[a].text, _ink(ls[a]), ls[b].text, _ink(ls[b])])
		assert_gt(pairs, 0, "CONTROL: pairs were compared at %s" % LABELS[i])


func test_every_letter_and_bar_stays_inside_its_slot() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		for p in _panels():
			var inner: Rect2 = (p as Control).get_global_rect().grow(-2.0)
			var ls: Array = []
			_labels_in(p, ls)
			for l in ls:
				assert_true(inner.encloses(_ink(l)),
					"Text Size %s: '%s' %s leaves its slot %s" % [LABELS[i], l.text, _ink(l), inner])
			var bars: Array = []
			_bars_in(p, bars)
			assert_eq(bars.size(), 10, "CONTROL: five HP bars, each a background and a fill, at %s" % LABELS[i])
			for bar in bars:
				assert_true(inner.encloses((bar as Control).get_global_rect()),
					"Text Size %s: an HP bar %s leaves its slot" % [LABELS[i], (bar as Control).get_global_rect()])


func test_no_hp_bar_sits_on_letters() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		var p: Control = _panels()[0]
		var ls: Array = []
		_labels_in(p, ls)
		var bars: Array = []
		_bars_in(p, bars)
		for bar in bars:
			var br: Rect2 = (bar as Control).get_global_rect()
			for l in ls:
				var x: Rect2 = br.intersection(_ink(l))
				assert_false(x.size.x > 0.5 and x.size.y > 0.5,
					"Text Size %s: the HP bar %s covers '%s' %s" % [LABELS[i], br, l.text, _ink(l)])


func test_a_section_caption_sits_clear_of_the_slots() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		var list: Control = _screen.get_node("SlotScroll/SlotList")
		var captions: Array = list.get_children().filter(func(c): return c is Label)
		assert_eq(captions.size(), 2, "CONTROL: Quick Save and Autosave captions at %s" % LABELS[i])
		for c in captions:
			for p in _panels():
				var x: Rect2 = _ink(c).intersection((p as Control).get_global_rect())
				assert_false(x.size.x > 0.5 and x.size.y > 0.5,
					"Text Size %s: the '%s' caption %s runs into a slot %s" % [LABELS[i], c.text, _ink(c), (p as Control).get_global_rect()])


func test_at_100_percent_the_slots_keep_their_rects_and_nothing_scrolls() -> void:
	await _build_at(1.0)
	var ps: Array = _panels()
	assert_eq(ps.size(), 5, "CONTROL: three slots, quick save and autosave")
	var want_y: Array = [60.0, 168.0, 276.0, 404.0, 532.0]
	for k in ps.size():
		var r: Rect2 = (ps[k] as Control).get_global_rect()
		assert_eq(r.position, Vector2(32, want_y[k]), "slot %d stays where it was at 100%%" % k)
		assert_eq(r.size, Vector2(1216, 96), "slot %d keeps its size at 100%%" % k)
	var bar: ScrollBar = (_screen.get_node("SlotScroll") as ScrollContainer).get_v_scroll_bar()
	assert_false(bar.visible, "everything fits at 100%, so no scroll bar")
	assert_true(bool(_screen.get("_hp_beside")), "at 100% the HP numbers sit beside their bar")
	assert_eq(int(_screen.get("_cards_per_row")), 5, "and five cards go across")


func test_the_picked_slot_stays_on_screen_when_the_list_scrolls() -> void:
	await _build_at(2.0)
	var scroll: ScrollContainer = _screen.get_node("SlotScroll")
	var view: Rect2 = scroll.get_global_rect()
	assert_lte(view.end.y, 720.0, "CONTROL: the list ends on screen")
	var last: Control = _panels()[_panels().size() - 1]
	assert_gt(last.get_global_rect().end.y, view.end.y + 0.5,
		"CONTROL: at 200%% the autosave starts below the fold (ends %.0f, list ends %.0f)" % [last.get_global_rect().end.y, view.end.y])
	for k in _panels().size() - 1:
		_screen._nav_step(1)
		await wait_frames(2)
	assert_eq(int(_screen.selected_slot), _panels().size() - 1, "CONTROL: stepped to the autosave")
	var r: Rect2 = last.get_global_rect()
	assert_true(r.position.y >= view.position.y - 0.5 and r.end.y <= view.end.y + 0.5,
		"the picked autosave must be scrolled into view: slot %s, list %s" % [r, view])
	_screen._nav_step(1)
	await wait_frames(2)
	var first: Control = _panels()[0]
	assert_true(first.get_global_rect().position.y >= view.position.y - 0.5,
		"and wrapping to Slot 1 brings the top back: slot %s, list %s" % [first.get_global_rect(), view])
