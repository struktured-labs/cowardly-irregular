extends GutTest

## A server that hangs cost the player 6 s before every line: six waits, about 36 s, in one talk. After two
## timeouts in a row the rest of that talk uses the authored lines at once.

const HTTPBackendScript := preload("res://src/llm/HTTPBackend.gd")
const FakeBackendScript := preload("res://test/unit/test_llm_fake_backend.gd")
const OPENING := "The well has been humming again."

var _svc = null
var _be: FakeBackendScript.FakeBackend = null
var _dc: DynamicConversation = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true


func before_each() -> void:
	_svc = get_tree().root.get_node_or_null("LLMService")
	assert_not_null(_svc, "CONTROL: LLMService autoload must exist")
	if _svc == null:
		return
	_orig_enabled = _svc.llm_enabled
	_orig_backends = _svc._backends.duplicate()
	_orig_active = _svc._active_backend
	_svc.llm_enabled = true
	_svc.cancel_all("quiet-server fixture isolation")
	_be = FakeBackendScript.FakeBackend.new()
	_be.name = "QuietServerFakeBE"
	_svc.add_child(_be)
	_svc._backends.clear()
	_svc._backends.append(_be)
	_be.request_finished.connect(_svc._on_backend_finished)
	_svc._active_backend = _be
	_dc = DynamicConversation.new()
	add_child_autofree(_dc)
	_dc.setup("Test NPC", "a wise sage", "Test Village", null, ["A plain line."], [OPENING])


func after_each() -> void:
	if _svc == null:
		return
	_svc.cancel_all("quiet-server fixture teardown")
	if _be != null and is_instance_valid(_be):
		_be.request_finished.disconnect(_svc._on_backend_finished)
		_svc.remove_child(_be)
		_be.free()
	_svc._backends.clear()
	_svc._backends.append_array(_orig_backends)
	_svc._active_backend = _orig_active
	_svc.llm_enabled = _orig_enabled


## The words HTTPBackend itself uses for a request that ran out of time.
func _timeout_text() -> String:
	var http = HTTPBackendScript.new()
	autofree(http)
	return http._result_to_error(HTTPRequest.RESULT_TIMEOUT)


func _time_out_once() -> void:
	_be.prime_next_error(_timeout_text())
	await _dc._fetch_npc_reply()


func test_after_two_timeouts_the_npc_answers_without_asking() -> void:
	await _time_out_once()
	assert_true(_dc._llm_available(), "one timeout may only be a model still loading")
	await _time_out_once()
	assert_eq(_be.submit_count, 2, "CONTROL: both were really asked")
	assert_false(_dc._llm_available())
	assert_eq(await _dc._fetch_npc_opening(), OPENING)
	assert_eq(await _dc._fetch_npc_sign_off(), DynamicConversation.SIGN_OFF_FALLBACK)
	assert_ne(str((await _dc._fetch_combined_reply()).get("reply", "")), "")
	assert_eq((await _dc._fetch_player_choices()).size(), DynamicConversation.REQUESTED_CHOICES, "and the player still has things to say")
	assert_eq(_be.submit_count, 2, "nothing more was asked, so nothing more was waited for")


func test_an_answer_in_between_starts_the_count_again() -> void:
	await _time_out_once()
	_be.prime_next('{"line": "Mind the bridge."}')
	assert_eq(await _dc._fetch_npc_opening(), "Mind the bridge.", "CONTROL: this one was answered")
	await _time_out_once()
	assert_true(_dc._llm_available())


func test_a_refusal_costs_no_wait_and_is_asked_again() -> void:
	for i in 3:
		_be.prime_next_error("connection refused")
		await _dc._fetch_npc_reply()
	assert_eq(_be.submit_count, 3)
	assert_true(_dc._llm_available())


## The wait the player really meets is LLMService's own, so its report must read as a timeout too.
func test_the_services_own_timeout_reads_as_one() -> void:
	var report: Dictionary = {}
	_be.hang()
	await _svc.complete_json("p", DialoguePrompts.SCHEMA_NPC_OPENING, {}, {"report": report, "client_timeout_sec": 0.05})
	assert_string_contains(str(report.get("detail", "")), "timed out")


func test_the_next_talk_asks_again() -> void:
	_dc._timeouts_in_a_row = DynamicConversation.TIMEOUTS_BEFORE_QUIET
	assert_false(_dc._llm_available(), "CONTROL: quiet before the new talk")
	_be.hang()
	_dc.run(null)
	assert_eq(_dc._timeouts_in_a_row, 0)
	assert_eq(_be.submit_count, 1, "the new greeting is really asked for")
	_dc.abort()
