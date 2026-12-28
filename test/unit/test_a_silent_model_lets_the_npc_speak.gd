extends GutTest

## With no reply from the model an NPC said "I see." and "Is that so?" to everything, while their own scripted lines
## were handed to the conversation and never spoken.

const FakeBackendScript := preload("res://test/unit/test_llm_fake_backend.gd")
const OWN := ["Halt! Who goes there?", "I keep monsters from getting IN.", "The cave... don't ask."]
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
	_svc.cancel_all("own-line fixture isolation")
	_be = FakeBackendScript.FakeBackend.new()
	_be.name = "OwnLineFakeBE"
	_svc.add_child(_be)
	_svc._backends.clear()
	_svc._backends.append(_be)
	_be.request_finished.connect(_svc._on_backend_finished)
	_svc._active_backend = _be
	_dc = DynamicConversation.new()
	add_child_autofree(_dc)
	_dc.setup("Test NPC", "a wise sage", "Test Village", null, OWN, [OPENING])


func after_each() -> void:
	if _svc == null:
		return
	_svc.cancel_all("own-line fixture teardown")
	if _be != null and is_instance_valid(_be):
		_be.request_finished.disconnect(_svc._on_backend_finished)
		_svc.remove_child(_be)
		_be.free()
	_svc._backends.clear()
	_svc._backends.append_array(_orig_backends)
	_svc._active_backend = _orig_active
	_svc.llm_enabled = _orig_enabled


func _refuse() -> void:
	_be.prime_next_error("connection refused")


func test_merged_replies_are_their_own_lines_in_order() -> void:
	for want in [OWN[1], OWN[2]]:
		_refuse()
		var got: Dictionary = await _dc._fetch_combined_reply()
		assert_eq(got.get("reply", ""), want)
		assert_eq((got.get("choices", []) as Array).size(), DynamicConversation.REQUESTED_CHOICES, "and the player still has things to say")


func test_single_replies_are_too() -> void:
	for want in [OWN[1], OWN[2]]:
		_refuse()
		assert_eq(await _dc._fetch_npc_reply(), want)


func test_without_asking_they_still_speak_for_themselves() -> void:
	_dc._timeouts_in_a_row = DynamicConversation.TIMEOUTS_BEFORE_QUIET
	assert_eq((await _dc._fetch_combined_reply()).get("reply", ""), OWN[1])
	assert_eq(await _dc._fetch_npc_reply(), OWN[2])
	assert_eq(_be.submit_count, 0, "CONTROL: nothing was asked")


func test_no_line_is_said_twice_in_a_talk() -> void:
	var heard: Array = []
	for i in 5:
		_dc._exchange_count = i
		_refuse()
		heard.append(await _dc._fetch_npc_reply())
	assert_eq(heard.slice(0, 2), [OWN[1], OWN[2]])
	for line in heard.slice(2):
		assert_true(line in DialoguePrompts.FALLBACK_NPC_REPLY_LINES, "their own lines ran out, so '%s' is a filler" % line)


func test_a_reply_from_the_model_uses_none_of_them_up() -> void:
	_be.prime_next('{"reply": "Rats, mostly.", "choices": ["How many?", "Where?", "Show me."]}')
	assert_eq((await _dc._fetch_combined_reply()).get("reply", ""), "Rats, mostly.")
	_refuse()
	assert_eq(await _dc._fetch_npc_reply(), OWN[1])


func test_the_next_talk_starts_them_over() -> void:
	_dc._own_line_next = 3
	_be.hang()
	_dc.run(null)
	assert_eq(_dc._own_line_next, 1)
	_dc.abort()
