extends GutTest

## struktured's 2026-12-12 log printed "[LLMService] cancel_all: scene_change" on all 20 scene changes, and none had a
## request to cancel. The line was the evidence for a real dropped proposal once (test_a_dropped_proposal_says_why),
## so it stays, but only when something was dropped or spared, and it now says how many of each.

const GUARD := {"a": "String"}

var _llm: Node
var _be = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true
var _got: Dictionary = {}


## A model that holds every request until the test tears it down.
class HeldModel extends LLMBackend:
	var waiting: Array = []
	func backend_id() -> String: return "held_model"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(id: String, _p: String, _o: Dictionary = {}) -> void:
		waiting.append(id)
	func cancel_all() -> void:
		waiting.clear()


func before_each() -> void:
	_got = {}
	_llm = get_tree().root.get_node("LLMService")
	_orig_enabled = _llm.llm_enabled
	_orig_backends = _llm._backends.duplicate()
	_orig_active = _llm._active_backend
	_llm.llm_enabled = true
	_llm.cancel_all("cancel-count fixture isolation")
	_llm.clear_cache()
	_be = HeldModel.new()
	_llm.add_child(_be)
	_llm._backends.clear()
	_llm._backends.append(_be)
	_be.request_finished.connect(_llm._on_backend_finished)
	_llm._active_backend = _be


func after_each() -> void:
	_llm.cancel_all("cancel-count fixture teardown")
	_be.request_finished.disconnect(_llm._on_backend_finished)
	_llm.remove_child(_be)
	_be.free()
	_llm._backends.clear()
	for b in _orig_backends:
		_llm._backends.append(b)
	_llm._active_backend = _orig_active
	_llm.llm_enabled = _orig_enabled
	_llm.clear_cache()


## Starts one JSON request and records its result under `tag` when it resolves; "unresolved" until then.
func _ask(tag: String, keeps: bool) -> void:
	_got[tag] = "unresolved"
	var opts: Dictionary = {_llm.OUTLIVES_SCENE_CHANGE: true} if keeps else {}
	_got[tag] = await _llm.complete_json("Say a %s." % tag, GUARD, null, opts)


func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func test_a_scene_change_with_nothing_waiting_logs_nothing() -> void:
	assert_eq(_llm._inflight_id, "", "CONTROL: nothing is in flight before the cancel")
	assert_eq(_llm._queue.size(), 0, "CONTROL: nothing is queued before the cancel")
	assert_eq(_llm.cancel_all("scene_change"), 0, "an idle cancel drops nothing")
	assert_eq(_llm.cancel_line("scene_change", 0, 0), "", "and has nothing to log")


func test_a_cancel_counts_the_in_flight_and_the_queued() -> void:
	_ask("first", false)
	_ask("second", false)
	await _frames()
	assert_eq(_be.waiting.size(), 1, "CONTROL: one request reached the model")
	assert_eq(_llm._queue.size(), 1, "CONTROL: the other waits behind it")
	assert_eq(_llm.cancel_all("scene_change"), 2, "both were cancelled")
	await _frames()
	assert_eq(_got.get("first", "missing"), null, "the in-flight request resolved to its fallback")
	assert_eq(_got.get("second", "missing"), null, "the queued request resolved to its fallback")


func test_a_spared_request_is_not_counted_as_cancelled() -> void:
	_ask("keeper", true)
	_ask("plain", false)
	await _frames()
	assert_eq(_be.waiting.size(), 1, "CONTROL: the keeper reached the model")
	assert_eq(_llm.cancel_all("scene_change"), 1, "only the plain request was cancelled")
	assert_eq(_got.get("keeper", "missing"), "unresolved", "the keeper is still waiting for its answer")


func test_the_line_names_the_reason_and_both_counts() -> void:
	var line: String = _llm.cancel_line("scene_change", 2, 1)
	assert_string_contains(line, "scene_change")
	assert_string_contains(line, "cancelled 2")
	assert_string_contains(line, "spared 1")
	assert_ne(_llm.cancel_line("scene_change", 0, 1), "", "a spare alone is still worth a line")
