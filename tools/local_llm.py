#!/usr/bin/env python3
"""Start, stop and check a small local LLM the game can talk to, on a weak box.

Built for moonshot (8 cores, ~1.8 GB free, weak GPU), measured 2026-12-07 with
llama.cpp b13045 + Qwen2.5-0.5B Q4_K_M: boss intent 1.3-3.6 s, banter 0.5-0.9 s,
~1.3 GB resident. The 1.5B model was OOM-killed at a 1.8 GB cap with -c 4096,
so the defaults here are the 0.5B model and a 2048 context.

The server runs as a transient systemd USER unit with a memory cap and a
runtime cap, bound to 127.0.0.1 only. It speaks the OpenAI chat API, which the
game's HTTPBackend already supports (api_format "openai").

    python3 tools/local_llm.py start  --server ~/spike-llm/x64/llama-b13045/llama-server \
                                      --model  ~/spike-llm/qwen2.5-0.5b-instruct-q4_k_m.gguf
    python3 tools/local_llm.py status
    python3 tools/local_llm.py byok      # the settings.json keys that point the game at it
    python3 tools/local_llm.py stop
    python3 tools/local_llm.py --selftest

`byok` only PRINTS the keys; it never edits anyone's settings.json. No API key
is involved: the server is local and unauthenticated on loopback.

--selftest reaches nothing outside this process: no subprocess, no network,
no file opened or written, no directory walked. It checks the pure builders.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

UNIT = "cowir-llm"
HOST = "127.0.0.1"
PORT = 8099
CTX = 2048
THREADS = 4
MEMORY_MAX = "1800M"
RUNTIME_MAX_SEC = 4 * 3600
ALIAS = "cowir-local"
HEALTH_WAIT_SEC = 90


def base_url(port: int = PORT) -> str:
    return f"http://{HOST}:{port}"


def run_argv(server: str, model: str, port: int = PORT, ctx: int = CTX,
             threads: int = THREADS, memory_max: str = MEMORY_MAX,
             runtime_max_sec: int = RUNTIME_MAX_SEC, unit: str = UNIT) -> list[str]:
    """The systemd-run command line that starts the capped server."""
    lib_dir = os.path.dirname(os.path.abspath(server))
    return [
        "systemd-run", "--user", f"--unit={unit}",
        "-p", f"MemoryMax={memory_max}",
        "-p", f"RuntimeMaxSec={runtime_max_sec}",
        f"--setenv=LD_LIBRARY_PATH={lib_dir}",
        os.path.abspath(server),
        "-m", os.path.abspath(model),
        "-c", str(ctx), "-t", str(threads),
        "--host", HOST, "--port", str(port),
        "--alias", ALIAS,
    ]


def byok_settings(port: int = PORT) -> dict:
    """The game's settings.json keys (GameState BYOK fields) for this server."""
    return {
        "llm_custom_backend_enabled": True,
        "llm_custom_base_url": base_url(port),
        "llm_custom_api_format": "openai",
        "llm_custom_model": ALIAS,
    }


def health_ok(code: int, body: bytes) -> bool:
    """llama-server answers 200 {"status":"ok"} once the model is loaded, 503 while loading."""
    if code != 200:
        return False
    try:
        return json.loads(body.decode("utf-8", "replace")).get("status") == "ok"
    except (ValueError, AttributeError):
        return False


def served_models(body: bytes) -> list[str]:
    try:
        data = json.loads(body.decode("utf-8", "replace"))
    except ValueError:
        return []
    rows = data.get("data", []) if isinstance(data, dict) else []
    return [str(r.get("id")) for r in rows if isinstance(r, dict) and r.get("id")]


def _get(url: str, timeout: float = 2.0) -> tuple[int, bytes]:
    try:
        with urllib.request.urlopen(url, timeout=timeout) as r:
            return r.status, r.read(65536)
    except urllib.error.HTTPError as e:
        return e.code, e.read(65536)
    except (urllib.error.URLError, OSError):
        return 0, b""


def _systemctl(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["systemctl", "--user", *args], capture_output=True, text=True)


def cmd_start(a) -> int:
    for path, what in ((a.server, "--server"), (a.model, "--model")):
        if not path or not os.path.isfile(os.path.expanduser(path)):
            print(f"local_llm: {what} {path!r} is not a file", file=sys.stderr)
            return 2
    if shutil.which("systemd-run") is None:
        print("local_llm: systemd-run not found; this tool needs a systemd user session", file=sys.stderr)
        return 2
    if health_ok(*_get(base_url(a.port) + "/health")):
        print(f"local_llm: already serving at {base_url(a.port)}")
        return 0
    _systemctl("stop", a.unit)
    _systemctl("reset-failed", a.unit)
    argv = run_argv(os.path.expanduser(a.server), os.path.expanduser(a.model), a.port, a.ctx,
                    a.threads, a.memory_max, a.runtime_max_sec, a.unit)
    r = subprocess.run(argv, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"local_llm: systemd-run failed ({r.returncode}): {r.stderr.strip()}", file=sys.stderr)
        return 1
    deadline = time.monotonic() + HEALTH_WAIT_SEC
    while time.monotonic() < deadline:
        if health_ok(*_get(base_url(a.port) + "/health")):
            print(f"local_llm: ready at {base_url(a.port)} (unit {a.unit}, model alias {ALIAS})")
            return 0
        if _systemctl("is-active", a.unit).stdout.strip() not in ("active", "activating"):
            break
        time.sleep(1)
    j = subprocess.run(["journalctl", "--user", "-u", a.unit, "-n", "15", "--no-pager"],
                       capture_output=True, text=True)
    print(f"local_llm: server did not become healthy; journal tail:\n{j.stdout}", file=sys.stderr)
    _systemctl("stop", a.unit)
    return 1


def cmd_stop(a) -> int:
    _systemctl("stop", a.unit)
    _systemctl("reset-failed", a.unit)
    still = health_ok(*_get(base_url(a.port) + "/health"))
    print("local_llm: stopped" if not still else f"local_llm: something still answers at {base_url(a.port)}")
    return 0 if not still else 1


def cmd_status(a) -> int:
    code, body = _get(base_url(a.port) + "/health")
    ok = health_ok(code, body)
    models = served_models(_get(base_url(a.port) + "/v1/models")[1]) if ok else []
    unit = _systemctl("is-active", a.unit).stdout.strip() or "unknown"
    mem = _systemctl("show", a.unit, "-p", "MemoryCurrent", "--value").stdout.strip()
    print(f"unit {a.unit}: {unit}  memory: {mem or '?'}")
    print(f"health {base_url(a.port)}: {'ok' if ok else f'not ready (HTTP {code})'}  models: {models}")
    return 0 if ok else 1


def cmd_byok(a) -> int:
    print(json.dumps(byok_settings(a.port), indent=2))
    return 0


def selftest() -> int:
    fails = []

    def check(cond: bool, what: str) -> None:
        if not cond:
            fails.append(what)

    argv = run_argv("/opt/l/llama-server", "/m/q.gguf")
    check(argv[:3] == ["systemd-run", "--user", "--unit=cowir-llm"], "argv starts a user unit")
    check(f"MemoryMax={MEMORY_MAX}" in argv, "argv caps memory")
    check(any(x.startswith("RuntimeMaxSec=") for x in argv), "argv caps runtime")
    check("--setenv=LD_LIBRARY_PATH=/opt/l" in argv, "argv points the loader at the server's own libs")
    check(argv[argv.index("--host") + 1] == "127.0.0.1", "server binds loopback only")
    check(argv[argv.index("-c") + 1] == "2048", "default context is 2048 (4096 OOMed the 1.5B)")
    check(argv[argv.index("--alias") + 1] == ALIAS, "server answers under the alias the game asks for")
    check("0.0.0.0" not in argv, "never binds every interface")

    s = byok_settings()
    check(s["llm_custom_api_format"] == "openai", "byok uses the OpenAI format")
    check(s["llm_custom_model"] == argv[argv.index("--alias") + 1], "byok model == served alias")
    check(s["llm_custom_base_url"] == "http://127.0.0.1:8099", "byok url matches the bound port")
    check(not any("key" in k for k in s), "byok carries no API key field")

    check(health_ok(200, b'{"status":"ok"}'), "health: 200 ok is ready")
    check(not health_ok(503, b'{"error":{"message":"Loading model"}}'), "health: 503 loading is not ready")
    check(not health_ok(200, b"<html>"), "health: a non-JSON 200 is not ready")
    check(not health_ok(0, b""), "health: no answer is not ready")
    check(served_models(b'{"data":[{"id":"cowir-local"}]}') == ["cowir-local"], "models: reads ids")
    check(served_models(b"nope") == [], "models: garbage is empty")

    if fails:
        for f in fails:
            print(f"FAIL: {f}")
        return 1
    print("local_llm selftest: all checks passed")
    return 0


def main(argv: list[str]) -> int:
    if argv[:1] == ["--selftest"]:
        return selftest()
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in ("start", "stop", "status", "byok"):
        sp = sub.add_parser(name)
        sp.add_argument("--port", type=int, default=PORT)
        sp.add_argument("--unit", default=UNIT)
        if name == "start":
            sp.add_argument("--server", required=True, help="path to llama-server")
            sp.add_argument("--model", required=True, help="path to a .gguf model")
            sp.add_argument("--ctx", type=int, default=CTX)
            sp.add_argument("--threads", type=int, default=THREADS)
            sp.add_argument("--memory-max", default=MEMORY_MAX)
            sp.add_argument("--runtime-max-sec", type=int, default=RUNTIME_MAX_SEC)
    a = p.parse_args(argv)
    return {"start": cmd_start, "stop": cmd_stop, "status": cmd_status, "byok": cmd_byok}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
