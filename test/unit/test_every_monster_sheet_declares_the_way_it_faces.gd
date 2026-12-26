extends GutTest

## struktured 2026-12-01: "specter facing wrong way in battle and ive seen other monsters too. WHY DOES THIS KEEP HAPPENING".
##
## WHY IT KEPT HAPPENING. The party stands at screen right, so every monster must FACE RIGHT. The engine flips a sheet drawn
## facing left; until today whether it did was decided by (a) a hand-reviewed list in ONE test that only ever named the sheets
## someone had already caught, and (b) a frame-size guess for everything else. A new or redrawn sheet arrives outside both, and
## the image model draws "the same direction as the reference" however it likes, so a wrong-way monster was a LEGAL sprite and
## nothing failed (cave_rat_king 07-25, mordaine 07-26, 75 job sheets 08-08, dragons 09-06, eleven monsters 10-12, brass_golem and
## pipe_phantom 11-19, and on 12-01 sixteen more sheets plus the attack frames of four).
##
## THE GUARD. Every monster sheet must DECLARE `drawn_facing` (left / right / front) and carry `facing_reviewed`, the sha256 of the
## PNG it was judged on. A new sheet has neither, so it reds. A regen or redraw changes the bytes, so it reds. The only way
## green again is tools/monster_facing_audit.py contact / declare, which means somebody looked at the pixels AS THE BATTLE FLIPS THEM.
## (No pixel measure of "which way does this creature face" is reliable -- head-mass lean overlapped completely on 24 sheets --
## so the instrument is a declaration pinned to a look, not an inference.)

const Loader := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const MANIFEST := "res://data/sprite_manifest.json"
const FACINGS := ["left", "right", "front"]
const CLAUDE := "res://CLAUDE.md"
## The generation prompts that draw monsters must NAME a direction, or the model picks one per sheet.
const PROMPT_FILES := [
	"res://tools/regen_s4_motion_frames.py",
	"res://tools/pipeline/prompts.py",
	"res://tools/regen_monster_artist_style.py",
]


## Parsed once per file: re-parsing the manifest per loop pass grew godot by GBs over a full run (.892 gate).
var _sheets_cache: Variant = null


func _sheets() -> Dictionary:
	if _sheets_cache == null:
		_sheets_cache = _sheets_uncached()
	return _sheets_cache


func _sheets_uncached() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	assert_true(parsed is Dictionary, "sprite_manifest.json must parse")
	return (parsed as Dictionary).get("monster_sheets", {}) if parsed is Dictionary else {}


func _png_sha(entry: Dictionary) -> String:
	return FileAccess.get_sha256(str(entry.get("path", "")))


func test_every_monster_sheet_declares_the_way_it_faces() -> void:
	var sheets := _sheets()
	assert_gt(sheets.size(), 100, "ANTI-VACUITY: only %d monster sheets -- wrong corpus" % sheets.size())
	var undeclared: Array = []
	var seen := {}
	for id in sheets:
		var f := str((sheets[id] as Dictionary).get("drawn_facing", ""))
		if not FACINGS.has(f):
			undeclared.append(id)
		else:
			seen[f] = int(seen.get(f, 0)) + 1
	assert_eq(undeclared, [],
		"these monster sheets do not declare drawn_facing (left|right|front). A sheet that has not been LOOKED at as the battle "
		+ "renders it is how a monster ends up facing away from the party. Render it with `python3 tools/monster_facing_audit.py "
		+ "contact <id>`, look, then `declare <id> left|right|front`: %s" % [undeclared])
	for f in FACINGS:
		assert_gt(int(seen.get(f, 0)), 0, "ANTI-VACUITY: no sheet declares '%s' -- the corpus or the field changed" % f)


func test_a_facing_declared_on_art_that_has_since_changed_must_be_looked_at_again() -> void:
	var stale: Array = []
	for id in _sheets():
		var e: Dictionary = _sheets()[id]
		if str(e.get("facing_reviewed", "")) != _png_sha(e):
			stale.append(id)
	assert_eq(stale, [],
		"these sheets' PNG bytes differ from the ones whose facing was reviewed (or were never reviewed). A regen/redraw is "
		+ "exactly when facing flips, including inside the attack strip. Run `python3 tools/monster_facing_audit.py contact <id>`, "
		+ "LOOK that idle AND attack face right as the battle flips them, `mirror` any frame that does not, then `declare`. "
		+ "Never re-pin blind: %s" % [stale])


func test_an_animation_cut_from_its_own_sheet_was_looked_at_too() -> void:
	## An animation may name its own "path" (goblin hit/dead live in goblin_reactions.png so AI frames stay out of Leo's
	## file). The row's facing_reviewed pins only the row's PNG, so each such animation pins ITS file's bytes as well.
	var stale: Array = []
	var own := 0
	for id in _sheets():
		var e: Dictionary = _sheets()[id]
		for anim in e.get("animations", {}):
			var a: Dictionary = e["animations"][anim]
			if str(a.get("path", "")) == "":
				continue
			own += 1
			if str(a.get("facing_reviewed", "")) != FileAccess.get_sha256(str(a["path"])):
				stale.append("%s/%s" % [id, anim])
	assert_gt(own, 0, "ANTI-VACUITY: no animation is cut from its own sheet -- the goblin reactions moved or the field was renamed")
	assert_eq(stale, [],
		"these animations come from their own PNG and its bytes differ from the ones whose facing was reviewed. Look at them "
		+ "as the battle flips them (the row's drawn_facing applies), then pin the sha256 in the animation's facing_reviewed: %s" % [stale])


func test_the_battle_flips_exactly_the_sheets_drawn_facing_left() -> void:
	## The battle's own question, both ways round for the frame-size fallback, so neither a 128px nor a 256px guess can
	## decide a sheet that has declared. flip_h, where still present, must say the same thing (one truth, two spellings).
	var sheets := _sheets()
	var wrong: Array = []
	var flipped := 0
	for id in sheets:
		var e: Dictionary = sheets[id]
		var want: bool = str(e.get("drawn_facing", "")) == "left"
		for guess in [true, false]:
			if Loader.monster_faces_party(str(id), guess) != want:
				wrong.append("%s: drawn_facing=%s but the battle flips=%s when the size guess is %s" % [id, e.get("drawn_facing"), Loader.monster_faces_party(str(id), guess), guess])
		if e.has("flip_h") and bool(e["flip_h"]) != want:
			wrong.append("%s: flip_h=%s disagrees with drawn_facing=%s" % [id, e["flip_h"], e.get("drawn_facing")])
		if want:
			flipped += 1
	assert_eq(wrong, [], "a monster would render facing away from the party: %s" % [wrong])
	assert_gt(flipped, 20, "ANTI-VACUITY: only %d sheets are flipped -- the declarations were lost" % flipped)


func test_every_enemy_in_the_roster_has_a_declared_sheet() -> void:
	var monsters: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	assert_true(monsters is Dictionary, "monsters.json must parse")
	var sheets := _sheets()
	var missing: Array = []
	for id in (monsters as Dictionary):
		if not sheets.has(id):
			missing.append(id)
	assert_eq(missing, [], "enemies with no monster sheet, so no declared facing: %s" % [missing])
	## Every body a boss swaps to mid-fight (phase_faces) is worn through the same facing question.
	var faces: Array = []
	var face_count := 0
	for id in (monsters as Dictionary):
		var entry: Variant = (monsters as Dictionary)[id]
		if entry is Dictionary and (entry as Dictionary).get("phase_faces") is Array:
			for face in (entry as Dictionary)["phase_faces"]:
				if face is Dictionary and str((face as Dictionary).get("sheet_id", "")) != "":
					face_count += 1
					if not sheets.has(str((face as Dictionary)["sheet_id"])):
						faces.append("%s -> %s" % [id, (face as Dictionary)["sheet_id"]])
	assert_gt(face_count, 3, "ANTI-VACUITY: only %d phase faces seen -- the monsters.json shape changed" % face_count)
	assert_eq(faces, [], "phase faces whose sheet has no manifest row, so no declared facing: %s" % [faces])


func test_two_ids_that_wear_one_png_agree_on_which_way_it_faces() -> void:
	var by_path := {}
	for id in _sheets():
		var e: Dictionary = _sheets()[id]
		var p := str(e.get("path", ""))
		by_path[p] = (by_path.get(p, []) as Array) + [id]
	var shared := 0
	var disagree: Array = []
	for p in by_path:
		var ids: Array = by_path[p]
		if ids.size() < 2:
			continue
		shared += 1
		var first := str(_sheets()[ids[0]].get("drawn_facing", ""))
		for id in ids:
			if str(_sheets()[id].get("drawn_facing", "")) != first:
				disagree.append("%s: %s" % [p, ids])
				break
	assert_gt(shared, 3, "ANTI-VACUITY: only %d shared sheets (fire_dragon/enraged, mordaine/calibrant, ...) -- corpus changed" % shared)
	assert_eq(disagree, [], "one picture declared two ways: %s" % [disagree])


func test_a_world_costume_is_flipped_by_the_sheet_it_wears_not_by_the_monster_that_spawned_it() -> void:
	## A slime spawns as "slime" and wears slime_suburban. Facing is a property of the SHEET WORN.
	var frames := Loader.load_monster_sprite_frames("slime_suburban", "slime")
	assert_not_null(frames, "CONTROL: the suburban slime costume loads")
	assert_eq(Loader.worn_sheet_id(frames, "slime"), "slime_suburban", "the worn sheet is what facing is asked of")
	var plain := Loader.load_monster_sprite_frames("slime")
	assert_eq(Loader.worn_sheet_id(plain, "slime"), "slime", "the plain sheet names itself")
	assert_eq(Loader.worn_sheet_id(null, "wolf"), "wolf", "no frames falls back to the spawning id")
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	assert_eq(src.count("monster_faces_party(HybridSpriteLoader.worn_sheet_id("), 2,
		"both battle flip sites (start and summon) must ask about the worn sheet")


func test_a_baked_mirror_names_frames_that_exist() -> void:
	var baked := 0
	for id in _sheets():
		var e: Dictionary = _sheets()[id]
		if not e.has("facing_baked_frames"):
			continue
		baked += 1
		var fw := maxi(1, int(e.get("frame_width", 256)))
		var tex := load(str(e["path"])) as Texture2D
		var count := (tex.get_width() / fw) * maxi(1, tex.get_height() / maxi(1, int(e.get("frame_height", 256))))
		for i in e["facing_baked_frames"]:
			assert_lt(int(i), count, "%s: baked frame %d is past the end of its sheet" % [id, int(i)])
	assert_gt(baked, 0, "ANTI-VACUITY: no sheet records a baked mirror -- the specter/dragons fix was lost")


func test_the_generation_prompts_name_the_direction_monsters_face() -> void:
	for path in PROMPT_FILES:
		var src := FileAccess.get_file_as_string(path)
		assert_ne(src, "", "%s must be readable" % path)
		assert_true(src.contains("FACING RIGHT"),
			"%s draws monsters but never says FACING RIGHT (the party is on the right); left to itself the model picks a side per sheet" % path)


func test_the_convention_is_written_where_lane_bots_read_it() -> void:
	var doc := FileAccess.get_file_as_string(CLAUDE)
	assert_true(doc.contains("drawn_facing") and doc.contains("monster_facing_audit"),
		"CLAUDE.md must tell lane bots about drawn_facing and tools/monster_facing_audit.py")


## struktured's Rat King raised his mace at the party and struck the other way (2026-12-24), and six more with him: one word covered a
## whole sheet. Now every frame battle can play has its letter, as it looks on screen: r toward the party, f front, l away.
static func _letter_problems(id: String, e: Dictionary) -> Array:
	var out: Array = []
	var said: Dictionary = e.get("frame_facing", {})
	var anims: Dictionary = e.get("animations", {})
	for a in anims:
		var rng: Dictionary = anims[a]
		var n: int = int(rng.get("end", rng.get("start", 0))) - int(rng.get("start", 0)) + 1
		var w: String = str(said.get(a, ""))
		if w.length() != n or not w.lstrip("rfl").is_empty():
			out.append("%s/%s: '%s' is not one of r, f, l for each of its %d frames" % [id, a, w, n])
		elif w.contains("l") and not a in ["hit", "dead"]:
			out.append("%s/%s: frame %d looks AWAY from the party" % [id, a, w.find("l") + 1])
		elif w.contains("l") and str((e.get("faces_away_because", {}) as Dictionary).get(a, "")).strip_edges().is_empty():
			out.append("%s/%s: looks away and gives no reason" % [id, a])
	return out


func test_every_frame_says_which_way_it_looks_and_no_blow_looks_away() -> void:
	var bad: Array = []
	var letters := 0
	for id in _sheets():
		bad.append_array(_letter_problems(id, _sheets()[id]))
		for w in (_sheets()[id].get("frame_facing", {}) as Dictionary).values():
			letters += str(w).length()
	assert_gt(letters, 900, "ANTI-VACUITY: only %d frames have a letter" % letters)
	assert_eq(bad, [], "look at `python3 tools/monster_facing_audit.py contact <id>`, then declare it with one letter per frame: %s" % [bad])


func test_the_letters_catch_a_blow_that_looks_away() -> void:
	var e: Dictionary = (_sheets()["cave_rat_king"] as Dictionary).duplicate(true)
	assert_eq(_letter_problems("rat", e), [], "CONTROL: the Rat King as he ships is fine")
	e["frame_facing"]["attack"] = "rl"
	assert_eq(_letter_problems("rat", e), ["rat/attack: frame 2 looks AWAY from the party"], "his second attack frame, the blow, is named")
	e["frame_facing"]["attack"] = "r"
	assert_eq(_letter_problems("rat", e).size(), 1, "a frame without a letter is refused")
	e["frame_facing"]["attack"] = "rr"
	e["frame_facing"]["dead"] = "rl"
	assert_eq(_letter_problems("rat", e).size(), 1, "a body may fall away only with a reason")
	e["faces_away_because"] = {"dead": "he drops backwards"}
	assert_eq(_letter_problems("rat", e), [], "and with one it may")
