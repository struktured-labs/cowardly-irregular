extends GutTest

## No monster frame may be near-invisible while its siblings are solid.
##
## Found 2026-08-22 auditing shipped art. meta_knight's WHOLE-SHEET opaque fraction is
## 49.7% — mid-pack, unremarkable on any per-sheet statistic — while its frame 0, the IDLE
## frame a player looks at for most of a battle, is 0.1% solid: a faint grey smear. Frames
## 0, 3 and 4 carry IDENTICAL ink counts, so one degraded image was written into three
## slots. An average over 8 frames cannot move enough for one dead frame to show.
##
## A sheet is its own control here, so there is no cross-sheet threshold to calibrate —
## which is what defeated three threshold-based detectors on the overworld walk grids.

const MANIFEST := "res://data/sprite_manifest.json"
const GHOST_MAX := 0.05
const HEALTHY_MIN := 0.25

## id -> why. Recorded so NEW breakage reds while these do not block; shrink it, never grow it.
## meta_knight left 2026-11-20: the S4 redraw made every frame solid; the crisp knight is its frame 0.
## masterite_tempo_futuristic and masterite_arbiter_futuristic left 2026-11-21: the S4 redraw replaced their panel frames.
## masterite_curator_medieval left 2026-11-21: the S4 redraw made its flame-wrapped hit frames solid.
## ghost left 2026-12-23: redrawn, and it now falls apart into solid wisps instead of fading. Nothing is excused any more.
const KNOWN := {}

## id -> why its idle has ink on the frame's bottom row. Shrink it, never grow it.
const BOTTOM_EDGE_KNOWN := {
	"the_coordinator": "shoes drawn whole and flush on the bottom row; nothing is cut",
	"the_regulator": "coat hem cut by the frame edge; needs an idle redraw",
	"masterite_arbiter_suburban": "legs cut by the frame edge; needs an idle redraw",
}


func _manifest() -> Dictionary:
	var txt := FileAccess.get_file_as_string(MANIFEST)
	assert_ne(txt, "", "sprite_manifest.json must be readable")
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


## Fully-opaque pixels over all ink, per frame. Empty frames report 0.0.
func _frame_solidity(img: Image, fw: int) -> Array:
	var out: Array = []
	var h := img.get_height()
	var n := int(img.get_width() / fw)
	for f in range(n):
		var ink := 0
		var solid := 0
		for y in range(h):
			for x in range(fw):
				var a := img.get_pixel(f * fw + x, y).a
				if a > 0.04:
					ink += 1
					if a >= 0.98:
						solid += 1
		out.append(0.0 if ink == 0 else float(solid) / float(ink))
	return out


func test_no_ghost_frame_beside_healthy_siblings() -> void:
	var sheets: Dictionary = _manifest().get("monster_sheets", {})
	assert_gt(sheets.size(), 10, "sanity: manifest should carry plenty of monster sheets")
	var scanned: Array = []
	var offenders: Array = []
	var short: Array = []
	var excused: Array = []
	for id in sheets:
		var entry: Dictionary = sheets[id]
		var path: String = str(entry.get("path", ""))
		if not ResourceLoader.exists(path):
			continue
		var tex = load(path)
		if tex == null or not (tex is Texture2D):
			continue
		var img: Image = tex.get_image()
		if img == null:
			continue
		var fw := int(entry.get("frame_width", img.get_height()))
		if fw <= 0 or int(img.get_width() / fw) < 2:
			continue
		scanned.append(id)
		var frames := int(img.get_width() / fw)
		var sol := _frame_solidity(img, fw)
		# a zero-assert helper that aborts returns a SHORT array, and fewer frames read means fewer ghosts found
		if sol.size() != frames:
			short.append("%s: read %d of %d frames" % [id, sol.size(), frames])
		var ghosts: Array = []
		var healthy := false
		for i in range(sol.size()):
			if float(sol[i]) < GHOST_MAX:
				ghosts.append(i)
			elif float(sol[i]) >= HEALTHY_MIN:
				healthy = true
		if healthy and not ghosts.is_empty():
			if KNOWN.has(id):
				excused.append(id)
			else:
				offenders.append("%s: frames %s are near-invisible beside solid siblings" % [id, str(ghosts)])
	# a named member the scan MUST reach — a count would pass on one stray match
	assert_true(scanned.has("wolf"), "scan must reach wolf (8 solid frames) — else it read nothing")
	assert_gt(scanned.size(), 50, "scan must cover the bulk of monster_sheets")
	assert_eq(short, [], "a frame-solidity read came back short — the scan skipped frames: %s" % [short])
	var want := KNOWN.keys()
	want.sort()
	excused.sort()
	# the allowlist is downstream of _frame_solidity, so a wrong-but-plausible read empties it
	assert_eq(excused, want,
		"every KNOWN sheet must STILL be detected as ghosted — a missing one means its art was fixed (drop the entry) or the solidity read is broken (the check above is vacuous)")
	assert_eq(offenders, [], "a frame this faint renders as nothing in battle")


func test_the_solidity_read_sees_a_faint_frame() -> void:
	## CONTROL: with KNOWN empty no shipped sheet proves the detector works, so a made one does.
	var img := Image.create(16, 8, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 8, 8), Color(1, 1, 1, 1))
	img.fill_rect(Rect2i(8, 0, 8, 8), Color(1, 1, 1, 0.3))
	var sol := _frame_solidity(img, 8)
	assert_eq(sol.size(), 2, "both frames are read")
	assert_gte(float(sol[0]), HEALTHY_MIN, "the solid frame is healthy")
	assert_lt(float(sol[1]), GHOST_MAX, "the faint one is caught")


func test_known_ghost_list_has_not_gone_stale() -> void:
	var sheets: Dictionary = _manifest().get("monster_sheets", {})
	var missing: Array = []
	for id in KNOWN:
		if not sheets.has(id):
			missing.append(id)
	assert_eq(missing, [], "KNOWN names a sheet that no longer exists — drop the entry")


func _bottom_row_ink(img: Image, fw: int, f: int) -> int:
	var y := img.get_height() - 1
	var n := 0
	for x in range(fw):
		if img.get_pixel(f * fw + x, y).a > 0.08:
			n += 1
	return n


## cowir-sprites 2026-11-23: masterite_warden_suburban's idle dripped an orange streak through its shadow to the bottom row.
func test_no_idle_frame_runs_off_the_bottom_of_its_frame() -> void:
	var sheets: Dictionary = _manifest().get("monster_sheets", {})
	var scanned: Array = []
	var offenders: Array = []
	var excused: Array = []
	for id in sheets:
		var entry: Dictionary = sheets[id]
		var path: String = str(entry.get("path", ""))
		if not ResourceLoader.exists(path):
			continue
		var tex = load(path)
		if tex == null or not (tex is Texture2D):
			continue
		var img: Image = tex.get_image()
		if img == null:
			continue
		var fw := int(entry.get("frame_width", img.get_height()))
		var idle: Dictionary = entry.get("animations", {}).get("idle", {})
		if fw <= 0 or idle.is_empty():
			continue
		scanned.append(id)
		var touched := false
		for f in range(int(idle["start"]), int(idle["end"]) + 1):
			if (f + 1) * fw <= img.get_width() and _bottom_row_ink(img, fw, f) > 0:
				touched = true
		if touched:
			if BOTTOM_EDGE_KNOWN.has(id):
				excused.append(id)
			else:
				offenders.append(id)
	assert_true(scanned.has("masterite_warden_suburban"), "scan must reach the suburban Warden, the sheet this arm was written for")
	assert_gt(scanned.size(), 50, "scan must cover the bulk of monster_sheets")
	var want := BOTTOM_EDGE_KNOWN.keys()
	want.sort()
	excused.sort()
	assert_eq(excused, want,
		"every BOTTOM_EDGE_KNOWN sheet must STILL touch the bottom row: a missing one was fixed (drop it) or the read is broken")
	assert_eq(offenders, [], "an idle frame runs off the bottom of its frame: %s" % [offenders])


## cowir-sprites 2026-12-25: Lockward, the barbarian, the courtier and the Curator were hit with a cut-off foot floating beside them;
## the cell edge had left the end of the fallen pose in the hit frame. A piece cut flat by a cell edge and loose from the body is that.
func test_no_frame_carries_a_piece_the_cell_edge_cut_off() -> void:
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["monster_sheets"]
	var loose: Array = []
	var frames := 0
	for id in sheets:
		var row: Dictionary = sheets[id]
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(str(row["path"]))) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		var fw := int(row["frame_width"])
		for i in range(int(img.get_width() / float(fw))):
			frames += 1
			var px := _loose_piece(img.get_region(Rect2i(i * fw, 0, fw, img.get_height())))
			if px > 0:
				loose.append("%s frame %d: %d px" % [id, i, px])
	assert_true(frames > 500, "CONTROL: the frames were read (%d)" % frames)
	assert_eq(loose, [], "a cut-off piece floats beside the monster (tools/rejoin_cut_frames.py): %s" % str(loose))


func test_the_loose_piece_check_tells_a_scrap_from_a_wide_body() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(10, 10, 30, 50), Color.WHITE)
	assert_eq(_loose_piece(img), 0, "a whole body has none")
	img.fill_rect(Rect2i(59, 40, 5, 12), Color.WHITE)
	assert_eq(_loose_piece(img), 60, "a flat scrap on the edge is one")
	img.fill_rect(Rect2i(40, 44, 20, 4), Color.WHITE)
	assert_eq(_loose_piece(img), 0, "joined to the body it is a limb")


## Size of a piece with 8 or more rows flat on the left or right cell edge and under a fifth of the frame's pixels; 0 = none.
func _loose_piece(cell: Image) -> int:
	var w := cell.get_width()
	var h := cell.get_height()
	var data := cell.get_data()
	var total := -1
	for x in [0, w - 1]:
		var y := 0
		while y < h:
			var top := y
			while y < h and data[(y * w + x) * 4 + 3] > 40:
				y += 1
			if y - top >= 8:
				if total < 0:
					total = 0
					for o in range(3, data.size(), 4):
						total += int(data[o] > 40)
				var size := _flood(data, w, h, Vector2i(x, top))
				if size * 5 < total:
					return size
			y += 1
	return 0


func _flood(data: PackedByteArray, w: int, h: int, from: Vector2i) -> int:
	var seen := {from: true}
	var todo: Array[Vector2i] = [from]
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q := p + Vector2i(dx, dy)
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or seen.has(q):
					continue
				if data[(q.y * w + q.x) * 4 + 3] > 40:
					seen[q] = true
					todo.append(q)
	return seen.size()
