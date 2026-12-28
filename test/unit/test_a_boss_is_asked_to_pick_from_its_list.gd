extends GutTest

## The boss-intent ask now sends the server a schema whose intent_id is limited to the phase's listed postures, as the rebalance daemon's does.

const DP := preload("res://src/llm/DialoguePrompts.gd")
const CTX := preload("res://src/battle/BossIntentContext.gd")

var _llm: Node
var _be = null
var _orig_backends: Array = []
var _orig_active = null
var _orig_enabled: bool = true


class RecordingModel extends LLMBackend:
	var reply: String = ""
	var last_opts: Dictionary = {}
	var last_prompt: String = ""
	func backend_id() -> String: return "recording_model"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(id: String, p: String, o: Dictionary = {}) -> void:
		last_opts = o.duplicate(true)
		last_prompt = p
		_emit.call_deferred(id)
	func _emit(id: String) -> void:
		request_finished.emit(id, true, reply, "")


func before_each() -> void:
	_llm = get_tree().root.get_node("LLMService")
	_orig_enabled = _llm.llm_enabled
	_orig_backends = _llm._backends.duplicate()
	_orig_active = _llm._active_backend
	_llm.llm_enabled = true
	_llm.cancel_all("boss list fixture isolation")
	_llm.clear_cache()
	_be = RecordingModel.new()
	_llm.add_child(_be)
	_llm._backends.clear()
	_llm._backends.append(_be)
	_be.request_finished.connect(_llm._on_backend_finished)
	_llm._active_backend = _be


func after_each() -> void:
	_llm.cancel_all("boss list fixture teardown")
	_be.request_finished.disconnect(_llm._on_backend_finished)
	_llm.remove_child(_be)
	_be.free()
	_llm._backends.clear()
	for b in _orig_backends:
		_llm._backends.append(b)
	_llm._active_backend = _orig_active
	_llm.llm_enabled = _orig_enabled
	_llm.clear_cache()


func _ask(reply: String, available: Array, boss_id: String = "chancellor_mordaine") -> Dictionary:
	_be.reply = reply
	var ctx = CTX.new()
	ctx.boss_id = boss_id
	ctx.phase = 1
	ctx.available_intents = available
	var boss_dlg: Node = get_tree().root.get_node("BossDialogue")
	return await boss_dlg.pick_intent_async(ctx)


func test_the_server_is_told_the_listed_postures() -> void:
	var got: Dictionary = await _ask('{"intent_id": "turtle", "reason": "low", "taunt": "Hide."}', ["aggress", "turtle"])
	assert_eq(str(got.get("intent_id", "")), "turtle", "CONTROL: the recording model's pick reached the battle")
	var schema: Variant = _be.last_opts.get("json_schema")
	assert_true(schema is Dictionary, "CONTROL: a JSON ask carries a json_schema")
	var enum_ids: Variant = ((schema as Dictionary).get("properties", {}) as Dictionary).get("intent_id", {}).get("enum")
	assert_eq(enum_ids, ["aggress", "turtle"], "the server must be held to this phase's postures, not to any string")


func test_a_loose_spelling_from_a_server_without_schemas_still_counts() -> void:
	var got: Dictionary = await _ask('{"intent_id": "Aggress", "reason": "", "taunt": "Fall."}', ["aggress", "turtle"])
	assert_eq(str(got.get("intent_id", "")), "aggress", "a BYOK server that ignores the schema still gets its pick honoured")


func test_the_wire_schema_names_exactly_the_list() -> void:
	var s: Dictionary = DP.boss_intent_wire_schema(["scorch", "eruption"])
	assert_eq(s["properties"]["intent_id"]["enum"], ["scorch", "eruption"], "the enum is the phase's list, in order")
	assert_eq(s["required"], ["intent_id", "reason", "taunt"], "the required keys match the guard's schema")
	assert_eq(DP.boss_intent_wire_schema([]), {}, "with nothing listed the guard's own schema goes out instead")


func _intent_line(prompt: String, id: String) -> String:
	for line in prompt.split("\n"):
		if line.strip_edges().begins_with("- %s" % id):
			return line
	return ""


func test_a_posture_with_a_lean_says_which_attacks_it_favours() -> void:
	await _ask('{"intent_id": "eruption", "reason": "", "taunt": "Burn."}', ["scorch", "eruption", "focus_healer"], "pyrroth")
	var p: String = _be.last_prompt
	assert_ne(p, "", "CONTROL: the boss ask reached the recording model")
	var scorch: String = _intent_line(p, "scorch")
	assert_true(scorch.contains("lean into") and scorch.contains("fire_breath") and scorch.contains("magma_eruption"), "scorch must name the attacks its bias raises, got: %s" % scorch)
	assert_true(_intent_line(p, "eruption").contains("magma_eruption"), "eruption must name Magma Eruption")
	assert_eq(_intent_line(p, "focus_healer").strip_edges(), "- focus_healer", "a posture that raises nothing gets no invented meaning")


func test_a_described_posture_keeps_its_words_and_adds_the_lean() -> void:
	var p: String = DP.build_boss_intent("Rat King", {"available_intents": ["aggress", "turtle"], "intent_leans": {"aggress": ["desperate_bite"]}})
	var line: String = _intent_line(p, "aggress")
	assert_true(line.contains("press the attack"), "CONTROL: the measured description stays")
	assert_true(line.contains("desperate_bite"), "and the boss's own lean is added, got: %s" % line)
	assert_false(_intent_line(p, "turtle").contains("lean into"), "a posture with no lean gets none")


func test_a_reply_with_only_the_pick_is_not_thrown_away() -> void:
	var failures: Array = []
	var on_fail := func(_mode: String, reason: String) -> void: failures.append(reason)
	_llm.inference_failed.connect(on_fail)
	var got: Dictionary = await _ask('{"intent_id": "turtle"}', ["aggress", "turtle"])
	_llm.inference_failed.disconnect(on_fail)
	assert_ne(_be.last_prompt, "", "CONTROL: the ask reached the model")
	assert_eq(failures, [], "THE DEFECT: the guard required reason and taunt, so a bare pick fell back")
	assert_eq(str(got.get("intent_id", "")), "turtle", "the bare pick is the posture the boss takes")
