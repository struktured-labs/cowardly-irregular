## LLMService — autoload singleton; central registry for LLM inference.
##
## Public API (all methods are safe to call when LLM is disabled):
##   is_available() -> bool
##   complete(prompt, fallback, opts)       -> Variant   (free text)
##   complete_json(prompt, schema, fallback, opts) -> Variant  (dict or fallback)
##   choose(prompt, valid_options, fallback, opts) -> String  (guaranteed ∈ options ∪ {fallback})
##   cancel_all(reason)                     — call on scene change
##
## Internals:
##   - Single in-flight request (serialized queue); requests queue while one is active.
##   - Per-session cache keyed by hash(mode+prompt+opts); bypassed on json_mode.
##   - Drop-oldest queue overflow (cap: QUEUE_CAP).
##   - inference_failed signal emitted on every fallback for telemetry.
##   - cancel_all routes all pending + in-flight requests to their fallbacks.
##
## Backend selection (first is_ready() wins):
##   LocalBackend → HTTPBackend → NullBackend
##
## Threading invariant: never blocks the main thread.  Uses `await signal`.
## Callers must also `await` — complete/complete_json/choose are async.

extends Node

# ── Signals ───────────────────────────────────────────────────────────────────

## Emitted every time a fallback is used (LLM failed or was skipped).
signal inference_failed(mode: String, reason: String)

## Emitted every time a request resolves to a guarded, non-fallback result.
signal inference_succeeded(mode: String)


# ── Constants ─────────────────────────────────────────────────────────────────
const QUEUE_CAP:          int    = 16    # Max queued (waiting) requests.
## opts key: this request belongs to no scene, so a scene change does not cancel it.
const OUTLIVES_SCENE_CHANGE := "outlives_scene_change"
## A JSON request with this opt goes out in plain JSON mode, with no schema: measured, the Rule Composer reads 12/12 that way and 10/12 under any schema.
const PLAIN_JSON := "plain_json"
## opts key: a Dictionary the caller shares; setting its "cancelled" true abandons the request like a timeout, so a dismissed screen does not keep the single queue busy.
const CANCEL_TOKEN := "cancel_token"
const CACHE_TTL_SECONDS:  float  = 300.0 # 5-minute TTL on cached responses.
const MAX_TEXT_CHARS:     int    = 2000  # Hard cap on free-text responses.
const MAX_CHOICE_TOKENS:  int    = 120   # Guard for choice-string length.

## Client-side guard. If the backend HTTPRequest hasn't resolved within
## CLIENT_TIMEOUT_SEC the awaiting caller takes the fallback so the player is
## never frozen for the full HTTPRequest timeout (default 30s). The backend
## request keeps running but is dropped on arrival via the stale-id guard.
## Matches design doc :155 ("set_can_move(false) freezes player for up to 30s
## during HTTPRequest timeout — no thinking indicator, no 6s guard").
const CLIENT_TIMEOUT_SEC: float  = 6.0

## Refusal pattern — any response starting/containing these is rejected.
const REFUSAL_PATTERNS: Array[String] = [
	"as an ai",
	"i'm an ai",
	"i cannot",
	"i'm unable",
	"i am unable",
]

# Request modes (used as cache key prefix + guard selector).
const MODE_TEXT   := "text"
const MODE_JSON   := "json"
const MODE_CHOICE := "choice"


# ── Configuration ─────────────────────────────────────────────────────────────
## False on Android and in a demo, where a saved ON (or a save copied from desktop) must not switch this on; a test sets it.
var llm_possible: bool = LLMContext.llm_possible()

## Master enable flag — when false, every call returns its fallback immediately.
var llm_enabled: bool = LLMContext.dynamic_dialogue_default():
	set(value):
		var was: bool = llm_enabled
		llm_enabled = value and llm_possible
		if llm_enabled and not was:
			_wake_waiting_probe()

## Backend instances (set up in _ready; replaceable for testing).
var _backends: Array[LLMBackend] = []

## Active backend (resolved lazily by _select_backend).
var _active_backend: LLMBackend = null


# ── Internal state ────────────────────────────────────────────────────────────

# Per-session response cache.  { cache_key:String → { text:String, ts:float } }
var _cache: Dictionary = {}

# Single in-flight slot: id of the current request, or "" if idle.
var _inflight_id: String = ""
## The opts of the request in flight; cancel_all reads whether it outlives a scene change.
var _inflight_opts: Dictionary = {}

# Queue of pending requests: Array of { id, resolve_signal, prompt, mode, opts, valid_options, fallback }
var _queue: Array[Dictionary] = []

# Maps request_id → signal for callers awaiting a result.
# We use a per-request Signal object created via Signal-as-value pattern.
# In GDScript 4 we store a Callable per id and use a local signal workaround.
# The implementation below uses a Dictionary of { id → result_container } where
# result_container is an Array[Variant] (mutable by reference via the closure).

# Pending completions map: id → Array (mutable box: [resolved:bool, value:Variant])
var _pending_boxes: Dictionary = {}

# Cancellation set: ids that have been cancelled.
var _cancelled_ids: Dictionary = {}

# Drain guard: true while cancel_all() is unwinding state so that any
# request_finished signal emitted synchronously by backend.cancel_all()
# does not re-enter _process_queue and submit a fresh request.
var _draining: bool = false

## True once 'no backend ready' has been logged this session.
## _select_backend() runs on every complete() call, so without this gate
## the warning fires for every NPC interaction / boss-strategy probe /
## party-chat fetch when LLM is enabled but no backend is reachable.
## One warning per session is plenty — it's status, not per-call info.
var _no_backend_warned: bool = false

# Active DynamicConversation registry — references to live DynamicConversation
# nodes so a scene-change can abort each one's UI/movement reset (LLM cancel
# alone leaves the choice menu visible).
var _active_conversations: Array = []


# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	# R4 (pause-safe): keep the await/poll loop alive when the SceneTree is
	# paused. _await_box yields on get_tree().process_frame; if the game pauses
	# mid-conversation a default-mode autoload would stop ticking and the
	# awaiting coroutine (and its CLIENT_TIMEOUT_SEC guard) would freeze until
	# unpause. PROCESS_MODE_ALWAYS makes the timeout fire regardless of pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if llm_possible:
		_start_local_model()
	else:
		llm_enabled = false  # a demo's default is the full game's, which is on
	_build_backends()
	_select_backend()


var _local_model: LocalModelServer = null


## Starts the player's local model (if settings.json names one) before the backends read their endpoint.
func _start_local_model() -> void:
	_local_model = LocalModelServer.new()
	_local_model.name = "LocalModelServer"
	add_child(_local_model)
	_local_model.plan_from_settings()
	if _local_model.start():
		_local_model_loading = true
		# A weak box can take longer than one fixed wait to load the model; keep asking until it answers.
		get_tree().create_timer(LOCAL_MODEL_POLL_SEC).timeout.connect(_on_local_model_poll.bind(LOCAL_MODEL_POLL_SEC))


const LOCAL_MODEL_POLL_SEC := 4.0
const LOCAL_MODEL_WAIT_SEC := 90.0
## True from a successful start until the model answers or the wait runs out.
var _local_model_loading: bool = false
## True once the server the game started exited before its model ever answered.
var _local_model_exited: bool = false


## Pure: seconds until the next look at a loading local model, or -1 to stop looking.
static func local_model_poll_delay(waited_sec: float, reached: bool) -> float:
	if reached or waited_sec >= LOCAL_MODEL_WAIT_SEC:
		return -1.0
	return LOCAL_MODEL_POLL_SEC


func _on_local_model_poll(waited_sec: float) -> void:
	var http: Node = get_node_or_null("HTTPBackend")
	if http == null or not http.has_method("refresh_availability") or _local_model_plan().is_empty():
		_local_model_loading = false
		return
	if str(http.get("base_url")) != str(_local_model_plan().get("base_url", "")):
		_local_model_loading = false
		return
	if not bool(http.get("_ready_flag")) and _local_model.unit_state() == "stopped":
		_local_model_loading = false
		_local_model_exited = true
		push_warning("[LLMService] the local model server stopped before it answered; see journalctl --user -u %s" % LocalModelServer.UNIT)
		return
	var delay := local_model_poll_delay(waited_sec, bool(http.get("_ready_flag")))
	if delay < 0.0:
		_local_model_loading = false
		if not bool(http.get("_ready_flag")):
			push_warning("[LLMService] the local model did not answer within %ds; still checking every %ds." % [int(LOCAL_MODEL_WAIT_SEC), int(HTTPBackend.PROBE_INTERVAL_SEC)])
		return
	http.refresh_availability()
	get_tree().create_timer(delay).timeout.connect(_on_local_model_poll.bind(waited_sec + delay))


const LOCAL_MODEL_MAX_RESTARTS := 3
## True once the local model this game started has answered at least once.
var _local_model_answered: bool = false
## Restarts this session of a local model that answered and then stopped (its unit's RuntimeMaxSec, or a crash).
var _local_model_restarts: int = 0
## True once a model that answered has stopped and will not be started again this session.
var _local_model_gave_up: bool = false


## Pure: restart only a model that answered before and whose unit is gone; one that dies while loading would only die again.
static func should_restart_local_model(answered_before: bool, unit_state: String, restarts: int) -> bool:
	return answered_before and unit_state == "stopped" and restarts < LOCAL_MODEL_MAX_RESTARTS


func _on_http_availability_changed(available: bool) -> void:
	var http: Node = get_node_or_null("HTTPBackend")
	if http == null or _local_model_plan().is_empty():
		return
	if str(http.get("base_url")) != str(_local_model_plan().get("base_url", "")):
		return
	if available:
		_local_model_answered = true
		_local_model_gave_up = false
		return
	var state := _local_model.unit_state()
	if not should_restart_local_model(_local_model_answered, state, _local_model_restarts):
		if _local_model_answered and state == "stopped" and not _local_model_gave_up:
			_local_model_gave_up = true
			push_warning("[LLMService] the local model stopped again after %d restarts; it stays down this session. See journalctl --user -u %s." % [_local_model_restarts, LocalModelServer.UNIT])
		return
	_local_model_restarts += 1
	push_warning("[LLMService] the local model stopped after answering (its unit runs at most %dh); restarting it (%d of %d)." % [LocalModelServer.RUNTIME_MAX_SEC / 3600, _local_model_restarts, LOCAL_MODEL_MAX_RESTARTS])
	if _local_model.start():
		_local_model_loading = true
		_local_model_exited = false
		get_tree().create_timer(LOCAL_MODEL_POLL_SEC).timeout.connect(_on_local_model_poll.bind(LOCAL_MODEL_POLL_SEC))
	else:
		_local_model_gave_up = true


## Only a server that actually came up redirects the endpoint; a failed start leaves Ollama in place.
func _local_model_plan() -> Dictionary:
	if _local_model == null or not _local_model.serving:
		return {}
	return _local_model.plan


func _build_backends() -> void:
	# NullBackend is always added last as the guaranteed fallback.
	# HTTPBackend and LocalBackend are added if they exist in the scene tree
	# already (set up by an external configurator), or created with defaults.
	var http := HTTPBackend.new()
	http.name = "HTTPBackend"
	add_child(http)
	http.availability_changed.connect(_on_http_availability_changed)

	var null_be := NullBackend.new()
	null_be.name = "NullBackend"
	add_child(null_be)

	_backends = [http, null_be]

	# Connect all backends.
	for be in _backends:
		be.request_finished.connect(_on_backend_finished)

	# Apply BYOK config from GameState — if the user toggled custom
	# backend on, this swaps the HTTPBackend defaults (localhost
	# Ollama) for their endpoint + key + model. Defaults survive if
	# BYOK is off.
	apply_byok_config()


## Public: re-read GameState's BYOK config and apply it to the
## HTTPBackend. Settings menu calls this when the user toggles the
## BYOK switch or edits a field at runtime — without it, the change
## doesn't take effect until the next game restart.
##
## When llm_custom_backend_enabled = false, this REVERTS the backend
## to the localhost Ollama defaults so toggling off doesn't strand the
## user with a half-applied config.
##
## Returns true if any backend got reconfigured; false if no BYOK
## fields exist (e.g. very early boot before GameState autoload).
func apply_byok_config() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return false
	if not ("llm_custom_backend_enabled" in gs):
		return false
	# Web build never holds keys — defensive even though GameState's
	# load_settings skips the BYOK section in web.
	if OS.has_feature("web"):
		return false
	var http: LLMBackend = null
	for be in _backends:
		if be is HTTPBackend:
			http = be
			break
	if http == null:
		return false
	if gs.llm_custom_backend_enabled and gs.byok_config_complete():
		# Stripped HERE because this is the one funnel every saved config comes through: a
		# pasted key or URL carries invisible whitespace, and Godot either refuses the
		# request outright (space -> error 31) or sends it and gets HTTP 400 (newline).
		# Both surface as a retry promise no amount of waiting can keep. Edges only, so a
		# value with an inner space is left exactly as the player typed it.
		http.base_url = str(gs.llm_custom_base_url).strip_edges()
		http.api_format = str(gs.llm_custom_api_format)
		http.model = str(gs.llm_custom_model).strip_edges()
		http.api_key = str(gs.llm_custom_api_key).strip_edges()
		_log_byok_applied(http)
	else:
		# Enabled-but-incomplete is the silent-fallback trap: the toggle reads ON,
		# the fields are blank, and Ollama answers every probe as if BYOK worked.
		if gs.llm_custom_backend_enabled:
			push_warning("[LLMService] BYOK is ON but base_url/model are empty — falling back to local Ollama. Your custom endpoint and key are NOT in use. Switched BYOK OFF so Settings stops reading ON; Set Up Your AI Server to add an endpoint.")
			# 2026-09-28: his settings sat ON-and-empty for days; the row read ON while every call went to Ollama.
			gs.llm_custom_backend_enabled = false
		http.base_url = "http://localhost:11434"
		http.api_format = "ollama"
		http.model = "llama3"
		http.api_key = ""
		# A local model the game started itself (LocalModelServer) outranks the Ollama default.
		var local: Dictionary = _local_model_plan()
		if bool(local.get("ok", false)):
			http.base_url = str(local["base_url"])
			http.api_format = str(local["api_format"])
			http.model = str(local["model"])
	# Probe the new endpoint NOW — the interval gate would otherwise block it for 30s.
	if http.has_method("invalidate_and_reprobe"):
		http.invalidate_and_reprobe()
	elif "_ready_flag" in http:
		http._ready_flag = false
	# Reset the "no backend" warning gate so a successful BYOK swap
	# can re-warn cleanly if the new endpoint also fails.
	_no_backend_warned = false
	return true


func _log_byok_applied(http: LLMBackend) -> void:
	print(byok_log_line(http))


## The BYOK config line, built rather than printed, so the one property that
## matters can be asserted on the TEXT instead of read in the source.
##
## `llm_custom_api_key` is SENSITIVE — never log, never print (`GameState.llm_custom_api_key`'s SENSITIVE marker,
## struktured's standing rule). This reports the key's PRESENCE and never its
## value, not even masked: a masked key still leaks length and both ends, and
## `user://logs/godot.log` persists on disk where a config line does not expire.
##
## The tempting edit is one token — swapping "<set>" for the masked helper "just
## for debugging" — and it is irreversible once a player has run it. Pinned by
## test_the_byok_log_never_carries_the_key.
static func byok_log_line(http: LLMBackend) -> String:
	return "[LLMService] BYOK applied: format=%s url=%s model=%s key=%s" % [
		str(http.api_format),
		str(http.base_url),
		str(http.model),
		"<set>" if str(http.api_key) != "" else "<empty>",
	]


func _select_backend() -> void:
	_active_backend = null
	for be in _backends:
		if be.is_ready():
			_active_backend = be
			break
	if _active_backend == null:
		if not _no_backend_warned:
			push_warning("[LLMService] No ready backend found — all calls will use fallbacks.")
			_no_backend_warned = true
	else:
		# Reset the gate when a backend comes back online (Ollama
		# returned, HTTP started accepting connections) — next outage
		# gets its own one-shot warning.
		_no_backend_warned = false


# ── Public API ────────────────────────────────────────────────────────────────

## Returns true when the LLM is enabled AND at least one non-Null backend is ready.
## ⛔ MODEL TEXT REACHES A BBCODE PARSER. `CutsceneDialogue._text_label` (`:735`) and
## `BattleDialogue._text_label` (`:292`) are RichTextLabels with `bbcode_enabled = true`, and the
## authored string is assigned RAW. A generated line containing `[s]`, `[b]` or `[color=red]` has
## those characters SILENTLY EATEN — measured on the shipped configuration: `[s]struck[/s]` renders
## as 6 of 13 characters.
##
## ⚠️ Nothing in the game emits a bbcode tag on purpose (zero authored strings in all of `data/`
## contain one) and the prompt says nothing about markup, so a model is neither constrained nor
## expected to avoid them. The game's own voice uses `[QUERY: ...]`/`[MEMORY_OVERFLOW]`, which makes
## a model reaching for brackets likely rather than remote.
##
## 🔑 `[lb]` is BBCode's own escape for a literal `[`, so the player sees the bracket the model
## wrote. Applied to GENERATED lines only — authored prose is untouched, per cowir-main's ruling,
## which is why this lives in the LLM layer and not at the shared sink.
static func escape_markup(text: String) -> String:
	return text.replace("[", "[lb]")


func is_available() -> bool:
	if not llm_enabled:
		return false
	for be in _backends:
		if be.backend_id() != "null" and be.is_ready():
			return true
	return false


## Reachability readout for UI. Returns {} when no real backend exists, so a
## caller can distinguish "no backend configured" from "backend unreachable".
## Passthrough so UI never reaches into backend internals.
func get_backend_status() -> Dictionary:
	for be in _backends:
		if be.backend_id() != "null" and be.has_method("get_availability_info"):
			var info: Dictionary = be.get_availability_info()
			info["llm_enabled"] = llm_enabled
			info.merge(local_model_status(str(be.get("base_url")) if "base_url" in be else ""), true)
			return info
	return {}


## What the Settings row needs about a local model this game started, keyed to the endpoint in use.
func local_model_status(base_url: String) -> Dictionary:
	var plan := _local_model_plan()
	var ours := not plan.is_empty() and base_url != "" and base_url == str(plan.get("base_url", ""))
	var file := ""
	if ours:
		var args: PackedStringArray = plan.get("args", PackedStringArray())
		var at := args.find("-m")
		file = args[at + 1].get_file() if at >= 0 and at + 1 < args.size() else str(plan.get("model", ""))
	return {"local_model": ours, "local_model_loading": ours and _local_model_loading,
		"local_model_exited": ours and _local_model_exited,
		"local_model_gave_up": ours and _local_model_gave_up, "local_model_restarts": _local_model_restarts,
		"local_model_max_restarts": LOCAL_MODEL_MAX_RESTARTS,
		"local_model_file": file, "local_poll_sec": LOCAL_MODEL_POLL_SEC}


## A backend that held its boot probe back for the toggle sends it now.
func _wake_waiting_probe() -> void:
	for be in _backends:
		if is_instance_valid(be) and "waits_for_toggle" in be and bool(be.get("waits_for_toggle")):
			be.refresh_availability()


## Force an immediate reachability re-probe (Settings "test connection").
## Returns false when there's no real backend to probe.
func refresh_backend_availability() -> bool:
	for be in _backends:
		if be.backend_id() != "null" and be.has_method("refresh_availability"):
			be.refresh_availability()
			return true
	return false


## Free-text completion.  Returns `fallback` if LLM is off or fails.
## MUST be awaited: `var result = await LLMService.complete(prompt, fallback)`
func complete(prompt: String, fallback: String, opts: Dictionary = {}) -> Variant:
	if not llm_enabled:
		return fallback
	_select_backend()  # Re-probe readiness on each call.
	if _active_backend == null or not _active_backend.is_ready():
		inference_failed.emit(MODE_TEXT, "no ready backend")
		return fallback

	## opts.cache = false opts OUT, as choose() already allows: a one-shot line must not replay a cached reply.
	var use_cache: bool = bool(opts.get("cache", true))
	var cache_key: String = _cache_key(MODE_TEXT, prompt, opts)
	var cached = _get_cache(cache_key) if use_cache else null
	if cached != null:
		return cached

	var raw: Variant = await _submit_and_wait(prompt, opts)
	if raw == null:
		inference_failed.emit(MODE_TEXT, "request failed or cancelled")
		return fallback

	var guarded: Variant = _guard_text(str(raw), fallback)
	if guarded == fallback:
		inference_failed.emit(MODE_TEXT, "guard rejected response")
	else:
		if use_cache:
			_set_cache(cache_key, guarded)
		inference_succeeded.emit(MODE_TEXT)
	return guarded


## True when nothing is in flight or queued: the voice pool's cue that the GPU is free.
func is_idle() -> bool:
	return _inflight_id == "" and _queue.is_empty()


## Someone is waiting behind the request in flight.
func has_queued_request() -> bool:
	return not _queue.is_empty()


## JSON-mode completion validated against `schema`.
## `schema` keys are required; primitive type and enum constraints are checked.
## Returns `fallback` on any failure.
## MUST be awaited.
## `opts.report` (a Dictionary) receives THIS call's fallback reason; inference_failed can't say whose request failed.
static func _report(opts: Dictionary, reason: String) -> void:
	if opts.get("report") is Dictionary:
		(opts["report"] as Dictionary)["reason"] = reason


## HOW a request ended with no reply (cancelled by what, timed out, the server's error), beside `reason`, whose fixed strings callers match on.
static func _report_detail(opts: Dictionary, detail: String) -> void:
	if opts.get("report") is Dictionary:
		(opts["report"] as Dictionary)["detail"] = detail


func complete_json(prompt: String, schema: Dictionary, fallback: Variant, opts: Dictionary = {}) -> Variant:
	if not llm_enabled:
		return fallback
	_select_backend()
	if _active_backend == null or not _active_backend.is_ready():
		_report(opts, "no ready backend")
		inference_failed.emit(MODE_JSON, "no ready backend")
		return fallback

	# NullBackend is always ready and declares supports_json() == false — don't ask it for JSON.
	if _active_backend.has_method("supports_json") and not _active_backend.supports_json():
		_report(opts, "backend cannot produce JSON")
		inference_failed.emit(MODE_JSON, "backend cannot produce JSON")
		return fallback

	# JSON responses are not cached (high variance + ephemeral by design).
	var merged_opts: Dictionary = opts.duplicate()
	merged_opts["json_mode"] = true
	## A feature whose guard leaves a key optional sends its own fuller schema: one built from the guard forbids that key on the wire.
	var wire: Variant = merged_opts.get("wire_schema")
	merged_opts.erase("wire_schema")
	merged_opts["json_schema"] = wire if wire is Dictionary and not (wire as Dictionary).is_empty() else to_json_schema(schema)
	if bool(merged_opts.get(PLAIN_JSON, false)):
		merged_opts.erase("json_schema")
	merged_opts.erase(PLAIN_JSON)

	var raw: Variant = await _submit_and_wait(prompt, merged_opts)
	if raw == null:
		_report(opts, "request failed or cancelled")
		inference_failed.emit(MODE_JSON, "request failed or cancelled")
		return fallback

	var guarded: Variant = _guard_json(str(raw), schema, fallback)
	# `==` on mismatched Variant types is a GDScript error that aborts this function.
	if typeof(guarded) == typeof(fallback) and guarded == fallback:
		_report(opts, "guard rejected response")
		inference_failed.emit(MODE_JSON, "guard rejected response")
	else:
		inference_succeeded.emit(MODE_JSON)
	return guarded


## Choice selection: returns a string guaranteed to be in `valid_options`,
## or `fallback` if the LLM fails or returns an unrecognised value.
## `fallback` MUST be a member of `valid_options` (asserted in debug builds).
## `opts.cache = false` asks the model every call; a repeated prompt otherwise replays one answer for CACHE_TTL_SECONDS.
## MUST be awaited.
func choose(prompt: String, valid_options: Array[String], fallback: String, opts: Dictionary = {}) -> String:
	assert(fallback in valid_options,
		"[LLMService] choose() fallback '%s' is not in valid_options." % fallback)

	if not llm_enabled:
		return fallback
	_select_backend()
	if _active_backend == null or not _active_backend.is_ready():
		inference_failed.emit(MODE_CHOICE, "no ready backend")
		return fallback

	var use_cache: bool = bool(opts.get("cache", true))
	var cache_key: String = _cache_key(MODE_CHOICE, prompt, opts)
	var cached = _get_cache(cache_key) if use_cache else null
	if cached != null and (cached as String) in valid_options:
		return cached as String

	var raw: Variant = await _submit_and_wait(prompt, opts)
	if raw == null:
		inference_failed.emit(MODE_CHOICE, "request failed or cancelled")
		return fallback

	var guarded: String = _guard_choice(str(raw), valid_options, fallback)
	if guarded == fallback and not (str(raw).strip_edges() in valid_options):
		inference_failed.emit(MODE_CHOICE, "guard rejected response")
	else:
		if use_cache:
			_set_cache(cache_key, guarded)
		inference_succeeded.emit(MODE_CHOICE)
	return guarded


## Register a live DynamicConversation so abort_all_conversations() can tear it
## down on scene change. Idempotent; stale (freed) entries are pruned lazily.
func register_conversation(conv: Node) -> void:
	if conv == null:
		return
	if not (conv in _active_conversations):
		_active_conversations.append(conv)


## Unregister a conversation that has ended normally.
func unregister_conversation(conv: Node) -> void:
	_active_conversations.erase(conv)


## Abort every registered conversation (calls abort() on each). Used by GameLoop
## on scene change so the choice menu / frozen player are reset alongside the
## LLM request cancel.
func abort_all_conversations() -> void:
	var snapshot: Array = _active_conversations.duplicate()
	_active_conversations.clear()
	for conv in snapshot:
		if conv != null and is_instance_valid(conv) and conv.has_method("abort"):
			conv.abort()


## Cancel all in-flight and queued requests.  Each pending caller receives its
## fallback (the deferred resolution in _on_backend_finished handles this).
## Call on every scene change to prevent stale responses from previous scenes.
##
## Ordering invariant (bug #3): we MUST resolve the in-flight box and clear
## _inflight_id BEFORE calling backend.cancel_all().  HTTPBackend.cancel_all()
## emits request_finished synchronously; if _inflight_id were still set, the
## emit would pass the stale-id guard inside _on_backend_finished, then call
## _process_queue() and submit the next queued request — while cancel_all is
## still trying to drain it.  The _draining flag below additionally no-ops
## _process_queue so re-entrancy is double-safe.
## Returns how many requests it cancelled; a spared request is not counted.
func cancel_all(reason: String = "scene_change") -> int:
	_draining = true
	var cancelled: int = 0
	## A scene change spares a request that belongs to no scene (opts.outlives_scene_change); any other reason cancels everything.
	var spare: bool = reason == "scene_change"

	# Snapshot the in-flight id so we can mark + resolve it without leaving
	# state observably half-cleared while we resolve.
	var in_id: String = _inflight_id
	var keep_inflight: bool = spare and in_id != "" and bool(_inflight_opts.get(OUTLIVES_SCENE_CHANGE, false))
	if not keep_inflight:
		_inflight_id = ""
		if in_id != "":
			## No _cancelled_ids entry: an in-flight id is never in _queue, so
			## _process_queue — the only reader — can never see it.
			cancelled += 1
			_report_detail(_inflight_opts, "cancelled (%s)" % reason)
			_resolve_box(in_id, null)
			_pending_boxes.erase(in_id)

	# Drain the queue — resolve each box with null so awaiting callers unblock.
	## No _cancelled_ids entries: a drained id leaves _queue below, so nothing marked here could ever reach the reader.
	var kept: Array[Dictionary] = []
	for item in _queue:
		if spare and bool((item["opts"] as Dictionary).get(OUTLIVES_SCENE_CHANGE, false)):
			kept.append(item)
			continue
		var id: String = item["id"]
		cancelled += 1
		_report_detail(item["opts"], "cancelled (%s)" % reason)
		_resolve_box(id, null)
		_pending_boxes.erase(id)
	_queue.clear()
	_queue.append_array(kept)

	# Now tell the backend to abort its HTTPRequest.  Any synchronously emitted
	# request_finished will hit the stale-id guard cleanly (in_id != _inflight_id="")
	# and the _draining flag below means even if it did reach _process_queue,
	# it would no-op.
	## The service sends one request at a time, so a spared in-flight request is the backend's only one: nothing to abort.
	if _active_backend != null and not keep_inflight:
		_active_backend.cancel_all()

	## The response cache is scene-scoped by contract — _get_cache's own severity
	## note says so, and until this line nothing made it true.
	clear_cache()

	_draining = false
	var line: String = cancel_line(reason, cancelled, kept.size() + (1 if keep_inflight else 0))
	if line != "":
		print(line)  # silent when nothing was waiting: a scene change with no request is not news
	## A spared request that was waiting behind a cancelled one goes out now.
	_process_queue()
	return cancelled


## The log line for a cancel, naming what it dropped and spared; "" when there was nothing to drop or spare.
static func cancel_line(reason: String, cancelled: int, spared: int) -> String:
	if cancelled == 0 and spared == 0:
		return ""
	return "[LLMService] cancel_all: %s — cancelled %d, spared %d" % [reason, cancelled, spared]


# ── Internal: request dispatch ────────────────────────────────────────────────

## Submit a request and await the response (as raw text Variant, or null on fail).
## This is the single choke-point through which all public API calls flow.
##
## Bug fix (Wave C): we race the in-flight HTTPRequest against a 6-second
## client-side timer. If the timer wins, _await_box marks the request as
## cancelled, resolves the box with null (so the caller picks its fallback),
## and emits inference_failed("…", "client_timeout") for telemetry. The
## backend HTTPRequest is left running — when it eventually completes,
## _on_backend_finished sees the stale-id guard (_inflight_id has moved on)
## and drops the response cleanly.
func _submit_and_wait(prompt: String, opts: Dictionary) -> Variant:
	var id: String = _generate_id()
	var box: Array = [false, null]  # [resolved, value]
	_pending_boxes[id] = box

	if _inflight_id != "":
		# Another request is in-flight; queue this one.
		if _queue.size() >= QUEUE_CAP:
			# Drop-oldest: evict the front of the queue.
			var dropped: Dictionary = _queue.pop_front()
			## No _cancelled_ids entry: the id is already out of the queue.
			var dropped_id: String = dropped["id"]
			_report_detail(dropped["opts"], "dropped from a full queue")
			_resolve_box(dropped_id, null)
			push_warning("[LLMService] Queue overflow — dropped request '%s'." % dropped_id)

		_queue.append({"id": id, "prompt": prompt, "opts": opts})
		# Wait for box to be resolved (by _process_queue when it's our turn).
		await _await_box(id, opts)
		# B1 (robust return): snapshot the resolved value the instant resolution
		# is observed. `box` is the same Array stored in _pending_boxes[id], and
		# cancel_all()/timeout paths may erase that dict entry (and other code may
		# reuse the id's slot); reading box[1] into a local NOW guarantees the
		# returned value can't be mutated out from under us afterwards.
		var queued_result: Variant = box[1]
		return queued_result

	# No in-flight — submit immediately.
	_inflight_id = id
	_inflight_opts = opts
	_active_backend.submit(id, prompt, opts)
	await _await_box(id, opts)
	# B1 (robust return): capture before returning — see note above.
	var result: Variant = box[1]
	return result


## Poll until box[0] is true, then return.  Uses a timer-based poll so we never
## spin-block the main thread.  This replaces a custom per-request Signal.
##
## Wave C: race the per-frame poll against a CLIENT_TIMEOUT_SEC timer. On
## timeout the box is force-resolved with null so the awaiting caller's
## fallback fires; the backend request is left in-flight and ignored on
## arrival via the stale-id guard in _on_backend_finished.
func _await_box(id: String, opts: Dictionary = {}) -> void:
	# Resolve the timeout for this call (allow override via opts for tests).
	var timeout: float = float(opts.get("client_timeout_sec", CLIENT_TIMEOUT_SEC))
	if timeout <= 0.0:
		# No client guard — fall back to legacy unbounded poll.
		while _pending_boxes.has(id) and not _pending_boxes[id][0]:
			await get_tree().process_frame
			if _token_cancelled(opts) and _pending_boxes.has(id) and not _pending_boxes[id][0]:
				_abandon(id, opts, false)
				return
		return

	# Wave F B4 fix — use wall-clock ticks instead of get_process_delta_time().
	# delta is the LAST process tick on this node — meaningless when the
	# LLMService autoload's process_mode is anything other than the default,
	# and outright zero for nodes that don't tick. Time.get_ticks_msec() is
	# always monotonic.
	var t0_msec: int = Time.get_ticks_msec()
	while _pending_boxes.has(id) and not _pending_boxes[id][0]:
		await get_tree().process_frame
		var elapsed: float = float(Time.get_ticks_msec() - t0_msec) / 1000.0
		if _token_cancelled(opts) and _pending_boxes.has(id) and not _pending_boxes[id][0]:
			_abandon(id, opts, false)
			return
		if elapsed >= timeout and _pending_boxes.has(id) and not _pending_boxes[id][0]:
			# Client timeout. Resolve the box with null so the awaiting
			# caller's fallback path fires immediately. Mark the id
			# cancelled and clear _inflight_id so:
			#   (a) the queue can dispatch the next pending request now,
			#       rather than waiting up to 30s for the HTTPRequest;
			#   (b) when the orphaned backend HTTPRequest eventually
			#       fires request_finished, the stale-id guard in
			#       _on_backend_finished (id != _inflight_id) drops it
			#       cleanly without re-resolving the box.
			# The _pending_boxes entry is erased here so the orphan can't
			# accidentally resolve into a re-used dict key later.
			_abandon(id, opts, true)
			return


## Shared by the client timeout and a caller's cancel token: resolve the caller with null, free the queue, abort the backend. A cancel reports no failure.
func _abandon(id: String, opts: Dictionary, timed_out: bool) -> void:
	_cancelled_ids[id] = true
	_report_detail(opts, "timed out after %.0fs%s" % [float(opts.get("client_timeout_sec", CLIENT_TIMEOUT_SEC)),
		"" if _inflight_id == id else " waiting behind another request"] if timed_out else "cancelled by the caller")
	_resolve_box(id, null)
	_pending_boxes.erase(id)
	if _inflight_id == id:
		_inflight_id = ""
	# R6 (no orphan requests): now that _inflight_id no longer points at
	# this id, ask the backend to abort the still-running HTTPRequest so
	# the node doesn't linger until the server (or the 30s HTTPRequest
	# timeout) replies. HTTPBackend.cancel(id) frees the HTTPRequest and
	# emits request_finished(id, ...) — possibly SYNCHRONOUSLY. That is
	# safe, and MEASURED which defence carries it (see
	# test_a_late_reply_cannot_overwrite_the_fallback):
	#   - LOAD-BEARING: _pending_boxes.erase(id) above. Remove it and the
	#     sync emit revives the request — that arm reds.
	#   - BELT AND BRACES: clearing _inflight_id before this call makes the
	#     stale-id guard hold too. Moving it AFTER the cancel reds nothing,
	#     so do not treat the ordering as the protection; the erase is.
	# This is independent of the cancel_all() path: _draining stays false
	# here, but the stale-id guard alone makes the sync emit harmless.
	if _active_backend != null and _active_backend.has_method("cancel"):
		_active_backend.cancel(id)
	if timed_out:
		var mode_label: String = MODE_JSON if opts.get("json_mode", false) else MODE_TEXT
		inference_failed.emit(mode_label, "client_timeout")
	# Kick the queue so any pending request runs immediately.
	_process_queue()


static func _token_cancelled(opts: Dictionary) -> bool:
	var t: Variant = opts.get(CANCEL_TOKEN)
	return t is Dictionary and bool((t as Dictionary).get("cancelled", false))


func _resolve_box(id: String, value: Variant) -> void:
	if _pending_boxes.has(id):
		_pending_boxes[id][0] = true
		_pending_boxes[id][1] = value
		# Don't erase yet — _await_box will see resolved=true and exit.


func _on_backend_finished(id: String, ok: bool, text: String, error: String) -> void:
	if id != _inflight_id:
		# Stale signal from a previous/cancelled request — ignore.
		return

	_inflight_id = ""

	if not ok:
		_report_detail(_inflight_opts, error if error != "" else "the server gave no reason")
	var value: Variant = text if ok else null
	_resolve_box(id, value)
	_pending_boxes.erase(id)

	# Dispatch the next queued request, if any.
	_process_queue()


func _process_queue() -> void:
	# Re-entrant guard: cancel_all() may indirectly trigger _on_backend_finished
	# synchronously (HTTPBackend.cancel_all emits request_finished in the same
	# call frame).  Skip dispatch while draining; cancel_all is mid-cleanup.
	if _draining:
		return
	if _queue.is_empty() or _inflight_id != "":
		return

	# Re-check backend readiness before dispatching.
	_select_backend()
	if _active_backend == null or not _active_backend.is_ready():
		# Drain the queue with failures.
		for item in _queue.duplicate():
			_report_detail(item["opts"], "the backend went away while it was queued")
			_resolve_box(item["id"], null)
			_pending_boxes.erase(item["id"])
		_queue.clear()
		return

	var next: Dictionary = _queue.pop_front()
	var id: String = next["id"]

	if _cancelled_ids.has(id):
		_cancelled_ids.erase(id)
		_resolve_box(id, null)
		_pending_boxes.erase(id)
		_process_queue()  # Try next.
		return

	_inflight_id = id
	_inflight_opts = next["opts"]
	_active_backend.submit(id, next["prompt"], next["opts"])


# ── Hallucination guard ────────────────────────────────────────────────────────
# Every branch returns a value the call site has already proved safe.

## TEXT guard: trim, clamp, reject refusals.
func _guard_text(raw: String, fallback: String) -> Variant:
	var text: String = raw.strip_edges()
	if text.is_empty():
		return fallback

	# Refusal check (case-insensitive prefix/contains scan).
	var lower: String = text.to_lower()
	for pattern in REFUSAL_PATTERNS:
		if lower.begins_with(pattern) or lower.contains(pattern):
			push_warning("[LLMService][guard/text] Refusal pattern '%s' detected." % pattern)
			return fallback

	# Hard length cap.
	if text.length() > MAX_TEXT_CHARS:
		text = text.left(MAX_TEXT_CHARS)

	return text


## CHOICE guard: exact match → whole-token match → {"choice":X} extraction → fallback.
func _guard_choice(raw: String, valid_options: Array[String], fallback: String) -> String:
	var trimmed: String = raw.strip_edges()

	# 1. Exact match (case-sensitive).
	if trimmed in valid_options:
		return trimmed

	# 2. Case-insensitive exact match.
	var lower: String = trimmed.to_lower()
	for opt in valid_options:
		if opt.to_lower() == lower:
			return opt

	# 3. Unique whole-token match — option appears as a standalone word in the response.
	var matches: Array[String] = []
	for opt in valid_options:
		# Use word-boundary-style search: check the response contains the option
		# surrounded by non-alphanumeric chars or at start/end.
		var pattern: String = opt.to_lower()
		var idx: int = lower.find(pattern)
		while idx != -1:
			var before_ok: bool = (idx == 0) or not _is_word_char(lower[idx - 1])
			var after_idx: int = idx + pattern.length()
			var after_ok: bool = (after_idx >= lower.length()) or not _is_word_char(lower[after_idx])
			if before_ok and after_ok:
				if not (opt in matches):
					matches.append(opt)
				break
			idx = lower.find(pattern, idx + 1)
	if matches.size() == 1:
		return matches[0]

	# 4. {"choice": X} extraction from JSON wrapper.
	var extracted: Variant = _extract_json_from_raw(trimmed)
	if extracted is Dictionary:
		var choice_val = extracted.get("choice", null)
		if choice_val != null:
			var choice_str: String = str(choice_val).strip_edges()
			if choice_str in valid_options:
				return choice_str
			# Case-insensitive.
			for opt in valid_options:
				if opt.to_lower() == choice_str.to_lower():
					return opt

	return fallback


## Letters and digits both continue a word, so option "1" is not found inside "17".
static func _is_word_char(ch: String) -> bool:
	var c: int = ch.unicode_at(0)
	return (c >= 97 and c <= 122) or (c >= 48 and c <= 57)


## JSON guard: extract JSON from raw → parse → schema validate → fallback.
func _guard_json(raw: String, schema: Dictionary, fallback: Variant) -> Variant:
	var extracted: Variant = _extract_json_from_raw(raw.strip_edges())
	if not (extracted is Dictionary):
		push_warning("[LLMService][guard/json] Failed to extract valid JSON from response.")
		return fallback

	var parsed: Dictionary = extracted as Dictionary

	# Lightweight schema validation: required keys + primitive types + enums.
	for key in schema.keys():
		if not parsed.has(key):
			push_warning("[LLMService][guard/json] Missing required key '%s'." % key)
			return fallback
		var spec: Variant = schema[key]
		var val: Variant = parsed[key]
		if spec is String:
			# Treat spec as a type name: "String", "int", "float", "bool", "Array", "Dictionary"
			if not _type_matches(val, spec):
				push_warning("[LLMService][guard/json] Key '%s' type mismatch (expected %s)." % [key, spec])
				return fallback
		elif spec is Array:
			# Treat spec as an enum of valid values; the caller receives the AUTHORED member, never JSON's float.
			var member: Variant = _enum_member(spec, val)
			if member == null:
				push_warning("[LLMService][guard/json] Key '%s' value '%s' not in enum %s." % [key, val, spec])
				return fallback
			parsed[key] = member

	return parsed


const _JSON_TYPES := {"String": "string", "int": "integer", "float": "number", "bool": "boolean", "Array": "array", "Dictionary": "object"}


## The guard's schema as a JSON Schema the server can constrain to; an unknown type name constrains nothing, as in the guard.
static func to_json_schema(schema: Dictionary) -> Dictionary:
	var props := {}
	for key in schema.keys():
		var spec: Variant = schema[key]
		if spec is Array:
			props[key] = {"enum": spec}
		elif spec is String and _JSON_TYPES.has(spec):
			props[key] = {"type": _JSON_TYPES[spec]}
		else:
			props[key] = {}
	return {"type": "object", "properties": props, "required": schema.keys()}


## The enum entry `val` names, or null. JSON parses every number as a float and `2.0 in [1, 2, 3]` is false in Godot 4.
static func _enum_member(spec: Array, val: Variant) -> Variant:
	if val in spec:
		return spec[spec.find(val)]
	if val is float or val is int:
		for e in spec:
			if (e is int or e is float) and float(e) == float(val):
				return e
	## A string member in the model's own case or separators ("No Change" for no_change) is that member; two that fold alike are left unmatched.
	if val is String:
		var hit: Variant = null
		for e in spec:
			if e is String and _enum_fold(e) == _enum_fold(val):
				if hit != null:
					return null
				hit = e
		return hit
	return null


static func _enum_fold(s: String) -> String:
	return s.strip_edges().to_lower().replace(" ", "_").replace("-", "_")


# ── JSON utilities ─────────────────────────────────────────────────────────────

## Extract a JSON object from raw text, stripping markdown fences and prose.
## Returns a Dictionary on success, or null on failure.
func _extract_json_from_raw(raw: String) -> Variant:
	# 1. Try direct parse.
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed

	# 2. Strip ``` fences.
	# Every fenced block, tried LAST first — same rule as step 3 and for the same
	# reason. This used to take the FIRST ``` and the next one, so a reply that fences
	# its reasoning and then fences its answer returned the reasoning:
	#
	#     ```json\n{"thinking":true}\n```\n```json\n{"rules":[…]}\n```
	#
	# and it returned it SUCCESSFULLY — a Dictionary, so step 3 never ran and no
	# caller could tell. Measured: with the old strip that reply yielded the preamble;
	# deleting the whole stage outright made it work, which is how it surfaced.
	for block in _fenced_blocks(raw):
		parsed = JSON.parse_string(block)
		if parsed is Dictionary:
			return parsed

	# 3. Try each COMPLETE brace-balanced object in the raw string, last one first.
	#
	# This used to be one slice from the first '{' to the last '}', which assumes the
	# reply contains exactly one object and nothing brace-shaped around it. Two
	# measured shapes defeat that, and both leave the player's composition unparsed:
	#   "Here is {your} result: {…}"   a prose brace ahead of the object
	#   "{\"thinking\":true} {…}"       a preamble object ahead of the answer
	# In each case first-to-last spans BOTH and parses as neither.
	#
	# LAST-FIRST because a preamble precedes the answer — the model's real reply is
	# the last complete object it emitted. Taking the first parseable candidate would
	# return the preamble and be wrong SILENTLY, which is worse than failing.
	#
	# Cannot regress step 3's old successes: if first-to-last parsed, that span was a
	# single balanced object, so it is also the last candidate this scan finds.
	var brace_open: int = raw.find("{")
	var spans: Array = _balanced_object_spans(raw)
	for i in range(spans.size() - 1, -1, -1):
		var span: Array = spans[i]
		parsed = JSON.parse_string(raw.substr(int(span[0]), int(span[1]) - int(span[0]) + 1))
		if parsed is Dictionary:
			return parsed

	# 4. Close an object the model stopped short of finishing.
	#
	# Measured against local llama3 on the rule-composition prompt: 14 of 20 replies
	# ended one '}' short of a complete object — the model closes its nested array,
	# reports done_reason=stop, and never emits the outer brace. Step 3 cannot help,
	# because rfind('}') lands INSIDE the array and yields an unbalanced slice.
	#
	# Only ever APPENDS closers, and only after every other strategy has failed, so
	# it can turn a failure into a parse but never change one that already worked.
	# A repaired object still faces the schema guard and each caller's validator, so
	# a truncation that lost real content fails there rather than passing as whole.
	if brace_open != -1:
		var repaired: String = _close_unbalanced_json(raw.substr(brace_open))
		if repaired != "":
			parsed = JSON.parse_string(repaired)
			if parsed is Dictionary:
				push_warning("[LLMService][guard/json] Repaired a truncated JSON object.")
				return parsed

	# 5. Repair a mangled operator key, then retry every strategy above.
	#
	# Models drop the JSON colon when the VALUE is an operator, because the value
	# already looks like punctuation — `"op":">="` comes back as `"op">=`, `"op">="`
	# or `"op">`. Measured across 100 local-llama3 rule compositions: 15 were
	# unparseable, 9 carried this exact shape, and 8 of those 9 parse once it is
	# repaired. It is the single largest cause of a composition never reaching the
	# validator.
	#
	# Unambiguous by construction: `"op"` followed by a comparison operator has
	# exactly one valid reading. Nothing is invented, only the missing colon and
	# quotes restored. Runs only after every ordinary strategy has failed, so it can
	# turn a failure into a parse and never alter one that already worked.
	var op_fixed: String = _repair_mangled_operator(raw)
	if op_fixed != raw:
		var from_fixed: Variant = _extract_json_from_raw(op_fixed)
		if from_fixed is Dictionary:
			push_warning("[LLMService][guard/json] Repaired a mangled operator key.")
			return from_fixed

	return null


## Restore the colon and quotes around an operator value the model ran together
## with its key: `"op">=` / `"op">="` / `"op">` all become `"op":">="` etc.
##
## Deliberately keyed to `op` alone. A generic "key followed by punctuation" rule
## would start guessing at fields whose values are not a closed set; the operator
## vocabulary is six fixed tokens and the reading is forced.
func _repair_mangled_operator(raw: String) -> String:
	var re := RegEx.new()
	# Longer operators first, or `>=` would match as `>` and leave a stray `=`.
	if re.compile('"op"\\s*(>=|<=|==|!=|>|<)"?') != OK:
		return raw
	return re.sub(raw, '"op":"$1"', true)


## The inner content of every ``` fenced block in `raw`, LAST BLOCK FIRST, with an
## opening language tag ("json") dropped. An unterminated final fence yields no block
## and is left to the brace scan, whose job is a reply that stopped mid-stream.
func _fenced_blocks(raw: String) -> Array[String]:
	var out: Array[String] = []
	var i: int = raw.find("```")
	while i != -1:
		var close: int = raw.find("```", i + 3)
		if close == -1:
			break  # unterminated — not a block
		var inner: String = raw.substr(i + 3, close - i - 3)
		## Drop an opening language tag, but only when it really is one: a short first
		## line. A bare fence whose JSON starts on the same line has no tag to drop.
		var nl: int = inner.find("\n")
		if nl != -1 and nl < 20:
			inner = inner.substr(nl + 1)
		inner = inner.strip_edges()
		if inner != "":
			out.append(inner)
		i = raw.find("```", close + 3)
	out.reverse()
	return out


## Every COMPLETE top-level {…} region in `raw`, as [start, end_inclusive] pairs in
## source order. String- and escape-aware, so a brace inside a JSON string value is
## not a nesting event — the same walk _close_unbalanced_json does, reporting spans
## instead of repairing one. A dangling unclosed '{' yields no span and is left to
## step 4, whose job is truncation.
func _balanced_object_spans(raw: String) -> Array:
	var spans: Array = []
	var depth: int = 0
	var start: int = -1
	var in_string: bool = false
	var escaped: bool = false
	for i in range(raw.length()):
		var ch: String = raw[i]
		if escaped:
			escaped = false
			continue
		if ch == "\\":
			escaped = true
			continue
		if ch == '"':
			in_string = not in_string
			continue
		if in_string:
			continue
		if ch == "{":
			if depth == 0:
				start = i
			depth += 1
		elif ch == "}":
			if depth == 0:
				continue  # a stray closer; nothing open to match it
			depth -= 1
			if depth == 0 and start != -1:
				spans.append([start, i])
				start = -1
	return spans


## Append the closers a truncated JSON fragment is missing, or "" if it is not
## repairable that way. Tracks string state so a brace inside a string value
## (the rules_json contract nests an encoded array) is never counted.
func _close_unbalanced_json(fragment: String) -> String:
	var stack: PackedStringArray = PackedStringArray()
	var in_string: bool = false
	var escaped: bool = false
	for i in range(fragment.length()):
		var ch: String = fragment[i]
		if escaped:
			escaped = false
			continue
		if ch == "\\":
			escaped = true
			continue
		if ch == '"':
			in_string = not in_string
			continue
		if in_string:
			continue
		if ch == "{" or ch == "[":
			stack.append("}" if ch == "{" else "]")
		elif ch == "}" or ch == "]":
			if stack.is_empty() or stack[stack.size() - 1] != ch:
				return ""  # mismatched — not a clean truncation
			stack.remove_at(stack.size() - 1)
	if in_string or stack.is_empty():
		return ""
	var out: String = fragment
	for i in range(stack.size() - 1, -1, -1):
		out += stack[i]
	return out


func _type_matches(val: Variant, type_name: String) -> bool:
	match type_name:
		"String":  return val is String
		"int":     return val is int or val is float
		"float":   return val is float or val is int
		"bool":    return val is bool
		"Array":   return val is Array
		"Dictionary": return val is Dictionary
		# DECLARED escape hatch: SCHEMA_RULE_COMPOSITION's rules_json needs presence without type.
		"Variant": return true
		_:
			# An unrecognised spec means this key is NOT validated. Silent before, so a typo
			# ("Strng") disabled the guard for that field and nothing said so.
			push_warning("[LLMService][guard/json] Unknown schema type '%s' — key NOT validated." % type_name)
			return true


# ── Cache helpers ─────────────────────────────────────────────────────────────

func _cache_key(mode: String, prompt: String, opts: Dictionary) -> String:
	return "%s:%d" % [mode, hash(prompt + str(opts))]


func _get_cache(key: String) -> Variant:
	if not _cache.has(key):
		return null
	var entry: Dictionary = _cache[key]
	var age: float = Time.get_unix_time_from_system() - float(entry.get("ts", 0.0))
	# A NEGATIVE age means the stamp is in the future — the system clock moved
	# backwards mid-session (NTP correction, DST, manual change). `age > TTL` is
	# then false and the entry NEVER expires, so a stale response is served for as
	# long as the lag persists. Evict instead: re-querying is the correct fallback
	# and costs one request. Third and mildest instance of the signed-threshold
	# class found in this lane today — the other two (conversation-reward backstop,
	# rebalance cadence) read from PERSISTED state and disabled whole features;
	# this cache is in-memory and cleared on scene change (cancel_all), so it
	# only costs freshness. NOTE: eviction is read-driven — an entry whose key is
	# never queried again is never visited, so the TTL bounds staleness and the
	# cancel_all clear is what bounds memory.
	if age < 0.0 or age > CACHE_TTL_SECONDS:
		_cache.erase(key)
		return null
	return entry.get("text", null)


func _set_cache(key: String, text: Variant) -> void:
	_cache[key] = {"text": text, "ts": Time.get_unix_time_from_system()}


## Clear the entire session cache (call on scene change alongside cancel_all).
func clear_cache() -> void:
	_cache.clear()


# ── Utility ───────────────────────────────────────────────────────────────────

var _id_counter: int = 0

func _generate_id() -> String:
	_id_counter += 1
	return "llm_%d_%d" % [_id_counter, int(Time.get_ticks_msec())]
