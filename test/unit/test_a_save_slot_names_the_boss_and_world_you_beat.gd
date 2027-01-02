extends GutTest
## The save slot's chapter title said "Warden of Industrial Falls" (the W4 boss is the Warden of the Assembly Line), "Suburban Sprawl Falls" and "The Network Falls" (an area, not World 5).

## A world-complete title may name the world by its lore name or its theme; these epithets are kept on purpose.
const EPITHETS := ["The Factory"]
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]


func _monsters() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	return d.get("monsters", d) if d is Dictionary else {}


func _lore_names() -> Dictionary:
	var ids := {"medieval": 1, "suburban": 2, "steampunk": 3, "industrial": 4, "digital": 5, "abstract": 6}
	var out := {}
	for p in (JSON.parse_string(FileAccess.get_file_as_string("res://data/lore.json")) as Dictionary)["world_phases"]:
		if ids.has(str(p.get("id", ""))):
			out[ids[str(p["id"])]] = str(p["name"])
	return out


func test_a_named_boss_title_uses_the_bosss_own_name() -> void:
	var mons := _monsters()
	var re := RegEx.create_from_string("^cutscene_flag_(warden|arbiter|tempo|curator)_(\\w+)_defeated$")
	var judged := 0
	for e in ChapterTitles.CHAPTERS:
		var m := re.search(str(e["flag"]))
		var title := str(e["title"])
		if m == null or not title.begins_with(m.get_string(1).capitalize() + " of "):
			continue
		var boss: Dictionary = mons.get("masterite_%s_%s" % [m.get_string(1), m.get_string(2)], {})
		assert_false(boss.is_empty(), "%s names a masterite that monsters.json has" % e["flag"])
		assert_eq(title, str(boss.get("name", "")) + " Falls", "%s's save-slot title" % e["flag"])
		judged += 1
	assert_gte(judged, 2, "CONTROL: the W2 and W4 Warden titles were both judged")


func test_a_world_complete_title_names_its_own_world() -> void:
	var lore := _lore_names()
	var judged := 0
	for e in ChapterTitles.CHAPTERS:
		var flag := str(e["flag"])
		var title := str(e["title"])
		if not (flag.begins_with("cutscene_flag_world") and flag.ends_with("_complete") and flag.count("_") == 3 and title.ends_with(" Falls")):
			continue
		var w := int(e["world"])
		var stem := title.trim_suffix(" Falls")
		var ok: Array = [str(lore.get(w, "")), ChapterTitles.world_name(w)] + EPITHETS
		assert_true(stem in ok, "World %d's completion title '%s' names it as one of %s" % [w, title, ok])
		judged += 1
	assert_gte(judged, 4, "CONTROL: worlds 2-5 completion titles were judged")


class FixtureSaveScreen extends "res://src/ui/SaveScreen.gd":
	var info := {}
	func _save_info_for(_slot: int) -> Dictionary:
		return info


## The producer's cap: whichever CHAPTERS entry makes the longest "W# World · Ch.N Title" line.
func _longest_story() -> Dictionary:
	var best := {}
	var best_len := -1
	for e in ChapterTitles.CHAPTERS:
		var w := int(e["world"])
		var line := "W%d %s  ·  Ch.%d  %s" % [w, ChapterTitles.world_name(w), int(e["chapter"]), str(e["title"])]
		if line.length() > best_len:
			best_len = line.length()
			best = {"chapter": int(e["chapter"]), "chapter_title": str(e["title"]), "world": w, "world_name": ChapterTitles.world_name(w)}
	return best


func _drawn_right(l: Label) -> float:
	if l.clip_text:
		return l.position.x + l.size.x
	var fs: int = l.get_theme_font_size("font_size")
	return l.position.x + l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func test_the_longest_chapter_title_fits_its_slot_at_every_size() -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	var saved: float = float(gs.text_size_scale)
	var info := _longest_story()
	info.merge({"location_name": "The Efficiency District", "play_time_formatted": "105:42:24", "save_date": "2026-12-27T20:32:11",
		"party_summary": [{"hp": 2433, "job": "Fighter", "job_id": "fighter", "level": 10, "max_hp": 2433, "name": "Fighter"}]})
	for s in PRESETS:
		gs.text_size_scale = s
		var scr := FixtureSaveScreen.new()
		scr.info = info
		scr.set_anchors_preset(Control.PRESET_TOP_LEFT)
		scr.size = Vector2(1280, 720)
		add_child_autofree(scr)
		await wait_frames(3)
		var seen := 0
		for p in scr._slot_panels:
			var labels: Array = (p as Control).find_children("*", "Label", true, false)
			var story: Label = null
			for l in labels:
				if (l as Label).text.ends_with(info["chapter_title"]):
					story = l
			if story == null:
				continue
			seen += 1
			assert_lte(_drawn_right(story), (p as Control).size.x - 4.0, "at %s the story line ends inside its panel" % s)
			for l in labels:
				var o := l as Label
				if o == story or o.text == "" or absf(o.position.y - story.position.y) > 1.0 or o.position.x <= story.position.x:
					continue
				assert_lte(_drawn_right(story), o.position.x, "at %s '%s' runs into '%s'" % [s, story.text, o.text])
		assert_gt(seen, 0, "CONTROL: at %s a slot shows '%s'" % [s, info["chapter_title"]])
		scr.queue_free()
	gs.text_size_scale = saved
