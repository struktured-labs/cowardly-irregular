extends GutTest

## The rebalance daemon has its own Settings toggle, but it asks through LLMService, whose
## is_available() is false whenever Dynamic Dialogue is off. With rebalance on and dialogue off,
## every proposal logged "no LLM backend reachable": blaming a server for a setting, the same
## misattribution RuleComposer.llm_unavailable_reason already splits out.

const Daemon := preload("res://src/llm/RebalanceDaemon.gd")

var _svc: Node = null
var _saved: Dictionary = {}


class ReadyModel extends LLMBackend:
	func backend_id() -> String:
		return "ready_model"
	func is_ready() -> bool:
		return true
	func supports_json() -> bool:
		return true


class UnreadyModel extends LLMBackend:
	func backend_id() -> String:
		return "unready_model"
	func is_ready() -> bool:
		return false


func before_each() -> void:
	_svc = get_node_or_null("/root/LLMService")
	if _svc != null:
		_saved = {"enabled": _svc.llm_enabled, "backends": _svc._backends.duplicate(), "active": _svc._active_backend}


func after_each() -> void:
	if _svc == null or _saved.is_empty():
		return
	for b in _svc._backends:
		if not (_saved["backends"] as Array).has(b) and is_instance_valid(b):
			b.free()
	_svc._backends.clear()
	for b in _saved["backends"]:
		_svc._backends.append(b)
	_svc._active_backend = _saved["active"]
	_svc.llm_enabled = bool(_saved["enabled"])
	_saved = {}


func _status_after_request(dialogue_on: bool, model: LLMBackend) -> String:
	_svc.llm_enabled = dialogue_on
	_svc._backends.clear()
	_svc._backends.append(model)
	_svc._active_backend = model if model.is_ready() else null
	var daemon = Daemon.new()
	assert_true(daemon.consider("level_up", {"member": "Fighter"}), "PREMISE: a fresh daemon considers the trigger")
	var ok: bool = await daemon.request_llm_proposal(0, [])
	assert_false(ok, "PREMISE: no proposal can come back in this arm")
	return str(daemon.pending[0].get("status", ""))


func test_dialogue_off_with_a_ready_server_blames_the_toggle() -> void:
	assert_not_null(_svc, "LLMService autoload must exist or every arm here is vacuous")
	var status: String = await _status_after_request(false, ReadyModel.new())
	assert_eq(status, "failed_dialogue_off", "a ready server behind an off toggle is the toggle's failure")
	var line: String = Daemon.outcome_line("level_up", status)
	assert_string_contains(line, "Dynamic Dialogue is off", "the line must name the setting to change")
	assert_false(line.contains("reachable"), "and must not call a ready server unreachable: %s" % line)


func test_dialogue_on_with_no_ready_server_still_blames_the_server() -> void:
	assert_not_null(_svc, "LLMService autoload must exist or every arm here is vacuous")
	var status: String = await _status_after_request(true, UnreadyModel.new())
	assert_eq(status, "failed_unavailable", "CONTROL: with the toggle on, an unready server is still the cause")
