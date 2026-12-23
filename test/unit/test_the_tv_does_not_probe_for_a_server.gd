extends GutTest

## The TV's 12-22 logcat: every boot printed ERROR "_sock == -1" and "LLM server unreachable", for a server its app has no permission to reach.

const BACKEND := "res://src/llm/HTTPBackend.gd"


func _backend(can_probe: bool) -> Node:
	var be = load(BACKEND).new()
	assert_true("can_probe" in be, "HTTPBackend.can_probe is gone, so this cannot stand on the TV's side")
	be.base_url = "http://127.0.0.1:9"
	be.set("can_probe", can_probe)
	add_child_autofree(be)
	return be


func test_where_no_server_can_answer_none_is_asked() -> void:
	var be := _backend(false)
	assert_null(be.get_node_or_null("Probe"), "the boot probe must not start")
	be.refresh_availability()
	assert_null(be.get_node_or_null("Probe"), "nor a forced re-check")
	be.invalidate_and_reprobe()
	assert_null(be.get_node_or_null("Probe"), "nor the probe an endpoint change asks for")
	assert_false(be.is_ready(), "and it must read as not ready, so every line falls back at once")


func test_control_elsewhere_the_boot_probe_still_starts() -> void:
	assert_not_null(_backend(true).get_node_or_null("Probe"), "desktop and web must still look for a server at boot")


func test_the_platform_decides_and_the_default_follows_it() -> void:
	var be = load(BACKEND).new()
	assert_eq(be.can_probe, LLMContext.llm_possible(), "the default must be the platform's own answer")
	be.free()
