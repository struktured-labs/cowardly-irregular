extends Node
class_name LocalModelServer

## Starts a capped local llama-server (systemd user unit, same caps as tools/local_llm.py) when settings.json names one; stops only a unit it started.

const UNIT := "cowir-llm"
const HOST := "127.0.0.1"
const PORT := 8099
const CTX := 2048
const THREADS := 4
const MEMORY_MAX := "1800M"
const RUNTIME_MAX_SEC := 4 * 3600
const MODEL_ALIAS := "cowir-local"

var plan: Dictionary = {}
var started_unit: bool = false
## True only once start() saw the unit come up (or already running); a planned-but-failed start stays false.
var serving: bool = false
## Runs a command and returns its exit code; tests swap it to drive start() without systemctl.
var run_cmd: Callable = func(cmd: String, args: PackedStringArray, out: Array) -> int: return OS.execute(cmd, args, out, true)


static func base_url() -> String:
	return "http://%s:%d" % [HOST, PORT]


## Pure: what start() would do for these inputs, or why it would do nothing.
static func launch_plan(server_path: String, model_path: String, is_web: bool, file_exists: Callable, has_systemd_run: bool) -> Dictionary:
	var server := server_path.strip_edges()
	var model := model_path.strip_edges()
	if is_web:
		return {"ok": false, "reason": "web builds never start a local model"}
	if server == "" and model == "":
		return {"ok": false, "reason": "off (no llm_local_server_path / llm_local_model_path set)"}
	if server == "" or not bool(file_exists.call(server)):
		return {"ok": false, "reason": "llm_local_server_path is not a file: '%s'" % server}
	if model == "" or not bool(file_exists.call(model)):
		return {"ok": false, "reason": "llm_local_model_path is not a file: '%s'" % model}
	if not has_systemd_run:
		return {"ok": false, "reason": "needs systemd-run (a systemd user session) to cap the server's memory"}
	var args := PackedStringArray([
		"--user", "--unit=" + UNIT, "--collect",
		"-p", "MemoryMax=" + MEMORY_MAX,
		"-p", "RuntimeMaxSec=%d" % RUNTIME_MAX_SEC,
		"--setenv=LD_LIBRARY_PATH=" + server.get_base_dir(),
		server, "-m", model,
		"-c", str(CTX), "-t", str(THREADS),
		"--host", HOST, "--port", str(PORT),
		"--alias", MODEL_ALIAS,
	])
	return {"ok": true, "reason": "starting %s" % model.get_file(), "cmd": "systemd-run", "args": args,
		"base_url": base_url(), "api_format": "openai", "model": MODEL_ALIAS}


static func _file_exists(path: String) -> bool:
	return FileAccess.file_exists(path)


static func _has_systemd_run() -> bool:
	if OS.get_name() != "Linux":
		return false
	return OS.execute("sh", PackedStringArray(["-c", "command -v systemd-run >/dev/null"])) == 0


## Reads GameState and decides; does not start anything.
func plan_from_settings() -> Dictionary:
	var gs: Node = get_node_or_null("/root/GameState")
	var server := ""
	var model := ""
	if gs != null and "llm_local_server_path" in gs:
		server = str(gs.llm_local_server_path)
		model = str(gs.llm_local_model_path)
	var web := OS.has_feature("web")
	var wanted := server.strip_edges() != "" or model.strip_edges() != ""
	plan = launch_plan(server, model, web, _file_exists, wanted and not web and _has_systemd_run())
	return plan


## Starts the unit unless one is already running; returns true if the server is (or will be) up.
func start() -> bool:
	if plan.is_empty():
		plan_from_settings()
	if not bool(plan.get("ok", false)):
		if str(plan.get("reason", "")).begins_with("off"):
			return false
		push_warning("[LocalModelServer] not starting: %s" % plan.get("reason", "?"))
		return false
	if int(run_cmd.call("systemctl", PackedStringArray(["--user", "is-active", "--quiet", UNIT]), [])) == 0:
		print("[LocalModelServer] %s already running; using it" % UNIT)
		serving = true
		return true
	run_cmd.call("systemctl", PackedStringArray(["--user", "reset-failed", UNIT]), [])
	var out: Array = []
	var ec := int(run_cmd.call(str(plan["cmd"]), plan["args"], out))
	if ec != 0:
		push_warning("[LocalModelServer] systemd-run failed (%d): %s" % [ec, "".join(out).strip_edges()])
		return false
	started_unit = true
	serving = true
	print("[LocalModelServer] %s at %s" % [plan["reason"], plan["base_url"]])
	return true


## Pure: "active", "stopped" (3 / 4), or "unknown"; exit 3 also means "activating", safe only while launch_plan stays Type=simple with no restart policy.
static func unit_state_for(exit_code: int) -> String:
	if exit_code == 0:
		return "active"
	if exit_code == 3 or exit_code == 4:
		return "stopped"
	return "unknown"


## The unit's state as systemctl reports it; a unit killed at its memory cap reads "stopped".
func unit_state() -> String:
	return unit_state_for(int(run_cmd.call("systemctl", PackedStringArray(["--user", "is-active", "--quiet", UNIT]), [])))


func stop() -> void:
	if not started_unit:
		return
	started_unit = false
	serving = false
	run_cmd.call("systemctl", PackedStringArray(["--user", "stop", UNIT]), [])


func _exit_tree() -> void:
	stop()
