extends GutTest

## Artist-collab transparency ratchet: every overworld walk sheet on disk
## (jobs + NPCs) must be registered in sprite_manifest.json with a tier tag,
## and every registered entry must resolve on disk. The 26 npc sheets and
## 9 advanced/meta job sheets shipped untracked before this audit — AI-vs-
## artist provenance is a core pillar (the artist has approval rights on
## what ships, so untracked AI sheets are a policy hole, not just tidiness).

const GdSource := preload("res://test/unit/helpers/gd_source.gd")
const HybridSpriteLoaderScript := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const MANIFEST_PATH := "res://data/sprite_manifest.json"
const VALID_TIERS := ["T0", "T1", "T2", "T3"]

## section name -> disk root holding <name>/overworld.png dirs
const SHEET_ROOTS := {
	"overworld_player_sheets": "res://assets/sprites/jobs",
	"overworld_npc_sheets": "res://assets/sprites/npcs",
}


func _load_manifest() -> Dictionary:
	var file = FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	assert_not_null(file, "sprite_manifest.json must open")
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Dictionary, "manifest root must be a Dictionary")
	return parsed if parsed is Dictionary else {}


func _disk_sheet_names(root: String) -> Array:
	var names: Array = []
	var dir = DirAccess.open(root)
	assert_not_null(dir, "sheet root must open: %s" % root)
	for sub in dir.get_directories():
		# FileAccess, not ResourceLoader: a deleted PNG keeps its .ctex, so ResourceLoader.exists
		# enumerates sheets that are gone and this whole audit runs against a phantom corpus.
		if FileAccess.file_exists("%s/%s/overworld.png" % [root, sub]):
			names.append(sub)
	return names


## Sections this file does NOT audit, and WHY. Without this the omission is invisible: the loops
## simply never visit them and every test passes. Measured 2026-09-11 -- overworld_monster_sheets
## was unaudited and nothing said so.
##
## The reason is structural, not neglect: SHEET_ROOTS entries are DIRECTORY-per-sheet
## (<root>/<name>/overworld.png) and _disk_sheet_names walks get_directories(). A FLAT section
## (<root>/<name>.png) cannot be walked that way. Declared here rather than omitted, and EARNED by
## the test below -- an entry claiming "flat" whose paths are not flat refuses.
const FLAT_LAYOUT_SECTIONS := {
	"overworld_monster_sheets": "res://assets/sprites/monsters/overworld",
}


## ⚠️ THE FLAT SECTION IS AUDITED AND ONLY HALF CONSUMED, and this paragraph said something
## stronger until 2026-09-16. It read: "has ZERO readers in src/ ... registering a monster sheet
## there wires NOTHING." That was measured on 2026-09-11 and TRUE THEN; it is false now, because
## HybridSpriteLoader.overworld_monster_geometry() gives the section its first reader and
## RoamingMonster takes frame size, column count and the walk_* ROW MAPPING from it.
##
## ⛔ THE HALF THAT IS STILL TRUE IS THE HALF THAT MATTERS HERE: the PATH is still composed and
## never read from the manifest, so registering an entry still wires no ART. Geometry yes, reach no.
## The arm below is unaffected and everything after this paragraph still holds.
##
## 🔑 A SECOND DECLARER OF ONE FACT, AND NEITHER NAMED THE OTHER (cowir-music, 2026-09-16: "a
## self-retiring pin protects the fact; it does not tell you how many pins the fact has"). The other
## declaration lives in data/sprite_manifest.json's `_section_provenance`, and when the section
## gained a reader my own census retired that entry automatically — while THIS one, being prose in
## another file, went stale silently. A symbol-built radius cannot find it: a declaration about a
## manifest section shares no code symbol with the guard that declares it differently
## (cowir-cutscenes). So the claim is pinned by an arm below rather than left as a sentence.
##
## The game resolves overworld monster art by COMPOSED PATH:
##   RoamingMonster / MasteriteEncounter   "res://assets/sprites/monsters/overworld/%s.png" % monster_id
## So the audit above proves provenance, NOT reachability, and a reader is entitled to assume it
## proves both. This arm checks the property that actually decides whether a player sees the art:
## the FILENAME must match a monster id, because that is the whole contract. 85 of 85 reachable at
## authoring; the direction it defends is dead art accumulating unnoticed, which no other arm sees.
## ⚠️ THE RULE BELOW IS THE CODE'S, NOT THIS FILE'S. The reachability arm depends on the sheet's
## FILENAME being exactly the monster id, and that is true only because two consumers compose the
## path that way -- inline, in both, with no shared helper (NPCs have HybridSpriteLoader
## .npc_overworld_path; monsters have nothing). A guard that restates the convention is a THIRD copy:
## change the template and the game loses every roaming monster's art while the guard stays green.
## So the template is read OUT of the consumers and the arm below is checked against what it finds.
const MONSTER_PATH_CONSUMERS: Array[String] = [
	"res://src/exploration/RoamingMonster.gd",
	"res://src/exploration/MasteriteEncounter.gd",
	"res://src/cutscene/CutsceneActor.gd",
]


func test_the_stripper_has_work_to_do_on_the_real_consumers() -> void:
	var checked := 0
	for path in MONSTER_PATH_CONSUMERS:
		var raw := FileAccess.get_file_as_string(path)
		assert_ne(raw, "", "%s is readable" % path)
		assert_true(raw.contains("#"),
			"ANTI-VACUITY: %s holds no comment at all, so the stripper cannot be shown to do anything here" % path)
		var stripped: String = GdSource.split(raw)["code"]
		assert_lt(stripped.length(), raw.length(),
			"the stripper removed NOTHING from %s — it is a no-op on the corpus the arms actually scan" % path)
		assert_false(stripped.contains("##"),
			"a ## doc comment survived stripping in %s" % path)
		checked += 1
	assert_eq(checked, MONSTER_PATH_CONSUMERS.size(),
		"every declared consumer was examined — a loop that visits nothing proves nothing")


func _composed_monster_templates() -> Dictionary:
	var re := RegEx.new()
	re.compile("\"(res://assets/sprites/monsters/overworld/[^\"]*)\"")
	var found := {}
	for path in MONSTER_PATH_CONSUMERS:
		var src := GdSource.code_of(path)
		if src == "":
			continue
		var m := re.search(src)
		if m != null:
			found[path] = m.get_string(1)
	return found


## ⚠️ MONSTER_PATH_CONSUMERS IS A HAND-LIST, which is the one shape that agrees with itself. The arm
## below reads the template out of those two files -- but a THIRD file composing its own overworld
## path is invisible to it, and a third file is exactly how a divergence arrives. So the list is
## checked against a derived sweep of src/: the hand-list stays (it is the premise, and deriving the
## premise from the thing under test is how a corpus drains to empty and passes), and this arm makes
## it impossible for the list to be WRONG without saying so.
## ⛔ STRIPPING IS SAFE HERE BY CONTENT, NOT BY LANGUAGE — so watch the content. A triple-quoted
## region means DOCUMENTATION only until someone ASSIGNS it to a name; assigned ones are shipping
## text (cowir-ai found exactly that in DialoguePrompts' grammar constants). ⚠️ THE TEST IS NOT AN
## OPERATOR LIST: assigned, returned, concatenated, interpolated and passed-as-argument are all
## content. The predicate that covers every form is IS THERE CODE BEFORE THE QUOTE on the opener
## line (cowir-controller/cowir-autogrind); documentation opens the line. ⛔ NO COUNT HERE ON
## PURPOSE — I wrote '4' from an assignment-only pattern, corrected to '5' when the returned form
## surfaced, and the fleet's prefix test then found 6. Three numbers in one hour, each from a
## narrower predicate than the last, and a count in a comment cannot be re-derived by its reader.
## ⛔ SO THIS ARM DOES NOT COUNT REGIONS AT ALL. It counts the NEEDLE, raw and stripped, and
## asserts nothing real is lost — which is correct whatever the region count turns out to be and
## whichever discriminator is fashionable. A count needs a right predicate; a loss measurement
## needs none. That is the whole reason to prefer it here.
func test_stripping_loses_no_real_consumer() -> void:
	var files := _walk_gd("res://src")
	assert_gt(files.size(), 0, "CONTROL: the sweep read something")
	var raw_hits := []
	var stripped_hits := []
	for path in files:
		var raw := FileAccess.get_file_as_string(path)
		if raw.contains("assets/sprites/monsters/overworld/"):
			raw_hits.append(path)
		if GdSource.split(raw)["code"].contains("assets/sprites/monsters/overworld/"):
			stripped_hits.append(path)
	assert_gt(raw_hits.size(), 0, "CONTROL: the needle exists in src/ at all — otherwise this compares two empty sets")
	var lost := []
	for h in raw_hits:
		if not stripped_hits.has(h):
			lost.append(h)
	assert_eq(lost.size(), 0,
		"stripping removed an overworld monster path that was NOT in a comment — an assigned triple-quoted region is shipping CONTENT, and deleting it makes a real consumer read as absent:\n" + "\n".join(lost))


func test_no_other_file_composes_an_overworld_monster_path() -> void:
	var found := _walk_gd("res://src")
	assert_gt(found.size(), 0, "CONTROL: the src sweep read something — an empty walk agrees with any list")
	var composers := []
	for path in found:
		var src := GdSource.code_of(path)
		if src.contains("assets/sprites/monsters/overworld/"):
			composers.append(path)
	composers.sort()
	var declared := PINNED_CONSUMERS_SORTED()
	assert_eq(composers, declared,
		"src/ composes overworld monster paths in a different set of files than MONSTER_PATH_CONSUMERS names — a file outside the list is never checked for template drift:\n  found:    %s\n  declared: %s" % [composers, declared])


func PINNED_CONSUMERS_SORTED() -> Array:
	var out := []
	for c in MONSTER_PATH_CONSUMERS:
		out.append(c)
	out.sort()
	return out


func _walk_gd(dir_path: String, acc: Array = []) -> Array:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return acc
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		var full := dir_path + "/" + f
		if dir.current_is_dir():
			if not f.begins_with("."):
				_walk_gd(full, acc)
		elif f.ends_with(".gd"):
			acc.append(full)
		f = dir.get_next()
	dir.list_dir_end()
	return acc


func test_the_overworld_monster_template_is_what_this_file_assumes() -> void:
	var found := _composed_monster_templates()
	assert_eq(found.size(), MONSTER_PATH_CONSUMERS.size(),
		"a consumer stopped composing an overworld monster path — the reachability arm's premise is gone, not merely unmet: %s" % [found])
	var values := []
	for k in found:
		values.append(found[k])
		# The arm below matches STEM to monster id. That holds only for <root>/%s.png exactly.
		assert_eq(found[k], "res://assets/sprites/monsters/overworld/%s.png",
			"%s composes a path this file's reachability arm cannot model; update BOTH or the arm lies" % k)
	# Two inline copies with no shared helper: they can drift apart silently.
	for v in values:
		assert_eq(v, values[0], "the two consumers compose DIFFERENT paths — one family of monsters is loading from somewhere this file never checks: %s" % [found])


## ⚠️ EVERY OTHER ARM IN THIS FILE IS A REGISTER CLAIM. They compare strings — a filename against a
## monster id, a template against a literal in source — and a string comparison cannot see a sheet
## that is ON DISK but did not IMPORT. That sheet renders NOTHING in game while every arm above stays
## green, because ResourceLoader reads the import cache and DirAccess reads the filesystem. This arm
## asks the question the player's machine asks: does the path the consumers build actually resolve?
func test_the_composed_path_actually_resolves_for_every_monster_with_art() -> void:
	var found := _composed_monster_templates()
	assert_gt(found.size(), 0, "no template to test — the premise arm above explains why")
	var template: String = found[found.keys()[0]]

	var root := "res://assets/sprites/monsters/overworld"
	var dir := DirAccess.open(root)
	assert_true(dir != null, "the flat root is readable")
	var on_disk := []
	for f in dir.get_files():
		if f.ends_with(".png"):
			on_disk.append(f.trim_suffix(".png"))
	assert_gt(on_disk.size(), 0, "the sweep found sheets — an empty root passes everything")

	var unresolved := []
	for id in on_disk:
		if not ResourceLoader.exists(template % id):
			unresolved.append(id)
	# ⛔ ALL failing means the tree is UNIMPORTED, not that the art is broken. Say which, or this
	# arm sends the next reader to look for 85 corrupt PNGs that are fine.
	if unresolved.size() == on_disk.size():
		assert_true(false,
			"NONE of %d sheets resolve through ResourceLoader — this tree is unimported, not broken. Run: XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --audio-driver Dummy --import" % on_disk.size())
	else:
		assert_eq(unresolved.size(), 0,
			"these sheets sit on disk but do NOT resolve through the loader — they render nothing in game while every string-comparison arm in this file passes:\n" + "\n".join(unresolved))


func test_every_flat_sheet_is_reachable_by_some_monster_id() -> void:
	var raw := FileAccess.get_file_as_string("res://data/monsters.json")
	var parsed: Variant = JSON.parse_string(raw)
	assert_true(parsed is Dictionary, "monsters.json parses")
	var ids: Dictionary = parsed as Dictionary
	assert_gt(ids.size(), 50, "control: the id corpus is real, not an empty dict passing vacuously")

	# ⚠️ THE SHEET VOCABULARY, NOT THE WORLD VOCABULARY. World 5 is "digital" to sprites and
	# "futuristic" to data/field_elites.json and the audio map. Deriving from field_elites read as
	# rigorous -- a real file, no typed list -- and rejected a correctly named <id>_digital sheet as
	# dead art while accepting an <id>_futuristic one the loader will never ask for. The authority is
	# the constant the loader itself indexes; see test_world_suffix_vocabulary_regression for the split.
	var worlds: Array = []
	for suffix in HybridSpriteLoaderScript.WORLD_SUFFIXES:
		if str(suffix) != "":
			worlds.append(str(suffix))
	assert_gt(worlds.size(), 0, "control: suffixes read from HybridSpriteLoader.WORLD_SUFFIXES, not an empty set")

	var unreachable: Array = []
	var checked := 0
	for section in FLAT_LAYOUT_SECTIONS:
		var root: String = FLAT_LAYOUT_SECTIONS[section]
		var dir := DirAccess.open(root)
		if dir == null:
			continue
		for f in dir.get_files():
			if not f.ends_with(".png"):
				continue
			checked += 1
			var stem := f.trim_suffix(".png")
			if ids.has(stem):
				continue
			var matched := false
			for w in worlds:
				if stem.ends_with("_" + str(w)) and ids.has(stem.trim_suffix("_" + str(w))):
					matched = true
					break
			if not matched:
				unreachable.append("%s/%s" % [root, f])
	assert_gt(checked, 0, "the sweep visited sheets — a flat root that walks nothing passes everything")
	assert_eq(unreachable.size(), 0,
		"overworld monster art is loaded by FILENAME (overworld/<monster_id>.png), so a sheet whose name matches no monster id can never be drawn — it is dead weight in the export:\n" + "\n".join(unreachable))


func test_flat_layout_sections_really_are_flat() -> void:
	# The exemption must be EARNED. Without this, FLAT_LAYOUT_SECTIONS is a suppression list that
	# would excuse any section someone wanted out of the audit.
	var manifest := _load_manifest()
	var wrong: Array = []
	for section in FLAT_LAYOUT_SECTIONS:
		var entries = manifest.get(section, {})
		assert_true(entries is Dictionary and not entries.is_empty(),
			"FLAT_LAYOUT_SECTIONS names '%s', which the manifest does not populate -- the entry excuses nothing" % section)
		for name in entries:
			var path := str(entries[name].get("path", ""))
			if path.ends_with("/overworld.png"):
				wrong.append("%s/%s is directory-per-sheet (%s) and belongs in SHEET_ROOTS" % [section, name, path])
	assert_eq(wrong, [], "a section declared FLAT holds directory-per-sheet paths: %s" % str(wrong))


## SHEET_ROOTS is the subject of every loop in this file, and draining it left all three tests GREEN
## (measured 2026-09-11, both magnitudes). The manifest is the independent register: every section
## it declares whose name matches the overworld-sheet shape must be audited here, so removing a
## root leaves its section unclassified rather than simply unvisited.
func test_every_overworld_manifest_section_is_audited() -> void:
	var manifest := _load_manifest()
	assert_gt(manifest.size(), 3, "CONTROL: manifest parsed %d sections -- a short read makes the sweep below free" % manifest.size())
	var unaudited: Array = []
	for section in manifest:
		if not (section is String) or not section.ends_with("_sheets"):
			continue
		if not str(section).begins_with("overworld_"):
			continue
		if not SHEET_ROOTS.has(section) and not FLAT_LAYOUT_SECTIONS.has(section):
			unaudited.append(section)
	assert_eq(unaudited, [],
		("a manifest section of overworld sheets is not in SHEET_ROOTS, so nothing in this file " +
		 "audits it -- disk and manifest can diverge there in silence: %s") % str(unaudited))


func test_every_disk_overworld_sheet_is_registered_with_tier() -> void:
	var manifest := _load_manifest()
	for section in SHEET_ROOTS:
		var entries = manifest.get(section, {})
		assert_true(entries is Dictionary and not entries.is_empty(),
			"manifest must have a populated '%s' section" % section)
		for name in _disk_sheet_names(SHEET_ROOTS[section]):
			assert_true(entries.has(name),
				"%s/%s/overworld.png is on disk but unregistered in %s — every AI sheet needs provenance tracking" % [SHEET_ROOTS[section], name, section])
			if entries.has(name):
				var tier = str(entries[name].get("tier", ""))
				assert_true(tier in VALID_TIERS,
					"%s entry '%s' needs a valid tier (got '%s') — T1=AI prototype, T2/T3=artist" % [section, name, tier])


func test_every_registered_overworld_sheet_exists_on_disk() -> void:
	var manifest := _load_manifest()
	for section in SHEET_ROOTS:
		var entries = manifest.get(section, {})
		for name in entries:
			var path = str(entries[name].get("path", ""))
			# This test is named "exists on disk" and asked ResourceLoader, which answers about the
			# IMPORT CACHE. Measured 2026-09-11: deleting monk/overworld.png and re-importing left
			# this GREEN -- --import rebuilds artifacts from bytes on disk but does not reap an
			# orphan, so load()/ResourceLoader.exists serve a sheet whose source is gone. The
			# premise here was already right (it iterates the manifest, every registered entry by
			# name); only the reader was wrong, and the two are independent.
			# GUT runs against the source tree, never an export, so FileAccess is the correct
			# authority -- do not "fix" this back for exported-build compatibility.
			assert_true(FileAccess.file_exists(path),
				"%s entry '%s' points at missing asset %s — stale manifest entry" % [section, name, path])


func test_registered_paths_match_naming_convention() -> void:
	# Entry key must equal the sheet's directory name — the loaders resolve
	# by convention (npcs/<archetype>/overworld.png), so a drifted key is a
	# silently-wrong provenance record.
	var manifest := _load_manifest()
	for section in SHEET_ROOTS:
		var entries = manifest.get(section, {})
		for name in entries:
			var expected = "%s/%s/overworld.png" % [SHEET_ROOTS[section], name]
			assert_eq(str(entries[name].get("path", "")), expected,
				"%s entry '%s' path must follow the <root>/<name>/overworld.png convention" % [section, name])


## ⛔ THE PARAGRAPH ABOVE IS PINNED, BECAUSE ITS PREDECESSOR WENT STALE FOR FIVE DAYS AND NOTHING
## NOTICED. It claimed `overworld_monster_sheets` had zero readers; a commit on 2026-09-16 gave it
## one, and the sentence kept telling the next reader the opposite. Prose about a fact ages; an
## assert about the same fact cannot.
##
## Both halves are pinned, and they move in opposite directions on purpose:
##   the section IS read for GEOMETRY   -> reds if that reader disappears and the note is now wrong
##   the PATH is still COMPOSED         -> reds if the manifest becomes the route, which would make
##                                         "registering wires no art" false too
func test_the_note_about_this_section_is_still_true() -> void:
	const GdSource := preload("res://test/unit/helpers/gd_source.gd")
	var loader: String = GdSource.code_of("res://src/battle/sprites/HybridSpriteLoader.gd")
	assert_gt(loader.length(), 1000, "PRECONDITION: HybridSpriteLoader must be readable and stripped")
	assert_true(loader.contains("\"overworld_monster_sheets\""),
		("the note above says this section HAS a reader — it no longer does, so the note is wrong in "
		+ "the other direction now. Restore the reader or rewrite the paragraph."))

	var roamer: String = GdSource.code_of("res://src/exploration/RoamingMonster.gd")
	assert_true(roamer.contains("overworld_monster_geometry("),
		"the note names RoamingMonster as the consumer of that geometry and it no longer asks for it")

	# The other half: the PATH must still be composed, or "registering an entry wires no art" is false.
	assert_true(roamer.contains("\"res://assets/sprites/monsters/overworld/%s.png\""),
		("the note says the path is COMPOSED rather than read from the manifest. If the manifest has "
		+ "become the route, registering an entry now DOES wire art and the paragraph must say so."))
	assert_false(roamer.contains("overworld_monster_sheets"),
		("RoamingMonster now names the section directly — it takes geometry through the loader's owner "
		+ "precisely so there is one reader, and a second one makes the note's 'geometry yes, reach no' "
		+ "split harder to state than it is worth."))
