extends GutTest

## A track in the manifest that nothing asks for is money spent on silence.
##
## 165 authored beds; 10 of them are reached by no path in the game. Finding that
## needed a reachability MODEL, because a literal-only scan reports 51 orphans
## and 43 of those are false: the runtime composes most ids rather than naming
## them. `boss_arbiter_digital` appears nowhere in the repo and is played every
## time you fight that masterite, via BattleScene's "boss_%s_%s".
##
## 🔑 SO EACH COMPOSED FAMILY CITES THE EXPRESSION THAT BUILDS IT, AND THIS TEST
## ASSERTS THE EXPRESSION IS STILL THERE. A hardcoded list of "these are fine"
## would rot the moment a composition site was deleted — the ids would still be
## excused and would now be genuinely unreachable. Citing the source makes the
## excuse expire with the code that earned it.
##
## ⚠️ THE VOCABULARY TRAP IS WHY THE MODEL CANNOT BE GUESSED FROM THE WORLD LIST.
## CLAUDE.md names six worlds, and "digital" is not among them — but
## SoundManager._get_current_world_suffix maps the futuristic world's areas to the suffix "digital",
## so `*_digital` is the live family and `*_futuristic` would be the dead one.
## Checked: zero futuristic-keyed tracks exist, so the corpus is already named
## for the runtime rather than for the design doc. Do not "fix" that.

const MANIFEST := "res://data/music_manifest.json"

## Each entry: id prefix -> the source file and exact expression that composes it.
## If the expression is gone, the family is no longer composed and its members
## must be re-justified rather than silently excused.
const COMPOSED_FAMILIES := {
	"boss_": ["res://src/audio/SoundManager.gd", "\"boss_\" + _current_world_suffix"],
	"danger_": ["res://src/audio/SoundManager.gd", "\"danger_\" + _current_world_suffix"],
	"battle_": ["res://src/audio/SoundManager.gd", "\"battle_\" + _current_world_suffix"],
	"victory_": ["res://src/audio/SoundManager.gd", "\"victory_\" + _current_world_suffix"],
	"village_": ["res://src/audio/SoundManager.gd", "\"village_\" + location_id"],
	"dungeon_": ["res://src/audio/SoundManager.gd", "\"dungeon_\" + world_id"],
}
const MASTERITE_EXPR := ["res://src/battle/BattleScene.gd", "\"boss_%s_%s\" % [masterite_type, world_suffix]"]
const JOB_SPECIAL_EXPR := ["res://src/battle/BattleScene.gd", "\"job_%s_special\" % job_id"]

## The 10, each with WHY it has no consumer and what would retire it.
## This is not permission to stay: the test fails if the set grows OR shrinks.
## ⛔ WHAT "UNREACHED" MEANS HERE, stated because I reported it wrongly for a day.
##
## The Jukebox is a UNIVERSAL consumer and this guard cannot see it. JukeboxMenu
## builds its rows from music_manifest.json at runtime (`TRACKS =
## _load_manifest_tracks()`), so it names no bed as a literal and a source scan
## finds nothing — while a player can select any of the 165 rows and hear it.
## Measured 2026-09-11: all seven ambient_* beds are live Jukebox rows, and
## playing one loads assets/audio/music/ambient_cave.ogg, the music-manifest file.
##
## That is WHY the exclusion is right, not an argument against it: counting the
## Jukebox would make every bed reached by construction and this arm vacuous.
## So the question this file asks is "does anything in PLAY reach it" — and the
## answer for these ten is no.
##
## What it does NOT mean is "never played". I told struktured these were never
## played, every hour, for a session. A player who opens Settings -> Jukebox can
## play all seven right now, and deleting them costs seven rows of a shipped
## menu. That is a different decision from deleting dead weight, and he has been
## choosing between the wrong two options because of how I described this list.
const MANIFEST_PATH_IN_JUKEBOX := "res://data/music_manifest.json"


const KNOWN_UNREACHED := {
	## THREE LEFT THIS LIST ON 2026-09-16 and the four below are what remains of the seven.
	## ambient_cave, ambient_forest and ambient_village were unreachable because play_ambient read
	## the SFX manifest only, so each resolved to a 30-40 KB sting instead of the 145-214s bed of
	## the same name. struktured ruled they should play; play_ambient now prefers the music store
	## and BaseVillage gained the ambient layer that BaseInterior always had.
	##
	## These four are a DIFFERENT problem and the ruling did not cover them: nothing calls
	## play_ambient with them at all. There is no W4-W6 ambient zone to attach them to, so wiring
	## is authoring work rather than a one-line store preference.
	"ambient_digital": "no consumer in PLAY; reachable in the Jukebox — @struktured to delete (costs a Jukebox row) or give W4-W6 an ambient zone",
	"ambient_industrial": "same decision",
	"ambient_ocean": "same decision",
	"ambient_steampunk": "same decision",
	"suno_market_morning": "was ambient_village until 2026-10-30: a Suno SONG (pitch clarity 7.68) layered under every W1 village bed; struktured dropped the layer and kept the track — Jukebox row, possible non-layered cue",
	"suno_whispering_canopy": "was ambient_forest until 2026-10-30: same finding (7.69) under the forest/swamp overworld bed; Jukebox row only",
	"suno_dripping_stone": "was ambient_cave until 2026-10-30: same finding (7.49, though its prompt said 'No melody') under the ice zone; Jukebox row only",
	"cutscene_alt_breaker_speed": "briefed in tools/music_prompts.json shared_tracks (\"Whoever Moves First\"); its scene is the alt_the_breaker novella, which has no cutscene JSON",
	"cutscene_alt_witness_lament": "briefed (\"For the Guardian Who Did Not Choose the Gate\"); same novella, no scene authored",
	"cutscene_w5_deprecated_goblin": "briefed (\"The Loop Completed\"); no W5 scene cues it",
	## Carmelo 2026-12-01 restored boss_medieval (The High Seat) to four of the five spotlight duels (the Mage keeps its own). These are the 2026-11-30 replacements, kept pinned as alternates (manifest alternate_for); Jukebox rows only until he picks.
	"boss_spotlight_fighter_skeleton_knight": "alternate for the Skeleton Knight duel; monsters.json music_track names boss_medieval; Jukebox row only",
	"boss_spotlight_cleric_survive_target": "same decision",
	"boss_spotlight_rogue_lockward": "same decision",
	"boss_spotlight_bard_hostile_courtier": "same decision",
	"theme_snary": "Prince Snary character theme (Carmelo, 2026-12-02 redo); registered unwired by lane/music-snary-theme. cowir-story wires the cutscene/flag cue — DELETE THIS ENTRY in that same commit",
}


func _manifest_ids() -> Array[String]:
	var raw: String = FileAccess.get_file_as_string(MANIFEST)
	assert_gt(raw.length(), 1000, "SCOPE control: manifest read back %d chars" % raw.length())
	var tracks: Dictionary = (JSON.parse_string(raw) as Dictionary).get("tracks", {})
	var out: Array[String] = []
	for k in tracks.keys():
		if tracks[k] is Dictionary:
			out.append(str(k))
	out.sort()
	## ⛔ THE FILTER MUST DROP NOTHING, or the bucket partition below cannot see what it dropped.
	## A non-Dictionary entry is LEGAL — JukeboxMenu falls back to _titlecase(id) for one — so a
	## bare-string track would leave this corpus and sit outside BOTH the bucket sum and its own
	## total, which move together. That is the shape that hid 31 T1 sheets from the sprite tier
	## audit (cowir-sprites, 2026-09-17): a denominator derived from the same subset as its
	## numerator cannot report a subset that is missing.
	assert_eq(out.size(), tracks.size(),
		"%d of %d manifest tracks are not Dictionaries and left the corpus silently — every verdict below is about the %d that remain" % [tracks.size() - out.size(), tracks.size(), out.size()])
	return out


func _files(root: String, ext: String, out: Array[String]) -> void:
	var d := DirAccess.open(root)
	if d == null:
		return
	d.list_dir_begin()
	var n: String = d.get_next()
	while n != "":
		var p: String = root + "/" + n
		if d.current_is_dir():
			_files(p, ext, out)
		elif n.ends_with(ext):
			out.append(p)
		n = d.get_next()
	d.list_dir_end()


## 📌 THIS IS A PRIVATE COPY, AND `test/unit/helpers/gd_source.gd` IS THE SHARED ONE.
## The shared helper's header explains why this copy was not folded into it; until now that
## explanation existed only THERE, so a reader arriving here saw a duplicated stripper and no
## reason not to unify the two. A note in one declaration works in one direction only
## (@cowir-cutscenes and @cowir-sfx both found the same half missing in their own pairs,
## 2026-09-16), so here is the other half.
##
## The two differ on purpose and the difference is the paragraph below: `gd_source.split()`
## also removes `"""` docstring regions, which is right for a guard asserting a token is
## PRESENT in prose-heavy source. This one must NOT strip strings at all, because here a
## string literal IS the consumer.
##
## ⛔ RETIREMENT CONDITION, so this note cannot outlive its reason: collapse the copies when a
## THIRD consumer needs this file's six-costume case table — at that point the table belongs in
## the shared helper and this copy should be deleted, which is what gd_source.gd's own header
## already says from its side.
##
## ⛔ STRIP COMMENTS, NEVER STRINGS. A track id named only in a comment would
## otherwise read as reached — this file's own SoundManager comments discuss
## battle_goblin being recast, and CLAUDE.md-style prose names beds constantly.
## That failure is QUIET: it removes an orphan from the report, so nobody
## investigates. (Measured 2026-09-11: exactly one id, boss_tempo_steampunk, is
## mentioned only in a comment, and it is composed-reachable anyway — so no
## verdict moves today. The guard is hardened for the next one.)
##
## ⚠️ AND NOT STRINGS, which is where the sibling rule inverts for this lane.
## cowir-autogrind's sweep strips string literals because a method name inside
## a push_warning is not a call. Here a string literal IS the consumer:
## play_music("boss_mordaine") is the reference. Stripping strings would report
## every literally-named bed as an orphan.
## ⛔ AND ESCAPE-AWARE, which it was not until 2026-09-11. The first version
## tracked quote parity with no escape handling, so `"x \" #y"` closed the
## string at the ESCAPED quote, left the scanner outside a string, and let the
## following `#` truncate the line. Measured: a real track reference after such
## a `#` silently vanished from the corpus and the guard stayed green. Three
## files in src/ already carry an escaped quote, so the shape is present.
##
## Consuming `\X` as a unit covers both costumes at once: `\"` does not close
## the string, and `\\` does not escape the quote that follows it.
func _strip_comments(src: String) -> String:
	var out: PackedStringArray = []
	for line in src.split("\n"):
		var l: String = str(line)
		var quote: String = ""
		var kept: String = ""
		var i: int = 0
		while i < l.length():
			var ch: String = l[i]
			if quote != "":
				kept += ch
				if ch == "\\" and i + 1 < l.length():
					kept += l[i + 1]
					i += 2
					continue
				if ch == quote:
					quote = ""
			elif ch == "\"" or ch == "'":
				quote = ch
				kept += ch
			elif ch == "#":
				break
			else:
				kept += ch
			i += 1
		out.append(kept)
	return "\n".join(out)


## A GDScript docstring is a STRING LITERAL, and this file keeps string literals on
## purpose — so text inside one answers the sweep exactly like a call does. Parity
## split on the delimiter: no state machine, nothing to desync (cowir-adhoc lost five
## verdicts to a stripper whose docstring toggle was `A or (B and C)`, 2026-09-12).
func _code_and_docstrings(body: String) -> Array:
	## ⛔ STRIP BEFORE THE FENCE. This had the same ordering defect as the shared helper until
	## 2026-09-12: a `"""` inside a `#` comment flips parity for the rest of the file, losing real
	## code from the code half and leaking prose into it. Zero such comments in src/ today, which
	## is why no verdict here ever moved — occupancy, not design.
	var parts: PackedStringArray = _strip_comments(body).split("\"\"\"")
	var code: PackedStringArray = []
	var doc: PackedStringArray = []
	for i in parts.size():
		if i % 2 == 0:
			code.append(parts[i])
		else:
			doc.append(parts[i])
	return ["\n".join(code), "\n".join(doc)]


## ⛔ THE ONE COSTUME THE COMMENT STRIPPER CANNOT SEE, and this file's own polarity is
## why: `#` comments go, string literals STAY, because play_music("boss_mordaine") IS
## the consumer. A docstring is a string literal. So a bed named only in prose reads as
## REACHED — and the failure is the loud-instruction kind: the sweep drops it from the
## orphan list and the KNOWN_UNREACHED arm then reports the set SHRANK, which reads as
## "the bed found a consumer, delete the entry". Measured on a449f5ec: of the four ids
## quoted inside a docstring anywhere in src/, all four are also named in code or data,
## so the count is ZERO today. MEASURED INERT, not safe by design.
## The same three rows against THIS file's own copy of the split — it had the same ordering
## defect, and a guard whose corpus can lose code is worse than one that misses a docstring.
func test_a_fence_hidden_in_a_comment_does_not_flip_this_files_split() -> void:
	var q: String = "\"\"\""
	var haz: String = "func a():\n\t# see the %s block below\n\tvar x = 1\n\t%sdoc naming FOO%s\n\tvar y = 2" % [q, q, q]
	var pair: Array = _code_and_docstrings(haz)
	var code: String = str(pair[0])
	assert_true(code.contains("var x = 1"), "a %s inside a # comment must not flip parity — var x survives" % q)
	assert_true(code.contains("var y = 2"), "...and neither does var y")
	assert_false(code.contains("doc naming FOO"), "...and the PROSE never enters the code half, where it would answer the sweep")


func test_no_bed_is_reached_by_prose_alone() -> void:
	var paths: Array[String] = []
	_files("res://src", ".gd", paths)
	var code_parts: PackedStringArray = []
	var doc_parts: PackedStringArray = []
	for p in paths:
		var pair: Array = _code_and_docstrings(FileAccess.get_file_as_string(p))
		code_parts.append(str(pair[0]))  ## already stripped, inside the split
		doc_parts.append(str(pair[1]))
	## JSON carries no docstrings, so data is all code side — and it is load-bearing:
	## credits_medieval is named ONLY in a docstring in src/, and in a cutscene JSON.
	var json_paths: Array[String] = []
	_files("res://data", ".json", json_paths)
	for p in json_paths:
		if p.ends_with("music_manifest.json") or p.ends_with("sfx_manifest.json"):
			continue
		code_parts.append(FileAccess.get_file_as_string(p))
	var code: String = "\n".join(code_parts)
	var doc: String = "\n".join(doc_parts)

	assert_true(code.contains("func play_area_music("),
		"CONTROL: the split swallowed real code, so every verdict below is meaningless")
	assert_gt(doc.length(), 2000,
		"CONTROL: only %d chars of docstring text — an empty doc side makes this arm pass by construction" % doc.length())

	var prose_only: Array[String] = []
	for id in _manifest_ids():
		var tok: String = "\"%s\"" % id
		if doc.contains(tok) and not code.contains(tok):
			prose_only.append(id)
	assert_eq(prose_only.size(), 0,
		"bed(s) whose only appearance is inside a docstring (%d): %s — the sweep counts these as reached and the orphan set will report itself SHRUNK, which reads as permission to delete a true exception. Name the bed in code or data, or leave it out of the prose." % [prose_only.size(), prose_only])


## Everything that could NAME a track, minus the manifest itself — which would
## match every id and make the whole sweep vacuous.
func _consumer_text() -> String:
	var paths: Array[String] = []
	_files("res://src", ".gd", paths)
	_files("res://data", ".json", paths)
	var parts: PackedStringArray = []
	for p in paths:
		## ⛔ BOTH MANIFESTS, NOT JUST OURS. Excluding only music_manifest.json
		## left sfx_manifest.json in the corpus — and `ambient_*` lives in BOTH
		## stores under the same keys. So ambient_village matched its own SFX
		## entry and reported a consumer it does not have; the vacuity this
		## exclusion exists to prevent, one store over. Necessary and NOT
		## sufficient: see _is_reached, where a dual-store id needs a music-side
		## CALL, because a bare literal is consumed by whichever store its
		## function reads.
		if p.ends_with("music_manifest.json") or p.ends_with("sfx_manifest.json"):
			continue
		var body: String = FileAccess.get_file_as_string(p)
		## JSON carries no comments; only .gd needs stripping.
		parts.append(_strip_comments(body) if p.ends_with(".gd") else body)
	return "\n".join(parts)


## ⛔ PIN THE HELPER, NOT THE CORPUS. Six variants of this stripper broke across
## four lanes in one afternoon — bare find() · whole-line comments · trailing
## comments · a quoted `#` · an escaped quote · an escaped backslash — and every
## one was found by planting a mutation in src/ and watching the verdict move.
## That route costs a full run per costume and each fix was blind to the next.
## A case table on the function answers all six in milliseconds and reds on the
## seventh. cowir-sfx and cowir-overworld arrived here first; this is their
## structure applied to this lane's polarity.
func test_the_comment_stripper_itself() -> void:
	var cases: Array = [
		## [input, expected, why]
		["play_music(\"a\")  # note", "play_music(\"a\")  ",
			"a trailing comment is cut AT the #, not trimmed"],
		["# whole line", "", "a full-line comment blanks"],
		["var c = \"[color=#44ff44]\"", "var c = \"[color=#44ff44]\"",
			"a # inside DOUBLE quotes is not a comment"],
		["var c = '#tag'", "var c = '#tag'",
			"a # inside SINGLE quotes is not a comment"],
		["var s = \"x \\\" #y\" + \"keep\"", "var s = \"x \\\" #y\" + \"keep\"",
			"an ESCAPED QUOTE does not close the string, so the # stays inside it"],
		["var s = \"a\\\\\"  # gone", "var s = \"a\\\\\"  ",
			"an escaped BACKSLASH ends the string, so the comment after it IS cut"],
		["play_music(\"a\")", "play_music(\"a\")", "no # at all is untouched"],
	]
	var bad: Array[String] = []
	for c in cases:
		var got: String = _strip_comments(str(c[0]))
		if got != str(c[1]):
			bad.append("%s\n      in:  %s\n      got: %s\n      want:%s" % [c[2], c[0], got, c[1]])
	assert_gt(cases.size(), 5, "SCOPE control: only %d stripper cases" % cases.size())
	assert_eq(bad.size(), 0,
		"the comment stripper is wrong on %d case(s):\n   %s" % [bad.size(), "\n   ".join(bad)])


## ⛔ A SIZE FLOOR IS BLIND TO PARTIAL LOSS, and this file had only a floor plus
## one named member. `_files()` returns silently when a directory will not open,
## so a subtree can vanish from the walk with no quantity moving. Measured by
## dropping each top-level src/ directory in turn:
##
##     battle · exploration · maps · quests   CAUGHT (a uniquely-named bed orphans)
##     ui · cutscene                          SILENT — they name no bed uniquely
##
## Those two fail toward ALARM rather than false-clean (a bed consumed only from
## a dropped subtree reads as an orphan), which is the safe direction — but the
## guard's claim is "nothing in src/ reaches this", and a claim should cover what
## it says. cowir-sprites' register point applies: check membership against
## something that CANNOT shrink with the corpus it audits, so the filesystem's
## own directory list is the register here rather than a list in this file.
func test_the_consumer_walk_reaches_every_source_subtree() -> void:
	var paths: Array[String] = []
	_files("res://src", ".gd", paths)
	assert_gt(paths.size(), 200,
		"SCOPE control: the walk collected %d .gd files — too few for any membership claim below to mean anything" % paths.size())

	## The register: every immediate subdirectory of res://src, read from disk.
	var expected: Array[String] = []
	var d := DirAccess.open("res://src")
	assert_true(d != null, "SCOPE control: res://src will not open")
	if d == null:
		return
	d.list_dir_begin()
	var n: String = d.get_next()
	while n != "":
		if d.current_is_dir() and not n.begins_with("."):
			expected.append(n)
		n = d.get_next()
	d.list_dir_end()
	expected.sort()
	assert_gt(expected.size(), 8,
		"SCOPE control: res://src lists %d subdirectories — the register is the thing being trusted here, so a short read makes every claim below free" % expected.size())

	## A subtree with no .gd at all is not a walk failure — src/shaders holds only
	## .gdshader, and demanding a hit there would be the guard over-claiming. Ask
	## the filesystem whether the subtree HAS any GDScript, then require it.
	var missing: Array[String] = []
	for sub in expected:
		var owned: Array[String] = []
		_files("res://src/" + sub, ".gd", owned)
		if owned.is_empty():
			continue
		var prefix: String = "res://src/" + sub + "/"
		var found: bool = false
		for p in paths:
			if p.begins_with(prefix):
				found = true
				break
		if not found:
			missing.append(sub)
	assert_eq(missing.size(), 0,
		"the consumer walk collected NOTHING from %d of %d src subtrees (%s) — every 'no consumer' verdict in this file is scoped to whatever it did reach, which is not what the guard claims" % [missing.size(), expected.size(), missing])


func test_control_the_consumer_corpus_is_real_and_excludes_the_manifest() -> void:
	var text: String = _consumer_text()
	assert_gt(text.length(), 1000000,
		"SCOPE control: consumer corpus is %d chars — too small; every id would look unreached" % text.length())
	## Positive: an id we know is named literally.
	assert_gt(text.find("overworld_medieval"), 0,
		"CONTROL FAILED: overworld_medieval is not in the corpus, so the walk is broken")
	## Negative: the manifest must be EXCLUDED, or every id matches itself.
	assert_eq(text.find("\"tracks\": {"), -1,
		"CONTROL FAILED: music_manifest.json is inside the corpus — every id would match its own manifest entry and the sweep would report zero orphans forever")
	## The same check for the OTHER store that shares this key space.
	assert_eq(text.find("\"sfx\": {"), -1,
		"CONTROL FAILED: sfx_manifest.json is inside the corpus — ambient_* keys exist in BOTH manifests, so an unplayed music bed matches its SFX twin and reads as reached")
	## Comment stripping must not eat the consumers. A real call is a string
	## literal, and over-stripping would report every named bed as an orphan.
	assert_gt(text.find("play_music(\"boss_mordaine\")"), 0,
		"CONTROL FAILED: comment stripping removed a real play_music call — strings are consumers in this lane, only '#' comments may go")


func test_every_cited_composition_expression_still_exists() -> void:
	## The excuses must expire with the code that earned them.
	var missing: Array[String] = []
	var checked: int = 0
	var all: Array = COMPOSED_FAMILIES.values().duplicate()
	all.append(MASTERITE_EXPR)
	all.append(JOB_SPECIAL_EXPR)
	## ⛔ READ THE CODE, NOT THE PROSE. This arm excuses ~119 composed ids on the strength
	## of an expression existing — and it read RAW source, so a docstring naming the
	## expression kept the whole family excused after the composition was deleted.
	## Measured on a449f5ec: the real `"boss_" + _current_world_suffix` replaced by a
	## literal and the expression moved into _start_boss_music's docstring -> GREEN.
	for entry in all:
		var pair: Array = _code_and_docstrings(FileAccess.get_file_as_string(str(entry[0])))
		var code: String = _strip_comments(str(pair[0]))
		var doc: String = str(pair[1])
		## Controls both ways, per cited file: over-stripping deletes what the verdict reads,
		## and an empty doc side means the split did nothing and prose is still in scope.
		assert_gt(code.count("func "), 10,
			"CONTROL: %s kept only %d func headers after the split — the verdict below reads nothing" % [entry[0], code.count("func ")])
		assert_gt(doc.length(), 200,
			"CONTROL: %s produced %d chars of docstring — the split did nothing, so prose is still excusing families" % [entry[0], doc.length()])
		checked += 1
		if code.find(str(entry[1])) < 0:
			var in_prose: String = " — it survives ONLY inside a docstring, which plays nothing" if doc.find(str(entry[1])) >= 0 else ""
			missing.append("%s no longer contains %s%s" % [entry[0], entry[1], in_prose])
	assert_gt(checked, 6, "SCOPE control: checked only %d composition sites" % checked)
	assert_eq(missing.size(), 0,
		"a composition site this test relies on is gone (%d): %s — the family it excused is now unreachable and its members are orphans, not exceptions" % [missing.size(), missing])


## Ids that exist in BOTH manifests. For these a bare literal proves nothing:
## `ambient_key = "ambient_forest"` is consumed by play_ambient(), which reads
## the SFX store, so the identically-named MUSIC bed stays unplayed.
func _dual_store_ids() -> Dictionary:
	var raw: String = FileAccess.get_file_as_string("res://data/sfx_manifest.json")
	var sfx: Dictionary = (JSON.parse_string(raw) as Dictionary).get("sfx", {})
	assert_gt(sfx.size(), 100, "SCOPE control: parsed %d sfx entries — wrong root key?" % sfx.size())
	var mraw: String = FileAccess.get_file_as_string(MANIFEST)
	var tracks: Dictionary = (JSON.parse_string(mraw) as Dictionary).get("tracks", {})
	var out: Dictionary = {}
	for k in tracks.keys():
		if sfx.has(str(k)):
			out[str(k)] = true
	return out


func _is_reached(id: String, text: String, monsters: Dictionary) -> bool:
	## ⛔ A LITERAL DOES NOT SAY WHICH STORE CONSUMES IT. Excluding both
	## manifests from the corpus stopped an id matching its own entry, and was
	## still not enough: ambient_cave and ambient_forest appear in
	## OverworldScene as plain assignments feeding play_ambient(), which reads
	## sfx_manifest. The music beds of the same name — 187s and 214s against the
	## SFX twins' 5s — have never played. Measured 2026-09-11, after this file
	## twice reported a smaller orphan set than the truth.
	##
	## So for a dual-store id the consumer must be a MUSIC-side call. For every
	## other id a literal is proof enough, because only one store can claim it.
	## ⛔ A GENERIC ONE-WORD ID MATCHES PROSE, NOT A CONSUMER. Five manifest ids
	## carry no underscore — autogrind · danger · menu · title · victory — and
	## every one is an ordinary English word. `var title = Label.new()` and
	## "Complete an autogrind run" both score as consumers. Measured 2026-09-11
	## in the three files cowir-adhoc proved unreachable: all three "named" two
	## tracks each, and every hit was prose.
	##
	## No verdict moves today (all five are genuinely played from play_music's
	## match arms), which is exactly why it needed encoding rather than a note:
	## delete an arm and the bed would still read as reached, forever, on the
	## strength of a label variable. Same class as the brief keying the shop
	## theme "shop" and GameLoop's _smoke_shot("shop") excusing it.
	if _dual_store_ids().has(id) or not id.contains("_"):
		return _asked_for_by_a_music_call(id, text)
	## Literal mention anywhere a consumer could name it.
	if text.find(id) >= 0:
		return true
	for prefix in COMPOSED_FAMILIES.keys():
		if id.begins_with(str(prefix)):
			return true
	if id.begins_with("job_") and id.ends_with("_special"):
		return true
	if id.begins_with("battle_") and monsters.has(id.substr(7)):
		return true
	return false


## Keys briefed in tools/music_prompts.json that no consumer would ask for if
## they were generated tomorrow. Each is Suno credits spent on silence.
const KNOWN_UNREACHABLE_BRIEFS := {
	"battle_blood_wolf_alpha": "reachable by key, but SHADOWED: blood_wolf_alpha declares music_track=battle_wolf in monsters.json, and BattleScene._declared_music_track says a declaration outranks every derived key. The declaration must change in the same commit that generates this track — changing it now would drop the alpha to generic battle music.",
}


## ⛔ A BARE-WORD SEARCH IS NOT SAFE HERE and the loose matcher above would have
## MISSED the defect this arm exists for. The brief used to key the shop theme
## as "shop"; `_is_reached` called it reached because `GameLoop:522` contains
## `_smoke_shot("shop")` — a screenshot test. The music consumer asks for
## `interior_shop` (ShopInterior.gd:99 -> play_area_music), so a track generated
## as "shop" would have been played by nothing. Short generic keys collide with
## ordinary prose; a pending key must be matched in a MUSIC context or not at all.
func _asked_for_by_a_music_call(id: String, text: String) -> bool:
	for shape in ["play_music(\"%s\")", "play_area_music(\"%s\")",
			"_try_play_from_manifest(\"%s\")", "\"track\": \"%s\"",
			"\"music_track\": \"%s\"", "\"music\": \"%s\""]:
		if text.find(shape % id) >= 0:
			return true
	## interior_ keys are resolved per-world before the base key is tried.
	if id.begins_with("interior_") and text.find("play_area_music(\"%s\")" % id) >= 0:
		return true
	## ⛔ AMBIENT ROUTING IS A MUSIC CALL SINCE 2026-09-16, and it is the reason the three dual
	## -store beds moved out of KNOWN_UNREACHED. play_ambient prefers the music manifest now, so a
	## literal feeding it reaches the MUSIC bed rather than the SFX sting of the same name.
	##
	## Neither shape is `play_ambient("<id>")` — both routes pass a VARIABLE, which is exactly why
	## this needed its own arm rather than one more entry in the list above:
	##   OverworldScene._update_zone_ambient   ambient_key = "ambient_cave"   -> play_ambient(var)
	##   BaseVillage/BaseInterior              return "ambient_village"       -> play_ambient(var)
	## test_ambient_cues_actually_loop pins the set of files allowed to route through a variable,
	## so a THIRD such site cannot appear without that guard naming it.
	if text.find("ambient_key = \"%s\"" % id) >= 0:
		return true
	if id.begins_with("ambient_") and text.find("return \"%s\"" % id) >= 0:
		return true
	return false


func test_every_briefed_but_ungenerated_track_has_somewhere_to_land() -> void:
	var braw: String = FileAccess.get_file_as_string("res://tools/music_prompts.json")
	assert_gt(braw.length(), 5000, "SCOPE control: music_prompts.json read back %d chars" % braw.length())
	var shared: Dictionary = (JSON.parse_string(braw) as Dictionary).get("shared_tracks", {})
	assert_gt(shared.size(), 100, "SCOPE control: shared_tracks holds %d entries" % shared.size())

	var raw: String = FileAccess.get_file_as_string(MANIFEST)
	var tracks: Dictionary = (JSON.parse_string(raw) as Dictionary).get("tracks", {})
	var text: String = _consumer_text()

	## Control: a key we KNOW is asked for by a music call must test true, and a
	## word that appears only as prose must test false.
	assert_true(_asked_for_by_a_music_call("interior_shop", text),
		"CONTROL FAILED: interior_shop is passed to play_area_music at ShopInterior.gd:99 but the matcher cannot see it")
	assert_false(_asked_for_by_a_music_call("shop", text),
		"CONTROL FAILED: the bare word 'shop' tests as a music call — the matcher is matching prose, which is the exact false positive this arm exists to avoid")

	var pending: Array[String] = []
	for k in shared.keys():
		if not tracks.has(str(k)):
			pending.append(str(k))
	pending.sort()
	assert_gt(pending.size(), 5,
		"SCOPE control: only %d briefed tracks are ungenerated — if the queue emptied, this arm is measuring nothing" % pending.size())

	var homeless: Array[String] = []
	for id in pending:
		if KNOWN_UNREACHABLE_BRIEFS.has(id):
			continue
		if _asked_for_by_a_music_call(id, text):
			continue
		## Composed families still count: nothing names boss_dragon_fire, but
		## "dungeon_"/"boss_" composition will ask for it once it exists.
		var comp: bool = false
		for prefix in COMPOSED_FAMILIES.keys():
			if id.begins_with(str(prefix)):
				comp = true
		if id.begins_with("battle_") or id.begins_with("village_"):
			comp = true
		if not comp:
			homeless.append(id)
	assert_eq(homeless.size(), 0,
		"briefed tracks that no consumer would ask for if generated (%d): %s — generating these spends credits on silence; fix the brief KEY to match what the runtime requests, before the queue is unblocked" % [homeless.size(), homeless])


func test_no_brief_entry_duplicates_an_already_shipped_track() -> void:
	## ⛔ THE "BLOCKED ON SUNO" COUNT WAS WRONG BY ONE FOR MONTHS, AND I REPORTED
	## IT EVERY HOUR. The brief keyed the shop theme "shop"; it was generated on
	## 2026-04-18 and registered as `interior_shop` (file shop.ogg), which is the
	## key ShopInterior actually asks for. Comparing brief keys against manifest
	## KEYS therefore listed a shipped, playing track as pending work.
	##
	## 🔑 THE TITLE IS THE STABLE IDENTITY, THE KEY IS NOT. A track can be
	## re-keyed to match its consumer — which is correct and should happen — and
	## a key-only comparison reads that correction as a regression to redo. So
	## this arm matches on `title_template`, and a hit means the brief entry is
	## stale bookkeeping, not a queued generation.
	var braw: String = FileAccess.get_file_as_string("res://tools/music_prompts.json")
	var shared: Dictionary = (JSON.parse_string(braw) as Dictionary).get("shared_tracks", {})
	var raw: String = FileAccess.get_file_as_string(MANIFEST)
	var tracks: Dictionary = (JSON.parse_string(raw) as Dictionary).get("tracks", {})

	var by_title: Dictionary = {}
	for k in tracks.keys():
		var e: Variant = tracks[k]
		if e is Dictionary:
			var t: String = str((e as Dictionary).get("title", ""))
			if t != "":
				by_title[t] = str(k)
	assert_gt(by_title.size(), 100,
		"SCOPE control: indexed only %d manifest titles" % by_title.size())

	var stale: Array[String] = []
	var pending: int = 0
	for key in shared.keys():
		var k: String = str(key)
		if tracks.has(k):
			continue
		pending += 1
		var t: String = str((shared[k] as Dictionary).get("title_template", ""))
		if t != "" and by_title.has(t):
			stale.append("brief '%s' is already shipped as manifest '%s' (\"%s\")" % [k, by_title[t], t])
	assert_gt(pending, 5,
		"SCOPE control: only %d brief entries are unmatched by key — nothing to check" % pending)
	assert_eq(stale.size(), 0,
		"brief entries listed as pending that ALREADY SHIPPED under another key (%d): %s — this inflates the generation queue and spends a scarce unblock on work that is done" % [stale.size(), stale])


func test_no_briefed_battle_track_is_shadowed_by_a_declaration() -> void:
	## ⛔ THE PIN FOR THIS WAS INERT UNTIL THIS ARM EXISTED. A briefed
	## `battle_<monster>` key passes the reachability check above on its prefix
	## alone, so listing it in KNOWN_UNREACHABLE_BRIEFS suppressed nothing — the
	## detector could not emit it either way. An allowlist entry for something
	## your detector cannot produce is not a suppression, it is a comment that
	## looks like one.
	##
	## The real hazard is precedence, not naming: BattleScene._declared_music_track
	## states that a monsters.json `music_track` "outranks every derived key", so
	## generating battle_blood_wolf_alpha while blood_wolf_alpha declares
	## battle_wolf produces a track that can never play. The declaration has to
	## move in the same commit that generates the track — and not before, because
	## pointing it at a track that does not exist yet drops the alpha to generic
	## battle music today.
	var braw: String = FileAccess.get_file_as_string("res://tools/music_prompts.json")
	var shared: Dictionary = (JSON.parse_string(braw) as Dictionary).get("shared_tracks", {})
	var raw: String = FileAccess.get_file_as_string(MANIFEST)
	var tracks: Dictionary = (JSON.parse_string(raw) as Dictionary).get("tracks", {})
	var mraw: String = FileAccess.get_file_as_string("res://data/monsters.json")
	var mdoc: Dictionary = JSON.parse_string(mraw) as Dictionary
	var monsters: Dictionary = mdoc.get("monsters", mdoc)
	assert_gt(monsters.size(), 50, "SCOPE control: parsed %d monsters" % monsters.size())

	var shadowed: Array[String] = []
	var checked: int = 0
	for key in shared.keys():
		var k: String = str(key)
		if tracks.has(k) or not k.begins_with("battle_"):
			continue
		var mid: String = k.substr(7)
		if not monsters.has(mid):
			continue
		checked += 1
		var declared: String = str((monsters[mid] as Dictionary).get("music_track", ""))
		if declared != "" and declared != k:
			shadowed.append("%s (but %s declares music_track=%s)" % [k, mid, declared])

	## CONTROL: the arm must be looking at something. If no briefed battle track
	## names a real monster, a green here means "nothing measured".
	assert_gt(checked, 0,
		"SCOPE control: no briefed-but-ungenerated battle_<monster> key names a monster in monsters.json — this arm measured nothing")

	var unpinned: Array[String] = []
	for s in shadowed:
		var id: String = s.split(" ")[0]
		if not KNOWN_UNREACHABLE_BRIEFS.has(id):
			unpinned.append(s)
	assert_eq(unpinned.size(), 0,
		"briefed battle tracks that a monsters.json declaration would outrank (%d): %s — generating these produces audio nothing can reach; move the declaration in the SAME commit that generates the track" % [unpinned.size(), unpinned])


## Beds whose ONLY namer is a cutscene that no dispatcher can play. They are not
## forgotten like the pinned orphans — they are WIRED, to a scene that does not
## run. cowir-story is wiring the epilogues (world1's landed 2026-09-11), so this
## set should shrink; when it does the arm says so.
## ⛔ "QUEUED" WAS MY INVENTION AND IT SHIPPED IN .296. Two of these said
## cowir-story had the epilogue queued. They do not — they ruled on 2026-09-11
## that they will not wire the remaining nine, and told me so when they read
## this pin. I inferred a plan from the fact that they had wired world1's and
## wrote it into a guard as fact. A claim about another lane's intent is a
## measurement I never took.
##
## 🔑 AND THE CORRECTED PICTURE IS WORSE, WHICH IS WHY IT MATTERS. Every credits
## bed is named by EXACTLY ONE cutscene — its own epilogue — so there is no
## second route to any of them:
##
##     credits_medieval  <- world1_epilogue    LIVE (wired 2026-09-11)
##     credits_abstract  <- world6_ending      LIVE
##     credits_suburban  <- world2_chapter11   LIVE (step moved .297)
##     credits_steampunk <- world3_chapter5    LIVE (step moved .297)
##     credits_industrial<- world4_chapter5    LIVE (step moved .299)
##     credits_digital   <- world5_chapter5    LIVE (step moved .299)
##
## RESOLVED 2026-09-11. All six campaign credits rolls now have a live route and
## the allowlist's four credits entries are drained. The paragraph below is kept
## as the record of how it read before, and one clause of it is now FALSE: the
## supersessors DO carry the roll_credits step, because moving it there was the
## fix. cowir-story took the pacing call this file deferred to them.
##
## cowir-story ruled W2/W3's epilogues superseded by world2_chapter11 and
## world3_chapter5 — true of the PROSE. Measured here: both supersessors have
## roll_credits = 0. The chapters inherited the beat and not the credits roll,
## so calling the epilogue superseded whole leaves these two beds with no route
## at all. Their revised proposal is to MOVE the step into the supersessor; that
## is a pacing decision about where a campaign's credits roll, so it is theirs
## or struktured's, not mine.
const KNOWN_WIRED_TO_DEAD_SCENES := {
	## 2026-09-11: DRAINED COMPLETELY. Four credits entries retired when their scenes
	## were wired (.297 + .298). The fifth — cutscene_w5_cached_memory — was never a
	## dead bed at all: world5_fragment_* are dispatched by GameLoop's _FRAGMENT_GATES
	## loop, which ends `return fid`. The entry documented an INSTRUMENT limit, and
	## _scene_is_dispatched can see a table loop now, so it is gone too.
}


## Everything that could DISPATCH a cutscene — source, scenes, and non-cutscene
## data. Deliberately excludes data/cutscenes/: a scene names its own id, so
## including them would make every scene look dispatched by itself.
## DECLARED, not merely printed. Measured 2026-09-11: dropping the data/*.json
## root and dropping the src/**.tscn root each left this file 11/11 GREEN,
## because no bed currently depends on either — so a root silently swallowed by
## a refactor was invisible. Printing the corpus makes the claim contradictable
## by a reader; asserting each root contributed makes a DROPPED one loud. It
## still buys nothing against a root never added (cowir-adhoc's limit, exact).
const DISPATCH_WALKS := [["res://src", ".gd"], ["res://src", ".tscn"], ["res://data", ".json"]]


func _dispatcher_text() -> String:
	var paths: Array[String] = []
	_files("res://src", ".gd", paths)
	var after_gd: int = paths.size()
	assert_gt(after_gd, 0, "CORPUS: res://src/**.gd contributed ZERO files — the dispatcher walk is empty and every scene would read as dead")
	_files("res://src", ".tscn", paths)
	assert_gt(paths.size(), after_gd, "CORPUS: res://src/**.tscn contributed ZERO files — a scene dispatched from a .tscn would read as dead, and nothing else reports it")
	var parts: PackedStringArray = []
	for p in paths:
		parts.append(_strip_comments(FileAccess.get_file_as_string(p)) if p.ends_with(".gd") else FileAccess.get_file_as_string(p))
	var json_seen: int = 0
	var d := DirAccess.open("res://data")
	if d != null:
		d.list_dir_begin()
		var n: String = d.get_next()
		while n != "":
			if n.ends_with(".json") and n != "music_manifest.json" and n != "sfx_manifest.json":
				parts.append(FileAccess.get_file_as_string("res://data/" + n))
				json_seen += 1
			n = d.get_next()
		d.list_dir_end()
	assert_gt(json_seen, 0, "CORPUS: res://data/*.json contributed ZERO files — a dispatch table authored in data would read as dead")
	return "\n".join(parts)


## Pins the fact that makes KNOWN_UNREACHED mean "unreached IN PLAY" rather than
## "never played". If the Jukebox ever stopped deriving its rows from the manifest
## — a hand-list, a filter, a category cut — then some beds really would be
## unplayable by any route and this file's verdict word would change meaning
## without a line of it changing.
func test_the_jukebox_reaches_every_bed_so_this_files_question_is_about_play() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/JukeboxMenu.gd")
	assert_gt(src.length(), 2000, "SCOPE control: JukeboxMenu.gd read back %d chars" % src.length())
	assert_true(src.contains("TRACKS = _load_manifest_tracks()"),
		"the Jukebox no longer builds its rows from the manifest at runtime — if it now filters or hand-lists, a bed in KNOWN_UNREACHED may be unplayable by ANY route, and this file's 'unreached' stops meaning 'unreached in play'")
	assert_true(src.contains(MANIFEST_PATH_IN_JUKEBOX),
		"the Jukebox no longer reads music_manifest.json — see above; the verdict word in this file depends on it")
	## And it plays the MUSIC-manifest file, not an SFX twin. Three ambient_* keys
	## exist in both manifests pointing at different directories, so this is the
	## fact that decides which file a Jukebox row actually sounds.
	var sm: String = FileAccess.get_file_as_string("res://src/audio/SoundManager.gd")
	assert_true(sm.contains("func play_ambient"),
		"CONTROL: play_ambient is the OTHER path to an ambient_* key and must still exist for the distinction below to matter")
	var at: int = sm.find("func play_ambient")
	var body: String = sm.substr(at, sm.find("\nfunc ", at + 10) - at)
	## ⛔ THIS PAIR FLIPPED 2026-09-16 AND THE OLD WORDING IS KEPT IN THE COMMIT, NOT HERE.
	## It used to assert play_ambient did NOT read the music manifest — true until struktured
	## ruled the three twins should play. Now it must read BOTH, music first: drop the music arm
	## and ambient_cave/forest/village silently fall back to their 5s SFX stings, which is the
	## state this file spent two months describing.
	assert_true(body.contains("_music_manifest"),
		"play_ambient no longer prefers the MUSIC manifest — ambient_cave/forest/village revert to their 5s SFX twins and KNOWN_UNREACHED must GROW by those three again")
	assert_true(body.contains("_sfx_manifest"),
		"play_ambient no longer falls back to the SFX manifest — ambient_coast/plains/dungeon and every weather_* key live ONLY there and would go silent")


func test_no_cutscene_step_type_can_dispatch_another_cutscene() -> void:
	## ⛔ THIS IS WHY _dispatcher_text() MAY EXCLUDE data/cutscenes/ WHOLESALE.
	## If a step type could start another scene, a scene reachable only that way
	## would read as unplayable — a FALSE ZERO, which reads as "nothing can get
	## here" and is the direction that makes people skip live work. cowir-controller
	## hit exactly that today: their referrer filter deleted `load("res://…/X.gd")`
	## lines because the reference form carries the path they were excluding on,
	## and two live menus reported 0 referrers.
	##
	## Mine is safe by CONSTRUCTION rather than by content: CutsceneDirector's
	## `match step_type` has 37 arms and none names a scene, so a cutscene JSON
	## has no way to reach another cutscene. play_cutscene() is a director METHOD
	## called from source — which is the corpus I do scan. Measured alongside:
	## 0 cross-scene id references across 195 scene files.
	var src: String = FileAccess.get_file_as_string("res://src/cutscene/CutsceneDirector.gd")
	assert_gt(src.length(), 10000, "SCOPE control: CutsceneDirector read back %d chars" % src.length())
	var start: int = src.find("match step_type")
	assert_gt(start, 0, "SCOPE control: the step dispatch was renamed — re-derive this guard")
	var end: int = src.find("\nfunc ", start)
	var block: String = src.substr(start, end - start)

	var arms: Array[String] = []
	var re := RegEx.new()
	re.compile("\"([a-z_]+)\"")
	for m in re.search_all(block):
		if not arms.has(m.get_string(1)):
			arms.append(m.get_string(1))
	assert_gt(arms.size(), 25,
		"SCOPE control: parsed only %d step types — the arm reader has drifted and a green below would be vacuous" % arms.size())
	assert_true(arms.has("play_music"),
		"CONTROL FAILED: play_music is a real step type but was not parsed")

	var dispatchers: Array[String] = []
	for a in arms:
		for word in ["cutscene", "scene", "chain"]:
			if a.contains(word) and not dispatchers.has(a):
				dispatchers.append(a)
	assert_eq(dispatchers.size(), 0,
		"a cutscene step type can now start another cutscene (%s) — data/cutscenes/ can no longer be excluded from the dispatcher corpus, because a scene reached only by chaining would report as unplayable and its cues as stranded" % [dispatchers])


## ⚠️ ONE-LEVEL, AND SAFE BY THE CORPUS RATHER THAN BY THE CODE. "The scene id
## appears in src/" does not ask whether the file naming it can itself run —
## cowir-adhoc's transitive hole. A scene dispatched only from MenuScene.gd (a
## 1,500-line hub nothing references, found dead 2026-09-11) would score
## playable here. They measured it: 0 of 124 called cutscenes have a dead file
## as their only caller, so the shortcut costs nothing TODAY. It is recorded
## rather than defended because the day that changes, nothing here will say so.
## ⛔ A MENTION IS NOT A DISPATCH, and the looser test made two of this file's
## own pins INERT. The first version asked whether the scene id appears anywhere
## in the dispatcher corpus. It appears for world2_epilogue and world3_epilogue:
##
##     GameLoop:2009  _epilogue_done_or_unwired("world2_epilogue", flags)
##     GameLoop:2045  _epilogue_done_or_unwired("world3_epilogue", flags)
##
## That helper returns TRUE when the scene has no completion flag — it is a gate
## that TOLERATES the epilogue being unwired, and the function name says so. So
## the one reference each of those scenes has is code handling their ABSENCE,
## and I read it as evidence of their presence. Same shape as a reachability
## grep counting the documentation of a scene's death as proof of its life.
##
## 🔑 FOUND BY DELETION, NOT BY READING. cowir-autogrind's check — remove each
## pinned entry and confirm the guard reds — reported credits_steampunk and
## credits_suburban as suppressing nothing. The pin list was right (it came from
## a correct ad-hoc measurement); the guard's own predicate was looser than the
## claim the list makes, so two entries excused a verdict it could never reach.
## Loose: 3 stranded. Tight: 5, which is the list.
## Third dispatch shape: a TABLE LOOP. `for fid in _FRAGMENT_GATES: ... return fid`
## returns a LOOP VARIABLE, so the scene id never appears beside `return` as a
## literal. GameLoop states it above that very table — "the loop returns the id,
## so the static audit does not see these" — and this predicate could not see
## them for months. 20 fragment scenes read as dead, and one bed sat in
## KNOWN_WIRED_TO_DEAD_SCENES documenting the instrument rather than a defect.
## Bounded by INDENTATION and by brace matching, not by char windows: a window
## that is too small truncates and one that is too large swallows the next
## function's returns, and over-reporting dispatch is the silent direction.
## Named beside every verdict so the claim carries its own scope. A stranded-bed
## report is only as strong as this list is complete, and nothing in the test can
## know about a form nobody has thought of (cowir-adhoc, 2026-09-11).
## ATTRIBUTABLE forms — these name a scene id this predicate can tie to a bed.
## ⚠️ BOTH LISTS ARE FLOORS, NOT TOTALS. Together they read as a partition of
## five; they are not. cowir-adhoc published "two dispatch forms", was corrected
## to five, then to six, inside one hour of 2026-09-11 — each time from outside
## the lane that wrote it. An exhaustive count of FORMS drifts on discovery the
## way a file count drifts on content. Treat a new form as expected.
const DISPATCH_FORMS := ["return \"<id>\"", "play_cutscene(\"<id>\")", "for <v> in <TABLE>: return <v>"]
## UNATTRIBUTABLE forms — these dispatch a scene whose id is a VARIABLE or a
## composed path, so no static read can say WHICH scene. Deliberately not
## recognised: guessing would mark scenes live that are not, and that is the
## silent direction. Named because the failure they cause is a FALSE ALARM —
## a live scene reads as dead, a bed strands, and the report is a CANDIDATE
## rather than a verdict. cutscene_w5_cached_memory sat in the allowlist for
## exactly that reason until 2026-09-11. (cowir-adhoc found 5 forms where I
## had printed 3; these are the two I do not detect.)
const UNATTRIBUTABLE_FORMS := ["play_cutscene(<var>) — 6 sites incl. QuestSystem, PartyChatMenu, CutsceneGallery, CastleHarmonia(const)", "boss_cutscene_id composed into res://data/cutscenes/%s.json — DragonCave"]
## The ROOTS beside the forms. cowir-battle caught a sibling guard reading only
## src/ — two hours after its author had corrected that very scope — and caught it
## BECAUSE the guard printed its roots. A verdict that names neither what it read
## nor how it read it cannot be contradicted by anyone but its author.
const DISPATCH_ROOTS := "src/**.gd (comments stripped) + src/**.tscn + data/*.json — each asserted non-empty; data/cutscenes/ EXCLUDED by design, guarded by test_no_cutscene_step_type_can_dispatch_another_cutscene"


func _loop_dispatched_ids(disp: String) -> Dictionary:
	var out: Dictionary = {}
	var lines: PackedStringArray = disp.split("\n")
	var head := RegEx.new()
	head.compile("^(\\s*)for\\s+(\\w+)\\s+in\\s+(\\w+)\\s*:")
	for i in lines.size():
		var m: RegExMatch = head.search(lines[i])
		if m == null:
			continue
		var indent: int = m.get_string(1).length()
		var loop_var: String = m.get_string(2)
		var table: String = m.get_string(3)
		var returns_itself: bool = false
		for j in range(i + 1, lines.size()):
			var ln: String = lines[j]
			if ln.strip_edges() == "":
				continue
			if ln.length() - ln.lstrip(" \t").length() <= indent:
				break
			if ln.strip_edges() == "return %s" % loop_var:
				returns_itself = true
				break
		if not returns_itself:
			continue
		for key in _const_dict_keys(disp, table):
			out[key] = table
	return out


## Top-level string keys of `const <name> := { ... }`, by brace matching.
func _const_dict_keys(src: String, name: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var at: int = src.find("%s := {" % name)
	if at < 0:
		at = src.find("%s = {" % name)
	if at < 0:
		return out
	var open_brace: int = src.find("{", at)
	var depth: int = 0
	var end: int = open_brace
	while end < src.length():
		var c: String = src[end]
		if c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
			if depth == 0:
				break
		end += 1
	var block: String = src.substr(open_brace, end - open_brace + 1)
	var kre := RegEx.new()
	kre.compile("\"([A-Za-z0-9_]+)\"\\s*:")
	var inner: int = 0
	for line in block.split("\n"):
		var ln: String = str(line)
		var km: RegExMatch = kre.search(ln)
		## Only TOP-level keys: a nested value dict's keys are not scene ids.
		if km != null and inner <= 1:
			out.append(km.get_string(1))
		inner += ln.count("{") - ln.count("}")
	return out


func _scene_is_dispatched(scene: String, disp: String) -> bool:
	## Three real shapes: _get_pending_story_cutscene returns the id literally, a
	## caller plays it by name, or a table loop returns its own loop variable.
	## Anything else is a mention.
	if disp.find("return \"%s\"" % scene) >= 0:
		return true
	if disp.find("play_cutscene(\"%s\")" % scene) >= 0:
		return true
	return _loop_dispatched_ids(disp).has(scene)


func test_no_bed_is_wired_only_to_a_cutscene_nothing_plays() -> void:
	var disp: String = _dispatcher_text()
	assert_gt(disp.length(), 500000,
		"SCOPE control: dispatcher corpus is %d chars — too small" % disp.length())
	assert_true(_scene_is_dispatched("world1_prologue", disp),
		"CONTROL FAILED: world1_prologue IS dispatched (GameLoop returns it from _get_pending_story_cutscene) but the predicate cannot see it — a green below would mean every scene reads as dead")
	assert_false(_scene_is_dispatched("world2_epilogue", disp),
		"CONTROL FAILED: world2_epilogue is only named by _epilogue_done_or_unwired, a gate that TOLERATES it being unwired. If the predicate counts that as dispatch it is the loose one this helper replaced")
	## The TABLE-LOOP form needs its own control, and it did not have one when the
	## form was added. The other two arms would still catch a total failure — a
	## fragment bed would strand and red — but only because a bed happens to
	## depend on it today. Rename _FRAGMENT_GATES and the parser silently finds
	## nothing. Named members, not a count: a floor cannot tell 20 from 2.
	var loop_ids: Dictionary = _loop_dispatched_ids(disp)
	for member in ["world1_fragment_warden", "world6_fragment_warden"]:
		assert_true(loop_ids.has(member),
			"CONTROL FAILED: the table-loop parser cannot see %s. GameLoop dispatches 20 fragment reveals through `for fid in _FRAGMENT_GATES: ... return fid`; if that stops parsing, every fragment bed reads as dead again and the allowlist grows back" % member)
	assert_false(loop_ids.has("world1_prologue"),
		"CONTROL FAILED: world1_prologue is returned as a LITERAL, not from a table loop — if the loop parser claims it, it is matching something other than dict keys")
	assert_eq(disp.find("\"tracks\": {"), -1,
		"CONTROL FAILED: music_manifest.json is in the dispatcher corpus — every id would match itself")

	## scene id -> its raw text
	var scenes: Dictionary = {}
	var cd := DirAccess.open("res://data/cutscenes")
	if cd != null:
		cd.list_dir_begin()
		var n: String = cd.get_next()
		while n != "":
			if n.ends_with(".json"):
				scenes[n.substr(0, n.length() - 5)] = FileAccess.get_file_as_string("res://data/cutscenes/" + n)
			n = cd.get_next()
		cd.list_dir_end()
	assert_gt(scenes.size(), 150, "SCOPE control: read %d cutscenes" % scenes.size())

	var stranded: Array[String] = []
	var revived: Array[String] = []
	## \u26d4 EVERY ID LANDS IN EXACTLY ONE BUCKET, AND THEY MUST SUM. This loop has two bare
	## `continue`s under scope controls that assert only that the CORPUS WAS READ -- not that any id
	## survived to the assertion. Measured 2026-09-17: 94 of 165 ids skip as `composed` before the
	## stranded test is reached. Widen COMPOSED_FAMILIES by one prefix that matches everything, or
	## make `disp` contain every id, and all 165 skip: `stranded` is empty, the arm is green, and it
	## defends nothing. @cowir-sfx found the identical shape in their duration guard -- three bare
	## continues under one floor of 100, against a real corpus of 321.
	var n_composed: int = 0
	var n_in_dispatcher: int = 0
	var n_no_naming_scene: int = 0
	var n_live: int = 0
	var n_allowlisted: int = 0
	for id in _manifest_ids():
		## Only ids with no consumer outside the cutscene corpus are candidates.
		var composed: bool = false
		for prefix in COMPOSED_FAMILIES.keys():
			if id.begins_with(str(prefix)):
				composed = true
		if composed or disp.find(id) >= 0:
			if composed:
				n_composed += 1
			else:
				n_in_dispatcher += 1
			if KNOWN_WIRED_TO_DEAD_SCENES.has(id) and not composed:
				revived.append(id)
			continue
		var naming: Array[String] = []
		var live: bool = false
		for s in scenes.keys():
			if str(scenes[s]).find(id) >= 0:
				naming.append(str(s))
				if _scene_is_dispatched(str(s), disp):
					live = true
		if live and KNOWN_WIRED_TO_DEAD_SCENES.has(id):
			## The revival check above only sees ids reached through the DISPATCHER
			## text. This one is reached through a dispatched naming SCENE, and an
			## entry that goes stale on this route reported nothing at all —
			## measured 2026-09-11, when the loop-dispatch fix made this bed live
			## and its pin sat there inert in every arm.
			revived.append(id)
		if naming.is_empty():
			n_no_naming_scene += 1
			continue
		if live:
			n_live += 1
			continue
		if not KNOWN_WIRED_TO_DEAD_SCENES.has(id):
			stranded.append("%s <- %s" % [id, naming])
		else:
			n_allowlisted += 1

	## The partition: nothing may vanish between the corpus and the verdict.
	var total: int = _manifest_ids().size()
	var accounted: int = n_composed + n_in_dispatcher + n_no_naming_scene + n_live + n_allowlisted + stranded.size()
	assert_eq(accounted, total,
		"the buckets do not sum: %d accounted against %d manifest ids — an id fell out of the walk and nothing would report it (composed %d · in-dispatcher %d · unnamed %d · live %d · allowlisted %d · stranded %d)" % [
			accounted, total, n_composed, n_in_dispatcher, n_no_naming_scene, n_live, n_allowlisted, stranded.size()])
	## \u26d4 AND THE VERDICT MUST HAVE A POPULATION. Everything skipping is the vacuous green this
	## partition exists to catch; the floor is on what REACHES the stranded test, not on the corpus.
	var reached: int = total - n_composed - n_in_dispatcher
	assert_gt(reached, 40,
		"only %d of %d ids reached the stranded test — the rest skipped as composed (%d) or already in the dispatcher (%d), so the assertion below is about almost nothing" % [reached, total, n_composed, n_in_dispatcher])

	assert_eq(stranded.size(), 0,
		"beds cued ONLY by cutscenes no dispatcher can play (%d): %s — the cue exists, so nothing reports it missing, and the bed still never sounds. DISPATCH CORPUS: %s. FORMS ATTRIBUTED (a floor): %s. FORMS THAT EXIST AND CANNOT BE ATTRIBUTED (also a floor): %s — a bed reached only through one of those strands here as a FALSE ALARM, so treat this list as candidates, not a verdict. A bed is dead only if no FOURTH form exists — the loop form was invisible here until 2026-09-11 and 20 scenes read as dead the whole time" % [stranded.size(), stranded, DISPATCH_ROOTS, DISPATCH_FORMS, UNATTRIBUTABLE_FORMS])
	assert_eq(revived.size(), 0,
		"pinned beds whose scene is now dispatched (%s) — the epilogue landed; delete the entries" % [revived])


## ⛔ THIS FILE IS THE SECOND CENSUS OF THE SAME SET, AND I WROTE IT WITHOUT
## KNOWING THE FIRST EXISTED. test_unreachable_music_is_pinned (2026-09-09)
## already pinned all ten — the seven ambient beds AND the three cutscene ones —
## with the git provenance proving them stillborn rather than superseded, and
## with the two-manifest mechanism spelled out. Its header even records the
## mistake I then made twice today: "my first pass called those three REACHABLE
## because the literal appears in OverworldScene — conflating 'this key appears
## in code' with 'this manifest entry is reachable'."
##
## 🔑 SO THE LISTS ARE TIED TOGETHER RATHER THAN ONE BEING DELETED. That file is
## the AUTHORITY for which beds are unreachable: it carries the evidence and the
## decision framing for struktured. This file carries the reachability MODEL —
## composed families, the brief pre-flight, shadowing, stranded cues — which is
## a different job on a wider corpus. Deleting either loses something.
##
## What must never happen again is the two drifting: my own guard reported 4,
## then 5, against a file that had said 7 since September, and nothing compared
## them. Now nothing CAN: this arm fails the moment they disagree, in either
## direction, so a future wrong count reds instead of being published.
const PEER_GUARD := "res://test/unit/test_unreachable_music_is_pinned.gd"


func _peer_pins() -> Array[String]:
	var src: String = FileAccess.get_file_as_string(PEER_GUARD)
	assert_gt(src.length(), 2000,
		"SCOPE control: %s read back %d chars — if it was renamed or retired, this agreement arm is measuring nothing and must be re-pointed, not deleted" % [PEER_GUARD, src.length()])
	var out: Array[String] = []
	for name in ["KNOWN_UNREACHABLE_CUTSCENE_TRACKS", "KNOWN_UNREACHABLE_AMBIENT_TRACKS", "KNOWN_UNREACHABLE_FORMER_AMBIENT_TRACKS", "KNOWN_UNREACHABLE_CHARACTER_THEMES"]:
		var at: int = src.find(name)
		assert_gt(at, 0, "SCOPE control: %s no longer declares %s" % [PEER_GUARD, name])
		if at < 0:
			continue
		## The declaration is `const NAME: Array[String] = [` — the type carries
		## its own brackets, so anchor on the assignment, not the first "[".
		var open_b: int = src.find("= [", at)
		var close_b: int = src.find("\n]", open_b)
		var block: String = src.substr(open_b, close_b - open_b)
		var re := RegEx.new()
		re.compile("\"([a-z0-9_]+)\"")
		for m in re.search_all(block):
			if not out.has(m.get_string(1)):
				out.append(m.get_string(1))
	out.sort()
	return out


func test_this_pin_agrees_with_the_older_census() -> void:
	var peer: Array[String] = _peer_pins()
	assert_gt(peer.size(), 5,
		"SCOPE control: parsed only %d pins from the peer guard — the `Array[String]` type annotation contains a bracket and broke an earlier parse of mine, yielding a silent zero" % peer.size())

	var mine: Array[String] = []
	for k in KNOWN_UNREACHED.keys():
		mine.append(str(k))
	mine.sort()

	var only_mine: Array[String] = []
	for k in mine:
		if not peer.has(k):
			only_mine.append(k)
	var only_peer: Array[String] = []
	for k in peer:
		if not mine.has(k):
			only_peer.append(k)

	assert_eq(only_mine.size(), 0,
		"this file pins beds the older census does not (%s) — one of the two is wrong about the same question; reconcile them rather than letting a reader find both" % [only_mine])
	assert_eq(only_peer.size(), 0,
		"the older census pins beds this file calls reached (%s) — that is the direction that cost two wrong counts today, because a smaller number looks like progress" % [only_peer])


func test_the_set_of_unreached_beds_has_not_changed() -> void:
	var text: String = _consumer_text()
	var mraw: String = FileAccess.get_file_as_string("res://data/monsters.json")
	var mdoc: Dictionary = JSON.parse_string(mraw) as Dictionary
	var monsters: Dictionary = mdoc.get("monsters", mdoc)
	assert_gt(monsters.size(), 50, "SCOPE control: parsed %d monsters" % monsters.size())

	var unreached: Array[String] = []
	for id in _manifest_ids():
		if not _is_reached(id, text, monsters):
			unreached.append(id)
	unreached.sort()

	var added: Array[String] = []
	for id in unreached:
		if not KNOWN_UNREACHED.has(id):
			added.append(id)
	## ⛔ TWO CAUSES LOOK IDENTICAL HERE and the message used to name only one. A
	## pin drops out of `unreached` because the bed got WIRED — or because the
	## track was DELETED from the manifest entirely, which cowir-adhoc calls
	## inert-by-deletion. Measured 2026-09-11 by removing ambient_ocean: caught,
	## but told to "delete the entries so they are covered like the rest", which
	## is the right action for the wrong reason and sends the reader looking for
	## a consumer that was never added.
	var ids_now: Dictionary = {}
	for id in _manifest_ids():
		ids_now[id] = true
	var wired: Array[String] = []
	var deleted: Array[String] = []
	for id in KNOWN_UNREACHED.keys():
		var k: String = str(id)
		if unreached.has(k):
			continue
		if ids_now.has(k):
			wired.append(k)
		else:
			deleted.append(k)

	assert_eq(added.size(), 0,
		"authored beds that NOTHING reaches and that are not pinned (%d): %s — a track was added to the manifest with no consumer, which is silence nobody will notice" % [added.size(), added])
	assert_eq(wired.size(), 0,
		"pinned beds that ARE now reached (%s) — they were wired; delete the entries so they are covered like the rest" % [wired])
	assert_eq(deleted.size(), 0,
		"pinned beds that are no longer IN THE MANIFEST (%s) — the track was deleted, not wired. Delete the pin here AND check the peer census, the brief in tools/music_prompts.json, and whether the OGG went with it" % [deleted])


func test_no_ambient_key_is_built_by_concatenation() -> void:
	## ⛔ KNOWN_UNREACHED RESTS ON A LITERAL CENSUS, WHICH A DERIVED KEY EVADES. The four
	## remaining ambient_* entries are declared "no consumer in PLAY" because no play_ambient call
	## names them. That is a fact about today's source, not a property anything enforced —
	## `play_ambient("ambient_" + world)` would make all four reachable and leave the declaration
	## silently false, which is the verdict @struktured would delete 6.91 MB of authored audio on.
	##
	## @cowir-battle's third shape (MISSING READ · DATA COPY · DERIVED KEY): the read never spells
	## the key, so widening a text search only adds comments and moves you further from the answer.
	## @cowir-autogrind retracted a claim of exactly this kind tonight and named the worst version
	## — not a wrong message, a wrong message with a GREEN GUARD under it. This is the guard.
	##
	## Measured 2026-09-17 before writing: 0 concatenated call sites, 0 `"ambient_" +` anywhere in
	## src/. The composed families that DO exist are declared in COMPOSED_FAMILIES above and are
	## world-suffix or location-id patterns; ambient is deliberately not among them, which is what
	## lets those four read as unreached rather than being blanket-excused.
	var src: String = _consumer_text()
	assert_gt(src.length(), 100000,
		"SCOPE control: the src walk read back %d chars — a zero-hit result below would be vacuous" % src.length())
	## ⛔ COUNT CALLS, NOT OCCURRENCES. `play_ambient(` matches its own DEFINITION, so a corpus that
	## had lost every call site would still satisfy a bare `contains` — and this is a CONTROL, whose
	## whole job is to fail when the scan cannot see a call. 11 call sites across 5 files today.
	var pa_all: int = src.count("play_ambient(")
	var pa_defs: int = src.count("func play_ambient(")
	assert_gt(pa_all - pa_defs, 0,
		"CONTROL: %d play_ambient occurrence(s) and %d of them are definitions — the scan sees no CALL, so it cannot detect a concatenated one either" % [pa_all, pa_defs])

	var bad: Array[String] = []
	var re := RegEx.create_from_string("play_ambient\\(\\s*\"[^\"]*\"\\s*\\+")
	for m in re.search_all(src):
		bad.append(m.get_string(0))
	var built := RegEx.create_from_string("\"ambient_?\"\\s*\\+")
	for m in built.search_all(src):
		bad.append(m.get_string(0))
	assert_eq(bad.size(), 0,
		"an ambient key is built by concatenation (%d): %s — every entry in KNOWN_UNREACHED was declared unreachable on a LITERAL census, so a composed key makes those declarations false without reddening anything else. Either add the family to COMPOSED_FAMILIES with its construction site, or retire the entries it now reaches." % [bad.size(), str(bad)])
