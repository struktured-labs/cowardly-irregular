extends GutTest

## Every web start asked http://localhost:11434 for an LLM server, though Dynamic Dialogue starts off there. Since Chrome 142 a public
## page needs the player's permission for that, so the game could ask for local-network access for a feature nobody had turned on.

const BACKEND := "res://src/llm/HTTPBackend.gd"

var _svc: Node
var _was_enabled: bool
var _was_backends: Array


func before_each() -> void:
	_svc = get_tree().root.get_node_or_null("LLMService")
	_was_enabled = _svc.llm_enabled
	_was_backends = _svc._backends.duplicate()


func after_each() -> void:
	_svc._backends.assign(_was_backends)
	_svc.llm_enabled = _was_enabled


func _backend(web: bool) -> Node:
	var be = load(BACKEND).new()
	assert_true("waits_for_toggle" in be, "HTTPBackend.waits_for_toggle is gone, so this cannot stand on web's side")
	be.base_url = "http://127.0.0.1:9"
	be.set("waits_for_toggle", web)
	add_child_autofree(be)
	return be


func _probing(be: Node) -> bool:
	return be.get_node_or_null("Probe") != null


func test_web_stays_quiet_while_the_toggle_is_off() -> void:
	_svc.llm_enabled = false
	var be := _backend(true)
	assert_false(_probing(be), "no request may leave the page at start")
	be.refresh_availability()
	assert_false(_probing(be), "nor from a forced re-check")
	assert_true(_probing(_backend(false)), "CONTROL: desktop still looks at boot with the toggle off")


func test_web_looks_as_soon_as_the_player_turns_it_on() -> void:
	_svc.llm_enabled = false
	var be := _backend(true)
	_svc._backends.assign([be])
	_svc.llm_enabled = true
	assert_true(_probing(be), "turning Dynamic Dialogue on must look for the server at once, or it would stay unavailable all session")


func test_web_with_a_saved_on_looks_at_boot() -> void:
	_svc.llm_enabled = true
	assert_true(_probing(_backend(true)), "a player who left it on must not have to toggle it again")


func test_turning_it_on_again_does_not_ask_twice() -> void:
	_svc.llm_enabled = true
	var be := _backend(true)
	be._cleanup_probe()
	await get_tree().process_frame
	_svc._backends.assign([be])
	_svc.llm_enabled = true
	assert_false(_probing(be), "setting ON while already on is not a new request")
