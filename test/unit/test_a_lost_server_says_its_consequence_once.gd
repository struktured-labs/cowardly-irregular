extends GutTest

## His 12-12 log: "LLM server unreachable at … - dynamic dialogue will use fallbacks. Re-probing every 30s;
## no restart needed once it's up. Falling back to scripted dialogue." The reason carried a dialogue claim of
## its own, so the lost-server warning said the consequence twice, the boot warning said "fallbacks" with the
## Dynamic Dialogue toggle off, and BYOK's model check showed a dialogue claim on an HTTP error. The reason now
## describes the server; the toggle-aware consequence is dialogue_consequence's, said once on both warnings.

const BACKEND := "res://src/llm/HTTPBackend.gd"


func _after_probe(code: int, result: int = HTTPRequest.RESULT_SUCCESS) -> HTTPBackend:
	var b := HTTPBackend.new()
	autofree(b)
	b.base_url = "http://localhost:11434"
	b.api_format = "ollama"
	b._on_probe_completed(result, code, PackedStringArray(), PackedByteArray())
	return b


func test_the_reason_describes_the_server_not_the_dialogue() -> void:
	var dead: HTTPBackend = _after_probe(0, HTTPRequest.RESULT_CANT_CONNECT)
	var erroring: HTTPBackend = _after_probe(500)
	assert_eq(dead.unavailable_kind(), "unreachable", "CONTROL: no answer is the unreachable kind")
	assert_eq(erroring.unavailable_kind(), "http_error", "CONTROL: a 500 is the http_error kind")
	for b in [dead, erroring]:
		var why: String = b.unavailable_reason()
		assert_true(why.contains("Re-probing every"), "CONTROL: the server reason still promises the re-probe: %s" % why)
		for claim in ["dialogue", "fallback", "falling back"]:
			assert_false(why.to_lower().contains(claim),
				"the %s reason makes a dialogue claim the toggle-aware consequence owns: %s" % [b.unavailable_kind(), why])


func test_the_lost_server_warning_says_its_consequence_once() -> void:
	var why: String = _after_probe(0, HTTPRequest.RESULT_CANT_CONNECT).unavailable_reason()
	for dialogue_on in [true, false]:
		var said: String = "%s %s" % [why, HTTPBackend.dialogue_consequence(false, dialogue_on)]
		var lower: String = said.to_lower()
		assert_eq(lower.count("fall"), 1 if dialogue_on else 0,
			"with Dynamic Dialogue %s the warning says the fallback %s: %s" % ["on" if dialogue_on else "off", "once" if dialogue_on else "never", said])


func test_every_warning_that_reads_the_reason_also_reads_the_consequence() -> void:
	var src: String = FileAccess.get_file_as_string(BACKEND)
	var warned: int = 0
	for line in src.split("\n"):
		if line.contains("push_warning(") and line.contains("unavailable_reason()"):
			warned += 1
			assert_true(line.contains("consequence"),
				"a warning prints the server reason without the toggle-aware consequence: %s" % line.strip_edges())
	assert_eq(warned, 2, "CONTROL: the boot warning and the lost-server warning both read the reason")
