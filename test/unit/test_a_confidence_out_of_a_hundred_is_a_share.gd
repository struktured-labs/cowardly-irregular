extends GutTest

## A model that ignores "confidence: 0.0-1.0" and writes 40 meant 40%. The daemon stored 40.0, which clears the 0.7
## auto-apply bar, so the change it was least sure of was the one applied without asking. Above 1 now reads out of 100.

const DAEMON := preload("res://src/llm/RebalanceDaemon.gd")

var _llm: Node
var _gs: Node
var _be = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true
var _orig_constants: Dictionary = {}


class ReplyModel extends LLMBackend:
	var reply: String = ""
	func backend_id() -> String: return "reply_model"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(id: String, _p: String, _o: Dictionary = {}) -> void:
		_emit.call_deferred(id)
	func _emit(id: String) -> void:
		request_finished.emit(id, true, reply, "")


func before_each() -> void:
	_llm = get_tree().root.get_node("LLMService")
	_gs = get_tree().root.get_node("GameState")
	_orig_constants = (_gs.game_constants as Dictionary).duplicate(true)
	_orig_enabled = _llm.llm_enabled
	_orig_backends = _llm._backends.duplicate()
	_orig_active = _llm._active_backend
	_llm.llm_enabled = true
	_llm.cancel_all("confidence fixture isolation")
	_llm.clear_cache()
	_be = ReplyModel.new()
	_llm.add_child(_be)
	_llm._backends.clear()
	_llm._backends.append(_be)
	_be.request_finished.connect(_llm._on_backend_finished)
	_llm._active_backend = _be


func after_each() -> void:
	_llm.cancel_all("confidence fixture teardown")
	_be.request_finished.disconnect(_llm._on_backend_finished)
	_llm.remove_child(_be)
	_be.free()
	_llm._backends.clear()
	for b in _orig_backends:
		_llm._backends.append(b)
	_llm._active_backend = _orig_active
	_llm.llm_enabled = _orig_enabled
	_llm.clear_cache()
	_gs.game_constants = _orig_constants


## A party-wipe nudge with one safe delta, at the confidence the model wrote; returns the proposal and the apply result.
func _propose_and_apply(confidence: String) -> Dictionary:
	_be.reply = '{"verdict": "nudge_easier", "confidence": %s, "deltas": [{"constant": "exp_multiplier", "multiplier": 1.05, "reason": "x"}], "reason": "x"}' % confidence
	_llm.clear_cache()
	var d = DAEMON.new()
	d.pending.append({"trigger": DAEMON.TRIGGER_PARTY_WIPE, "ts": 0, "context_summary": "wipes=3", "status": "pending"})
	var ok: bool = await d.request_llm_proposal(0)
	var p: Dictionary = d.pending[0] if d.pending.size() > 0 else {}
	var applied: String = d.try_auto_apply(0) if ok else ""
	return {"ok": ok, "p": p, "applied": applied}


func test_forty_out_of_a_hundred_waits_for_the_player() -> void:
	var r: Dictionary = await _propose_and_apply("40")
	assert_true(r["ok"], "the reply is still a proposal")
	assert_almost_eq(float(r["p"].get("confidence", -1.0)), 0.4, 0.0001, "THE DEFECT: 40 was stored as 40.0, not 40%")
	assert_eq(r["applied"], DAEMON.APPLY_NEEDS_REVIEW, "a 40%-sure nudge is not auto-applied")


func test_ninety_out_of_a_hundred_is_ninety_percent() -> void:
	var r: Dictionary = await _propose_and_apply("90")
	assert_almost_eq(float(r["p"].get("confidence", -1.0)), 0.9, 0.0001, "90 out of 100 is 0.9")


func test_a_confidence_past_a_hundred_or_below_zero_is_none() -> void:
	assert_eq(DAEMON.confidence_share(250), 0.0, "past 100 is not a scale anyone meant")
	assert_eq(DAEMON.confidence_share(-0.5), 0.0, "below zero is no confidence")
	assert_eq(DAEMON.confidence_share("high"), 0.0, "a word is no number")
	assert_almost_eq(DAEMON.confidence_share("0.8"), 0.8, 0.0001, "a number sent as text still reads")


## CONTROL: an answer on the asked 0..1 scale is unchanged, and a confident one still auto-applies.
func test_control_a_share_is_kept_and_a_sure_nudge_applies() -> void:
	assert_eq(DAEMON.confidence_share(1), 1.0, "1 is full confidence, not 1%")
	var r: Dictionary = await _propose_and_apply("0.9")
	assert_almost_eq(float(r["p"].get("confidence", -1.0)), 0.9, 0.0001, "0.9 stays 0.9")
	assert_eq(r["applied"], DAEMON.APPLY_APPLIED, "a sure, safe nudge from a wipe still lands")
