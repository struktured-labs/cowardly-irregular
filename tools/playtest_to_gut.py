#!/usr/bin/env python3
"""Turn cowir-player runs into compact, data-driven GUT regression tests."""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIRS = {(1, 0): "ui_right", (-1, 0): "ui_left", (0, 1): "ui_down", (0, -1): "ui_up"}
ACTIONS = set(DIRS.values())
ANOMALIES = {"stuck", "stuck_poke", "global_watchdog", "reload_failed", "crash", "timeout", "ice_floor4_bypass"}
EXPECT_KEYS = {"floor", "tile", "can_move"}


class BridgeError(ValueError):
    pass


def require(condition, message):
    if not condition:
        raise BridgeError(message)


def pair(value):
    if isinstance(value, str):
        m = re.fullmatch(r"Vector2i?\(\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)", value.strip())
        require(m is not None, f"invalid coordinate: {value!r}")
        value = [float(m.group(1)), float(m.group(2))]
    require(isinstance(value, (list, tuple)) and len(value) == 2, f"invalid coordinate: {value!r}")
    require(all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in value), f"invalid coordinate: {value!r}")
    return [int(v) if float(v).is_integer() else float(v) for v in value]


def tile(value):
    p = pair(value)
    require(all(isinstance(v, int) and v >= 0 for v in p), f"invalid tile: {value!r}")
    return p


def read_json(path):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, json.JSONDecodeError) as e:
        raise BridgeError(f"{path}: {e}") from e


def read_events(path):
    path = Path(path)
    if path.suffix == ".jsonl":
        events = []
        for n, line in enumerate(path.read_text().splitlines(), 1):
            if not line.strip():
                continue
            try:
                e = json.loads(line)
            except json.JSONDecodeError as err:
                raise BridgeError(f"{path}:{n}: invalid JSON: {err.msg}") from err
            require(isinstance(e, dict), f"{path}:{n}: event must be an object")
            events.append(e)
        return events
    data = read_json(path)
    if isinstance(data, dict):
        data = data.get("events")
    require(isinstance(data, list) and all(isinstance(e, dict) for e in data), f"{path}: expected a list of events")
    return data


def load_run(path, trace=None):
    path = Path(path)
    run, events = {}, []
    if path.is_dir():
        directory = path
        if (directory / "run.json").is_file():
            run = read_json(directory / "run.json")
    elif path.suffix == ".jsonl":
        directory = path.parent.parent if path.parent.name == "telemetry" else path.parent
        trace = trace or path
        if (directory / "run.json").is_file():
            run = read_json(directory / "run.json")
    else:
        directory = path.parent
        run = read_json(path)
        if isinstance(run, list):
            events, run = read_events(path), {}
    require(isinstance(run, dict), f"{path}: expected an object")
    if trace:
        events = read_events(trace)
    elif isinstance(run.get("events"), list):
        events = run["events"]
        require(all(isinstance(e, dict) for e in events), f"{path}: events must be objects")
    elif not events:
        for candidate in ("telemetry/events.jsonl", "events.jsonl", "telemetry.jsonl"):
            if (directory / candidate).is_file():
                events = read_events(directory / candidate)
                break
    # Only a run directory or run.json auto-discovers sibling telemetry.
    if path.is_file() and path.suffix == ".json" and path.name != "run.json" and not trace and "events" not in run:
        events = []
    run.setdefault("id", directory.name)
    return run, events


def dungeons(root=ROOT):
    found = {}
    for p in sorted((Path(root) / "src/maps/dungeons").glob("*.gd")):
        s = p.read_text()
        if not re.search(r"^extends DragonCave\s*$", s, re.M):
            continue
        m = re.search(r'^\s*cave_id\s*=\s*"([^"]+)"', s, re.M)
        if m:
            found[m.group(1)] = p
    return found


def layouts(path):
    s = Path(path).read_text()
    m = re.search(r"floor_layouts\s*=\s*\{", s)
    require(m is not None, f"{path}: no authored floor layouts")
    result = {}
    # Read only the literal floor rows; other dungeon data may use Godot-specific syntax.
    for f in re.finditer(r"^\s*(\d+)\s*:\s*\[(.*?)\]", s[m.end():], re.M | re.S):
        body = f.group(2)
        rows = re.findall(r'"([^"\n]*)"', body)
        if not rows:
            continue
        result[int(f.group(1))] = rows
        # Stop when the layout dictionary closes.
        rest = s[m.end() + f.end():]
        if re.match(r"\s*,?\s*\}", rest):
            break
    return result


def cell(rows, floor, p):
    grid = rows.get(int(floor), [])
    x, y = p
    return grid[y][x] if 0 <= y < len(grid) and 0 <= x < len(grid[y]) else ""


def find_char(rows, floor, ch):
    hits = [[x, y] for y, row in enumerate(rows.get(int(floor), [])) for x, c in enumerate(row) if c == ch]
    require(len(hits) == 1, f"floor {floor}: expected one {ch!r} arrival tile, found {len(hits)}")
    return hits[0]


def source(run):
    out = {"run": str(run.get("id", "unknown"))}
    build = run.get("build_sha", run.get("build"))
    if isinstance(build, (str, int)):
        out["build"] = str(build)
    if run.get("seed") is not None:
        require(isinstance(run["seed"], int) and not isinstance(run["seed"], bool), "seed must be an integer or null")
        out["seed"] = run["seed"]
    return out


def dungeon_cases(run, events, root=ROOT):
    caves = dungeons(root)
    cases, switches = [], {}
    current = None
    for i, e in enumerate(events):
        kind = e.get("kind")
        if kind == "puzzle" and isinstance(e.get("switches"), dict):
            switches[e.get("map")] = dict(e["switches"])
        if kind != "ice_slide":
            continue
        m = e.get("map")
        if m not in caves:
            continue
        rows = layouts(caves[m])
        start, landing = tile(e.get("from")), tile(e.get("landing"))
        floor = int(e["floor"])
        # The bot logs the floor after the slide, so recover the origin floor.
        origin = floor
        for j in range(i - 1, -1, -1):
            prev = events[j]
            if prev.get("map") == m and prev.get("kind") in ("floor_settled", "ice_slide", "puzzle", "loaded_save"):
                origin = int(prev["floor"])
                break
        target = landing
        delta = (target[0] - start[0], target[1] - start[1])
        if delta == (0, 0):
            current = None
            continue
        require(delta[0] == 0 or delta[1] == 0, f"event {i}: non-cardinal ice slide")
        direction = ((delta[0] > 0) - (delta[0] < 0), (delta[1] > 0) - (delta[1] < 0))
        enter = start
        if cell(rows, origin, start) not in ("j", "l"):
            enter = [start[0] + direction[0], start[1] + direction[1]]
        require(cell(rows, origin, enter) == "j", f"event {i}: recorded slide does not start on slide ice in the current map")
        expected = {"floor": floor, "tile": landing, "can_move": True}
        if floor != origin:
            require(abs(floor - origin) == 1, f"event {i}: unexpected floor jump")
            expected["tile"] = find_char(rows, floor, "D" if floor > origin else "U")
        step = {"action": DIRS[direction], "expect": expected}
        if current and current["start"]["map"] == m:
            last = current["steps"][-1]["expect"]
            if last["floor"] == origin and last["tile"] == start:
                current["steps"].append(step)
                if floor != origin:
                    current = None
                continue
        current = {
            "id": f"dungeon_{i}",
            "adapter": "dungeon",
            "source": source(run),
            "start": {"map": m, "floor": origin, "tile": enter, "switches": switches.get(m, {})},
            "steps": [step],
        }
        cases.append(current)
        if floor != origin:
            current = None
    return cases


def save_cases(run, events, root=ROOT):
    caves = dungeons(root)
    cases, switches = [], {}
    snapshots = []
    loaded = [i for i, e in enumerate(events) if e.get("kind") == "loaded_save"]
    settled = [i for i, e in enumerate(events) if e.get("kind") == "floor_settled" and e.get("map") in caves]
    wanted = set(loaded[:1])
    if settled:
        # Keep the deepest recorded floor, preferring the first visit.
        wanted.add(max(settled, key=lambda i: (int(events[i].get("floor", 1)), -i)))
    for i, e in enumerate(events):
        if e.get("kind") == "puzzle" and isinstance(e.get("switches"), dict):
            switches[e.get("map")] = dict(e["switches"])
        if i in wanted:
            snapshots.append((i, e, dict(switches.get(e.get("map"), {}))))
    for i, e, sw in snapshots:
        party = e.get("party", {})
        members = party.get("members") if isinstance(party, dict) else None
        if not members or e.get("map") not in caves:
            continue
        if "at" in e:
            pos = tile(e["at"])
        elif "pos" in e:
            pos = [int(v // 32) for v in pair(e["pos"])]
        else:
            continue
        # Use the nearest recorded heartbeat for gold when a floor snapshot omits it.
        gold = e.get("gold")
        if gold is None:
            for prev in reversed(events[:i]):
                if isinstance(prev.get("gold"), (int, float)):
                    gold = prev["gold"]
                    break
        if gold is None:
            continue
        cases.append({
            "id": f"save_{i}",
            "adapter": "save",
            "source": source(run),
            "start": {"map": e["map"], "floor": int(e["floor"]), "tile": pos, "switches": sw},
            "gold": int(gold),
            "party": [{
                "name": str(p["name"]), "job": str(p["job"]), "alive": bool(p.get("alive", True)),
                "hp": int(p["hp"]), "max_hp": int(p["max_hp"]), "mp": int(p.get("mp", 0)),
                "level": int(p.get("level", 1)),
            } for p in members],
        })
    return cases


def explicit_cases(run):
    raw = []
    if "replay" in run:
        raw.extend(run["replay"] if isinstance(run["replay"], list) else [run["replay"]])
    for key in ("bugs", "findings"):
        for finding in run.get(key) or []:
            if isinstance(finding, dict) and "replay" in finding:
                r = finding["replay"]
                raw.extend(r if isinstance(r, list) else [r])
    cases = []
    for i, c in enumerate(raw):
        require(isinstance(c, dict), "replay case must be an object")
        c = json.loads(json.dumps(c))
        c.setdefault("id", f"replay_{i}")
        c.setdefault("source", source(run))
        cases.append(c)
    return cases


def validate(cases, root=ROOT):
    require(bool(cases), "no replayable cases found; use --list to see findings that need a replay checkpoint")
    caves = dungeons(root)
    seen = set()
    for c in cases:
        require(isinstance(c, dict), "case must be an object")
        adapter = c.get("adapter")
        require(adapter in ("dungeon", "save"), f"unsupported adapter: {adapter!r}")
        src = c.get("source", {})
        require(isinstance(src, dict), "source must be an object")
        c["source"] = {k: src[k] for k in ("run", "build", "seed") if k in src}
        key = (str(src.get("run", "")), str(c.get("id", "")))
        require(key not in seen, f"duplicate case: {key}")
        seen.add(key)
        if adapter in ("dungeon", "save"):
            st = c.get("start")
            require(isinstance(st, dict) and st.get("map") in caves, f"unsupported dungeon: {st}")
            require(isinstance(st.get("floor"), int) and st["floor"] >= 1, "start floor must be a positive integer")
            tile(st.get("tile"))
            require(isinstance(st.get("switches", {}), dict), "switches must be an object")
        if adapter == "dungeon":
            steps = c.get("steps")
            require(isinstance(steps, list) and bool(steps), "dungeon replay needs at least one step")
            for step in steps:
                require(isinstance(step, dict) and step.get("action") in ACTIONS, f"invalid step: {step}")
                ex = step.get("expect")
                require(isinstance(ex, dict) and bool(ex), "every step needs an expected checkpoint")
                require(set(ex) <= EXPECT_KEYS, f"unknown checkpoint fields: {sorted(set(ex) - EXPECT_KEYS)}")
                if "tile" in ex:
                    tile(ex["tile"])
                if "floor" in ex:
                    require(isinstance(ex["floor"], int) and ex["floor"] >= 1, "expected floor must be positive")
                if "can_move" in ex:
                    require(isinstance(ex["can_move"], bool), "can_move must be boolean")
        elif adapter == "save":
            require(isinstance(c.get("gold"), int), "save case needs integer gold")
            require(isinstance(c.get("party"), list) and 1 <= len(c["party"]) <= 5, "save case needs 1-5 party members")
            require(any(p.get("alive") for p in c["party"]), "save case needs a living party member")
            for p in c["party"]:
                require(all(k in p for k in ("name", "job", "alive", "hp", "max_hp", "mp", "level")), "incomplete party member")
        allowed = {
            "dungeon": {"id", "adapter", "source", "start", "steps"},
            "save": {"id", "adapter", "source", "start", "gold", "party"},
        }[adapter]
        require(set(c) <= allowed, f"unknown case fields: {sorted(set(c) - allowed)}")
        if "start" in c:
            require(set(c["start"]) <= {"map", "floor", "tile", "switches"}, "unknown start fields")
    return cases


def extract(run, events, adapter="auto", root=ROOT):
    explicit = explicit_cases(run)
    if explicit:
        return [c for c in explicit if adapter == "auto" or c.get("adapter") == adapter]
    adapters = {"dungeon": dungeon_cases, "save": save_cases}
    if adapter != "auto":
        return adapters[adapter](run, events, root)
    out = []
    for fn in adapters.values():
        out.extend(fn(run, events, root))
    return out


def report(run, events, cases):
    findings = []
    for key in ("bugs", "bugs_filed", "findings", "issues_filed"):
        for f in run.get(key) or []:
            if isinstance(f, dict):
                findings.append({
                    "severity": f.get("severity", "unknown"),
                    "description": f.get("description", f.get("title", "")),
                    "replayable": "replay" in f,
                })
            else:
                findings.append({"description": str(f), "replayable": False})
    anomalies = {}
    for e in events:
        if e.get("kind") in ANOMALIES:
            anomalies[e["kind"]] = anomalies.get(e["kind"], 0) + 1
    if run.get("crash"):
        anomalies["run_crash"] = 1
    return {
        "source": source(run),
        "cases": [{"id": c["id"], "adapter": c.get("adapter")} for c in cases],
        "findings": findings,
        "anomalies": anomalies,
    }


def render_test(name):
    return (
        "extends GutTest\n\n"
        "## Generated by tools/playtest_to_gut.py; provenance is stored in the fixture.\n"
        'const Trace := preload("res://test/unit/helpers/playtest_trace_helper.gd")\n'
        "var trace\n\n\n"
        "func after_each() -> void:\n"
        "\tif trace:\n"
        "\t\ttrace.cleanup()\n"
        "\t\ttrace = null\n\n\n"
        "func test_recorded_playtest() -> void:\n"
        "\ttrace = Trace.new(self)\n"
        f'\tawait trace.replay_file("res://test/fixtures/playtest/{name}.json")\n'
    )


def generate(cases, name, root=ROOT, force=False):
    require(re.fullmatch(r"[a-z][a-z0-9_]{0,63}", name or "") is not None, "--name must be a lowercase identifier (max 64 characters)")
    validate(cases, root)
    root = Path(root)
    fixture = root / "test/fixtures/playtest" / f"{name}.json"
    test = root / "test/unit" / f"test_playtest_{name}_regression.gd"
    if not force:
        require(not fixture.exists() and not test.exists(), f"{name} already exists; pass --force to replace it")
    fixture.parent.mkdir(parents=True, exist_ok=True)
    test.parent.mkdir(parents=True, exist_ok=True)
    # Keep each small record on one line so fixtures stay readable and diffs stay short.
    def compact(value, depth=0):
        flat = json.dumps(value, sort_keys=True)
        if len(flat) + depth * 2 <= 110 or not isinstance(value, (dict, list)):
            return flat
        pad = "  " * (depth + 1)
        end = "  " * depth
        if isinstance(value, dict):
            items = [pad + json.dumps(k) + ": " + compact(value[k], depth + 1) for k in sorted(value)]
            return "{\n" + ",\n".join(items) + "\n" + end + "}"
        return "[\n" + ",\n".join(pad + compact(v, depth + 1) for v in value) + "\n" + end + "]"

    fixture.write_text(compact({"schema": 1, "cases": cases}) + "\n")
    test.write_text(render_test(name))
    return fixture, test


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("inputs", nargs="*", type=Path, help="run directory, run.json, telemetry, or structured finding")
    ap.add_argument("--trace", type=Path, help="explicit telemetry file (single input only)")
    ap.add_argument("--adapter", choices=["auto", "dungeon", "save"], default="auto")
    ap.add_argument("--case", action="append", dest="cases", help="select a case id; repeatable")
    ap.add_argument("--name", help="generated test and fixture name")
    ap.add_argument("--list", action="store_true", help="list candidates, findings, and anomalies without writing")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--root", type=Path, default=ROOT, help=argparse.SUPPRESS)
    args = ap.parse_args(argv)
    try:
        require(bool(args.inputs), "provide at least one input")
        require(not args.trace or len(args.inputs) == 1, "--trace requires a single input")
        cases = []
        for p in args.inputs:
            run, events = load_run(p, args.trace)
            found = extract(run, events, args.adapter, args.root)
            if args.cases:
                found = [c for c in found if c.get("id") in args.cases]
            if args.list:
                print(json.dumps(report(run, events, found), indent=2))
            cases.extend(found)
        if args.list:
            return 0
        if args.cases:
            missing = set(args.cases) - {c.get("id") for c in cases}
            require(not missing, f"unknown case ids: {sorted(missing)}")
        fixture, test = generate(cases, args.name, args.root, args.force)
        print(f"{len(cases)} case(s): {fixture.relative_to(args.root)} -> {test.relative_to(args.root)}")
        return 0
    except (BridgeError, OSError, KeyError, TypeError, ValueError) as e:
        print(f"playtest_to_gut: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
