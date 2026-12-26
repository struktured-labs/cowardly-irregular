extends GutTest

## With a server up but a request that failed, timed out or came back as garbage, an NPC greeted the player with "..."
## and left with "...", and every mid-chat reply was "Hmm... go on.". The canned line went in as complete_json's
## fallback and came back looking like the model's words, so the authored openings only showed with NO server at all.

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
	_svc.cancel_all("authored-line fixture isolation")
	_be = FakeBackendScript.FakeBackend.new()
	_be.name = "AuthoredLineFakeBE"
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
	_svc.cancel_all("authored-line fixture teardown")
	if _be != null and is_instance_valid(_be):
		_be.request_finished.disconnect(_svc._on_backend_finished)
		_svc.remove_child(_be)
		_be.free()
	_svc._backends.clear()
	_svc._backends.append_array(_orig_backends)
	_svc._active_backend = _orig_active
	_svc.llm_enabled = _orig_enabled


## One bad answer per case: the request fails, the text is not JSON, the line is blank.
func _prime_bad(kind: String) -> void:
	match kind:
		"failed":
			_be.prime_next_error("connection refused")
		"garbage":
			_be.prime_next("I am a teapot")
		"blank":
			_be.prime_next('{"line": "   ", "reply": "   "}')


func test_a_failed_greeting_is_the_authored_opening() -> void:
	for kind in ["failed", "garbage", "blank"]:
		_prime_bad(kind)
		var before: int = _be.submit_count
		var line: String = await _dc._fetch_npc_opening()
		assert_eq(_be.submit_count, before + 1, "CONTROL (%s): the server was really asked" % kind)
		assert_eq(line, OPENING, "a %s greeting says the NPC's own opening" % kind)


func test_a_failed_goodbye_is_a_goodbye() -> void:
	for kind in ["failed", "garbage", "blank"]:
		_prime_bad(kind)
		var before: int = _be.submit_count
		var line: String = await _dc._fetch_npc_sign_off()
		assert_eq(_be.submit_count, before + 1, "CONTROL (%s): the server was really asked" % kind)
		assert_eq(line, DynamicConversation.SIGN_OFF_FALLBACK, "a %s goodbye still says goodbye" % kind)


func test_failed_replies_take_turns() -> void:
	var merged: Dictionary = {}
	var single: Dictionary = {}
	for i in range(3):
		_dc._exchange_count = i
		_prime_bad("failed")
		var combined: Dictionary = await _dc._fetch_combined_reply()
		merged[str(combined.get("reply", ""))] = true
		assert_eq((combined.get("choices", []) as Array).size(), DynamicConversation.REQUESTED_CHOICES, "the player still has things to say")
		_prime_bad("failed")
		single[await _dc._fetch_npc_reply()] = true
	assert_eq(_be.submit_count, 6, "CONTROL: the server was really asked each time")
	assert_eq(merged.size(), 3, "three failed replies in a row are three different lines: %s" % str(merged.keys()))
	assert_eq(single.size(), 3, "and so on the single-reply path: %s" % str(single.keys()))


## An authored line is shown whole: the model's length limit is not applied to it.
func test_a_long_authored_opening_is_not_cut() -> void:
	var long_line: String = "The road is long. ".repeat(20).strip_edges()
	assert_gt(long_line.length(), DialoguePrompts.MAX_LINE_CHARS, "PRECONDITION: longer than a model line may be")
	_dc.setup("Test NPC", "a wise sage", "Test Village", null, [], [long_line])
	_prime_bad("failed")
	assert_eq(await _dc._fetch_npc_opening(), long_line)


func test_a_good_answer_is_still_the_models_own() -> void:
	_be.prime_next('{"line": "You smell of cave."}')
	assert_eq(await _dc._fetch_npc_opening(), "You smell of cave.")
	_be.prime_next('{"line": "Mind the bridge."}')
	assert_eq(await _dc._fetch_npc_sign_off(), "Mind the bridge.")
	_be.prime_next('{"reply": "Rats, mostly.", "choices": ["How many?", "Where?", "Show me."]}')
	var combined: Dictionary = await _dc._fetch_combined_reply()
	assert_eq(combined.get("reply", ""), "Rats, mostly.")
	assert_eq(combined.get("choices", []), ["How many?", "Where?", "Show me."])
