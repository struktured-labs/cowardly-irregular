extends GutTest

## Full-manifest loop-agreement ratchet (2026-07-16).
##
## Every track that ships must have its .import `loop` flag agree with
## the manifest's `loop` key. Rationale is the same as the monster-track
## ratchet (test_battle_monster_import_loop_matches_manifest.gd): the
## runtime path _try_play_from_manifest overrides the .import loop with
## the manifest value, but other code paths (like _start_monster_music)
## bypass the manifest and load the OGG directly — .import then wins at
## runtime. The 2026-07-16 slime/bat regression was exactly this drift
## in the bypass path; extending the ratchet to the full manifest closes
## the same class of bug for every future new play-code path that skips
## the override.
##
## ⚠️ MEASURED 2026-09-09 — THE NAMED BYPASS IS DORMANT, NOT ACTIVE.
## The rationale above cites _start_monster_music as a path where .import wins.
## Grepped the consumer rather than trusting the comment (fleet rule, same day):
##   the comment is TRUE about the function — it builds "battle_%s.ogg" and
##   load()s it directly, never touching the manifest. Verified by reading it.
##   BUT it has exactly 10 call sites, all match arms inside play_music, and
##   play_music RETURNS on a manifest hit BEFORE reaching the match. All 10
##   keys (slime bat mushroom imp goblin brute skeleton wolf ghost snake) have
##   shipped files. So it cannot execute on the current corpus — on web either,
##   since none of those 10 match the Web preset's exclude patterns.
##
## That does NOT retire this ratchet, and the distinction matters: the function
## is a FALLBACK, not dead code. It fires the moment any of those 10 manifest
## entries loses its file — which is exactly when a loop-flag disagreement
## would start mattering. The guard defends a real class whose cited instance
## is currently asleep. Do not delete _start_monster_music, and do not read the
## 39 remaining allowlist entries as an ACTIVE runtime hazard; they are a
## design ruling awaiting struktured, and that is all.
##
## Two guarantees:
##   1. Any NEW mismatched track fails the gate on the first CI run.
##   2. Any KNOWN_LOOP_MISMATCHES entry that now agrees fails the gate
##      until it's removed from the snapshot — no stale allowlist drift.
##
## 2026-09-09: the 14 job_*_special entries LEFT this list because the
## question resolved itself. They are 1.9-5.3s fragments that a Limit Break
## plays over an ongoing battle, and _try_play_from_manifest classified a
## stinger by NAME ("stinger_" prefix), so all 14 took manifest loop=true and
## looped forever while the battle theme never returned. They now declare
## `stinger: true` and loop=false, which agrees with their .import. What is
## left below is genuinely still his call.
##
## The current snapshot covers the tracks whose loop semantics are a
## user design ruling (should victory theme loop? should job_special
## stingers keep playing after triggering? etc. — logged on
## struktured's open-questions list per cowir-main msg 2625). Once he
## rules and the two files are aligned per class, entries drop off.


const MANIFEST_PATH := "res://data/music_manifest.json"

## Snapshot of manifest.loop ≠ .import loop. Empty as of 2026-11-30: every
## previously-allowlisted track had its .import `loop` flag aligned to the
## manifest (the runtime-authoritative value via _try_play_from_manifest).
## Victory / game_over / credits / cutscene beds keep manifest loop=true;
## only the .import files moved, so the primary play path is unchanged.
## Remove an entry when the two files agree; add nothing without cowir-main sign-off.
const KNOWN_LOOP_MISMATCHES: Array[String] = [
]


func _read(p: String) -> String:
	var t: String = FileAccess.get_file_as_string(p)
	assert_ne(t, "", "Expected %s to be readable" % p)
	return t


func _import_loop_flag(ogg_res_path: String) -> String:
	## Read `loop=` from an .import file. Returns "true", "false", or "" if absent.
	var text: String = _read(ogg_res_path + ".import")
	for line in text.split("\n"):
		var stripped: String = line.strip_edges()
		if stripped.begins_with("loop="):
			return stripped.substr(len("loop=")).strip_edges().to_lower()
	return ""


func test_no_new_manifest_import_loop_drift() -> void:
	var text: String = _read(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary and parsed.has("tracks"),
		"music_manifest.json must parse into {tracks: {...}}")
	var tracks: Dictionary = parsed["tracks"]

	var actual_mismatches: Array[String] = []
	var checked: int = 0
	for key in tracks.keys():
		var k: String = str(key)
		var entry: Dictionary = tracks[k]
		var ogg_path: String = entry.get("file", "")
		if ogg_path == "":
			continue  # placeholder-only entries
		if not ogg_path.begins_with("res://"):
			ogg_path = "res://" + ogg_path
		var manifest_loop: bool = bool(entry.get("loop", false))
		var import_loop_str: String = _import_loop_flag(ogg_path)
		if import_loop_str == "":
			continue  # no loop line in .import — treat as separate concern
		var import_loop: bool = import_loop_str == "true"
		checked += 1
		if import_loop != manifest_loop:
			actual_mismatches.append(k)

	# Guarantee 1: no NEW drift.
	var known_set := {}
	for k in KNOWN_LOOP_MISMATCHES:
		known_set[k] = true
	var new_drift: Array[String] = []
	for k in actual_mismatches:
		if not known_set.has(k):
			new_drift.append(k)
	assert_eq(new_drift.size(), 0,
		"NEW manifest/import loop drift (%d): %s — runtime relies on _try_play_from_manifest override but any new bypass code path (like _start_monster_music) makes .import authoritative. Fix by aligning .import loop with manifest, OR add to KNOWN_LOOP_MISMATCHES with a documented reason." % [new_drift.size(), new_drift])

	# Guarantee 2: no snapshot rot — every allowlisted entry must still mismatch.
	var actual_set := {}
	for k in actual_mismatches:
		actual_set[k] = true
	var stale_allowlist: Array[String] = []
	for k in KNOWN_LOOP_MISMATCHES:
		if not actual_set.has(k):
			stale_allowlist.append(k)
	assert_eq(stale_allowlist.size(), 0,
		"KNOWN_LOOP_MISMATCHES entries that now AGREE — remove them from the allowlist (%d): %s" % [stale_allowlist.size(), stale_allowlist])

	assert_gt(checked, 100,
		"Sanity: expected 100+ tracks to be checked, got %d — manifest walk is broken" % checked)
