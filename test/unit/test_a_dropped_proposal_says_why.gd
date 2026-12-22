extends GutTest

## struktured's .760 preview log: entering the item shop started a rebalance request (:3953), the scene change cancelled
## it (:3956 "[LLMService] cancel_all: scene_change"), and the daemon then logged "area_entered produced no proposal —
## the model's reply was not usable" (:3957), blaming a reply the model never sent. complete_json now reports THIS call's
## fallback reason through opts.report, and the daemon's outcome line names it.

const DAEMON := preload("res://src/llm/RebalanceDaemon.gd")

var _llm: Node
var _be = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true


## Never answers, like a model still thinking when the player walks through a door.
class SilentModel extends LLMBackend:
	func backend_id() -> String: return "silent_model"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(_id: String, _p: String, _o: Dictionary = {}) -> void:
		pass


func before_each() -> void:
	_llm = get_tree().root.get_node("LLMService")
	_orig_enabled = _llm.llm_enabled
	_orig_backends = _llm._backends.duplicate()
	_orig_active = _llm._active_backend
	_llm.llm_enabled = true
	_llm.cancel_all("dropped proposal fixture isolation")
	_be = SilentModel.new()
	_llm.add_child(_be)
	_llm._backends.clear()
	_llm._backends.append(_be)
	_be.request_finished.connect(_llm._on_backend_finished)
	_llm._active_backend = _be


func after_each() -> void:
	_llm.cancel_all("dropped proposal fixture teardown")
	_be.request_finished.disconnect(_llm._on_backend_finished)
	_llm.remove_child(_be)
	_be.free()
	_llm._backends.clear()
	for b in _orig_backends:
		_llm._backends.append(b)
	_llm._active_backend = _orig_active
	_llm.llm_enabled = _orig_enabled


## A scene change no longer cancels the daemon's request (test_a_rebalance_request_outlives_a_scene_change); another cancel still does.
func test_a_cancellation_is_named_as_the_cause() -> void:
	var d = DAEMON.new()
	d.pending.append({"trigger": "area_entered", "ts": 0, "context_summary": "map_id=shop_interior_item", "status": "pending"})
	var done := {"ok": null}
	var run := func() -> void: done["ok"] = await d.request_llm_proposal(0)
	run.call()
	for i in 3:
		await get_tree().process_frame
	_llm.cancel_all("llm_switched_off")
	for i in 3:
		await get_tree().process_frame
	assert_eq(done["ok"], false, "FIXTURE: the cancelled request produced no proposal")
	var line: String = DAEMON.outcome_line("area_entered", str(d.pending[0].get("status", "")), d.pending[0])
	assert_string_contains(line, "cancelled", "THE DEFECT: a cancelled request was reported as the model's unusable reply")
	assert_false(line.contains("the model's reply was not usable"), "and the reply it never sent is not blamed")


func test_each_cause_has_its_own_words() -> void:
	assert_string_contains(DAEMON.fallback_cause("request failed or cancelled"), "cancelled")
	assert_string_contains(DAEMON.fallback_cause("no ready backend"), "no backend")
	assert_string_contains(DAEMON.fallback_cause("deltas not a list"), "list of changes")
	assert_eq(DAEMON.fallback_cause("guard rejected response"), "the model's reply was not usable",
		"a reply the guard rejected IS the model's reply not being usable")
	assert_eq(DAEMON.fallback_cause(""), "the model's reply was not usable", "an unknown cause keeps the old wording")


## His 12-18 log: "boss_defeat produced no proposal — the request was cancelled, failed or timed out". Three causes, one line, no way to tell.
func _outcome_after(end: Callable, trigger: String = "boss_defeat") -> String:
	var d = DAEMON.new()
	d.pending.append({"trigger": trigger, "ts": 0, "context_summary": "", "status": "pending"})
	var done := {"ok": null}
	var run := func() -> void: done["ok"] = await d.request_llm_proposal(0)
	run.call()
	for i in 3:
		await get_tree().process_frame
	end.call()
	for i in 3:
		await get_tree().process_frame
	assert_eq(done["ok"], false, "FIXTURE: the request must have ended with no proposal")
	return DAEMON.outcome_line(trigger, str(d.pending[0].get("status", "")), d.pending[0])


func test_a_server_error_is_named() -> void:
	var line: String = await _outcome_after(func() -> void:
		_be.request_finished.emit(_llm._inflight_id, false, "", "HTTP 500: model failed to load"))
	assert_string_contains(line, "HTTP 500: model failed to load", "the server said why, and the log dropped it")
	assert_false(line.contains("cancelled"), "a server error must not read as a possible cancel: " + line)


func test_a_cancel_names_who_cancelled() -> void:
	var line: String = await _outcome_after(func() -> void: _llm.cancel_all("llm_switched_off"))
	assert_string_contains(line, "cancelled (llm_switched_off)")
	assert_false(line.contains("timed out"), "a cancel must not read as a possible timeout: " + line)


func test_a_timeout_says_how_long_it_waited() -> void:
	var report := {}
	var got: Variant = await _llm.complete_json("p", {"a": TYPE_STRING}, null, {"report": report, "client_timeout_sec": 0.05})
	assert_null(got, "FIXTURE: a silent model must fall back")
	assert_eq(str(report.get("reason", "")), "request failed or cancelled", "the fixed reason callers match on is unchanged")
	assert_string_contains(str(report.get("detail", "")), "timed out after")
	assert_false(str(report.get("detail", "")).contains("waiting behind"), "it was the request in flight, not a queued one")


func test_a_queued_request_that_is_cancelled_reports_too() -> void:
	var first := {}
	var second := {}
	var a := func() -> void: await _llm.complete_json("a", {"a": TYPE_STRING}, null, {"report": first})
	var b := func() -> void: await _llm.complete_json("b", {"a": TYPE_STRING}, null, {"report": second})
	a.call()
	b.call()
	assert_eq(_llm._queue.size(), 1, "FIXTURE: the second request must be waiting in the queue")
	_llm.cancel_all("test_reason")
	for i in 3:
		await get_tree().process_frame
	assert_eq(str(first.get("detail", "")), "cancelled (test_reason)", "the request in flight")
	assert_eq(str(second.get("detail", "")), "cancelled (test_reason)", "the request still queued")
