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
