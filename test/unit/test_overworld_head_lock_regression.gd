extends GutTest

## Regression test for the inter-frame upper-body swivel bug.
##
## Bug history (2026-05-02):
##   Players reported the fighter's face "swivels back and forth like he's
##   looking left and right per step" when walking south (row 0 / DOWN).
##   Initial fix applied a 45% head-lock — heads pixel-identical across the
##   walk cycle, only legs animated. Same-day playtest revealed the chest
##   and shoulders were still drifting ("the body kinda swivels a bit too
##   in an unnatural fashion"). Threshold raised to 65% upper-body lock,
##   matching classic SNES JRPG sprite convention (head + torso + arms
##   locked, only legs alternate).
##
## What we assert:
##   For each row, the upper 65% of the chibi (head + neck + torso + arms)
##   must be pixel-identical across all 4 frames. We detect the chibi's
##   vertical bbox per row from frame 0's alpha channel and compare the
##   upper-body region across frames 1/2/3.
##
## Mirror property is checked separately by test_overworld_facing_regression.gd.

const FRAME_SIZE := 32
const HEAD_FRAC := 0.65
const STARTER_JOBS := ["fighter", "cleric", "rogue", "mage"]

## Advanced/meta job overworld sheets. Added 2026-07-30 — they were on disk and
## the gate never looked at them. All ten measure 0 diffs, so this is coverage,
## not a fix. Joined to the corpus by test_head_lock_coverage_derived.
const OTHER_JOBS := [
    "bard", "guardian", "ninja", "summoner", "speculator",
    "scriptweaver", "time_mage", "necromancer", "bossbinder", "skiptrotter",
]
const NPC_ARCHETYPES := [
    "old_man", "old_woman", "young_man", "young_woman", "child",
    "guard", "merchant", "scholar",
    "innkeeper", "blacksmith", "priestess", "noble", "noblewoman",
    "king", "queen", "soldier", "farmer", "fisherman", "monk", "traveler",
    "dr_temporal",
    # Added 2026-07-30, measured 0 diffs. Named story NPCs were absent entirely.
    "chancellor_mordaine",
    # Added 2026-08-06 with the sheets. Tutorial Fairy Pip and Ghost Barkeep Claude
    # were rendering as generic humans; these are their archetype sheets.
    "fairy", "ghost",
    # Added 2026-07-30 after the exemption-expiry test proved they pass the
    # gate's own metric: bram/elder_theron/marta/phil/scholar_milo measure 0
    # diffs under _frame_bbox_y. My 32-diff reading used a different anchor.
    "bram", "elder_theron", "marta", "phil", "scholar_milo",
	# Added 2026-09-11 with the per-world variant relanding. The coverage test caught that
	# 76 sheets existed that this gate never measured — every _<world> variant plus four base
	# archetypes. Listing them MEASURES them; any that fail the head lock are real findings.
	"blacksmith_digital", "blacksmith_industrial", "blacksmith_steampunk", "blacksmith_suburban", "child_abstract",
	"child_digital", "child_industrial", "child_suburban", "curator", "elder",
	"fairy_abstract", "fairy_digital", "fairy_industrial", "fairy_steampunk", "fairy_suburban",
	"farmer_abstract", "farmer_digital", "farmer_industrial", "farmer_suburban", "fisherman_abstract",
	"fisherman_suburban", "ghost_abstract", "ghost_digital", "ghost_industrial", "ghost_steampunk",
	"ghost_suburban", "guard_digital", "guard_industrial", "guard_suburban", "innkeeper_abstract",
	"innkeeper_suburban", "king_abstract", "king_digital", "king_industrial", "king_steampunk",
	"king_suburban", "merchant_abstract", "merchant_digital", "merchant_industrial", "monk_abstract",
	"monk_industrial", "monk_steampunk", "noble_industrial", "noble_steampunk", "noblewoman_suburban",
	"old_man_abstract", "old_man_digital", "old_man_steampunk", "old_man_suburban", "old_woman_abstract",
	"old_woman_digital", "old_woman_steampunk", "old_woman_suburban", "priestess_digital", "priestess_suburban",
	"queen_digital", "queen_suburban", "scholar_abstract", "scholar_digital", "scholar_industrial",
	"scholar_steampunk", "soldier_abstract", "soldier_steampunk", "soldier_suburban", "tempo",
	"traveler_steampunk", "traveler_suburban", "warden", "young_man_abstract", "young_man_digital",
	"young_man_steampunk", "young_man_suburban", "young_woman_abstract", "young_woman_digital", "young_woman_steampunk",
	"young_woman_suburban",
	# plus the 2026-09-11 regenerated variants (same drop, second pass).
	"blacksmith_abstract", "child_steampunk", "farmer_steampunk", "fisherman_digital", "fisherman_industrial",
	"fisherman_steampunk", "guard_abstract", "guard_steampunk", "innkeeper_digital", "innkeeper_industrial",
	"innkeeper_steampunk", "merchant_steampunk", "merchant_suburban", "monk_digital", "monk_suburban",
	"noble_abstract", "noble_digital", "noble_suburban", "noblewoman_abstract", "noblewoman_digital",
	"noblewoman_industrial", "noblewoman_steampunk", "old_man_industrial", "old_woman_industrial", "priestess_abstract",
	"priestess_industrial", "priestess_steampunk", "queen_abstract", "queen_industrial", "queen_steampunk",
	"scholar_suburban", "soldier_digital", "soldier_industrial", "traveler_abstract", "traveler_digital",
	"traveler_industrial", "young_man_industrial", "young_woman_industrial",
	# the two base archetypes the variant tool cannot make (2026-09-11).
	"arbiter", "mysterious",
	# Shop keepers who draw their own sheet (2026-10-30); a 48px frame, derived from the sheet like the rest.
	"keeper_willow", "keeper_mortimer",
	# The Race Condition's doubled sheets (2026-11-30): young_man drawn twice per cell, so both heads must hold.
	"race_condition", "race_condition_digital",
]


func _load_image(path: String) -> Image:
    if not ResourceLoader.exists(path):
        return null
    var tex = load(path) as Texture2D
    if tex == null:
        return null
    return tex.get_image()


func _frame_bbox_y(img: Image, row_idx: int, col_idx: int, fs: int = FRAME_SIZE) -> Vector2i:
    # Returns Vector2i(y_top, y_bot) for the frame's opaque bbox.
    # If frame is empty, returns Vector2i(-1, -1).
    var y_top := -1
    var y_bot := -1
    var ox := col_idx * fs
    var oy := row_idx * fs
    for y in range(fs):
        var any_opaque := false
        for x in range(fs):
            if img.get_pixel(ox + x, oy + y).a > 0.05:
                any_opaque = true
                break
        if any_opaque:
            if y_top < 0:
                y_top = y
            y_bot = y
    return Vector2i(y_top, y_bot)


func _head_pixels_match_shifted(img: Image, row_idx: int, col_a: int, col_b: int, y_top: int, y_lock_end: int, dy: int, fs: int = FRAME_SIZE, dx: int = 0) -> int:
    # Like _head_pixels_match but frame B is sampled dy pixels lower —
    # a UNIFORM 1px stride bob (2026-07-11 robed-walker fix) is deliberate
    # whole-sprite rhythm, not garble; garbled heads match NO shift.
    var diffs := 0
    var oy := row_idx * fs
    var oxa := col_a * fs
    var oxb := col_b * fs
    for y in range(y_top, y_lock_end):
        var yb := y + dy
        if yb < 0 or yb >= fs:
            continue
        for x in range(fs):
            var xb := x + dx
            if xb < 0 or xb >= fs:
                continue
            var pa := img.get_pixel(oxa + x, oy + y)
            var pb := img.get_pixel(oxb + xb, oy + yb)
            if abs(pa.a - pb.a) > 0.02:
                diffs += 1
                continue
            if pa.a < 0.05 and pb.a < 0.05:
                continue
            var d: float = abs(pa.r - pb.r) + abs(pa.g - pb.g) + abs(pa.b - pb.b)
            if d > 0.02:
                diffs += 1
    return diffs


func _head_pixels_match(img: Image, row_idx: int, col_a: int, col_b: int, y_top: int, y_lock_end: int, fs: int = FRAME_SIZE) -> int:
    # Counts mismatched pixels in the head region between two frames.
    # Compares alpha + only-opaque RGB (Godot's fix_alpha_border setting bleeds
    # RGB into transparent pixels, so RGB on alpha=0 isn't reliable).
    var diffs := 0
    var oy := row_idx * fs
    var oxa := col_a * fs
    var oxb := col_b * fs
    for y in range(y_top, y_lock_end):
        for x in range(fs):
            var pa := img.get_pixel(oxa + x, oy + y)
            var pb := img.get_pixel(oxb + x, oy + y)
            if abs(pa.a - pb.a) > 0.02:
                diffs += 1
                continue
            if pa.a < 0.05 and pb.a < 0.05:
                continue
            var d: float = abs(pa.r - pb.r) + abs(pa.g - pb.g) + abs(pa.b - pb.b)
            if d > 0.02:
                diffs += 1
    return diffs


## Returns "" when the sheet was MEASURED, else why it was not. It returned void and bare-returned
## on every skip, so a listed sheet that vanished, changed size, or lost its reference column was
## silently not checked. Measured 2026-09-11: with assets/sprites/npcs deleted entirely this file
## reported EC 0 -- 145 listed archetypes, zero measured, success. Only a sibling file redded, and
## only because it walks DISK rather than the list.
## RIGGED sheets: whole-body motion is AUTHORED, so only the HEAD is locked, and it may move as a
## rigid 1px translation in x and y. struktured 2026-11-29 on the knight: "proportions and lack of
## body movement when walking are the main issues" -- the 65% lock froze everything above the hips,
## which is exactly the "only the legs move" he rejected. The swivel this gate exists for (a head
## REDRAWN per frame) still fails here: a redrawn head matches no translation. A sheet joins this
## table only when a tool moves its parts rigidly (tools/rework_knight_field_walk.py for fighter).
const RIGGED_HEAD_FRAC := {
	"job:fighter": 0.30,
}

func _assert_head_locked(path: String, label: String) -> String:
    # FileAccess FIRST: load() resolves a retained .ctex for a PNG that has been DELETED, so the
    # null arm below never fires in a tree that has ever imported. Measured 2026-09-11 -- removing
    # monk/overworld.png and re-importing left this gate green until this line existed.
    if not FileAccess.file_exists(path):
        return "%s: no file at %s" % [label, path]
    var img = _load_image(path)
    if img == null:
        return "%s: %s exists but does not load as an image" % [label, path]
    # A sheet is a 4x4 grid of square cells: 32px for the generated placeholders, 48px for the 2026-10-16 redraws.
    if img.get_width() != img.get_height() or img.get_width() % 4 != 0:
        return "%s: %dx%d, not the square 4x4 grid this gate can measure" % [label, img.get_width(), img.get_height()]
    var fs := img.get_width() / 4
    var rows_measured := 0
    for row in range(4):
        var bbox := _frame_bbox_y(img, row, 0, fs)
        if bbox.x < 0:
            continue  # row 0 frame is empty -- skip
        rows_measured += 1
        var frac: float = float(RIGGED_HEAD_FRAC.get(label, HEAD_FRAC))
        var rigged := RIGGED_HEAD_FRAC.has(label)
        var head_h := maxi(1, int(float(bbox.y - bbox.x + 1) * frac))
        var y_lock_end := mini(fs, bbox.x + head_h)
        for col in [1, 2, 3]:
            var diffs := _head_pixels_match(img, row, 0, col, bbox.x, y_lock_end, fs)
            for dy in [-1, 1]:
                diffs = mini(diffs, _head_pixels_match_shifted(img, row, 0, col, bbox.x, y_lock_end, dy, fs))
            if rigged:
                for dx in [-1, 1]:
                    for dy in [-1, 0, 1]:
                        diffs = mini(diffs, _head_pixels_match_shifted(img, row, 0, col, bbox.x, y_lock_end, dy, fs, dx))
            assert_lt(diffs, 4,
                "%s row %d frame %d: head region (y=%d..%d) should be pixel-identical to frame 0. Got %d diffs (expected <4)." %
                [label, row, col, bbox.x, y_lock_end, diffs])
    if rows_measured == 0:
        return "%s: every row-0 reference frame is empty -- nothing to lock the walk cycle against" % label
    return ""


## COUNT WHAT RAN, NOT WHAT FAILED. Every listed name must be MEASURED, not merely visited: the
## per-sheet assertions live inside a loop, so a list whose sheets are all unreadable runs zero of
## them and reports success. Collected and asserted ONCE outside the loop, so a list that drains
## cannot retire the guard either.
func _sweep(names: Array, template: String, kind: String) -> void:
    assert_gt(names.size(), 0, "CONTROL: the %s list is empty -- this gate would pass by doing nothing" % kind)
    var unmeasured: Array = []
    for n in names:
        var why := _assert_head_locked(template % n, kind + ":" + n)
        if why != "":
            unmeasured.append(why)
    assert_eq(unmeasured, [],
        "%d of %d %s sheets were NOT measured by this gate -- a skipped sheet is indistinguishable from a passing one: %s" % [
            unmeasured.size(), names.size(), kind, str(unmeasured)])


func test_starter_jobs_head_locked() -> void:
    _sweep(STARTER_JOBS, "res://assets/sprites/jobs/%s/overworld.png", "job")


func test_other_jobs_head_locked() -> void:
    _sweep(OTHER_JOBS, "res://assets/sprites/jobs/%s/overworld.png", "job")


func test_npc_archetypes_head_locked() -> void:
    _sweep(NPC_ARCHETYPES, "res://assets/sprites/npcs/%s/overworld.png", "npc")


## PER-WORLD VARIANTS WERE OUTSIDE EVERY HEAD-LOCK CORPUS. The sweeps above walk
## jobs/<job>/overworld.png -- the BASE -- so all 30 overworld_<suffix>.png sheets went ungated.
## They are head-locked in fact (all 25 shipped starter variants measure 0), but by the GENERATOR,
## not by anything that would notice a later edit breaking it. Measured 2026-09-11: rescaling the
## five new ninja variants took them to 156-206 diffs and every gate in this file stayed green.
##
## Derived from disk rather than listed, so a new variant joins the sweep when it lands rather than
## when someone remembers to name it.
const VARIANT_SUFFIXES := ["suburban", "steampunk", "industrial", "digital", "abstract"]


func test_per_world_job_variants_head_locked() -> void:
    var dir := DirAccess.open("res://assets/sprites/jobs")
    assert_not_null(dir, "jobs dir must open")
    if dir == null:
        return
    var found: Array = []
    var unmeasured: Array = []
    for job in dir.get_directories():
        for suffix in VARIANT_SUFFIXES:
            var path: String = "res://assets/sprites/jobs/%s/overworld_%s.png" % [job, suffix]
            if not FileAccess.file_exists(path):
                continue
            found.append("%s/%s" % [job, suffix])
            var why := _assert_head_locked(path, "job:%s_%s" % [job, suffix])
            if why != "":
                unmeasured.append(why)
    assert_gt(found.size(), 20,
        "CONTROL: only %d per-world job variants found (30 at time of writing) -- the walk is broken and any clean result is free" % found.size())
    assert_eq(unmeasured, [],
        "per-world job variants this gate could not measure: %s" % str(unmeasured))
