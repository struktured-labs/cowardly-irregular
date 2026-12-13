extends Node

## The ready pool (spec 2b.2): one LLM-written, synthesized line per speaker + trigger, filled one at a time while nothing else uses the GPU.

const TRIGGER_ORDER := ["turn_start", "big_hit_taken", "low_hp", "used_signature_ability", "victory"]
const SYNTH_TIMEOUT_SEC := 20.0
const FAIL_COOLDOWN_MSEC := 5000
## Ceiling for the backoff below. Five minutes still recovers from a server blip within
## one battle, and bounds a hopeless model to 12 attempts an hour instead of 720.
const FAIL_BACKOFF_CAP_MSEC := 300000
## Minimum gap between fills, so the prefetch cannot hold the LLM channel back to back.
## `_process` re-grabbed it the instant it freed, so while slots were empty the channel was
## busy continuously and a player talking to an NPC queued behind a whole prefetch round
## trip — LLMService is strict FIFO with no priority (`_submit_and_wait` appends,
## `_process_queue` takes the front). Spacing costs the pool nothing: a character speaks at
## most once per PARTY_LINE_COOLDOWN_ROUNDS, so filling ahead slowly is still well ahead.
const MIN_FILL_GAP_MSEC := 15000
const STASH_CAP := 8

var store: VoicePoolStore
var discarded: int = 0
var repeated: int = 0
var _filling := false
var _retry_after_msec := 0
## Consecutive failed fills, reset by the first success. Every attempt is an UNCACHED
## completion (`{"cache": false}` in _fill), so a flat 5s retry on a model that cannot
## produce a usable line spent 12 round trips a minute, indefinitely, on the player's own
## key — and `next_empty_slot` keeps handing back the same empty slot, so it never stops.
var consecutive_failures: int = 0
## Earliest next fill, enforcing MIN_FILL_GAP_MSEC. Separate from _retry_after_msec so the
## failure backoff and the politeness gap compose: whichever is later wins.
var _next_fill_msec: int = 0
var _stash: Dictionary = {}
var _stash_order: Array[String] = []
var _next_token := 0
var _recent: Dictionary = {}
## The fill's own ask: cancelled the moment anything else waits for the LLM, so a prefetch never makes a player's ask wait.
var _fill_token: Dictionary = {"cancelled": false}
var _asking := false


func _ready() -> void:
	store = VoicePoolStore.new()
	store.load_from_disk()
	var vs := get_node_or_null("/root/VoiceService")
	if vs != null and store.drop_stale(vs._cast) > 0:
		store.save()


func _process(_delta: float) -> void:
	_yield_to_a_waiting_ask()
	if can_fill():
		var slot := next_empty_slot()
		if not slot.is_empty():
			fill_slot(slot[0], slot[1])


## Prefetch is the lowest priority there is: a queued ask behind it cancels it rather than waiting out its round trip.
func _yield_to_a_waiting_ask() -> void:
	if not _asking or _fill_token["cancelled"]:
		return
	var llm := get_node_or_null("/root/LLMService")
	if llm != null and llm.has_queued_request():
		_fill_token["cancelled"] = true


## The player opted into both LLM party lines and live voice, on desktop.
func is_enabled() -> bool:
	var vs := get_node_or_null("/root/VoiceService")
	var gs := get_node_or_null("/root/GameState")
	if vs == null or gs == null or vs.is_web:
		return false
	return bool(gs.get("tts_live_enabled")) and bool(gs.get("party_llm_dialogue_enabled"))


func can_fill() -> bool:
	var now: int = Time.get_ticks_msec()
	if _filling or now < _retry_after_msec or now < _next_fill_msec or not is_enabled():
		return false
	var vs := get_node_or_null("/root/VoiceService")
	var llm := get_node_or_null("/root/LLMService")
	if llm == null or not llm.is_available() or not llm.is_idle():
		return false
	return vs.is_live_ready() and not vs.is_busy()


func _speakers() -> Array[String]:
	var vs := get_node_or_null("/root/VoiceService")
	var gs := get_node_or_null("/root/GameState")
	var out: Array[String] = []
	if vs == null or gs == null:
		return out
	for m in gs.player_party:
		var job := str((m as Dictionary).get("job_id", ""))
		if job != "" and not vs.voice_for(job).is_empty() and not out.has(job):
			out.append(job)
	return out


## Most frequent trigger first, so the lines a battle needs soonest are ready soonest.
func next_empty_slot() -> Array:
	for trigger in TRIGGER_ORDER:
		for speaker in _speakers():
			if not store.has_line(speaker, trigger):
				return [speaker, trigger]
	return []


## Jobs, party members and every monster: a line written before its battle cannot know who is in it.
func forbidden_names() -> Array[String]:
	var out: Array[String] = []
	var js := get_node_or_null("/root/JobSystem")
	if js != null and "jobs" in js:
		for j in js.jobs.keys():
			out.append(str(j).replace("_", " "))
			out.append(str((js.jobs[j] as Dictionary).get("name", "")))
	for n in _world_job_names():
		if n.contains(" "):
			out.append(n)
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		for m in gs.player_party:
			out.append(str((m as Dictionary).get("name", "")))
	var es := get_node_or_null("/root/EncounterSystem")
	if es != null and "monster_database" in es:
		for id in es.monster_database:
			out.append(str(id).replace("_", " "))
			out.append(str((es.monster_database[id] as Dictionary).get("name", "")))
	return out


## A single-word world job name (Steamknight, Faith, Voice) is a TITLE only when capitalised mid-sentence; as a plain word it is fine.
func forbidden_titles() -> Array[String]:
	var out: Array[String] = []
	for n in _world_job_names():
		if not n.contains(" "):
			out.append(n)
	return out


## Every job's name in every world: a pooled line may play in any of them, so none of them may appear in it.
func _world_job_names() -> Array[String]:
	var out: Array[String] = []
	var js := get_node_or_null("/root/JobSystem")
	if js == null or not ("job_world_names" in js):
		return out
	var per_job: Variant = (js.job_world_names as Dictionary).get("jobs", {})
	if not (per_job is Dictionary):
		return out
	for j in per_job:
		var names: Variant = per_job[j]
		if names is Dictionary:
			for theme in names:
				var n := str(names[theme]).strip_edges()
				if n != "" and not out.has(n):
					out.append(n)
	return out


func fill_slot(speaker: String, trigger: String) -> bool:
	_filling = true
	_fill_token = {"cancelled": false}
	var ok := await _fill(speaker, trigger)
	_filling = false
	## Set on BOTH outcomes: the gap is about not hogging the channel, and a failed attempt
	## occupied it just as long as a successful one.
	_next_fill_msec = Time.get_ticks_msec() + MIN_FILL_GAP_MSEC
	## A fill that stepped aside did nothing wrong, so it earns no backoff.
	if not ok and _fill_token["cancelled"]:
		return false
	if ok:
		## A success clears the debt: one blip must never leave prefetch permanently slow.
		consecutive_failures = 0
	else:
		consecutive_failures += 1
		_retry_after_msec = Time.get_ticks_msec() + fail_cooldown_msec()
	return ok


## 5s doubling to the cap: 5, 10, 20, 40, 80, 160, 300, 300… The first failure is unchanged,
## because the common case is a transient one and should still retry promptly.
func fail_cooldown_msec() -> int:
	var shift: int = mini(maxi(consecutive_failures - 1, 0), 16)
	return mini(FAIL_COOLDOWN_MSEC << shift, FAIL_BACKOFF_CAP_MSEC)


func _fill(speaker: String, trigger: String) -> bool:
	var pp := get_node_or_null("/root/PartyPersonas")
	var llm := get_node_or_null("/root/LLMService")
	var vs := get_node_or_null("/root/VoiceService")
	if pp == null or llm == null or vs == null:
		return false
	var key := VoicePoolStore.slot_key(speaker, trigger)
	var phrases: Array = pp.get_signature_phrases(speaker)
	var prompt := DialoguePrompts.build_pooled_party_line(str(pp.get_persona(speaker)), phrases, speaker, trigger, _held_lines(speaker).slice(-8))
	_asking = true
	var raw: Variant = await llm.complete_json(prompt, DialoguePrompts.PARTY_LINE_GUARD, DialoguePrompts.FALLBACK_PARTY_LINE, {"cache": false, llm.CANCEL_TOKEN: _fill_token, "wire_schema": DialoguePrompts.party_line_wire_schema()})
	_asking = false
	if _fill_token["cancelled"]:
		return false
	var line := str(DialoguePrompts.validate_party_line(raw).get("line", ""))
	if line == "" or not is_enabled():
		return false
	if VoicePoolStore.names_anyone(line, forbidden_names()) or VoicePoolStore.names_a_title(line, forbidden_titles()):
		discarded += 1
		return false
	if _repeats_the_pool(speaker, line, phrases):
		repeated += 1
		return false
	var stream: AudioStream = await vs.synthesize(speaker, line, SYNTH_TIMEOUT_SEC)
	if stream == null:
		return false
	var v: Dictionary = vs.voice_for(speaker)
	store.put(speaker, trigger, line, str(v.get("voice", "")), int(v.get("rev", 0)))
	store.save()
	var recent: Array = _recent.get(key, [])
	recent.append(line)
	_recent[key] = recent.slice(-5)
	return true


## Every line this speaker has ready, plus what it already said this session.
func _held_lines(speaker: String) -> Array:
	var out: Array = store.lines_for(speaker)
	for k in _recent:
		if str(k).begins_with(speaker + "|"):
			out.append_array(_recent[k])
	return out


## cowir-story 2026-10-06: never the same line twice from one speaker, and at most one pooled line per speaker quoting a signature phrase.
func _repeats_the_pool(speaker: String, line: String, phrases: Array) -> bool:
	var n := normalized(line)
	for held in _held_lines(speaker):
		if normalized(str(held)) == n:
			return true
	if not quotes_phrase(line, phrases):
		return false
	return store.lines_for(speaker).any(func(l): return quotes_phrase(l, phrases))


## Lowercase letters and digits, single-spaced: a repeat is a repeat whatever its punctuation.
static func normalized(line: String) -> String:
	var re := RegEx.new()
	re.compile("[^a-z0-9]+")
	return re.sub(line.to_lower(), " ", true).strip_edges()


## A line quotes a phrase when it carries a whole sentence of it (two words or more); shared vocabulary does not count.
static func quotes_phrase(line: String, phrases: Array) -> bool:
	var hay := " %s " % normalized(line)
	var split := RegEx.new()
	split.compile("[.!?\u2026]+")
	for p in phrases:
		for sentence in [str(p)] + Array(split.sub(str(p), "|", true).split("|")):
			var s := normalized(sentence)
			if s.split(" ").size() >= 2 and hay.contains(" %s " % s):
				return true
	return false


## A ready line and a one-shot token for its audio. {} when the pool has nothing playable.
func take_line(speaker: String, trigger: String) -> Dictionary:
	if not is_enabled() or not store.has_line(speaker, trigger):
		return {}
	## PEEK, not take: the slot was spent before the audio was resolved, so every miss destroyed a
	## line that cost an LLM call and a synthesis. A wedged mix is the case the cache itself guards
	## against — get_cached keeps the key on purpose — and the slot was thrown away anyway.
	var slot := store.peek(speaker, trigger)
	var vs := get_node_or_null("/root/VoiceService")
	var stream: AudioStream = vs.get_cached(speaker, str(slot["line"])) if vs != null else null
	if stream == null:
		## Blob gone (evicted, unreadable, or the voice changed under it) — the slot can never
		## play, so spend it and let the filler replace it. Blob still there means a transient
		## refusal: keep the slot and try again next turn rather than wedging it forever.
		if vs == null or not vs.has_cached(speaker, str(slot["line"])):
			store.take(speaker, trigger)
			store.save()
		return {}
	store.take(speaker, trigger)
	store.save()
	_next_token += 1
	var token := "pool:%d" % _next_token
	_stash[token] = stream
	_stash_order.append(token)
	while _stash_order.size() > STASH_CAP:
		_stash.erase(_stash_order.pop_front())
	return {"line": str(slot["line"]), "token": token}


func claim_stream(token: String) -> AudioStream:
	var s: AudioStream = _stash.get(token, null)
	_stash.erase(token)
	_stash_order.erase(token)
	return s
