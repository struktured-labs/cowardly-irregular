extends GutTest

## 2026-07-03: the web pck crept to 226 MB and itch.io's 200 MB
## HTML5-embed limit broke the deployed page (user report). Two causes
## live here as pins:
## 1. Sprite-pipeline intermediates regenerate on disk and gitignore
##    does NOT stop the exporter — the exclude filter is the only wall.
## 2. W4-W6 music (75 MB of deep-endgame audio, graceful procedural
##    fallback when missing) is web-excluded; desktop keeps it all.
## The deploy pipeline additionally hard-fails at PCK_LIMIT in tools/deploy_web.sh.

## ⚠️ cutscene_w6* was here until 2026-09-11 and was REMOVED DELIBERATELY.
## Its nine beds ship now: world6_ending stopped its music, requested
## cutscene_w6_epilogue, and got silence for the rest of the campaign's
## closer on web. +7.02 MiB at the shipped 48k tier, 6.3 MiB inside the warn
## band (cowir-deploy, measured on the real pack), and reversible to the byte
## by putting the glob back. cowir-main ruled 2026-09-11.
##
## Anything still listed here must stay out. Removing an entry is a budget
## decision with a measurement behind it, not a cleanup.
## ⚠️ SCOPE, added 2026-09-11: these classes govern the WEB_STAGE=0 DIRECT export
## only. The published path (make_web_stage.sh, WEB_STAGE=1, the default) swaps in
## a 48 kbps tier and drops every music exclusion, shipping 161 of 161 masters. So
## the *.png and doc classes below are load-bearing for both paths, and the music
## ones are load-bearing for the fallback alone. Do not read a music entry here as
## a statement about what a player hears.
const REQUIRED_WEB_EXCLUDES := [
	"*.pre_normalize.png",
	"*.pre_palette.png",
	"assets/audio/music/*futuristic*",
	"assets/audio/music/cutscene_w4*",
	"assets/audio/music/cutscene_w5*",
]


func _web_exclude_filter() -> String:
	var cfg: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	var web: int = cfg.find("platform=\"Web\"")
	assert_gt(web, -1, "Web preset must exist")
	## Line-scoped, not a char window: at 1283 chars the filter overran the old substr(web, 600), find("\n") returned -1, and the read truncated mid-list — reporting still-present classes as LOST.
	## Bounded by the PRESET, not by a char count and not unbounded. It was
	## substr(web, 600) — too short, and the filter line outgrew it. Unbounded
	## replaced that with a worse failure: with no exclude_filter in the Web
	## preset, find() returns the NEXT preset's line instead of -1, so the guard
	## would vouch for Android's exclusions while reporting on Web.
	var tail: String = cfg.substr(web)
	var nxt: int = tail.find("platform=", 1)
	var seg: String = tail.substr(0, nxt) if nxt > -1 else tail
	var f: int = seg.find("exclude_filter=")
	assert_gt(f, -1)
	return seg.substr(f, seg.find("\n", f) - f)


func test_web_preset_excludes_all_size_offenders() -> void:
	var filter := _web_exclude_filter()
	for pat in REQUIRED_WEB_EXCLUDES:
		assert_true(filter.contains(pat),
			"web exclude_filter lost '%s' — that class re-bloats the pck past itch's 200 MB embed limit" % pat)


func test_w1_w3_music_is_not_excluded() -> void:
	## Only the music patterns: a picture may have "medieval" in its name (battle_world1_medieval.png, which nothing loads).
	var filter := ", ".join(Array(_web_exclude_filter().split(",")).filter(func(p): return str(p).contains("assets/audio/")))
	assert_gt(filter.length(), 100, "CONTROL: the music patterns were found")
	for pat in ["medieval", "suburban", "steampunk"]:
		assert_false(filter.contains(pat),
			"reachable-world (W1-W3) music must ship — '%s' found in the web exclude filter" % pat)

## The three W4-W6 world classes used to be pinned as the bare globs
## `*industrial*` / `*digital*` / `*abstract*` in REQUIRED_WEB_EXCLUDES above.
## That pinned the FORM of the exclusion, so un-excluding one file meant
## deleting the guard. This asks the question the guard exists for instead:
## does every W4-W6 world bed still stay out of the pack?
const WEB_RESCUED := ["credits_industrial.ogg", "credits_digital.ogg", "credits_abstract.ogg"]


func test_w4_w6_world_music_stays_out_of_the_pack_except_the_credits_beds() -> void:
	var filter := _web_exclude_filter()
	var globs: PackedStringArray = filter.split('"')[1].split(",")
	var dir := DirAccess.open("res://assets/audio/music")
	assert_not_null(dir, "SCOPE control: the music directory did not open")
	var leaked: Array[String] = []
	var rescued: Array[String] = []
	var walked: int = 0
	for f in dir.get_files():
		var name: String = str(f)
		if not name.ends_with(".ogg"):
			continue
		if not (name.contains("industrial") or name.contains("digital") or name.contains("abstract")):
			continue
		walked += 1
		var path: String = "assets/audio/music/" + name
		var hit: bool = false
		for g in globs:
			if path.match(str(g).strip_edges()):
				hit = true
				break
		if hit:
			continue
		if WEB_RESCUED.has(name):
			rescued.append(name)
		else:
			leaked.append(name)
	assert_gt(walked, 30, "SCOPE control: only %d W4-W6 world beds walked — the name test stopped selecting" % walked)
	assert_eq(leaked.size(), 0,
		"%d W4-W6 world bed(s) now ship on web that did not before: %s — a replacement glob is missing a content prefix, and the pck grows by bytes nobody asked for" % [leaked.size(), leaked])
	assert_eq(rescued.size(), WEB_RESCUED.size(),
		"the credits beds this preset deliberately ships are not all shipping (%d of %d): %s — world6_ending's roll_credits step names credits_abstract and the campaign ending would roll in silence" % [rescued.size(), WEB_RESCUED.size(), rescued])

## The tier projection must answer the constraint that BINDS, and today that is the browser
## cache line rather than the itch limit. A pck at 163.81 MiB is inside 189 and outside 160:
## reporting only the itch limit says FITS about the wrong question, and a player re-downloads
## the whole thing every visit (cowir-deploy, 2026-09-12).
func test_the_tier_projection_reports_the_cache_line_not_just_the_itch_limit() -> void:
	var sh: String = FileAccess.get_file_as_string("res://tools/make_web_audio.sh")
	assert_gt(sh.length(), 2000, "SCOPE control: make_web_audio.sh read back %d chars" % sh.length())
	assert_gt(sh.find("CACHE_LIMIT_MIB=160"), 0,
		"make_web_audio.sh no longer carries the 160 MiB browser cache line. FIX: restore CACHE_LIMIT_MIB and the second projection line — without it a run at any bitrate reports FITS against the 189 MiB itch limit while the pck is still re-downloaded on every visit")
	assert_gt(sh.find("browser cache line"), 0,
		"the projection no longer PRINTS the cache-line verdict. FIX: keep the second print in the projection block; the constant alone is not a report")

	## ⛔ And it must not derive the non-music payload from master bytes minus the WEB
	## preset's exclude_filter. The published path is WEB_STAGE=1, which DROPS every music
	## exclusion, and the pck holds TIER bytes — two errors that partly cancelled and left
	## every projection 1.82 MiB optimistic (measured 2026-09-12).
	assert_eq(sh.find("in_pck = sum(os.path.getsize(f) for f in (allm - ex))"), -1,
		"the projection is deriving music-in-pck from masters minus the fallback exclusion list again. FIX: derive it from the shipped TIER (make_web_stage.sh's default bitrate) and skip the projection if that tier is not on disk, rather than mixing master bytes with a tier-sized pck")
	## Pin the PROPERTY, not the variable name. Pinning `shipped_tier` by name went RED on
	## cfe941e24's correct rename to `ref_tier` and would go GREEN on a master-bytes sum reusing it.
	assert_gt(sh.find("glob.glob(\"tmp/web_audio/music_%dk/*.ogg\""), 0,
		"the projection no longer globs a TIER directory for music-in-pck. FIX: derive it from tmp/web_audio/music_<kbps>/, never from masters — the pck holds tier bytes, so a master-byte term is the wrong quantity regardless of which bitrate it names")
	var sum_re: RegEx = RegEx.create_from_string("in_pck = sum\\(os\\.path\\.getsize\\(f\\) for f in ([a-z_]+)\\)")
	var m: RegExMatch = sum_re.search(sh)
	assert_true(m != null,
		"could not find the `in_pck = sum(os.path.getsize(f) for f in <name>)` line at all — if the projection's arithmetic moved, this arm must move with it rather than pass silently")
	if m != null:
		## Whatever the term is called, it must be BOUND from the tier glob.
		assert_gt(sh.find("%s = glob.glob(\"tmp/web_audio/music_" % m.get_string(1)), 0,
			"music-in-pck is summed over `%s`, which is not bound from a tier glob — that is the master-bytes term the comment block above rejects, wearing a different name" % m.get_string(1))
