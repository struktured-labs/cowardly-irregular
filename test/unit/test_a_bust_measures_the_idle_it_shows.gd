extends GutTest

## A cutscene bust cut from a monster sheet takes its box from figure_rect, which measured FRAME 0, and then offsets
## that box into the frame the idle animation starts on (CutsceneDialogue._create_bust_from_monster_sheet). Those were
## the same frame until idle ranges moved off frame 0: a8eac3de6 moved five, and .785 moved seventeen whose frame 0 is
## an empty void oval. A bust of any of them would be framed around the oval and cut out of the creature beside it.
## Latent on 2026-11-07 (every such monster that speaks wears a drawn portrait), so it is fixed at the measure rather
## than at each speaker: figure_rect reads the frame a monster sheet's idle actually shows.

const RATIO := 0.55
## A second face of a shared PNG (fire_dragon_enraged: the idle heated, plus a 1-px rim) may differ from the measured figure by this many px a side.
const SECOND_FACE_SLACK := 4


func _sheets() -> Dictionary:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))
	return manifest["monster_sheets"]


func _idle_start(entry: Dictionary) -> int:
	return int(((entry.get("animations", {}) as Dictionary).get("idle", {}) as Dictionary).get("start", 0))


func _used_rect_of(path: String, index: int) -> Rect2i:
	var img: Image = (load(path) as Texture2D).get_image()
	var h := img.get_height()
	return img.get_region(Rect2i(index * h, 0, h, h)).get_used_rect()


func test_a_monster_whose_idle_moved_is_measured_on_its_idle() -> void:
	var sheets := _sheets()
	var wrong: Array = []
	var first_owner := {}
	var second_faces := 0
	for id in sheets:
		var e: Dictionary = sheets[id]
		var start := _idle_start(e)
		if not first_owner.has(str(e["path"])):
			first_owner[str(e["path"])] = id
		if start == 0 or not ResourceLoader.exists(str(e["path"])):
			continue
		## figure_rect is keyed by PATH, so a PNG two ids share is measured on its FIRST owner's idle; a second face must hold nearly the same figure there.
		if first_owner[str(e["path"])] != id:
			second_faces += 1
			var shown := _used_rect_of(str(e["path"]), start)
			var measured := HybridSpriteLoader.figure_rect(str(e["path"]))
			if maxi(absi(shown.position.x - measured.position.x), absi(shown.position.y - measured.position.y)) > SECOND_FACE_SLACK \
					or maxi(absi(shown.size.x - measured.size.x), absi(shown.size.y - measured.size.y)) > SECOND_FACE_SLACK:
				wrong.append("%s: a second face of %s, but its idle frame %d holds %s against the measured %s (give it its own PNG)" % [id, first_owner[str(e["path"])], start, shown, measured])
			continue
		var want := _used_rect_of(str(e["path"]), start)
		var got := HybridSpriteLoader.figure_rect(str(e["path"]))
		if got != want:
			wrong.append("%s: measured %s, its idle frame %d holds %s" % [id, got, start, want])
	assert_gt(second_faces, 0, "CONTROL: a second face of a shared PNG with its own idle was judged (%d)" % second_faces)
	assert_eq(wrong, [], "a bust is measured on a frame the monster never idles on: %s" % [wrong])


func test_an_idle_moved_off_frame_0_moves_the_measure() -> void:
	## CONTROL for the arm above: the ghost's redraw (2026-12-23) left no sheet idling off frame 0, so one is moved here and put back.
	var path := str(_sheets()["cursed_armor"]["path"])
	HybridSpriteLoader._load_manifest()
	var idle: Dictionary = HybridSpriteLoader._monster_manifest["cursed_armor"]["animations"]["idle"]
	var was: Variant = idle["start"]
	idle["start"] = 13
	HybridSpriteLoader._figure_rect_cache.erase(path)
	var got := HybridSpriteLoader.figure_rect(path)
	idle["start"] = was
	HybridSpriteLoader._figure_rect_cache.erase(path)
	assert_ne(_used_rect_of(path, 13), _used_rect_of(path, 0), "CONTROL: the fallen armor fills another box than the standing one")
	assert_eq(got, _used_rect_of(path, 13), "the bust is measured on the frame the idle starts on")
	assert_eq(HybridSpriteLoader.figure_rect(path), _used_rect_of(path, 0), "and the sheet is put back")


func test_a_monster_idling_on_frame_0_and_a_job_sheet_are_unchanged() -> void:
	var fire: Dictionary = _sheets()["fire_dragon"]
	assert_eq(_idle_start(fire), 0, "CONTROL: fire_dragon idles from frame 0")
	assert_eq(HybridSpriteLoader.figure_rect(str(fire["path"])), _used_rect_of(str(fire["path"]), 0),
		"a monster idling on frame 0 is measured there")
	var job := HybridSpriteLoader.job_asset_path("fighter", "idle", "")
	assert_true(ResourceLoader.exists(job), "CONTROL: the fighter's idle sheet exists")
	assert_eq(HybridSpriteLoader.figure_rect(job), _used_rect_of(job, 0), "a job sheet is measured on frame 0, as before")
