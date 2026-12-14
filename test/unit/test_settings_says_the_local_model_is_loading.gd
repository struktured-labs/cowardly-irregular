extends GutTest

## The LLM Connection row read "UNREACHABLE (cowir-local)" while the local model the game started was still loading, and never said which model it was once it answered.

const SETTINGS_SRC := "res://src/ui/SettingsMenu.gd"
const LLMSvc := preload("res://src/llm/LLMService.gd")


## Answers what LLMService.get_backend_status passes through; must extend LLMBackend or the typed array refuses it.
class StubBackend extends LLMBackend:
	var info: Dictionary = {}
	var base_url: String = ""
	func backend_id() -> String: return "stub"
	func is_ready() -> bool: return bool(info.get("available", false))
	func get_availability_info() -> Dictionary: return info.duplicate()


var _svc: Node = null
var _saved_plan: Dictionary = {}
var _saved_serving: bool = false
var _saved_loading: bool = false
var _saved_exited: bool = false
var _saved_down: Array = [false, 0]
var _saved_runner: Callable
var _unit_ec: int = 0


func _exists_all(_p: String) -> bool:
	return true


func _ok_plan() -> Dictionary:
	return LocalModelServer.launch_plan("/opt/llama/llama-server", "/m/qwen-0.5b.gguf", false, _exists_all, true)


func before_each() -> void:
	_svc = get_node_or_null("/root/LLMService")
	if _svc != null and _svc.get("_local_model") != null:
		_saved_plan = _svc._local_model.plan.duplicate(true)
		_saved_serving = _svc._local_model.serving
		_saved_loading = _svc._local_model_loading
		_saved_exited = _svc._local_model_exited
		_saved_down = [_svc._local_model_gave_up, _svc._local_model_restarts]
		_saved_runner = _svc._local_model.run_cmd
		_unit_ec = 0
		_svc._local_model.run_cmd = func(_c: String, _a: PackedStringArray, _o: Array) -> int: return _unit_ec


func after_each() -> void:
	if _svc != null and _svc.get("_local_model") != null:
		_svc._local_model.plan = _saved_plan
		_svc._local_model.serving = _saved_serving
		_svc._local_model_loading = _saved_loading
		_svc._local_model_exited = _saved_exited
		_svc._local_model_gave_up = _saved_down[0]
		_svc._local_model_restarts = _saved_down[1]
		_svc._local_model.run_cmd = _saved_runner


func _subtitle(base_url: String, available: bool, loading: bool, exited: bool = false) -> String:
	assert_not_null(_svc, "CONTROL: LLMService autoload must exist")
	if _svc == null:
		return ""
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_svc._local_model_loading = loading
	_svc._local_model_exited = exited
	var stub := StubBackend.new()
	add_child_autofree(stub)
	stub.base_url = base_url
	stub.info = {"available": available, "probed": true, "model": LocalModelServer.MODEL_ALIAS,
		"probe_interval_sec": 30.0, "probe_code": 200 if available else 0,
		"model_present": true, "kind": "" if available else "unreachable"}
	var saved: Array = _svc._backends.duplicate()
	var saved_active = _svc._active_backend
	var saved_on: bool = _svc.llm_enabled
	_svc._backends.clear()
	_svc._backends.append(stub)
	assert_eq(_svc._backends.size(), 1, "PREMISE: the stub backend must actually be in _backends")
	_svc._active_backend = stub
	_svc.llm_enabled = true
	var menu = load(SETTINGS_SRC).new()
	add_child_autofree(menu)
	var out: String = menu._get_llm_status_subtitle()
	_svc._backends.assign(saved)
	_svc._active_backend = saved_active
	_svc.llm_enabled = saved_on
	return out


func test_a_loading_local_model_says_it_is_loading() -> void:
	var local := LocalModelServer.base_url()
	var loading := _subtitle(local, false, true)
	assert_string_contains(loading, "LOCAL MODEL LOADING", "a model still loading is not an outage")
	assert_string_contains(loading, "qwen-0.5b.gguf", "the row names the model file the game started")
	var gave_up := _subtitle(local, false, false)
	assert_true(gave_up.begins_with("UNREACHABLE"), "control: once the wait is over, a silent model is unreachable: %s" % gave_up)


func test_a_connected_local_model_says_it_is_the_one_the_game_started() -> void:
	var ours := _subtitle(LocalModelServer.base_url(), true, false)
	assert_string_contains(ours, "the local model this game started", "the row says whose model is answering")
	assert_string_contains(ours, "qwen-0.5b.gguf")
	var ollama := _subtitle("http://localhost:11434", true, false)
	assert_eq(ollama, "Connected — %s. Select to re-check." % LocalModelServer.MODEL_ALIAS, "control: another endpoint keeps the plain line")


func test_another_endpoint_is_never_called_the_local_model() -> void:
	var byok := _subtitle("http://byok.example:1", false, true)
	assert_false(byok.contains("LOCAL MODEL"), "a BYOK endpoint in use is not the local model, even mid-load: %s" % byok)
	assert_true(byok.begins_with("UNREACHABLE"), "control: it reads as the endpoint it is")


func test_the_loading_flag_clears_once_the_model_answers() -> void:
	if _svc == null or _svc.get_node_or_null("HTTPBackend") == null:
		fail_test("LLMService or its HTTPBackend is missing")
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		fail_test("GameState is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	var was_ready: bool = http._ready_flag
	var saved_byok: bool = gs.llm_custom_backend_enabled
	var last := LLMSvc.LOCAL_MODEL_WAIT_SEC - LLMSvc.LOCAL_MODEL_POLL_SEC
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	gs.llm_custom_backend_enabled = false
	_svc.apply_byok_config()
	assert_eq(http.base_url, LocalModelServer.base_url(), "PREMISE: the game is pointed at the local model")
	http._cleanup_probe()
	_svc._local_model_loading = true
	http._ready_flag = false
	_svc._on_local_model_poll(last)
	assert_true(_svc._local_model_loading, "control: a model not answering yet is still loading")
	http._cleanup_probe()
	http._ready_flag = true
	_svc._on_local_model_poll(last)
	assert_false(_svc._local_model_loading, "a model that answered is no longer loading")
	http._ready_flag = was_ready
	gs.llm_custom_backend_enabled = saved_byok
	_svc._local_model.plan = _saved_plan
	_svc._local_model.serving = _saved_serving
	_svc.apply_byok_config()


func test_a_server_that_died_while_loading_says_it_stopped() -> void:
	var local := LocalModelServer.base_url()
	var died := _subtitle(local, false, false, true)
	assert_true(died.begins_with("LOCAL MODEL STOPPED"), "a server killed before it answered is not still loading: %s" % died)
	assert_string_contains(died, "qwen-0.5b.gguf")
	assert_string_contains(died, "journalctl --user -u %s." % LocalModelServer.UNIT, "the row names the unit the game actually started")
	assert_false(_settings_code().contains("-u cowir-llm"), "the unit name is read from LocalModelServer.UNIT, never typed into the row")
	assert_false(_subtitle("http://byok.example:1", false, false, true).contains("LOCAL MODEL"), "control: another endpoint is never called the local model")


func test_a_look_at_a_dead_server_stops_looking() -> void:
	if _svc == null or _svc.get_node_or_null("HTTPBackend") == null:
		fail_test("LLMService or its HTTPBackend is missing")
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		fail_test("GameState is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	var was_ready: bool = http._ready_flag
	var saved_byok: bool = gs.llm_custom_backend_enabled
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	gs.llm_custom_backend_enabled = false
	_svc.apply_byok_config()
	assert_eq(http.base_url, LocalModelServer.base_url(), "PREMISE: the game is pointed at the local model")
	http._ready_flag = false
	_svc._local_model_loading = true
	_svc._local_model_exited = false
	http._cleanup_probe()
	_svc._on_local_model_poll(LLMSvc.LOCAL_MODEL_WAIT_SEC - LLMSvc.LOCAL_MODEL_POLL_SEC)
	assert_not_null(http._probe_request, "control: a live server still loading is looked at")
	assert_true(_svc._local_model_loading, "control: and is still loading")
	assert_false(_svc._local_model_exited)
	for ec in [1, -1, 127]:
		_unit_ec = ec
		http._cleanup_probe()
		_svc._on_local_model_poll(LLMSvc.LOCAL_MODEL_WAIT_SEC - LLMSvc.LOCAL_MODEL_POLL_SEC)
		assert_false(_svc._local_model_exited, "control: systemctl that cannot answer (%d) is unknown, not dead" % ec)
		assert_true(_svc._local_model_loading, "control: so the model is still loading (%d)" % ec)
		assert_not_null(http._probe_request, "control: and is still looked at (%d)" % ec)
	http._cleanup_probe()
	_unit_ec = 3
	_svc._on_local_model_poll(LLMSvc.LOCAL_MODEL_WAIT_SEC - LLMSvc.LOCAL_MODEL_POLL_SEC)
	assert_true(_svc._local_model_exited, "a unit that is no longer active has exited")
	assert_false(_svc._local_model_loading, "and is no longer called loading")
	assert_null(http._probe_request, "nobody is listening, so no probe is sent")
	http._ready_flag = was_ready
	gs.llm_custom_backend_enabled = saved_byok
	_svc._local_model.plan = _saved_plan
	_svc._local_model.serving = _saved_serving
	_svc.apply_byok_config()


func test_only_inactive_or_missing_reads_as_stopped() -> void:
	assert_eq(LocalModelServer.unit_state_for(0), "active")
	assert_eq(LocalModelServer.unit_state_for(3), "stopped", "inactive")
	assert_eq(LocalModelServer.unit_state_for(4), "stopped", "no such unit: --collect removed it")
	for ec in [1, 2, 5, -1, 127]:
		assert_eq(LocalModelServer.unit_state_for(ec), "unknown", "exit %d is systemctl failing to answer, not a dead server" % ec)
	var args: PackedStringArray = _ok_plan()["args"]
	for a in args:
		assert_false(a.begins_with("--service-type") or a.begins_with("Restart") or a.begins_with("--property=Restart"),
			"exit 3 reads as stopped only because a Type=simple unit is never 'activating'; %s would make a starting unit read as dead" % a)


func _settings_code() -> String:
	return str(GdSource.split(FileAccess.get_file_as_string(SETTINGS_SRC))["code"])


func test_a_model_that_stopped_for_good_does_not_promise_a_retry() -> void:
	if _svc == null:
		fail_test("LLMService autoload must exist")
		return
	var local := LocalModelServer.base_url()
	_svc._local_model_gave_up = false
	var quiet := _subtitle(local, false, false)
	assert_true(quiet.begins_with("UNREACHABLE") and quiet.contains("retrying"), "CONTROL: without the flag this stub reaches the retry row: %s" % quiet)
	_svc._local_model_gave_up = true
	_svc._local_model_restarts = _svc.LOCAL_MODEL_MAX_RESTARTS
	var down := _subtitle(local, false, false)
	assert_true(down.begins_with("LOCAL MODEL STOPPED"), "a model that stopped for good says so: %s" % down)
	assert_false(down.contains("retrying"), "and does not promise a retry that will never bring it back: %s" % down)
	assert_string_contains(down, "%d of %d restarts used" % [_svc.LOCAL_MODEL_MAX_RESTARTS, _svc.LOCAL_MODEL_MAX_RESTARTS])
	assert_string_contains(down, "restart the game")
	assert_string_contains(down, "qwen-0.5b.gguf")
	assert_false(_subtitle("http://byok.example:1", false, false).contains("LOCAL MODEL"), "control: another endpoint is never called the local model")


func _ink_bottom(l: Label) -> float:
	return l.global_position.y + maxi(l.get_line_count(), 1) * l.get_theme_font("font").get_height(l.get_theme_font_size("font_size"))


## The longest text the LLM Connection row can show, built for real at every Text Size: it must stay inside its fixed-height row (cowir-adhoc on #757).
func test_the_stopped_for_good_row_fits_at_every_text_size() -> void:
	if _svc == null:
		fail_test("LLMService autoload must exist")
		return
	var presets: Array = (load(SETTINGS_SRC) as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step")
	var saved_scale := float(GameState.text_size_scale)
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_svc._local_model_loading = false
	_svc._local_model_exited = false
	_svc._local_model_gave_up = true
	_svc._local_model_restarts = _svc.LOCAL_MODEL_MAX_RESTARTS
	var stub := StubBackend.new()
	add_child_autofree(stub)
	stub.base_url = LocalModelServer.base_url()
	stub.info = {"available": false, "probed": true, "model": LocalModelServer.MODEL_ALIAS,
		"probe_interval_sec": 30.0, "probe_code": 0, "model_present": true, "kind": "unreachable"}
	var saved: Array = _svc._backends.duplicate()
	var saved_active = _svc._active_backend
	var saved_on: bool = _svc.llm_enabled
	_svc._backends.clear()
	_svc._backends.append(stub)
	_svc._active_backend = stub
	_svc.llm_enabled = true
	var bad: Array = []
	var measured := 0
	for s in presets:
		GameState.text_size_scale = float(s)
		var vp := SubViewport.new()
		vp.size = Vector2i(1280, 720)
		add_child_autofree(vp)
		var layer := CanvasLayer.new()
		vp.add_child(layer)
		var m: Control = load(SETTINGS_SRC).new()
		m.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(m)
		await get_tree().process_frame
		await get_tree().process_frame
		var row: Control = null
		for item in m._settings_items:
			if str(item.get("id", "")) == "llm_connection":
				row = item.get("control")
		if row == null:
			bad.append("@%s: no llm_connection row" % s)
			continue
		var bottom: float = row.get_global_rect().end.y
		var found := false
		for l in row.find_children("*", "Label", true, false):
			var lab := l as Label
			if lab.visible and lab.text.begins_with("LOCAL MODEL STOPPED"):
				found = true
				measured += 1
				if _ink_bottom(lab) > bottom + 0.5:
					bad.append("@%s: the row's text ends %.0f px below it (%d lines)" % [s, _ink_bottom(lab) - bottom, lab.get_line_count()])
		if not found:
			bad.append("@%s: the row does not show the stopped-for-good text" % s)
	GameState.text_size_scale = saved_scale
	_svc._backends.assign(saved)
	_svc._active_backend = saved_active
	_svc.llm_enabled = saved_on
	assert_eq(measured, presets.size(), "CONTROL: the stopped-for-good text was built and measured at every size")
	assert_eq(bad, [], "the longest LLM Connection text stays inside its row:\n%s" % "\n".join(PackedStringArray(bad)))
