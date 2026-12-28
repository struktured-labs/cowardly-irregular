extends GutTest

## Compose read every failure as "the model's answer could not be read as rules, try Regenerate, or rephrase",
## including a server that never answered, so the player reworded a request that was fine.

const FakeBackendScript := preload("res://test/unit/test_llm_fake_backend.gd")
const HTTPBackendScript := preload("res://src/llm/HTTPBackend.gd")
const RuleComposerScript := preload("res://src/llm/RuleComposer.gd")
const OverlayScene := preload("res://src/ui/autobattle/RuleComposerOverlay.tscn")

var _svc = null
var _rc = null
var _fake: FakeBackendScript.FakeBackend = null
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
	_fake = FakeBackendScript.FakeBackend.new()
	_svc.add_child(_fake)
	_svc._backends.clear()
	_svc._backends.append(_fake)
	_fake.request_finished.connect(_svc._on_backend_finished)
	_svc._active_backend = _fake


func after_each() -> void:
	_fake.request_finished.disconnect(_svc._on_backend_finished)
	_svc._backends.clear()
	for b in _orig_backends:
		_svc._backends.append(b)
	_svc._active_backend = _orig_active
	_svc.llm_enabled = _orig_enabled
	_rc.can_reach_servers = _orig_reach
	_rc.answer_timeout_sec = RuleComposerScript.ANSWER_TIMEOUT_SEC
	_svc.remove_child(_fake)
	_fake.free()


## What the player reads after pressing Compose.
func _shown() -> String:
	var o: Control = OverlayScene.instantiate()
	add_child_autofree(o)
	o.open("autobattle", "fighter", [])
	await o.compose("attack when healthy")
	return o._status_label.text


func test_a_server_that_is_down_does_not_blame_the_ask() -> void:
	_fake.prime_next_error("cannot connect to server")
	var shown: String = await _shown()
	assert_string_contains(shown, RuleComposerScript.NO_ANSWER)
	assert_eq(shown.find("rephrase"), -1, "rewording cannot start a server: '%s'" % shown)


func test_a_server_that_hangs_is_called_slow() -> void:
	_fake.hang()
	_rc.answer_timeout_sec = 0.3
	var shown: String = await _shown()
	assert_string_contains(shown, RuleComposerScript.TOO_SLOW)


func test_a_refused_key_names_the_key() -> void:
	_fake.prime_next_error("HTTP 401")
	var shown: String = await _shown()
	assert_string_contains(shown, RuleComposerScript.KEY_REFUSED)


func test_the_servers_own_text_is_never_shown() -> void:
	_fake.prime_next_error("HTTP 500: upstream said sk-planted-0000")
	var shown: String = await _shown()
	assert_string_contains(shown, RuleComposerScript.SERVER_ERROR % 500)
	assert_eq(shown.find("planted"), -1, "server text can carry part of a key: '%s'" % shown)


## CONTROL: a reply that did arrive and was not rules keeps the line that says so.
func test_an_answer_that_was_not_rules_still_says_so() -> void:
	_fake.prime_next("Sure! Here are some great rules for your fighter.")
	var shown: String = await _shown()
	assert_string_contains(shown, RuleComposerScript.UNREADABLE_REPLY)


func test_the_failure_signal_tells_the_two_apart() -> void:
	watch_signals(_rc)
	_fake.prime_next_error("no response")
	await _rc.compose_async("autobattle", "attack", "fighter", [])
	assert_signal_emitted_with_parameters(_rc, "composition_failed", ["no_answer", {}])
	_fake.prime_next("not rules")
	await _rc.compose_async("autobattle", "attack", "fighter", [])
	assert_signal_emitted_with_parameters(_rc, "composition_failed", ["invalid_json", {}])


## The lines are picked from HTTPBackend's own words, so read them from it rather than from a copy here.
func test_the_backends_real_errors_reach_the_right_line() -> void:
	var http = HTTPBackendScript.new()
	autofree(http)
	var body: PackedByteArray = "{}".to_utf8_buffer()
	var want: Dictionary = {
		http._result_to_error(HTTPRequest.RESULT_TIMEOUT): RuleComposerScript.TOO_SLOW,
		http._result_to_error(HTTPRequest.RESULT_CANT_CONNECT): RuleComposerScript.NO_ANSWER,
		http._result_to_error(HTTPRequest.RESULT_CANT_RESOLVE): RuleComposerScript.NO_ANSWER,
		str(http._extract_text(401, body)[2]): RuleComposerScript.KEY_REFUSED,
		str(http._extract_text(403, body)[2]): RuleComposerScript.KEY_REFUSED,
		str(http._extract_text(429, body)[2]): RuleComposerScript.SERVER_BUSY,
		str(http._extract_text(404, body)[2]): RuleComposerScript.SERVER_ERROR % 404,
		str(http._extract_text(200, body)[2]): RuleComposerScript.NO_TEXT,
		str(http._extract_text(200, PackedByteArray())[2]): RuleComposerScript.NO_TEXT,
	}
	assert_eq(want.size(), 9, "CONTROL: nine different errors, none empty or merged")
	for detail in want:
		assert_eq(RuleComposerScript.failure_notice({"reason": "request failed or cancelled", "detail": detail}), want[detail],
			"'%s' reads as the wrong cause" % detail)
