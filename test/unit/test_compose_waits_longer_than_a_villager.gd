extends GutTest

## Compose inherited LLMService's 6 s wait, which exists so a slow villager cannot freeze the player. A full
## answer is 512 tokens, so any model under about 85 tokens a second was cut off before it could finish.

const LLMServiceScript := preload("res://src/llm/LLMService.gd")
const RuleComposerScript := preload("res://src/llm/RuleComposer.gd")
const OverlayScene := preload("res://src/ui/autobattle/RuleComposerOverlay.tscn")


class RecordingBackend extends LLMBackend:
	var seen: Dictionary = {}
	func backend_id() -> String: return "recording"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(id: String, _prompt: String, opts: Dictionary = {}) -> void:
		seen = opts
		(func(): request_finished.emit(id, false, "", "no response")).call_deferred()
	func cancel(_id: String) -> void: pass
	func cancel_all() -> void: pass


var _svc = null
var _rc = null
var _be: RecordingBackend = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true
var _orig_reach: bool = true


func before_each() -> void:
	_svc = get_tree().root.get_node_or_null("LLMService")
	_rc = get_tree().root.get_node_or_null("RuleComposer")
	assert_not_null(_svc, "CONTROL: LLMService autoload must exist")
	assert_not_null(_rc, "CONTROL: RuleComposer autoload must exist")
	_orig_reach = _rc.can_reach_servers
	_rc.can_reach_servers = true
	_orig_enabled = _svc.llm_enabled
	_svc.llm_enabled = true
	_svc.cancel_all("composer fixture isolation")
	_orig_backends = _svc._backends.duplicate()
	_orig_active = _svc._active_backend
	_be = RecordingBackend.new()
	_svc.add_child(_be)
	_svc._backends.clear()
	_svc._backends.append(_be)
	_be.request_finished.connect(_svc._on_backend_finished)
	_svc._active_backend = _be


func after_each() -> void:
	_be.request_finished.disconnect(_svc._on_backend_finished)
	_svc._backends.clear()
	for b in _orig_backends:
		_svc._backends.append(b)
	_svc._active_backend = _orig_active
	_svc.llm_enabled = _orig_enabled
	_rc.can_reach_servers = _orig_reach
	_svc.remove_child(_be)
	_be.free()


func test_compose_asks_for_its_own_longer_wait() -> void:
	await _rc.compose_async("autobattle", "attack when healthy", "fighter", [])
	assert_false(_be.seen.is_empty(), "CONTROL: the request reached the backend")
	var waits: float = float(_be.seen.get("client_timeout_sec", LLMServiceScript.CLIENT_TIMEOUT_SEC))
	assert_eq(waits, RuleComposerScript.ANSWER_TIMEOUT_SEC)
	assert_gt(waits, LLMServiceScript.CLIENT_TIMEOUT_SEC * 2.0, "a set of rules takes far longer to write than one spoken line")
	assert_gte(float(_be.seen.get("timeout_sec", 0.0)), waits, "the connection must not close before the wait is over")


func test_the_screen_says_it_can_take_a_while_and_can_be_cancelled() -> void:
	var o: Control = OverlayScene.instantiate()
	add_child_autofree(o)
	o.open("autobattle", "fighter", [])
	o.compose("attack when healthy")
	assert_true(o._busy, "PRECONDITION: still waiting")
	assert_string_contains(o._status_label.text, "half a minute")
	assert_string_contains(o._status_label.text, "cancel")
	for i in 120:
		if not o._busy:
			break
		await get_tree().process_frame
	assert_false(o._busy, "and the wait ends once the backend has answered")
