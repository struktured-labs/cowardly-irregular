extends GutTest

## The game starts a capped local llama-server when settings.json names one (moonshot: 0.5B, 1.3 GB), and talks to it when BYOK is off.

const LLMSvc := preload("res://src/llm/LLMService.gd")

var _svc: Node = null
var _gs: Node = null
var _saved_plan: Dictionary = {}
var _saved_byok: bool = false
var _saved_serving: bool = false
var _saved_runner: Callable
var _saved_started: bool = false
var _saved_svc_state: Array = []


func _exists_all(_p: String) -> bool:
	return true


func _exists_none(_p: String) -> bool:
	return false


func _ok_plan() -> Dictionary:
	return LocalModelServer.launch_plan("/opt/llama/llama-server", "/m/qwen.gguf", false, _exists_all, true)


func before_each() -> void:
	_svc = get_node_or_null("/root/LLMService")
	_gs = get_node_or_null("/root/GameState")
	if _svc != null and _svc.get("_local_model") != null:
		_saved_plan = _svc._local_model.plan.duplicate(true)
		_saved_serving = _svc._local_model.serving
		_saved_runner = _svc._local_model.run_cmd
		_saved_started = _svc._local_model.started_unit
		_saved_svc_state = [_svc._local_model_loading, _svc._local_model_exited, _svc._local_model_answered, _svc._local_model_restarts, _svc._local_model_gave_up]
		_svc._local_model.run_cmd = func(_c: String, _a: PackedStringArray, _o: Array) -> int: return 0
	if _gs != null:
		_saved_byok = _gs.llm_custom_backend_enabled


func after_each() -> void:
	if _svc != null and _svc.get("_local_model") != null:
		_svc._local_model.plan = _saved_plan
		_svc._local_model.serving = _saved_serving
		_svc._local_model.run_cmd = _saved_runner
		_svc._local_model.started_unit = _saved_started
		_svc._local_model_loading = _saved_svc_state[0]
		_svc._local_model_exited = _saved_svc_state[1]
		_svc._local_model_answered = _saved_svc_state[2]
		_svc._local_model_restarts = _saved_svc_state[3]
		_svc._local_model_gave_up = _saved_svc_state[4]
	if _gs != null:
		_gs.llm_custom_backend_enabled = _saved_byok
	if _svc != null:
		_svc.apply_byok_config()


func test_nothing_starts_unless_settings_name_a_model() -> void:
	var p := LocalModelServer.launch_plan("", "", false, _exists_all, true)
	assert_false(p["ok"], "empty paths must never start a server")
	assert_true(str(p["reason"]).begins_with("off"), "empty paths read as off, not as an error: %s" % p["reason"])
	assert_false(LocalModelServer.launch_plan("/s", "/m", true, _exists_all, true)["ok"], "a web build must never start one")
	assert_false(LocalModelServer.launch_plan("/s", "/m", false, _exists_none, true)["ok"], "a missing binary or model must not start")
	assert_false(LocalModelServer.launch_plan("/s", "/m", false, _exists_all, false)["ok"], "without systemd-run there is no memory cap, so no start")


func test_the_server_is_capped_and_loopback_only() -> void:
	var p := _ok_plan()
	assert_true(p["ok"], "a full config plans a start: %s" % p.get("reason", ""))
	var args: PackedStringArray = p["args"]
	assert_eq(p["cmd"], "systemd-run")
	assert_has(args, "--user")
	assert_has(args, "MemoryMax=" + LocalModelServer.MEMORY_MAX)
	assert_has(args, "--setenv=LD_LIBRARY_PATH=/opt/llama")
	assert_eq(args[args.find("--host") + 1], "127.0.0.1", "never listens beyond this machine")
	assert_eq(args[args.find("-c") + 1], "2048", "4096 context OOMed on moonshot")
	assert_eq(args[args.find("--alias") + 1], p["model"], "the server answers to the model name the game asks for")
	assert_eq(p["base_url"], "http://127.0.0.1:%d" % LocalModelServer.PORT)


func test_byok_off_talks_to_the_local_model_when_one_is_planned() -> void:
	if _svc == null or _gs == null or _svc.get("_local_model") == null:
		fail_test("LLMService or its LocalModelServer is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	_gs.llm_custom_backend_enabled = false
	_svc._local_model.plan = {"ok": false, "reason": "off"}
	_svc.apply_byok_config()
	assert_eq(http.base_url, "http://localhost:11434", "control: with no local model, BYOK off still means Ollama")
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_svc.apply_byok_config()
	assert_eq(http.base_url, "http://127.0.0.1:%d" % LocalModelServer.PORT, "BYOK off must point at the started local model")
	assert_eq(http.api_format, "openai")
	assert_eq(http.model, LocalModelServer.MODEL_ALIAS)


func test_a_start_that_failed_leaves_ollama_in_place() -> void:
	if _svc == null or _gs == null or _svc.get("_local_model") == null:
		fail_test("LLMService or its LocalModelServer is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	_gs.llm_custom_backend_enabled = false
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_svc.apply_byok_config()
	assert_eq(http.base_url, "http://127.0.0.1:%d" % LocalModelServer.PORT, "control: a serving local model is used")
	_svc._local_model.serving = false
	_svc.apply_byok_config()
	assert_eq(http.base_url, "http://localhost:11434", "a planned start that never came up must not point the game at a dead port")
	assert_eq(http.model, "llama3")


## A fake run_cmd: is-active answers `active_ec`, systemd-run answers `run_ec`, everything else 0.
func _fake_runner(active_ec: int, run_ec: int, calls: Array) -> Callable:
	return func(cmd: String, args: PackedStringArray, _out: Array) -> int:
		calls.append(cmd + " " + " ".join(args))
		if cmd == "systemctl" and args.has("is-active"):
			return active_ec
		if cmd == "systemd-run":
			return run_ec
		return 0


func test_start_marks_serving_only_when_the_server_came_up() -> void:
	var calls: Array = []
	var ok := LocalModelServer.new()
	ok.plan = _ok_plan()
	ok.run_cmd = _fake_runner(3, 0, calls)
	assert_true(ok.start(), "systemd-run exit 0 is a start")
	assert_true(ok.serving, "a start that came up must be marked serving, or the game never uses it")
	assert_true(ok.started_unit, "the game owns a unit it started")
	assert_true(calls.any(func(c): return str(c).begins_with("systemd-run ")), "control: start() really reached systemd-run")
	ok.stop()
	assert_false(ok.serving, "stop() ends serving")
	ok.free()

	var failed := LocalModelServer.new()
	failed.plan = _ok_plan()
	failed.run_cmd = _fake_runner(3, 1, [])
	assert_false(failed.start(), "systemd-run exit 1 is not a start")
	assert_false(failed.serving, "a failed start must not be marked serving")
	failed.free()

	var already := LocalModelServer.new()
	already.plan = _ok_plan()
	already.run_cmd = _fake_runner(0, 1, [])
	assert_true(already.start(), "an already-running unit is used")
	assert_true(already.serving, "an already-running unit is serving")
	assert_false(already.started_unit, "and not ours to stop")
	already.free()


func test_a_model_slower_than_one_wait_is_still_looked_for() -> void:
	var step := LLMSvc.LOCAL_MODEL_POLL_SEC
	assert_eq(LLMSvc.local_model_poll_delay(step, false), step, "a model not up yet is asked again")
	assert_eq(LLMSvc.local_model_poll_delay(step, true), -1.0, "control: a model that answered is not asked again")
	assert_eq(LLMSvc.local_model_poll_delay(LLMSvc.LOCAL_MODEL_WAIT_SEC, false), -1.0, "the looking is bounded")
	var waited := step
	var looks := 0
	while LLMSvc.local_model_poll_delay(waited, false) > 0.0 and looks < 1000:
		waited += step
		looks += 1
	assert_gt(waited, 60.0, "a model taking a minute to load is still found before the 30 s interval would take over")
	assert_gt(looks, 1, "more than the one fixed wait the game used to give it")


func test_each_look_really_asks_the_server() -> void:
	if _svc == null or _gs == null or _svc.get("_local_model") == null or _svc.get_node_or_null("HTTPBackend") == null:
		fail_test("LLMService, GameState, LocalModelServer or HTTPBackend is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	var was_ready: bool = http._ready_flag
	var last := LLMSvc.LOCAL_MODEL_WAIT_SEC - LLMSvc.LOCAL_MODEL_POLL_SEC
	http._cleanup_probe()
	http._ready_flag = false
	_svc._local_model.serving = false
	_svc._on_local_model_poll(last)
	assert_null(http._probe_request, "control: with no local model serving there is nothing to look for")
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_gs.llm_custom_backend_enabled = true
	http.base_url = "http://byok.example:1"
	http._cleanup_probe()
	_svc._on_local_model_poll(last)
	assert_null(http._probe_request, "control: a BYOK endpoint in use is not the local model, so nothing is looked for")
	_gs.llm_custom_backend_enabled = false
	_svc.apply_byok_config()
	assert_eq(http.base_url, LocalModelServer.base_url(), "control: BYOK off points the game at the local model")
	http._cleanup_probe()
	http._ready_flag = true
	_svc._on_local_model_poll(last)
	assert_null(http._probe_request, "control: a model that already answered is left alone")
	http._ready_flag = false
	_svc._on_local_model_poll(last)
	assert_not_null(http._probe_request, "a model not up yet gets a probe now, not after the 30 s interval")
	http._cleanup_probe()
	http._ready_flag = was_ready


func test_only_a_model_that_answered_and_then_stopped_is_restarted() -> void:
	assert_true(LLMSvc.should_restart_local_model(true, "stopped", 0), "a model that answered and whose unit is gone comes back")
	assert_false(LLMSvc.should_restart_local_model(false, "stopped", 0), "control: one that died while loading would only die again")
	assert_false(LLMSvc.should_restart_local_model(true, "active", 0), "control: a live unit that missed one probe is left alone")
	assert_false(LLMSvc.should_restart_local_model(true, "unknown", 0), "control: systemctl that cannot answer is not a dead unit")
	assert_false(LLMSvc.should_restart_local_model(true, "stopped", LLMSvc.LOCAL_MODEL_MAX_RESTARTS), "control: a model that keeps dying is not restarted forever")


func _starts(calls: Array) -> int:
	var n := 0
	for c in calls:
		if str(c).begins_with("systemd-run"):
			n += 1
	return n


func test_a_long_session_gets_its_local_model_back() -> void:
	if _svc == null or _gs == null or _svc.get("_local_model") == null or _svc.get_node_or_null("HTTPBackend") == null:
		fail_test("LLMService, GameState, LocalModelServer or HTTPBackend is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	var calls: Array = []
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_gs.llm_custom_backend_enabled = false
	_svc.apply_byok_config()
	assert_eq(http.base_url, LocalModelServer.base_url(), "PREMISE: the game is pointed at the local model")
	http._cleanup_probe()
	_svc._local_model.run_cmd = _fake_runner(3, 0, calls)
	_svc._local_model_answered = false
	_svc._local_model_restarts = 0
	_svc._local_model_loading = false
	_svc._on_http_availability_changed(false)
	assert_eq(_starts(calls), 0, "control: a model that never answered is not restarted on going quiet")
	_svc._on_http_availability_changed(true)
	assert_true(_svc._local_model_answered, "an answer is remembered")
	_svc._local_model.run_cmd = _fake_runner(0, 0, calls)
	_svc._on_http_availability_changed(false)
	assert_eq(_starts(calls), 0, "control: a unit that is still active is not started again")
	_svc._local_model.run_cmd = _fake_runner(3, 0, calls)
	_svc._on_http_availability_changed(false)
	assert_eq(_starts(calls), 1, "a model that answered and whose unit stopped is started again")
	assert_eq(_svc._local_model_restarts, 1)
	assert_true(_svc._local_model_loading, "and the row says it is loading while it comes back")
	_svc._local_model_restarts = LLMSvc.LOCAL_MODEL_MAX_RESTARTS
	_svc._on_http_availability_changed(false)
	assert_eq(_starts(calls), 1, "control: past the cap it stays down")
	_svc._local_model_restarts = 0
	_gs.llm_custom_backend_enabled = true
	http.base_url = "http://byok.example:1"
	_svc._on_http_availability_changed(false)
	assert_eq(_starts(calls), 1, "control: a BYOK endpoint going quiet never starts the local model")
	http._cleanup_probe()


func test_a_model_that_cannot_come_back_is_marked_down() -> void:
	if _svc == null or _gs == null or _svc.get("_local_model") == null or _svc.get_node_or_null("HTTPBackend") == null:
		fail_test("LLMService, GameState, LocalModelServer or HTTPBackend is missing")
		return
	var http: Node = _svc.get_node("HTTPBackend")
	var calls: Array = []
	_svc._local_model.plan = _ok_plan()
	_svc._local_model.serving = true
	_gs.llm_custom_backend_enabled = false
	_svc.apply_byok_config()
	assert_eq(http.base_url, LocalModelServer.base_url(), "PREMISE: the game is pointed at the local model")
	http._cleanup_probe()
	_svc._local_model_answered = true
	_svc._local_model_gave_up = false
	_svc._local_model_restarts = 0
	_svc._local_model.run_cmd = _fake_runner(0, 0, calls)
	_svc._on_http_availability_changed(false)
	assert_false(_svc._local_model_gave_up, "control: a live unit that missed one probe is not given up on")
	_svc._local_model_restarts = LLMSvc.LOCAL_MODEL_MAX_RESTARTS
	_svc._local_model.run_cmd = _fake_runner(3, 0, calls)
	_svc._on_http_availability_changed(false)
	assert_eq(_starts(calls), 0, "PREMISE: past the cap nothing is started")
	assert_true(_svc._local_model_gave_up, "a model that answered and stopped past the cap is down for the session")
	assert_true(bool(_svc.local_model_status(LocalModelServer.base_url()).get("local_model_gave_up", false)), "and the status the row reads says so")
	_svc._on_http_availability_changed(true)
	assert_false(_svc._local_model_gave_up, "an answer clears it")
	_svc._local_model_restarts = 0
	_svc._local_model.run_cmd = _fake_runner(3, 1, calls)
	_svc._on_http_availability_changed(false)
	assert_eq(_svc._local_model_restarts, 1, "PREMISE: a restart was tried")
	assert_true(_svc._local_model_gave_up, "a restart that failed to start is down too")
	_svc._local_model_gave_up = false
	_svc._local_model_answered = false
	_svc._local_model_restarts = 0
	_svc._local_model.run_cmd = _fake_runner(3, 0, calls)
	_svc._on_http_availability_changed(false)
	assert_false(_svc._local_model_gave_up, "control: a model that never answered is the stopped-while-loading row, not this one")
	http._cleanup_probe()
