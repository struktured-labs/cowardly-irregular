extends GutTest

## `assets/sprites/jobs/` holds seven directories no job id can ever name — LoRA experiments
## (`*_sdxl`), separate artist drops (`*_artist`) and the aseprite sources. Nothing in `src/`
## references them and `HybridSpriteLoader` resolves a sheet by JOB ID, so no lookup can reach
## them. They were shipping in every build: 1.92 MB of art a player downloads and cannot see.
##
## That is small against a 321 MB desktop download and NOT small against the web build, whose
## pipeline hard-fails at its PCK_LIMIT (tools/deploy_web.sh) — headroom spent on art nothing loads.
##
## ⛔ THE DANGEROUS DIRECTION IS THE OTHER ONE. An over-broad filter ships a game with no party
## sprites, which is far worse than shipping spare ones, so the first arm below exists to fail
## loudly if a LIVE job's art is ever caught by these patterns.
const MANIFEST := "res://data/sprite_manifest.json"
const JOBS := "res://data/jobs.json"
const PRESETS := "res://export_presets.cfg"
const JOB_DIR := "res://assets/sprites/jobs"


func _job_ids() -> Array[String]:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(JOBS))
	var out: Array[String] = []
	if parsed is Dictionary:
		for k in parsed:
			out.append(str(k))
	elif parsed is Array:
		for e in parsed:
			if e is Dictionary and e.has("id"):
				out.append(str(e["id"]))
	return out


## Every preset's exclude_filter, as a list of {preset, patterns}. Read from the real file:
## a guard that models the filter it is checking proves nothing about the shipped one.
func _exclude_filters() -> Array:
	var out: Array = []
	var text := FileAccess.get_file_as_string(PRESETS)
	var preset := "?"
	for line in text.split("\n"):
		var l := str(line).strip_edges()
		if l.begins_with("name="):
			preset = l.substr(5).replace("\"", "")
		elif l.begins_with("exclude_filter="):
			var inner := l.substr("exclude_filter=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
			var pats: Array[String] = []
			for p in inner.split(","):
				var s := str(p).strip_edges()
				if s != "":
					pats.append(s)
			out.append({"preset": preset, "patterns": pats})
	return out


func _excluded_by(patterns: Array, path: String) -> bool:
	for p in patterns:
		if path.matchn(str(p)):
			return true
	return false


func _dirs_under_jobs() -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(JOB_DIR)
	if d == null:
		return out
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if d.current_is_dir() and not n.begins_with("."):
			out.append(n)
		n = d.get_next()
	d.list_dir_end()
	out.sort()
	return out


## ⛔ THE SAFETY ARM. If this reds, a build ships without a party member's sprites.
func test_no_live_jobs_art_is_excluded_from_any_export() -> void:
	var filters := _exclude_filters()
	assert_gt(filters.size(), 0, "ANTI-VACUITY: no exclude_filter was parsed out of export_presets.cfg")
	var lost: Array = []
	var checked := 0
	for job in _job_ids():
		var probe := "assets/sprites/jobs/%s/idle.png" % job
		if not FileAccess.file_exists("res://" + probe):
			continue
		checked += 1
		for f in filters:
			if _excluded_by(f["patterns"], probe):
				lost.append("%s would be excluded from the %s export by one of its filters" % [probe, f["preset"]])
	assert_gt(checked, 4, "ANTI-VACUITY: only %d job sheets were probed — the arm must see the real roster" % checked)
	assert_eq(lost, [], "an export filter catches a LIVE job's sprites — that build ships a party with no art: %s" % [lost])


## Every directory under jobs/ that no job id names must be excluded from EVERY preset. One
## preset missing it is how the web build (the one with a hard pck cap) keeps the payload.
func test_no_unloadable_sprite_dir_ships_in_any_export() -> void:
	var jobs := _job_ids()
	var filters := _exclude_filters()
	var shipped: Array = []
	var dead_dirs := 0
	for dir_name in _dirs_under_jobs():
		if jobs.has(dir_name):
			continue
		dead_dirs += 1
		var probe := "assets/sprites/jobs/%s/idle.png" % dir_name
		for f in filters:
			if not _excluded_by(f["patterns"], probe):
				shipped.append("%s/ is not excluded from the %s export — no job id can load it" % [dir_name, f["preset"]])
	assert_gt(dead_dirs, 0,
		"ANTI-VACUITY: no unloadable sprite dir exists any more, so this guard is defending nothing — check whether the filters are still earning their place")
	assert_eq(shipped, [], "a sprite dir no job can load is still in a player's download: %s" % [shipped])


## A LOOSE png directly under jobs/ is a master sheet, not a job. `assets/sprites/jobs/fighter.png`
## is the artist's 4x6 grid of 256px frames the per-animation files were cut from — 3.58 MB as an
## imported texture, referenced by nothing but the ledger's provenance pin.
##
## ⛔ IT MUST BE EXCLUDED BY EXACT PATH. `assets/sprites/jobs/*.png` reads like the right glob and
## ALSO matches `assets/sprites/jobs/fighter/idle.png`, because `*` spans `/` — which ships a game
## with no Fighter. The safety arm above catches that; this one requires the exclusion to exist.
func test_loose_master_sheets_under_jobs_do_not_ship() -> void:
	var filters := _exclude_filters()
	var shipped: Array = []
	var loose := 0
	var d := DirAccess.open(JOB_DIR)
	assert_not_null(d, "jobs dir must open")
	if d == null:
		return
	d.list_dir_begin()
	var n := d.get_next()
	while n != "":
		if not d.current_is_dir() and n.ends_with(".png"):
			loose += 1
			var probe := "assets/sprites/jobs/%s" % n
			for f in filters:
				if not _excluded_by(f["patterns"], probe):
					shipped.append("%s is in the %s download — a master sheet no job id can load" % [probe, f["preset"]])
		n = d.get_next()
	d.list_dir_end()
	assert_gt(loose, 0,
		"ANTI-VACUITY: no loose png sits under jobs/ any more, so this arm guards nothing — check whether its filter is stale")
	assert_eq(shipped, [], "a master sheet ships to players: %s" % [shipped])


## The manifest registers four of these dirs as `sheets` entries. That is provenance, not a
## route — but it is also how a reader concludes they are live, so the claim is pinned here.
func test_the_registered_experiment_sheets_are_not_job_ids() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	assert_true(parsed is Dictionary, "sprite_manifest.json must parse")
	var sheets: Dictionary = parsed.get("sheets", {}) if parsed is Dictionary else {}
	assert_gt(sheets.size(), 0, "ANTI-VACUITY: no sheets registered")
	var jobs := _job_ids()
	var non_job := 0
	for k in sheets:
		if not jobs.has(str(k)):
			non_job += 1
	assert_gt(non_job, 0,
		"every sheets entry is now a job id — the experiment registrations are gone, so the export filters for them may be stale")
	assert_gt(sheets.size() - non_job, 4,
		"only %d sheets entries are real job ids — the roster cannot have shrunk that far, so this arm is measuring the wrong thing" % (sheets.size() - non_job))


## Loose art in ui/ and backgrounds/ is loaded by its full path. A picture no script or data file names cannot be shown:
## title_key_art.png was the biggest image in the web download (689 KB) and nothing has ever loaded it.
const LOOSE_ART_DIRS := ["assets/sprites/ui", "assets/sprites/backgrounds"]


func _everything_that_can_name_art() -> String:
	var parts: PackedStringArray = [FileAccess.get_file_as_string("res://project.godot")]
	var todo: Array[String] = ["res://src", "res://data"]
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for d in DirAccess.get_directories_at(dir):
			todo.append(dir.path_join(d))
		for f in DirAccess.get_files_at(dir):
			## The ledger pins every picture's bytes, shown or not.
			if f.get_extension() in ["gd", "json", "tscn", "tres"] and f != "artist_sprite_ledger.json":
				parts.append(FileAccess.get_file_as_string(dir.path_join(f)))
	return "\n".join(parts)


func test_loose_art_ships_exactly_when_something_names_it() -> void:
	var named := _everything_that_can_name_art()
	var filters := _exclude_filters()
	assert_gt(filters.size(), 0, "ANTI-VACUITY: no exclude_filter was parsed")
	var wasted: Array = []
	var lost: Array = []
	var live := 0
	var dead := 0
	for dir in LOOSE_ART_DIRS:
		for f in DirAccess.get_files_at("res://" + dir):
			if f.get_extension() != "png":
				continue
			var path: String = "%s/%s" % [dir, f]
			var used: bool = named.contains("res://" + path)
			live += int(used)
			dead += int(not used)
			for e in filters:
				var out: bool = _excluded_by(e["patterns"], path)
				if used and out:
					lost.append("%s is loaded, and the %s export leaves it out" % [path, e["preset"]])
				elif not used and not out:
					wasted.append("%s is in the %s download, and nothing loads it" % [path, e["preset"]])
	assert_gt(live, 9, "ANTI-VACUITY: the art that is used was seen")
	assert_gt(dead, 0, "ANTI-VACUITY: no unused picture is left, so the filters for them may be stale")
	assert_eq(lost, [], "a build would show a missing picture: %s" % [lost])
	assert_eq(wasted, [], "exclude it by exact path in every preset, or load it: %s" % [wasted])
