extends GutTest

## Four of the five spotlight duels play boss_medieval ("The High Seat"), not their own 2026-11-30 themes.
## The Mage's duel is the exception on purpose and keeps its own theme.
##
## Carmelo 2026-12-01, playing the moonshot build: "I think I missed the epic battle music the
## spotlights used to have tbh. lockward fight feels weaker especially", then: "not sure if its
## that I don't like the replacements or that prev song is just really good".
##
## History: a spotlight duel's enemy is flagged boss, so BattleScene played the generic "boss" bed,
## which SoundManager resolves to boss_<world> = boss_medieval in W1 (every duel scene also names
## "music": "boss_medieval"). Commits 2a365a9a9, becd2f1d1, c67d9cef5, 6cfe404ac and ea9daf60d
## (2026-11-30, "fill in missing battle or boss themed") gave each duel monster a monsters.json
## music_track of its own boss_spotlight_* theme, replacing it.
##
## Carmelo 2026-12-01, 10:55-10:56 PM ET: "for now leave the [mage] hero spotlight song, that one is a
## banger". The Mage (job id `mage`; black_mage is only its legacy save alias in job_aliases.json, so
## there is exactly one mage hero and one mage duel) keeps boss_spotlight_mage_prismatic_construct,
## "Kaleidoscope, Turning", exactly as on main. test_the_mage_duel_keeps_its_own_theme pins that.
##
## The replacements are NOT deleted: they stay in the manifest, pinned, as alternates
## (alternate_for = boss_medieval), reachable in the Jukebox. Flipping a row back is one data edit.

const MONSTERS := "res://data/monsters.json"
const MANIFEST := "res://data/music_manifest.json"
const HIGH_SEAT := "boss_medieval"

## duel monster id -> its 2026-11-30 replacement, kept as the alternate.
const DUELS := {
	"fighter_skeleton_knight": "boss_spotlight_fighter_skeleton_knight",
	"cleric_survive_target": "boss_spotlight_cleric_survive_target",
	"rogue_lockward": "boss_spotlight_rogue_lockward",
	"bard_hostile_courtier": "boss_spotlight_bard_hostile_courtier",
}

## The Mage's duel: NOT restored. Its own theme stays the live one.
const MAGE_DUEL := "mage_prismatic_construct"
const MAGE_THEME := "boss_spotlight_mage_prismatic_construct"


func _json(path: String, min_chars: int = 1000) -> Dictionary:
	var raw: String = FileAccess.get_file_as_string(path)
	assert_gt(raw.length(), min_chars, "SCOPE control: %s read back %d chars" % [path, raw.length()])
	return JSON.parse_string(raw) as Dictionary


func _monsters() -> Dictionary:
	var d: Dictionary = _json(MONSTERS)
	return d.get("monsters", d)


func test_every_spotlight_duel_declares_the_high_seat() -> void:
	var monsters: Dictionary = _monsters()
	var wrong: Array[String] = []
	for mid in DUELS.keys():
		assert_true(monsters.has(mid), "CONTROL: %s must exist in monsters.json" % mid)
		var got: String = str((monsters.get(mid, {}) as Dictionary).get("music_track", ""))
		if got != HIGH_SEAT:
			wrong.append("%s -> '%s'" % [mid, got])
	assert_eq(wrong, [] as Array[String],
		"spotlight duels not on %s: %s — Carmelo 2026-12-01 restored it ('lockward fight feels weaker')" % [HIGH_SEAT, wrong])


func test_lockward_plays_the_high_seat() -> void:
	## The one he named. Spelled out so a table edit above cannot quietly drop it.
	var rec: Dictionary = _monsters().get("rogue_lockward", {})
	assert_eq(str(rec.get("music_track", "")), HIGH_SEAT, "The Lockward plays boss_medieval")
	assert_true(bool(rec.get("boss", false)), "CONTROL: the Lockward is a boss row, so the declared track is what BattleScene's boss arm reads")


func test_the_high_seat_is_a_real_looping_bed_on_every_build() -> void:
	var e: Dictionary = (_json(MANIFEST).get("tracks", {}) as Dictionary).get(HIGH_SEAT, {})
	assert_false(e.is_empty(), "boss_medieval must be a manifest entry")
	assert_true(FileAccess.file_exists("res://" + str(e.get("file", ""))), "boss_medieval's file must exist")
	assert_true(bool(e.get("loop", false)), "boss_medieval loops")
	## BattleScene._declared_music_track drops a desktop_only theme on web and falls to the world bed.
	## The High Seat is the shipped W1 bed, so it must not be desktop_only or web would lose the pin.
	assert_false(bool(e.get("desktop_only", false)), "boss_medieval is in the web build too, so the duels sound the same there")


func test_each_replacement_is_kept_as_a_pinned_alternate() -> void:
	var tracks: Dictionary = _json(MANIFEST).get("tracks", {})
	var bad: Array[String] = []
	for mid in DUELS.keys():
		var tid: String = str(DUELS[mid])
		var e: Variant = tracks.get(tid, null)
		if not (e is Dictionary):
			bad.append("%s: manifest entry gone" % tid)
			continue
		var d: Dictionary = e
		if not FileAccess.file_exists("res://" + str(d.get("file", ""))):
			bad.append("%s: file missing" % tid)
		if not bool(d.get("pinned", false)):
			bad.append("%s: not pinned (a regeneration would overwrite it)" % tid)
		if str(d.get("alternate_for", "")) != HIGH_SEAT:
			bad.append("%s: alternate_for != %s" % [tid, HIGH_SEAT])
		if not (d.get("used_by", []) as Array).is_empty():
			bad.append("%s: used_by still names a monster, but nothing plays it" % tid)
	assert_eq(bad, [] as Array[String], "alternates not kept: %s" % [bad])


func test_the_duel_scenes_name_the_same_bed() -> void:
	## The cutscene step's "music" key agreed with boss_medieval all along; a drift between it and
	## the monster row is how the replacement went unnoticed.
	var dir := DirAccess.open("res://data/cutscenes")
	assert_not_null(dir, "CONTROL: data/cutscenes opens")
	var checked: int = 0
	var bad: Array[String] = []
	dir.list_dir_begin()
	var n: String = dir.get_next()
	while n != "":
		if n.begins_with("world1_spotlight_") and n.ends_with(".json"):
			var txt: String = FileAccess.get_file_as_string("res://data/cutscenes/" + n)
			for line in txt.split("\n"):
				if "\"music\":" in line:
					checked += 1
					if not ("\"%s\"" % HIGH_SEAT) in line:
						bad.append("%s: %s" % [n, str(line).strip_edges()])
		n = dir.get_next()
	dir.list_dir_end()
	assert_gt(checked, 4, "SCOPE control: only %d duel music keys found" % checked)
	assert_eq(bad, [] as Array[String], "duel scenes whose music is not %s: %s" % [HIGH_SEAT, bad])


func test_the_mage_duel_keeps_its_own_theme() -> void:
	## Carmelo: "leave the mage hero spotlight song, that one is a banger". The restore must not touch it.
	var rec: Dictionary = _monsters().get(MAGE_DUEL, {})
	assert_eq(str(rec.get("music_track", "")), MAGE_THEME, "the Mage duel keeps Kaleidoscope, Turning")
	var e: Dictionary = (_json(MANIFEST).get("tracks", {}) as Dictionary).get(MAGE_THEME, {})
	assert_false(e.is_empty(), "the Mage theme stays in the manifest")
	assert_true(FileAccess.file_exists("res://" + str(e.get("file", ""))), "the Mage theme's file stays")
	assert_true(bool(e.get("pinned", false)), "the Mage theme stays pinned")
	assert_eq(e.get("used_by", []), [MAGE_DUEL], "the Mage theme is still used by its duel")
	assert_false(e.has("alternate_for"), "the Mage theme is the live track, not an alternate")


func test_the_mage_is_one_hero_so_the_exemption_has_no_second_candidate() -> void:
	## black_mage is only the legacy alias of the mage job, and the Mage has the only mage spotlight scene.
	var aliases: Dictionary = _json("res://data/job_aliases.json", 40)
	assert_eq(str(aliases.get("black_mage", "")), "mage", "black_mage is an alias of mage, not a second hero")
	var txt: String = FileAccess.get_file_as_string("res://data/cutscenes/world1_spotlight_mage_ch3.json")
	assert_true(txt.contains(MAGE_DUEL), "CONTROL: the mage spotlight scene fights " + MAGE_DUEL)
