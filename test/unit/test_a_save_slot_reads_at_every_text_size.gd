extends GutTest

## The save slots laid their header out on fixed rows: slot name at (12,4), story at (80,4), location at (80,20),
## play time at y 4 and date at y 22, party at y 44. The pixel face steps in whole multiples, so from 125% a 12 px
## line is 24 tall. Measured on main (.859), every filled slot at 125%: the story line ran 8 px into the location,
## the play time 6 px into the date, and "Quick Save" (104 px wide) 36 px into the story; at 200% "Slot N" too.
## Now each line starts below the one above it, the story starts clear of the slot's name, the party row starts
## under the header and the slot grows by that much, and the list scrolls once the slots no longer fit, keeping the
## picked slot on screen. At 100% nothing moves.

const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]
const LABELS: Array = ["80%", "100%", "125%", "150%", "200%"]


## Filled slots through SaveScreen's own read, never a file (a write would land on his real save under a real profile).
class FixtureSaveScreen extends "res://src/ui/SaveScreen.gd":
	func _save_info_for(_slot: int) -> Dictionary:
		return {
			"chapter": 9, "chapter_title": "The Throne", "location_name": "Overworld",
			"play_time_formatted": "05:42:24", "save_date": "2026-09-07T20:32:11", "world": 1, "world_name": "Medieval",
			"party_summary": [{"hp": 2433, "job": "Fighter", "job_id": "fighter", "level": 10, "max_hp": 2433, "name": "Fighter"}],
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
	await wait_frames(3)


func _panels() -> Array:
	return (_screen._slot_panels as Array).filter(func(p): return is_instance_valid(p))


func _font_px(l: Label) -> int:
	var fs: int = l.get_theme_font_size("font_size")
	return 12 if fs <= 0 else fs


## The box a label's text occupies in its panel: its clip box where it clips, the text's own width where it does not;
## one line tall.
func _box(l: Label) -> Rect2:
	var w: float = l.size.x
	if not l.clip_text:
		w = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_px(l)).x
	return Rect2(l.position, Vector2(w, l.get_minimum_size().y))


func _header_labels(panel: Control) -> Array:
	return panel.get_children().filter(func(c): return c is Label and (c as Label).text != "")


func test_control_the_header_lines_grow_from_125() -> void:
	## The premise: if a 12 px line did not get taller, nothing could stack.
	await _build_at(1.0)
	var small: float = (_header_labels(_panels()[0])[0] as Label).get_minimum_size().y
	await _build_at(1.25)
	var big: float = (_header_labels(_panels()[0])[0] as Label).get_minimum_size().y
	assert_gt(big, small, "CONTROL: the slot's first line is taller at 125%% (%.0f) than at 100%% (%.0f)" % [big, small])


func test_no_two_header_lines_overlap_at_any_size() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		var pairs := 0
		for p in _panels():
			var ls: Array = _header_labels(p)
			assert_gte(ls.size(), 5, "CONTROL: a filled slot has name, story, location, time and date at %s" % LABELS[i])
			for a in ls.size():
				for b in range(a + 1, ls.size()):
					pairs += 1
					var ra := _box(ls[a])
					var rb := _box(ls[b])
					assert_false(ra.intersects(rb),
						"Text Size %s: '%s' %s and '%s' %s overlap" % [LABELS[i], ls[a].text, ra, ls[b].text, rb])
		assert_gt(pairs, 0, "CONTROL: pairs were compared at %s" % LABELS[i])


func test_the_party_row_starts_under_the_header_and_inside_the_slot() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		for p in _panels():
			var panel := p as Control
			var bottom := 0.0
			for l in _header_labels(panel):
				bottom = maxf(bottom, _box(l).end.y)
			var members: Array = panel.get_children().filter(func(c): return c is Control and not (c is Label) and not (c is ColorRect) and not (c is Button))
			assert_gt(members.size(), 0, "CONTROL: the slot shows its party at %s" % LABELS[i])
			for m in members:
				assert_gte((m as Control).position.y, bottom,
					"Text Size %s: the party row at y %.0f starts inside the header, which ends at %.0f" % [LABELS[i], m.position.y, bottom])
				assert_lte((m as Control).position.y + 52.0, panel.size.y,
					"Text Size %s: the party row runs out of its %.0f-tall slot" % [LABELS[i], panel.size.y])


func test_a_section_caption_sits_clear_of_the_slots() -> void:
	for i in PRESETS.size():
		await _build_at(PRESETS[i])
		var list: Control = _screen.get_node("SlotScroll/SlotList")
		var captions: Array = list.get_children().filter(func(c): return c is Label)
		assert_eq(captions.size(), 2, "CONTROL: Quick Save and Autosave captions at %s" % LABELS[i])
		for c in captions:
			var rc := Rect2((c as Label).position, (c as Label).get_minimum_size())
			for p in _panels():
				var rp := Rect2((p as Control).position, (p as Control).size)
				assert_false(rc.intersects(rp),
					"Text Size %s: the '%s' caption %s runs into a slot %s" % [LABELS[i], c.text, rc, rp])


func test_at_100_percent_nothing_moves() -> void:
	await _build_at(1.0)
	var ps: Array = _panels()
	assert_eq(ps.size(), 5, "CONTROL: three slots, quick save and autosave")
	var want_y: Array = [60.0, 168.0, 276.0, 404.0, 532.0]
	for k in ps.size():
		var r: Rect2 = (ps[k] as Control).get_global_rect()
		assert_eq(r.position, Vector2(32, want_y[k]), "slot %d stays where it was at 100%%" % k)
		assert_eq(r.size, Vector2(1216, 96), "slot %d keeps its size at 100%%" % k)
	var at: Dictionary = {}
	for l in _header_labels(ps[0]):
		at[l.text] = l.position
	assert_eq(at.get("Slot 1"), Vector2(12, 4), "the slot name stays put")
	assert_eq(at.get("Overworld"), Vector2(80, 20), "the location stays put")
	assert_eq(at.get("05:42:24"), Vector2(1216 - 90, 4), "the play time stays put")
	var bar: ScrollBar = (_screen.get_node("SlotScroll") as ScrollContainer).get_v_scroll_bar()
	assert_false(bar.visible, "everything fits at 100%, so no scrollbar")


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
