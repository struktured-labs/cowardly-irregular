extends GutTest

## Every monster and every boss resolves to a DEDICATED theme, never the world fallback.
##
## Carmelo 2026-11-30: "Redo skeleton battle theme fill in missing battle or boss themed".
## Before this lane 50-odd monsters.json rows had no bed of their own: a regular fight with
## them fell through SoundManager's battle_X -> battle_<world> rewrite, and a boss with no
## music_track fell to boss_<world>. Both play SOMETHING, which is why nothing reported it.
##
## This mirrors the selection in BattleScene._start_battle_music (the block that reads
## _declared_music_track) rather than calling it, because the regular arm needs a live
## battle; test_declared_music_track_resolves already pins that the helper returns the
## declared VALUE. What this file adds is COVERAGE: for every row, the key the scene would
## request is a manifest entry with a file on disk, and it is not one of the generic beds.

const MONSTERS := "res://data/monsters.json"
const MANIFEST := "res://data/music_manifest.json"

## The generic beds a fight lands on when it has nothing of its own. Reaching one of these
## is the defect this file exists for.
const GENERIC_BEDS := ["battle", "boss",
	"battle_medieval", "battle_suburban", "battle_steampunk", "battle_industrial", "battle_digital", "battle_abstract",
	"boss_medieval", "boss_suburban", "boss_steampunk", "boss_industrial", "boss_digital", "boss_abstract"]

## Bosses whose theme comes from a hard-coded BattleScene arm instead of a music_track key.
## They ARE dedicated; they are listed so the arm is checked rather than skipped.
const CODE_ARM_BOSSES := {
	"cave_rat_king": "boss_rat_king",
	"chancellor_mordaine": "boss_mordaine",
}

## Masterite ids end in a world word; the futuristic set plays the digital suffix.
const MASTERITE_WORLD := {"medieval": "medieval", "suburban": "suburban", "steampunk": "steampunk",
	"industrial": "industrial", "futuristic": "digital", "abstract": "abstract"}

## Intentional exceptions: id -> why it has no dedicated theme. Keep this EMPTY unless a
## row genuinely should share the world bed; every entry here is silence nobody hears.
const KNOWN_WITHOUT_THEME := {
	## Carmelo 2026-12-01, playing the moonshot build: "I missed the epic battle music the
	## spotlights used to have ... lockward fight feels weaker especially", then "not sure if its
	## that I don't like the replacements or that prev song is just really good". Until the
	## 2026-11-30 themes (c67d9cef5 and four siblings) the five duels played boss_medieval (four are restored; the Mage keeps its own, his call), "The
	## High Seat". The four replacements stay in the manifest as pinned alternates. His ruling, so this
	## is deliberate; test_spotlight_duels_play_the_high_seat pins it.
	"fighter_skeleton_knight": "spotlight duel: boss_medieval (The High Seat), Carmelo 2026-12-01",
	"cleric_survive_target": "spotlight duel: boss_medieval (The High Seat), Carmelo 2026-12-01",
	"rogue_lockward": "spotlight duel: boss_medieval (The High Seat), Carmelo 2026-12-01",
	"bard_hostile_courtier": "spotlight duel: boss_medieval (The High Seat), Carmelo 2026-12-01",
}


func _json(path: String) -> Dictionary:
	var raw: String = FileAccess.get_file_as_string(path)
	assert_gt(raw.length(), 1000, "SCOPE control: %s read back %d chars" % [path, raw.length()])
	return JSON.parse_string(raw) as Dictionary


func _is_boss(rec: Dictionary) -> bool:
	## The three spawn paths set is_miniboss (what _check_for_boss reads) for exactly these flags.
	return bool(rec.get("boss", false)) or bool(rec.get("miniboss", false))


## The key BattleScene would request for a fight led by this monster.
func _requested_key(mid: String, rec: Dictionary) -> String:
	var declared: String = str(rec.get("music_track", ""))
	if _is_boss(rec):
		if declared != "":
			return declared
		if bool(rec.get("masterite", false)) and str(rec.get("masterite_type", "")) != "":
			var world: String = mid.get_slice("_", mid.get_slice_count("_") - 1)
			return "boss_%s_%s" % [rec["masterite_type"], MASTERITE_WORLD.get(world, world)]
		if CODE_ARM_BOSSES.has(mid):
			return str(CODE_ARM_BOSSES[mid])
		return "boss"
	return declared if declared != "" else "battle_" + mid


func test_every_monster_and_boss_resolves_to_its_own_theme() -> void:
	var mdoc: Dictionary = _json(MONSTERS)
	var monsters: Dictionary = mdoc.get("monsters", mdoc)
	var tracks: Dictionary = _json(MANIFEST).get("tracks", {})
	assert_gt(monsters.size(), 100, "SCOPE control: parsed %d monsters" % monsters.size())
	assert_gt(tracks.size(), 150, "SCOPE control: parsed %d manifest tracks" % tracks.size())

	var bosses: int = 0
	var missing: Array[String] = []
	var generic: Array[String] = []
	var no_file: Array[String] = []
	for key in monsters.keys():
		var mid: String = str(key)
		var rec: Variant = monsters[mid]
		if not (rec is Dictionary) or mid.begins_with("_"):
			continue
		if _is_boss(rec):
			bosses += 1
		if KNOWN_WITHOUT_THEME.has(mid):
			continue
		var want: String = _requested_key(mid, rec)
		if GENERIC_BEDS.has(want):
			generic.append("%s -> %s" % [mid, want])
			continue
		if not tracks.has(want):
			missing.append("%s -> %s (no manifest entry: SoundManager rewrites it to the world bed)" % [mid, want])
			continue
		var file: String = str((tracks[want] as Dictionary).get("file", ""))
		if file == "" or not FileAccess.file_exists("res://" + file):
			no_file.append("%s -> %s (%s)" % [mid, want, file])

	assert_gt(bosses, 40, "SCOPE control: only %d rows read as bosses — the boss predicate is not matching the data" % bosses)
	assert_eq(generic.size(), 0,
		"monsters/bosses that fall to a GENERIC world bed (%d): %s" % [generic.size(), generic])
	assert_eq(missing.size(), 0,
		"monsters/bosses whose theme key has no manifest entry (%d): %s" % [missing.size(), missing])
	assert_eq(no_file.size(), 0,
		"themes whose audio file is missing (%d): %s" % [no_file.size(), no_file])


func test_the_predicate_controls() -> void:
	## Controls: a known boss reads as one, a known regular does not, and the generic
	## fallback is what an undeclared boss would request — so a green above is not vacuous.
	var mdoc: Dictionary = _json(MONSTERS)
	var monsters: Dictionary = mdoc.get("monsters", mdoc)
	assert_true(_is_boss(monsters["fire_dragon"]), "CONTROL: fire_dragon must read as a boss")
	assert_false(_is_boss(monsters["slime"]), "CONTROL: slime must read as a regular fight")
	assert_eq(_requested_key("zz_probe", {"boss": true}), "boss",
		"CONTROL: an undeclared boss must request the generic boss bed, which the main arm rejects")
	assert_eq(_requested_key("zz_probe", {}), "battle_zz_probe",
		"CONTROL: an undeclared regular must request battle_<id>")
	assert_eq(_requested_key("masterite_tempo_futuristic", {"boss": true, "masterite": true, "masterite_type": "tempo"}),
		"boss_tempo_digital", "CONTROL: the futuristic Masterites play the digital suffix")


func test_every_new_theme_loops_in_both_places() -> void:
	## A theme added by this lane must loop in the manifest AND its .import sidecar: a newly
	## imported OGG defaults to loop=false, and any path that loads the stream directly would
	## get a boss theme that stops mid-fight (the 2026-08-27 seven-for-seven defect).
	var tracks: Dictionary = _json(MANIFEST).get("tracks", {})
	var checked: int = 0
	var bad: Array[String] = []
	for key in tracks.keys():
		var e: Dictionary = tracks[key]
		if str(e.get("generated_at", "")) != "2026-11-30":
			continue
		checked += 1
		var imp: String = FileAccess.get_file_as_string("res://" + str(e.get("file", "")) + ".import")
		if not bool(e.get("loop", false)) or imp.find("loop=true") < 0:
			bad.append(str(key))
	assert_gt(checked, 0, "SCOPE control: no 2026-11-30 themes found — this arm measured nothing")
	assert_eq(bad.size(), 0, "new themes that do not loop in manifest AND .import: %s" % [bad])
