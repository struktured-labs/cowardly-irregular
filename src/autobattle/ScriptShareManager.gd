extends RefCounted
class_name ScriptShareManager

## ScriptShareManager — Export/import autobattle scripts and autogrind rules as JSON.
## Files go to user://script_exports/ for easy sharing between players.

## static var, not const, ONLY so tests can point it at a per-process dir: user:// keys by app name so all 24 worktrees share one, and fixed filenames there race between concurrent gates. Production default is unchanged and pinned by test_script_share.
static var EXPORT_DIR := "user://script_exports/"
const FILE_VERSION = 1
## Clipboard share codes: "COWIR1:" + base64(gzip(json)) — the only sharing path that works on web (user:// is IndexedDB) and survives a Discord paste.
const SHARE_CODE_PREFIX = "COWIR1:"
const SHARE_CODE_MAX_DECOMPRESSED = 262144


## Compact clipboard share code for one character's active script ("" if none).
static func encode_share_code(character_id: String) -> String:
	var script = AutobattleSystem.get_character_script(character_id)
	if script.is_empty():
		return ""
	var data = {
		"version": FILE_VERSION,
		"type": "autobattle_script",
		"character_id": character_id,
		"script": script,
	}
	var raw: PackedByteArray = JSON.stringify(data).to_utf8_buffer()
	var packed: PackedByteArray = raw.compress(FileAccess.COMPRESSION_GZIP)
	return SHARE_CODE_PREFIX + Marshalls.raw_to_base64(packed)


## Decode + validate a share code. Returns the export dict ({} on ANY failure —
## bad prefix, bad base64, bad gzip, bad JSON, or rules failing the grammar).
static func decode_share_code(code: String) -> Dictionary:
	var c := code.strip_edges()
	if not c.begins_with(SHARE_CODE_PREFIX):
		return {}
	## Clear FIRST. Without this a refusal for one reason can be explained with the PREVIOUS
	## import's reason — a confident wrong answer, which is worse than "no reason reported".
	last_import_errors = []
	var packed: PackedByteArray = Marshalls.base64_to_raw(c.substr(SHARE_CODE_PREFIX.length()))
	if packed.is_empty():
		return {}
	var raw: PackedByteArray = packed.decompress_dynamic(SHARE_CODE_MAX_DECOMPRESSED, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return {}
	var parsed = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	# One prefix, two payload types — validation branches per grammar
	var errs: Array = []
	match parsed.get("type"):
		"autobattle_script":
			errs = validate_imported_script(parsed.get("script", {}))
		"autogrind_rules":
			errs = validate_imported_autogrind_rules(parsed.get("rules", []))
		_:
			return {}
	if not errs.is_empty():
		## Kept for last_import_reason(), which both paste paths show: a code using a condition
		## this build lacks is well-formed and merely newer, not "not a valid share code".
		last_import_errors = errs
		push_warning("[SHARE] Share code rejected — %d invalid rule(s): %s" % [errs.size(), str(errs)])
		return {}
	return parsed

## Export a character's active autobattle script to a JSON file.
## Returns the file path on success, empty string on failure.
static func export_character_script(character_id: String) -> String:
	last_export_errors = []
	var script = AutobattleSystem.get_character_script(character_id)
	if script.is_empty():
		last_export_errors = ["%s has no autobattle script yet — build one in the editor first" % character_id]
		print("[SHARE] No script found for %s" % character_id)
		return ""

	var export_data = {
		"version": FILE_VERSION,
		"type": "autobattle_script",
		"character_id": character_id,
		"exported_at": Time.get_datetime_string_from_system(),
		"script": script,
	}

	var filename = "%s_autobattle.json" % character_id
	return _write_export(filename, export_data)


## Export all party autobattle scripts as a single bundle.
static func export_all_scripts(party: Array) -> String:
	last_export_errors = []
	var scripts: Dictionary = {}
	for member in party:
		if member is Combatant:
			var char_id = member.combatant_name.to_lower().replace(" ", "_")
			var script = AutobattleSystem.get_character_script(char_id)
			if not script.is_empty():
				scripts[char_id] = script

	if scripts.is_empty():
		last_export_errors = ["no party member has an autobattle script yet — there is nothing to bundle"]
		print("[SHARE] No scripts to export")
		return ""

	var export_data = {
		"version": FILE_VERSION,
		"type": "autobattle_bundle",
		"exported_at": Time.get_datetime_string_from_system(),
		"scripts": scripts,
	}

	var filename = "party_autobattle.json"
	return _write_export(filename, export_data)


## Export autogrind rules to a JSON file.
static func export_autogrind_rules() -> String:
	last_export_errors = []
	var rules = AutogrindSystem.get_autogrind_rules()
	if rules.is_empty():
		last_export_errors = ["there are no autogrind rules to export yet — add some in the editor first"]
		print("[SHARE] No autogrind rules to export")
		return ""

	var export_data = {
		"version": FILE_VERSION,
		"type": "autogrind_rules",
		"exported_at": Time.get_datetime_string_from_system(),
		"rules": rules,
	}

	var filename = "autogrind_rules.json"
	return _write_export(filename, export_data)


## Import a script/rules file. Returns a dict with "type" and content, or empty on failure.
## Tick 168: every failure mode now uses push_warning instead of
## print. Imports are player-driven (user picks a file to import
## a friend's autobattle script). When import silently fails, the
## player has no signal beyond "the script didn't appear" — no
## hint whether the file was missing, malformed, or wrong shape.
## push_warning surfaces in the editor warnings panel + CI test
## runs. Also added the missing root-Dictionary check (pre-fix
## a parsed-but-non-Dict root would crash on the typed assignment
## `var data: Dictionary = json.data` at the next line).
static func import_file(filename: String) -> Dictionary:
	## Clear FIRST, as decode_share_code does: a file that fails to OPEN has no rule errors, and
	## without this the caller would caption it with the previous import's reason.
	last_import_errors = []
	last_import_advisories = []
	## ⚠ THE REASONS DO NOT NAME THE FILE. Both display sites already do — the grid editor's
	## "Could not apply %s: %s" and the autogrind loop's "%s could not be read%s" — so embedding
	## it here printed it twice: "Could not apply party_autobattle.json: 'party_autobattle.json'
	## is not valid JSON". Found by RENDERING the refusal and reading it, which is the only way
	## that shows: every arm asserting the reason "names the file" passed, because it did.
	## A reason is a reason; the caller supplies the subject.
	## ⛔ EVERY `return {}` RECORDS A REASON. All five used to return with `last_import_errors`
	## empty while both callers ask for one. AutobattleGridEditor's share picker falls back to
	## "Could not apply <file> to <character>", which blames a character/script mismatch for what
	## is actually an unreadable or non-export file — and the character is not involved at any of
	## these exits. AutogrindUI's bulk loop renders the literal "(no reason recorded)".
	## The parser's own message and line number were computed here and handed only to
	## push_warning: the log the player never reads.
	var path = EXPORT_DIR + filename
	if not FileAccess.file_exists(path):
		## Reachable from the picker: `list_exports()` builds the row list, and the file can be
		## gone by the time the player presses accept.
		last_import_errors = ["it is not there any more — it may have been moved or deleted since the list was built"]
		push_warning("[SHARE] Import file not found: %s" % path)
		return {}

	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		last_import_errors = ["it is there but could not be opened for reading (%s)" % error_string(FileAccess.get_open_error())]
		push_warning("[SHARE] Import file exists but FileAccess.open failed: %s" % path)
		return {}

	var json_text = file.get_as_text()
	file.close()

	var json = JSON.new()
	if json.parse(json_text) != OK:
		## The one refusal a player can act on directly, and the one whose detail was most worth
		## keeping: a hand-edited share file gets the parser's message AND the line it gave up on.
		## +1 because JSON.get_error_line() is 0-BASED and every text editor the player will open
		## the file in is 1-based — measured: a one-line broken file reports line 0.
		last_import_errors = ["not valid JSON — %s (line %d)" % [json.get_error_message(), json.get_error_line() + 1]]
		push_warning("[SHARE] Import file '%s' JSON parse error: %s" % [filename, json.get_error_message()])
		return {}

	if not (json.data is Dictionary):
		## "list" rather than "Array": the likeliest shape here is a bare rules array that someone
		## copied out of the middle of an export, and the player is reading a status flash.
		var shape: String = "list" if json.data is Array else "single value"
		last_import_errors = ["valid JSON, but not an export — the top level is a %s, not an object" % shape]
		push_warning("[SHARE] Import file '%s' parsed but root is not a Dictionary — expected a script/bundle export" % filename)
		return {}

	var data: Dictionary = json.data
	if not data.has("type") or not data.has("version"):
		last_import_errors = ["no 'type'/'version' header — a .json in the export folder, but not a share export"]
		push_warning("[SHARE] Import file '%s' missing required 'type' or 'version' fields — not a valid export" % filename)
		return {}

	return data


## Why the last import was refused, for the UI to show. The appliers return bool and pushed the
## real reason to push_warning — the log the player never reads — so both paste paths said
## "Share code valid but could not apply", which is self-contradictory AND actionless while the
## rule index and the offending field were already computed one frame earlier.
static var last_import_errors: Array = []

## Rules that IMPORTED but will not fire for THIS character — a share code is written against the
## sender's progression, so an ability outside the receiver's kit fizzles a turn at runtime. Advisory
## rather than a refusal on purpose: rejecting these would break legitimate sharing between players
## at different progression, which is the whole point of a share code.
static var last_import_advisories: Array = []


## First refusal reason in player-facing form, or "" when the last import succeeded.
static func last_import_reason() -> String:
	if last_import_errors.is_empty():
		return ""
	var first: String = str(last_import_errors[0])
	if last_import_errors.size() > 1:
		return "%s (+%d more)" % [first, last_import_errors.size() - 1]
	return first


## Why the last EXPORT produced no file, for the UI to show. Symmetric with `last_import_errors`
## and added for the same reason one direction over: `_write_export` has three failure exits —
## the file would not open, the write was short, the rename into place failed — and each one
## computes a precise reason, pushes it to `push_warning`, and returns a bare "". Every caller
## reads "" as "there was nothing to write", so BOTH export UIs told a player whose disk was full
## or whose export folder was unwritable "Nothing to export". In the grid editor that is said
## about a script they are looking at on screen.
static var last_export_errors: Array = []


## Why the last export wrote no file, in player-facing form, or "" when it wrote one.
static func last_export_reason() -> String:
	if last_export_errors.is_empty():
		return ""
	var first: String = str(last_export_errors[0])
	if last_export_errors.size() > 1:
		return "%s (+%d more)" % [first, last_export_errors.size() - 1]
	return first


## Validate an imported script's rules against the engine's grammar (shallow —
## structure + registered condition/target types, NOT fizzle/kit checks, since a
## shared script may have been authored for a different character/job). Returns
## the flattened error list ([] = clean). Guards against a hand-edited, malformed,
## or newer-version shared script silently misbehaving at runtime once applied.
static func validate_imported_script(script: Dictionary) -> Array:
	var errors: Array = []
	if not script.has("rules"):
		return ["script has no 'rules' key — not a valid export"]
	var rules = script["rules"]
	if typeof(rules) != TYPE_ARRAY:
		return ["'rules' is not an array"]
	for i in range(rules.size()):
		var rule = rules[i]
		if typeof(rule) != TYPE_DICTIONARY:
			errors.append("rule %d is not a dictionary" % i)
			continue
		for e in AutobattleSystem.validate_rule(rule):
			errors.append("rule %d: %s" % [i, str(e)])
	return errors


## Reachability check per rule, AFTER grammar validation passed. The share path had the character_id
## in hand and never used it — so the STRONGEST check ran on the most trusted source (our own
## composer) and not on the least trusted (a stranger's clipboard). Reachability ONLY: the deep
## check's MP-guard arm is authoring style and fires on ordinary rules, which would make every
## shared code arrive with a warning and teach players to dismiss them.
static func _deep_advisories(script: Dictionary, character_id: String) -> Array:
	var out: Array = []
	var unchecked: bool = false
	var rules: Array = script.get("rules", [])
	for i in range(rules.size()):
		for e in AutobattleSystem.deep_check_reachability(rules[i], character_id):
			var msg: String = str(e)
			## "cannot resolve job" means the check could not RUN. Skipping it silently made an
			## empty advisory list mean two different things — "every rule is reachable" and "I
			## never looked" — and the player cannot tell those apart, which is the whole reason
			## the advisory exists. Not-checked gets its own line.
			if msg.begins_with("cannot resolve job"):
				unchecked = true
				continue
			out.append("Rule %d: %s" % [i + 1, player_text_for_finding(msg, rules[i], character_id)])
	if unchecked and out.is_empty():
		out.append("could not check this code against '%s' — the character's job did not resolve, so there is no compatibility advice either way" % character_id)
	return out


## A reachability finding in the player's words: the ability as the menu names it, the job as THIS world does,
## no lint vocabulary (2026-11-05). The kind is read off the rule's own action ids; anything not recognised passes
## through unchanged. The lint text itself stays as written: it is the Rule Composer's repair hint (model-facing).
static func player_text_for_finding(msg: String, rule: Dictionary, character_id: String) -> String:
	var job_id: String = str(AutobattleSystem.get_deep_check_kit(character_id).get("job_id", ""))
	var job_name: String = Combatant.job_display_name_for_id(job_id) if job_id != "" else "character"
	for a in rule.get("actions", []):
		if str(a.get("type", "")) != "ability":
			continue
		var aid: String = str(a.get("id", ""))
		if msg.begins_with("ability '%s' not in " % aid):
			return "%s isn't learned yet by this %s, so the rule is skipped until then" % [AbilityIcons.name_of(aid), job_name]
		for up in (a.get("upgrades", []) as Array):
			if msg.begins_with("upgrade ability '%s' not learnable" % str(up)):
				return "%s can't be learned by this %s at any level" % [AbilityIcons.name_of(str(up)), job_name]
	return msg


## Rules that imported but will not fire for this character, in player-facing form.
static func last_import_advisory_text() -> String:
	if last_import_advisories.is_empty():
		return ""
	var first: String = str(last_import_advisories[0])
	if last_import_advisories.size() > 1:
		return "%s (+%d more)" % [first, last_import_advisories.size() - 1]
	return first


## Apply an imported autobattle script to a character.
static func apply_character_script(character_id: String, data: Dictionary) -> bool:
	## Clear at ENTRY, not per branch: this function has FOUR `return false` exits and only one of
	## them used to clear. An empty script (:is_empty), a bundle not containing you, and an unknown
	## type all returned with the PREVIOUS import's reason still loaded — specific, plausible, and
	## about a different file. Placement is cowir-autogrind's; clearing per branch closed one exit.
	last_import_errors = []
	last_import_advisories = []
	if data.get("type") == "autobattle_script":
		var script = data.get("script", {})
		if script.is_empty():
			return false
		var errs := validate_imported_script(script)
		if not errs.is_empty():
			last_import_errors = errs
			push_warning("[SHARE] Rejected import for %s — %d invalid rule(s): %s" % [character_id, errs.size(), str(errs)])
			return false
		AutobattleSystem.set_character_script(character_id, script)
		last_import_advisories = _deep_advisories(script, character_id)
		if not last_import_advisories.is_empty():
			print("[SHARE] Applied to %s with %d advisory(ies)" % [character_id, last_import_advisories.size()])
		else:
			print("[SHARE] Applied script to %s" % character_id)
		return true

	if data.get("type") == "autobattle_bundle":
		var scripts = data.get("scripts", {})
		if scripts.has(character_id):
			## This branch computed the errors and gave them only to push_warning, so a bundle
			## refusal reached the player as "no reason reported" while the reason existed.
			var errs := validate_imported_script(scripts[character_id])
			if not errs.is_empty():
				last_import_errors = errs
				push_warning("[SHARE] Rejected bundled import for %s — %d invalid rule(s): %s" % [character_id, errs.size(), str(errs)])
				return false
			AutobattleSystem.set_character_script(character_id, scripts[character_id])
			print("[SHARE] Applied bundled script to %s" % character_id)
			return true

	return false


## Apply an imported autobattle bundle to all matching characters.
##
## ⛔ A PARTIAL BUNDLE USED TO REPORT ONLY ITS SUCCESSES. Skipping a malformed entry is
## right — one bad script should not sink the rest — but the skip went to `push_warning`
## alone, so the only number that reached the player was the count that worked. Import a
## five-character bundle with two bad scripts and the log said "Imported 3 autobattle
## scripts", in the success colour, with nothing to distinguish it from a clean import of
## three. Two party members silently kept their old scripts.
##
## The per-character reason is now recorded in `last_import_errors`, the same place the
## single-script path puts it and the same place `last_import_reason()` reads, so the
## caller can name what was skipped and why. Cleared at ENTRY for the reason
## `apply_character_script` states: a stale reason from the PREVIOUS import is specific,
## plausible and about a different file.
static func apply_script_bundle(data: Dictionary) -> int:
	last_import_errors = []
	last_import_advisories = []
	if data.get("type") != "autobattle_bundle":
		return 0
	var scripts = data.get("scripts", {})
	var count = 0
	var skipped: Array = []
	for char_id in scripts:
		var errs := validate_imported_script(scripts[char_id])
		if not errs.is_empty():
			# Skip the malformed one, keep importing the rest — a single bad
			# entry shouldn't sink an otherwise-good bundle.
			skipped.append(char_id)
			## Named per character: with several bad entries, "the reason" is useless
			## unless it says WHOSE script it is about.
			last_import_errors.append("%s: %s" % [char_id, str(errs[0])])
			push_warning("[SHARE] Skipped bundled script for %s — %d invalid rule(s): %s" % [char_id, errs.size(), str(errs)])
			continue
		AutobattleSystem.set_character_script(char_id, scripts[char_id])
		count += 1
	if skipped.is_empty():
		print("[SHARE] Applied %d scripts from bundle" % count)
	else:
		print("[SHARE] Applied %d scripts from bundle, skipped %d (%s)" % [count, skipped.size(), ", ".join(PackedStringArray(skipped))])
	return count


## Validate imported autogrind rules against the engine grammar (mirrors
## validate_imported_script — the autobattle path validated, this one didn't).
static func validate_imported_autogrind_rules(rules) -> Array:
	if typeof(rules) != TYPE_ARRAY:
		return ["'rules' is not an array"]
	var errors: Array = []
	for i in range(rules.size()):
		if typeof(rules[i]) != TYPE_DICTIONARY:
			errors.append("rule %d is not a dictionary" % i)
			continue
		for e in AutogrindSystem.validate_rule(rules[i]):
			errors.append("rule %d: %s" % [i, str(e)])
	return errors


## Apply imported autogrind rules (validated — untrusted imports never apply raw).
static func apply_autogrind_rules(data: Dictionary) -> bool:
	## Clear at ENTRY, matching apply_character_script. Two exits below sat ABOVE the old clear.
	## LATENT, not live: both callers (decode_share_code, import_file) already clear before they
	## get here, so nothing reaches these carrying a stale reason today — this removes the
	## dependence on every caller remembering, which nothing in the function stated.
	last_import_errors = []
	last_import_advisories = []
	## ⛔ EVERY `return false` RECORDS A REASON. Three of these four used to return with
	## `last_import_errors` empty, and both callers ask for it: the file path prints
	## `_refusal_suffix()`, which renders the literal "(no reason recorded)", and the
	## clipboard path falls back to "Clipboard has no valid autogrind share code" — which
	## is WRONG for an empty rule set, because the code decoded fine and simply had no
	## rules in it. The reason existed in every case; only the rule-error exit passed it on.
	if data.get("type") != "autogrind_rules":
		last_import_errors = ["not an autogrind rule export (type is '%s')" % str(data.get("type", ""))]
		return false
	var rules = data.get("rules", [])
	if rules.is_empty():
		last_import_errors = ["the export contains no autogrind rules — nothing to import"]
		return false
	var errs := validate_imported_autogrind_rules(rules)
	if not errs.is_empty():
		last_import_errors = errs
		push_warning("[SHARE] Rejected autogrind import — %d invalid rule(s): %s" % [errs.size(), str(errs)])
		return false
	# Defense-in-depth: the choke point revalidates. If it rejects after our pre-check passed the validators drifted — surface it instead of lying to the user.
	if not AutogrindSystem.set_autogrind_rules(rules):
		## The comment above says "surface it instead of lying to the user", and the
		## push_warning only reached the console: the player got "(no reason recorded)".
		last_import_errors = ["the rules passed the import check but the engine refused them — this is a bug, please report it"]
		push_warning("[SHARE] Import pre-check passed but choke point rejected — validator drift between validate_imported_autogrind_rules and AutogrindSystem.validate_rule?")
		return false
	print("[SHARE] Applied autogrind rules (%d rules)" % rules.size())
	return true


## Clipboard share code for the active autogrind rule set ("" if none).
static func encode_autogrind_share_code() -> String:
	var rules = AutogrindSystem.get_autogrind_rules()
	if rules.is_empty():
		return ""
	var data = {"version": FILE_VERSION, "type": "autogrind_rules", "rules": rules}
	var raw: PackedByteArray = JSON.stringify(data).to_utf8_buffer()
	return SHARE_CODE_PREFIX + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))


## List all available export files.
static func list_exports() -> Array[String]:
	var files: Array[String] = []
	if not DirAccess.dir_exists_absolute(EXPORT_DIR):
		return files
	var dir = DirAccess.open(EXPORT_DIR)
	if not dir:
		return files
	dir.list_dir_begin()
	var filename = dir.get_next()
	while filename != "":
		if filename.ends_with(".json"):
			files.append(filename)
		filename = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


## Get a human-readable summary of an export file without fully loading it.
static func get_export_summary(filename: String) -> String:
	var data = import_file(filename)
	if data.is_empty():
		return "Invalid file"
	var type_str = data.get("type", "unknown")
	var date = data.get("exported_at", "unknown")
	match type_str:
		"autobattle_script":
			var char_id = data.get("character_id", "?")
			var rules_count = data.get("script", {}).get("rules", []).size()
			return "%s script (%d rules) — %s" % [char_id, rules_count, date]
		"autobattle_bundle":
			var count = data.get("scripts", {}).size()
			return "Party bundle (%d characters) — %s" % [count, date]
		"autogrind_rules":
			var count = data.get("rules", []).size()
			return "Autogrind rules (%d rules) — %s" % [count, date]
	return "%s — %s" % [type_str, date]


## Internal: write export data to file.
static func _write_export(filename: String, data: Dictionary) -> String:
	## Clear at ENTRY as well as in every public caller: the three exits below are the only places
	## that know WHY nothing landed, and a private helper that depends on each caller having
	## cleared is the dependence `apply_autogrind_rules` had to remove one direction over.
	last_export_errors = []
	if not DirAccess.dir_exists_absolute(EXPORT_DIR):
		DirAccess.make_dir_recursive_absolute(EXPORT_DIR)

	var path = EXPORT_DIR + filename
	## ⛔ EXPORT FILENAMES ARE FIXED, not timestamped — re-exporting the same character OVERWRITES
	## the previous export, so open(dest, WRITE) truncates a file the player may already have
	## shared. Staged like every other writer; the destination is never the partial state.
	var staged = path + ".new"
	var json_string = JSON.stringify(data, "\t")
	var file = FileAccess.open(staged, FileAccess.WRITE)
	if not file:
		## Tick 168: push_warning so the editor + CI surface this.
		## Export failures matter: the player triggered the export
		## expecting a file to land. Silent failure breaks the
		## share workflow (they hand a friend a path that doesn't
		## exist). Which is also why "Nothing to export" is the one
		## sentence that cannot be true at this exit.
		## error_string() rather than the bare enum: measured, the number a player would have been
		## asked to quote is "12", and the sentence they can act on is "File: Can't open".
		last_export_errors = ["could not create %s — the export folder is not writable (%s)" % [filename, error_string(FileAccess.get_open_error())]]
		push_warning("[SHARE] Could not open %s for write — export will fail (error: %s)" % [staged, FileAccess.get_open_error()])
		return ""

	file.store_string(json_string)
	## This function RETURNS the path as its success signal, so a short write hands the player a
	## path to a truncated file they will give a friend. store_string cannot report one.
	var werr: int = file.get_error()
	file.close()
	var chk = FileAccess.open(staged, FileAccess.READ)
	var written: int = chk.get_length() if chk != null else -1
	if chk != null:
		chk.close()
	if werr != OK or written != json_string.to_utf8_buffer().size():
		DirAccess.remove_absolute(staged)
		last_export_errors = ["only %d of %d bytes of %s reached the disk — it may be full; your previous export was left intact" % [written, json_string.to_utf8_buffer().size(), filename]]
		push_warning("[SHARE] Short write to %s (%d of %d bytes, error %d) — previous export left intact" % [staged, written, json_string.to_utf8_buffer().size(), werr])
		return ""
	if DirAccess.rename_absolute(staged, path) != OK:
		DirAccess.remove_absolute(staged)
		last_export_errors = ["%s was written but could not be moved into place — your previous export was left intact" % filename]
		push_warning("[SHARE] Could not rename %s into place — previous export left intact" % staged)
		return ""
	WebSaveStore.keep(path)
	print("[SHARE] Exported to %s" % path)
	return path
