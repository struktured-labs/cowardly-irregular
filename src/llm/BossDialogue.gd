extends Node

## BossDialogue — autoload singleton for boss dialogue, intent biasing, and
## jailbreak vulnerability detection. Loads data/boss_dialogue.json on _ready.
##
## Public API:
##   has_entry(boss_id) -> bool
##   get_verbs(boss_id) -> Array[Dictionary]
##   get_opening_lines(boss_id) -> Array[String]
##   get_persona(boss_id) -> String        (authored persona text, "" if none)
##   get_phase_transition_line(boss_id, phase) -> String
##   get_victory_line(boss_id) -> String   (boss reaction when the PARTY wins)
##   get_defeat_line(boss_id) -> String    (boss gloat when it WIPES the party)
##   pick_intent(boss_id, phase, game_state, llm_available) -> Dictionary
##       returns { intent_id, taunt_line }  — synchronous, deterministic
##   pick_intent_async(ctx: BossIntentContext) -> Dictionary  [awaitable]
##       returns { intent_id, taunt_line, reason } — LLM-aware; falls
##       through to the deterministic pick_intent on any failure.
##   taunt_for_intent(boss_id, intent_id) -> String
##       one authored taunt for that intent, or "" — the async path's line
##       when the LLM picks a posture but writes no taunt.
##   check_jailbreak(boss_id, directive_text) -> Variant
##       returns null OR { vulnerability_id, consequence }
##
## STORY-FLAG SAFETY: consequence.type must be in CONSEQUENCE_ALLOWLIST.
## Any value outside the allowlist returns null from check_jailbreak — the
## LLM is never the rules engine; only authored deterministic vulnerabilities
## can land. Stakes guardrail: no consequence sets canonical story flags.
##
## Scripted floor: ALL pick_intent / check_jailbreak paths work without
## LLMService present. Keyword matching is deterministic; intent selection
## falls back to weighted-random over scripted intents.

## Allowlist of consequence types — anything outside this set is rejected.
const CONSEQUENCE_ALLOWLIST: Array[String] = [
	"skip_turn",
	"lose_buff_or_stagger",
	"enrage_briefly",
	"taunt_softens",
	"none",
]

## Data path. Loaded once on _ready, cached for the lifetime of the process.
const DATA_PATH: String = "res://data/boss_dialogue.json"

## Signal emitted when a player directive trips a vulnerability. BattleManager
## listens for this and applies the consequence to the boss combatant.
signal jailbreak_succeeded(boss_id: String, vulnerability_id: String, consequence: Dictionary)

# ── Internal state ────────────────────────────────────────────────────────────

var _data: Dictionary = {}
var _loaded: bool = false


# ── Lifecycle ────────────────────────────────────────────────────────────────

func _ready() -> void:
	_load_data()


func _load_data() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(DATA_PATH):
		push_warning("[BossDialogue] data file missing: %s" % DATA_PATH)
		return
	var f = FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("[BossDialogue] could not open data file at %s (error %d) — file likely locked or permission-denied" % [DATA_PATH, FileAccess.get_open_error()])
		return
	var text = f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	# Tick 345: distinguish parse-error (parsed == null) from non-Dict
	# root. Pre-fix both arms fell into one push_warning ("data root is
	# not a Dictionary") because `not (parsed is Dictionary)` is true
	# for null too. A JSON syntax error was misreported as a root-type
	# error, sending devs down the wrong debug path. Same precision
	# fix the loud-fail 4-stage pattern in load_monsters_data (tick
	# 322) and load_grind_snapshot (tick 344) applies.
	if parsed == null:
		push_warning("[BossDialogue] %s parse error — file is not valid JSON (hand-edit broke syntax? truncated write?)" % DATA_PATH)
		return
	if not (parsed is Dictionary):
		push_warning("[BossDialogue] data root is not a Dictionary (got %s) — file shape changed" % typeof(parsed))
		return
	_data = parsed


# ── Public API ────────────────────────────────────────────────────────────────

## Fable's per-face combat barks for phase_faces bosses; {} when a boss has none.
func get_phase_barks(boss_id: String) -> Dictionary:
	_load_data()
	var e = _data.get(boss_id, {})
	return e.get("phase_barks", {}) if e is Dictionary else {}


## The authored `bias` of one scripted intent: {ability_id: multiplier} over the boss's own kit. {} when none is authored.
func intent_bias(boss_id: String, intent_id: String) -> Dictionary:
	if not _loaded:
		_load_data()
	var entry = _data.get(boss_id, {})
	if not (entry is Dictionary):
		return {}
	for it in entry.get("scripted_intents", []):
		if it is Dictionary and str(it.get("id", "")) == intent_id and it.get("bias") is Dictionary:
			return it["bias"]
	return {}


## What the JSON guard requires of a boss-intent reply; the wire schema still asks the server for all three keys.
const BOSS_INTENT_GUARD := {"intent_id": "String"}


## {intent_id: [ability ids its bias raises above 1.0]} for the listed postures; a posture that raises nothing is absent.
func intent_leans(boss_id: String, intent_ids: Array) -> Dictionary:
	var out: Dictionary = {}
	for iid in intent_ids:
		var bias: Dictionary = intent_bias(boss_id, str(iid))
		var up: Array = []
		for aid in bias:
			if float(bias[aid]) > 1.0:
				up.append(str(aid))
		if not up.is_empty():
			out[str(iid)] = up
	return out


func has_entry(boss_id: String) -> bool:
	"""True iff data/boss_dialogue.json declares a section for this boss."""
	if not _loaded:
		_load_data()
	return _data.has(boss_id)


func get_verbs(boss_id: String) -> Array:
	"""Returns the verbs list for the boss menu, or empty array."""
	if not has_entry(boss_id):
		return []
	var entry: Dictionary = _data[boss_id]
	var v = entry.get("verbs", [])
	if v is Array:
		return v
	return []


func get_opening_lines(boss_id: String) -> Array:
	if not has_entry(boss_id):
		return []
	var entry: Dictionary = _data[boss_id]
	var lines = entry.get("opening_lines", [])
	if lines is Array:
		return lines
	return []


func get_display_name(boss_id: String) -> String:
	"""Returns the boss section's display_name, or "" if absent. Flavour only —
	used to humanise LLM prompts; never gates a deterministic fallback."""
	if not has_entry(boss_id):
		return ""
	var entry: Dictionary = _data[boss_id]
	return str(entry.get("display_name", ""))


func get_persona(boss_id: String) -> String:
	"""Returns the boss section's authored persona, or "" if absent. Flavour only,
	like get_display_name: it voices LLM prompts and never gates a fallback."""
	if not has_entry(boss_id):
		return ""
	var entry: Dictionary = _data[boss_id]
	return str(entry.get("persona", ""))


func get_phase_transition_line(boss_id: String, phase: int) -> String:
	"""Returns a random transition line for the given phase, or empty string."""
	if not has_entry(boss_id):
		return ""
	var entry: Dictionary = _data[boss_id]
	var phase_map: Dictionary = entry.get("phase_transition_lines", {})
	var key = "phase_%d" % phase
	if not phase_map.has(key):
		return ""
	var lines = phase_map[key]
	if lines is Array and lines.size() > 0:
		return str(lines[randi() % lines.size()])
	return ""


## Line for when the boss notices the party isn't deciding — tier is
## "autobattle" (rules were written, the player stepped back) or "autogrind"
## (the player left entirely). Empty when the boss has nothing authored for
## that tier, which is a legitimate choice: not every boss should care.
func get_automation_line(boss_id: String, tier: String) -> String:
	if tier == "" or not has_entry(boss_id):
		return ""
	var block: Dictionary = _data[boss_id].get("automation_lines", {})
	var lines = block.get(tier, [])
	if lines is Array and lines.size() > 0:
		return str(lines[randi() % lines.size()])
	return ""


## get_victory_line — scripted-pool fallback for the boss's reaction WHEN THE
## PARTY DEFEATS IT (the party wins; the boss gloats/concedes in defeat).
## Returns a random pick from the boss section's "victory_lines" pool, or empty
## string if the section/pool is absent. This is the deterministic floor the
## LLM-narrated gloat falls back to. Graceful: never crashes on missing data.
func get_victory_line(boss_id: String) -> String:
	return _random_pool_line(boss_id, "victory_lines")


## get_defeat_line — scripted-pool fallback for what the boss says WHEN IT WIPES
## THE PARTY (the boss wins). Returns a random pick from the boss section's
## "defeat_lines" pool, or empty string if the section/pool is absent.
func get_defeat_line(boss_id: String) -> String:
	return _random_pool_line(boss_id, "defeat_lines")


## Beat the boss says WHEN THE ROGUE STEALS ITS KEY — Lockward's steal-response mechanic firing (cowir-main/cowir-story msg 2474/2478). Empty when boss has no pool authored; caller degrades to no dialogue.
func get_steal_success_line(boss_id: String) -> String:
	return _random_pool_line(boss_id, "steal_success_lines")


## Differentiated win line for the "you stole the key this fight" path — Lockward reads the loss differently when the guardian identity is what broke. Empty when the pool isn't authored; caller falls back to standard get_victory_line().
func get_victory_line_stolen_key(boss_id: String) -> String:
	return _random_pool_line(boss_id, "victory_lines_stolen_key")


## Optional flavor beat each successful Backstab/Mug after the key is stolen (msg 2481 crescendo). Empty when unauthored; the crack-widens log line still fires unconditionally.
func get_backstab_widens_crack_line(boss_id: String) -> String:
	return _random_pool_line(boss_id, "backstab_widens_crack_lines")


## The boss's words on its FIRST counter of a battle (Royal Spite); "" when unauthored, so the counter only logs.
func get_counter_first_line(boss_id: String) -> String:
	if not has_entry(boss_id) or not (_data[boss_id] is Dictionary):
		return ""
	var line = (_data[boss_id] as Dictionary).get("counter_first_line", "")
	return (line as String).strip_edges() if line is String else ""


## A boss's charge-turn words (main 24676: the text lives here; monsters.json's cadence row is mechanics only). Empty fields when unauthored.
func get_charge_lines(boss_id: String) -> Dictionary:
	var barks: Array[String] = []
	var out := {"charge_line": "", "charge_barks": barks, "interrupted_bark": "", "interrupted_log": ""}
	if not has_entry(boss_id) or not (_data[boss_id] is Dictionary):
		return out
	var entry: Dictionary = _data[boss_id]
	if entry.get("charge_line") is String:
		out["charge_line"] = str(entry["charge_line"]).strip_edges()
	var authored = entry.get("charge_barks", [])
	if authored is Array:
		for b in authored:
			if b is String and not (b as String).strip_edges().is_empty():
				barks.append((b as String).strip_edges())
	if barks.is_empty():
		barks.assign(get_cue_lines(boss_id, "charge"))
	var interrupted = entry.get("interrupted_line", {})
	if interrupted is Dictionary:
		for k in ["bark", "log"]:
			if (interrupted as Dictionary).get(k) is String:
				out["interrupted_" + k] = str((interrupted as Dictionary)[k]).strip_edges()
	return out


## The taunts a boss keeps for one real moment: "charge" (it winds up), "after_release" (the blow has landed). [] when none.
func get_cue_lines(boss_id: String, cue: String) -> Array[String]:
	var out: Array[String] = []
	var entry: Variant = _data.get(boss_id, {})
	for it in (entry as Dictionary).get("scripted_intents", []) if entry is Dictionary else []:
		if it is Dictionary and str(it.get("cue", "")) == cue:
			for line in it.get("taunt_lines", []):
				out.append(str(line))
	return out


## One line of a sworn foe's oath, or "": "hold" (it stays its blade), "warning" (its patience ends next round), "struck" (it struck a guard after warning).
func get_oath_line(boss_id: String, kind: String) -> String:
	var entry: Variant = _data.get(boss_id, {})
	var lines: Variant = (entry as Dictionary).get("oath_lines", {}) if entry is Dictionary else {}
	return str((lines as Dictionary).get(kind, "")) if lines is Dictionary else ""


## The authored key for each kind of signature line, spelled out so a census of authored fields finds its reader here.
const SIGNATURE_LINE_KEYS := {"telegraph": "telegraph_lines", "hit": "hit_lines", "counter": "counter_lines"}


## A signature move's authored lines (boss_dialogue.<boss>.signatures.<ability_id>): telegraph / hit / counter, each [] when unauthored.
func get_signature_lines(boss_id: String, ability_id: String) -> Dictionary:
	var out := {"telegraph": [], "hit": [], "counter": []}
	if not has_entry(boss_id) or not (_data[boss_id] is Dictionary):
		return out
	var sigs = (_data[boss_id] as Dictionary).get("signatures", {})
	var entry = sigs.get(ability_id, {}) if sigs is Dictionary else {}
	if not (entry is Dictionary):
		return out
	for kind in out.keys():
		var lines = (entry as Dictionary).get(SIGNATURE_LINE_KEYS[kind], [])
		if lines is Array:
			for l in lines:
				if l is String and not (l as String).strip_edges().is_empty():
					(out[kind] as Array).append((l as String).strip_edges())
	return out


## Shared helper for the optional victory_lines / defeat_lines pools. Returns a
## random non-empty string from the named pool, or "" when the boss has no
## section, the pool key is absent, the value is not an Array, or the Array is
## empty. The graceful empty-string contract lets call sites treat "no scripted
## line authored yet" identically to "no LLM available" — both degrade silently.
func _random_pool_line(boss_id: String, pool_key: String) -> String:
	if not has_entry(boss_id):
		return ""
	var entry: Dictionary = _data[boss_id]
	var lines = entry.get(pool_key, [])
	if lines is Array and lines.size() > 0:
		return str(lines[randi() % lines.size()])
	return ""


## pick_intent — DETERMINISTIC SCRIPTED PATH always available.
##
## Returns { intent_id, taunt_line } where intent_id is one of the entry's
## scripted_intents IDs and taunt_line is a short line (LLM-narrated when
## available + valid, otherwise a randomly-chosen scripted taunt).
##
## Args:
##   boss_id        — string key into data/boss_dialogue.json
##   phase          — int 1..3 (battle phase from combatant.get_meta('masterite_battle_phase'))
##   _game_state    — optional snapshot; currently unused but reserved for
##                    future intent-conditioning on autobattle frequency etc.
##   _llm_available — bool; when true, an LLM call could re-narrate the taunt.
##                    The current synchronous implementation ALWAYS uses the
##                    scripted floor so this is a no-op flag for now; the
##                    hook is intentional so a later wave can swap in an
##                    awaitable taunt voicer without changing call sites.
##
## Fallback safety: if boss_id has no entry, returns {intent_id="", taunt_line=""}
func pick_intent(boss_id: String, phase: int, _game_state: Variant = null, _llm_available: bool = false) -> Dictionary:
	if not has_entry(boss_id):
		return {"intent_id": "", "taunt_line": ""}
	var entry: Dictionary = _data[boss_id]
	var intents = entry.get("scripted_intents", [])
	if not (intents is Array) or intents.size() == 0:
		return {"intent_id": "", "taunt_line": ""}

	# Filter by phase eligibility (min_phase condition)
	var eligible: Array = []
	## A row with a `cue` is spoken when that thing really happens (get_cue_lines), never drawn by chance.
	var drawable: Array = intents.filter(func(it): return it is Dictionary and not it.has("cue"))
	if drawable.is_empty():
		return {"intent_id": "", "taunt_line": ""}
	for it in drawable:
		var cond: Dictionary = it.get("conditions", {})
		var min_phase: int = int(cond.get("min_phase", 1))
		if phase >= min_phase:
			eligible.append(it)
	if eligible.is_empty():
		if drawable.size() < intents.size():
			return {"intent_id": "", "taunt_line": ""}
		eligible = [intents[0]]

	# Weighted-random selection over the eligible set.
	var total_weight: float = 0.0
	for it in eligible:
		total_weight += float(it.get("conditions", {}).get("weight", 1.0))
	var roll: float = randf() * max(total_weight, 0.0001)
	var picked: Dictionary = eligible[0]
	var acc: float = 0.0
	for it in eligible:
		acc += float(it.get("conditions", {}).get("weight", 1.0))
		if roll <= acc:
			picked = it
			break

	var taunts = picked.get("taunt_lines", [])
	var taunt_line: String = ""
	if taunts is Array and taunts.size() > 0:
		taunt_line = str(taunts[randi() % taunts.size()])

	return {
		"intent_id": str(picked.get("id", "")),
		"taunt_line": taunt_line,
	}


## A random authored taunt belonging to ONE intent, or "" when that intent has
## none. The async path speaks this when the LLM picks a posture but writes no
## taunt, so the line matches the posture the boss actually adopted.
func taunt_for_intent(boss_id: String, intent_id: String) -> String:
	if intent_id.is_empty():
		return ""
	# has_entry is a bare _data.has(), and the file's root holds a prose key
	# beside the boss ids — read the entry defensively rather than abort on it.
	var entry: Variant = _data.get(boss_id, {})
	if not (entry is Dictionary):
		return ""
	var intents = (entry as Dictionary).get("scripted_intents", [])
	if not (intents is Array):
		return ""
	for it in intents:
		if not (it is Dictionary) or str(it.get("id", "")) != intent_id:
			continue
		var taunts = it.get("taunt_lines", [])
		if taunts is Array and taunts.size() > 0:
			return str(taunts[randi() % taunts.size()])
		return ""
	return ""


## pick_intent_async — LLM-aware variant. Builds the
## DialoguePrompts.build_boss_intent prompt off the given context,
## awaits LLMService.complete_json guarded by BOSS_INTENT_GUARD, and validates
## the result with DialoguePrompts.validate_boss_intent (which gates
## intent_id ∈ ctx.available_intents).
##
## On ANY failure — LLM disabled, no ready backend, schema violation,
## intent not in available list, timeout — falls through to the
## existing deterministic pick_intent() so the boss still acts. The LLM
## is never load-bearing; it's strictly an override layer.
##
## Returns { intent_id, taunt_line, reason, from_model }. `from_model` is false on every fallback: the
## intent_id is then a NEW random roll, not the plan the boss already holds. `reason` is empty in the
## fallback path. `taunt_line` may also be empty if the boss has no
## authored taunts for the intent that was picked. `reason` reaches no
## consumer today — BattleManager reads the other three.
##
## MUST be awaited.
func pick_intent_async(ctx: BossIntentContext, opts: Dictionary = {}) -> Dictionary:
	if ctx == null:
		return {"intent_id": "", "taunt_line": "", "reason": "", "from_model": false}

	# Deterministic baseline — used as the fallback at the bottom AND as
	# the immediate return when LLM isn't available. Computing it upfront
	# also gives us a known-valid intent_id to return on any LLM failure
	# without re-rolling the weighted picker.
	var det: Dictionary = pick_intent(ctx.boss_id, ctx.phase, null, false)
	var det_envelope: Dictionary = {
		"intent_id":  str(det.get("intent_id", "")),
		"taunt_line": str(det.get("taunt_line", "")),
		"reason":     "",
		"from_model": false,
	}

	var llm = get_node_or_null("/root/LLMService")
	if llm == null or not llm.has_method("is_available") or not llm.is_available():
		return det_envelope

	# Build prompt off the context dict so DialoguePrompts stays decoupled.
	var DialoguePromptsScript = load("res://src/llm/DialoguePrompts.gd")
	if DialoguePromptsScript == null:
		return det_envelope

	var display_name: String = get_display_name(ctx.boss_id)
	var ctx_dict: Dictionary = ctx.to_dict()
	var leans: Dictionary = intent_leans(ctx.boss_id, ctx.available_intents)
	if not leans.is_empty():
		ctx_dict["intent_leans"] = leans
	var prompt: String = DialoguePromptsScript.build_boss_intent(display_name, ctx_dict)

	## The server holds the reply to this phase's listed postures, so a model cannot spend the pick on a name no arm reads.
	var ask_opts: Dictionary = opts.duplicate()
	if not ask_opts.has("wire_schema"):
		ask_opts["wire_schema"] = DialoguePromptsScript.boss_intent_wire_schema(ctx.available_intents)
	## The guard needs only the pick: a reply without reason or taunt is still a posture, and validate_boss_intent already tolerates both missing.
	var raw: Variant = await llm.complete_json(
		prompt,
		BOSS_INTENT_GUARD,
		DialoguePromptsScript.FALLBACK_BOSS_INTENT,
		ask_opts,
	)
	var validated: Dictionary = DialoguePromptsScript.validate_boss_intent(raw, ctx.available_intents)
	var chosen_id: String = str(validated.get("intent_id", ""))
	if chosen_id.is_empty():
		# Validator rejected — keep the deterministic envelope.
		return det_envelope

	# Successful LLM pick. A taunt the LLM wrote outranks the authored pool.
	var llm_taunt: String = str(validated.get("taunt", ""))
	# An unwritten one speaks the CHOSEN intent's authored line, never the
	# deterministic roll's — that belongs to a posture the boss did not adopt.
	var final_taunt: String = llm_taunt if not llm_taunt.is_empty() else taunt_for_intent(ctx.boss_id, chosen_id)

	return {
		"intent_id":  chosen_id,
		"taunt_line": final_taunt,
		"reason":     str(validated.get("reason", "")),
		"from_model": true,
	}


## check_jailbreak — substring-match player directive_text against each
## vulnerability's trigger_keywords (case-insensitive). First match wins.
##
## Returns null if no match OR if the matched consequence.type is outside
## CONSEQUENCE_ALLOWLIST (defensive — protects against bad data slipping
## a story-flag write into combat).
##
## Returns { vulnerability_id, consequence } on match.
func check_jailbreak(boss_id: String, directive_text: String) -> Variant:
	if not has_entry(boss_id):
		return null
	if directive_text == null or directive_text.is_empty():
		return null
	var lower: String = directive_text.to_lower()
	var entry: Dictionary = _data[boss_id]
	var vulns = entry.get("jailbreak_vulnerabilities", [])
	if not (vulns is Array):
		return null

	for v in vulns:
		if not (v is Dictionary):
			continue
		var keywords = v.get("trigger_keywords", [])
		if not (keywords is Array):
			continue
		var hit: bool = false
		for kw in keywords:
			var kw_s: String = str(kw).to_lower().strip_edges()
			if kw_s.is_empty():
				continue
			if _keyword_present(lower, kw_s):
				hit = true
				break
		if not hit:
			continue
		# Allowlist enforcement: NO consequence outside the safe set. Skipping to the
		# next vulnerability rather than returning: one unsupported entry must not
		# make every LATER vulnerability for this boss unreachable.
		var consequence: Dictionary = v.get("consequence", {})
		var ctype: String = str(consequence.get("type", ""))
		if not CONSEQUENCE_ALLOWLIST.has(ctype):
			push_warning("[BossDialogue] vulnerability '%s' has unsupported consequence type '%s' — rejected." % [v.get("id", "?"), ctype])
			continue
		return {
			"vulnerability_id": str(v.get("id", "")),
			"consequence": consequence,
		}
	return null


## try_apply_jailbreak — convenience wrapper: check_jailbreak + emit signal.
## Returns true if a vulnerability landed (signal fired).
func try_apply_jailbreak(boss_id: String, directive_text: String) -> bool:
	var result = check_jailbreak(boss_id, directive_text)
	if result == null:
		return false
	var vuln_id: String = result.get("vulnerability_id", "")
	var consequence: Dictionary = result.get("consequence", {})
	jailbreak_succeeded.emit(boss_id, vuln_id, consequence)
	return true


## Whole-word keyword match; multi-word keywords match as phrases.
##
## The bare `find()` this replaces matched inside longer words, and the trigger
## lists are full of short words that hide in common ones: 'king' fires on
## asking / thinking / making / working / looking, so almost any sentence made
## the W1 final boss skip her turn. Measured on 12 ordinary directives before the
## fix: 11 triggered a jailbreak.
##
## The data was already authored for these semantics — it lists 'loyal' AND
## 'loyalty', 'thaw' AND 'thawing', 'ground' AND 'grounded', 'bored' AND
## 'boring'. Every one of those pairs is redundant under substring matching and
## necessary under whole-word matching.
##
## An apostrophe is deliberately NOT a word character, so "the king's guard"
## still matches 'king'.
static func _keyword_present(haystack: String, needle: String) -> bool:
	if needle.is_empty():
		return false
	if needle.find(" ") != -1:
		return haystack.find(needle) != -1
	var from: int = 0
	while from <= haystack.length():
		var at: int = haystack.find(needle, from)
		if at == -1:
			return false
		var before_ok: bool = at == 0 or not _is_word_char(haystack[at - 1])
		var after_idx: int = at + needle.length()
		var after_ok: bool = after_idx >= haystack.length() or not _is_word_char(haystack[after_idx])
		if before_ok and after_ok:
			return true
		from = at + 1
	return false


## Word characters for boundary purposes. The haystack is already lowercased.
static func _is_word_char(c: String) -> bool:
	return c.length() == 1 and "abcdefghijklmnopqrstuvwxyz0123456789".find(c) != -1
