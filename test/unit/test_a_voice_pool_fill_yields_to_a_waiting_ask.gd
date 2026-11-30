extends GutTest

## The ready pool fills while the LLM is idle, but a fill already in flight held the one LLM slot for its whole round trip.
## A player who spoke to an NPC then queued behind it and could time out into the scripted line. A fill now yields:
## anything queued behind it cancels it at once, and the stepped-aside fill earns no failure backoff.

const Replay := preload("res://tools/replay_tts_backend.gd")
const DIR := "user://test_voice_pool_yield_cache"
## Well under CLIENT_TIMEOUT_SEC, so a send inside it is the yield and not the timeout.
const QUICK_MS := 1000

class HungModel extends LLMBackend:
	var prompts: Array[String] = []
	func backend_id() -> String: return "hung_model"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(_id: String, p: String, _o: Dictionary = {}) -> void:
		prompts.append(p)

var _model: HungModel
var _replay
var _saved := {}


func _wipe() -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)


func before_each() -> void:
	_results = {}
	_wipe()
	_saved = {
		"cast": VoiceService._cast.duplicate(true), "cache": VoiceService.cache, "web": VoiceService.is_web,
		"store": VoicePool.store, "tts": GameState.tts_live_enabled, "pld": GameState.party_llm_dialogue_enabled,
		"party": GameState.player_party.duplicate(true), "backends": LLMService._backends.duplicate(),
		"active": LLMService._active_backend, "llm_on": LLMService.llm_enabled,
		"bard_persona": (PartyPersonas._data.get("bard", {}) as Dictionary).duplicate(true),
	}
	var persona: Dictionary = (_saved["bard_persona"] as Dictionary).duplicate(true)
	persona["signature_phrases"] = ["Hold for applause. No? Tough room.", "Verse two, with feeling!"]
	PartyPersonas._data["bard"] = persona
	VoiceService.cache = VoiceCache.new(DIR, 10_000_000)
	VoiceService._cast = {"bard": {"voice": "bard.wav", "rev": 1}}
	_replay = Replay.new()
	_replay.next_wav = WavFixture.tone(0.3, 8000)
	VoiceService.install_backend(_replay)
	VoicePool.store = VoicePoolStore.new(DIR + "/pool.json")
	VoicePool.discarded = 0
	VoicePool.repeated = 0
	VoicePool._retry_after_msec = 0
	VoicePool._next_fill_msec = 0
	VoicePool._recent = {}
	VoicePool.set_process(false)
	GameState.tts_live_enabled = true
	GameState.party_llm_dialogue_enabled = true
	GameState.player_party.assign([{"name": "Brom", "job_id": "fighter"}, {"name": "Lyra", "job_id": "bard"}])
	_model = HungModel.new()
	LLMService.add_child(_model)
	LLMService._backends.clear()
	LLMService._backends.append(_model)
	_model.request_finished.connect(LLMService._on_backend_finished)
	LLMService._active_backend = _model
	LLMService.llm_enabled = true


func after_each() -> void:
	VoicePool._recent = {}  # one arm plants a value; autoload state outlives the FILE
	LLMService.cancel_all("voice pool test teardown")
	_model.request_finished.disconnect(LLMService._on_backend_finished)
	LLMService.remove_child(_model)
	_model.free()
	LLMService._backends.assign(_saved["backends"])
	LLMService._active_backend = _saved["active"]
	LLMService.llm_enabled = _saved["llm_on"]
	VoiceService._cast = _saved["cast"]
	VoiceService.cache = _saved["cache"]
	VoiceService.is_web = _saved["web"]
	VoiceService.apply_config()
	VoicePool.store = _saved["store"]
	VoicePool._retry_after_msec = 0
	VoicePool._next_fill_msec = 0
	## New autoload state, same reason as the line above: a debt left here escalates a LATER
	## file's first cooldown, and this file's own header warns autoload state outlives it.
	VoicePool.consecutive_failures = 0
	VoicePool.set_process(true)
	GameState.tts_live_enabled = _saved["tts"]
	GameState.party_llm_dialogue_enabled = _saved["pld"]
	GameState.player_party.assign(_saved["party"])
	PartyPersonas._data["bard"] = _saved["bard_persona"]
	_wipe()


var _results: Dictionary = {}


func _frames_until(cond: Callable, max_ms: int = 2000) -> int:
	var t0: int = Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < max_ms:
		await get_tree().process_frame
	return Time.get_ticks_msec() - t0


## Starts the bard's fill on the hung model; the arm owns whether VoicePool processes.
func _start_fill() -> void:
	var into: Dictionary = _results
	var go := func() -> void: into["fill"] = await VoicePool.fill_slot("bard", "turn_start")
	go.call()
	await _frames_until(func() -> bool: return _model.prompts.size() == 1)


## Ends a still-hung fill inside its own arm, so its late return cannot write a backoff into the next file.
func _settle_fill() -> void:
	VoicePool._fill_token["cancelled"] = true
	await _frames_until(func() -> bool: return _results.has("fill"))
	VoicePool.consecutive_failures = 0
	VoicePool._retry_after_msec = 0


func _ask_as_an_npc() -> void:
	var into: Dictionary = _results
	var go := func() -> void: into["npc"] = await LLMService.complete_json("npc prompt", {"line": "String"}, {"line": "FB"}, {})
	go.call()


func test_the_surface_this_file_reaches_still_exists() -> void:
	assert_true(LLMService.has_method("has_queued_request"), "LLMService.has_queued_request is how the pool sees a waiting ask")
	assert_true(VoicePool.has_method("_yield_to_a_waiting_ask"), "VoicePool._yield_to_a_waiting_ask is the yield")
	assert_true("_fill_token" in VoicePool and "consecutive_failures" in VoicePool, "the fill's token and its failure count")


func test_without_the_yield_an_npc_waits_behind_a_fill() -> void:
	_results = {}
	await _start_fill()
	assert_eq(_model.prompts.size(), 1, "PRECONDITION: the fill's ask holds the slot on a hung model")
	_ask_as_an_npc()
	await _frames_until(func() -> bool: return _model.prompts.has("npc prompt"), 400)
	assert_false(_model.prompts.has("npc prompt"), "CONTROL: with the pool not processing, the NPC's ask waits, so the arm below measures the yield")
	assert_true(LLMService.has_queued_request(), "CONTROL: and sits in the queue")
	await _settle_fill()


func test_an_npc_ask_makes_a_fill_step_aside_without_a_backoff() -> void:
	_results = {}
	await _start_fill()
	assert_eq(_model.prompts.size(), 1, "PRECONDITION: the fill's ask holds the slot on a hung model")
	VoicePool.set_process(true)
	_ask_as_an_npc()
	var waited: int = await _frames_until(func() -> bool: return _model.prompts.has("npc prompt"))
	await _frames_until(func() -> bool: return _results.has("fill"))
	VoicePool.set_process(false)
	assert_true(_model.prompts.has("npc prompt"), "the NPC's ask is sent once a fill is ahead of it")
	assert_lt(waited, QUICK_MS, "at once, not after the 6 s client timeout (%d ms)" % waited)
	assert_eq(_results.get("fill"), false, "the stepped-aside fill reports no line")
	assert_false(VoicePool.store.has_line("bard", "turn_start"), "and stores none")
	assert_eq(VoicePool.consecutive_failures, 0, "stepping aside is not a failure, so prefetch does not back off for it")
	assert_eq(VoicePool._retry_after_msec, 0, "and sets no failure cooldown")
	assert_gt(VoicePool._next_fill_msec, Time.get_ticks_msec(), "the politeness gap still applies, so it does not grab the slot straight back")


func test_a_fill_with_nobody_waiting_keeps_its_ask() -> void:
	_results = {}
	await _start_fill()
	VoicePool.set_process(true)
	await _frames_until(func() -> bool: return _results.has("fill"), 400)
	VoicePool.set_process(false)
	assert_false(_results.has("fill"), "with an empty queue the yield cancels nothing; the fill keeps waiting on its model")
	assert_false(VoicePool._fill_token["cancelled"], "its token is untouched")
	await _settle_fill()
