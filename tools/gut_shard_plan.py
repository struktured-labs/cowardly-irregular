#!/usr/bin/env python3
"""gut_shard_plan.py — partition GUT test files across N shards for tools/run_tests_sharded.sh.

Longest-processing-time (LPT) bin packing: files sorted by estimated seconds (descending,
ties by name), each placed on the shard with the least estimated load so far. Files named in
the pinned list (tests that write FIXED paths under the shared tmp/ directory, which two
concurrent shards would race on) all go to shard 0, where one Godot process runs them one
after another, exactly as the serial suite does.

Subcommands:
  plan   --jobs N --files LIST --timings JSON [--pinned FILE] --out DIR
         writes DIR/shard_XX.lst (one res:// path per line) and DIR/plan.txt
  timings --junit XML [--junit XML ...] --out JSON [--previous JSON]
         per-file seconds from GUT JUnit output (testsuite time per script)
  selftest
"""
import argparse, json, os, sys, tempfile, shutil
import xml.etree.ElementTree as ET

DEFAULT_SECONDS = 0.6


def load_timings(path):
    default = DEFAULT_SECONDS
    files = {}
    if path and os.path.exists(path):
        data = json.load(open(path))
        default = float(data.get("_default", DEFAULT_SECONDS))
        files = {k: float(v) for k, v in data.get("files", {}).items()}
    return files, default


def load_pinned(path):
    pinned = []
    if path and os.path.exists(path):
        for line in open(path):
            line = line.split("#", 1)[0].strip()
            if line:
                pinned.append(line)
    return pinned


def plan(files, jobs, timings, default, pinned):
    files = sorted(set(files))
    pinned_set = [f for f in files if f in set(pinned)]
    shards = [[] for _ in range(jobs)]
    load = [0.0] * jobs
    est = lambda f: timings.get(f, default)
    for f in sorted(pinned_set):
        shards[0].append(f)
        load[0] += est(f)
    rest = [f for f in files if f not in set(pinned_set)]
    for f in sorted(rest, key=lambda f: (-est(f), f)):
        j = min(range(jobs), key=lambda k: (load[k], len(shards[k]), k))
        shards[j].append(f)
        load[j] += est(f)
    return shards, load, pinned_set


def cmd_plan(a):
    files = []
    for line in open(a.files):
        line = line.strip()
        if line:
            files.append(line[6:] if line.startswith("res://") else line)
    timings, default = load_timings(a.timings)
    pinned = load_pinned(a.pinned)
    jobs = max(1, min(a.jobs, len(set(files))))
    shards, load, pinned_set = plan(files, jobs, timings, default, pinned)
    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "plan.txt"), "w") as p:
        p.write(f"jobs={jobs} files={len(set(files))} pinned={len(pinned_set)} default={default}\n")
        for i, s in enumerate(shards):
            with open(os.path.join(a.out, f"shard_{i:02d}.lst"), "w") as fh:
                # Alphabetical within a shard = the order the serial suite runs them in, so a
                # test sees the same RELATIVE order of its shard-mates as it does serially.
                # LPT assignment order would otherwise run long files first and expose
                # order dependencies the serial gate never meets (measured: three files that
                # leave SoundManager's world suffix "abstract" sort after
                # test_a_boss_from_exploration_is_a_boss_fight.gd, which assumes "medieval").
                for f in sorted(s):
                    fh.write("res://" + f + "\n")
            npin = sum(1 for f in s if f in set(pinned_set))
            p.write(f"shard {i:02d}: files={len(s)} est={load[i]:.1f}s pinned={npin}\n")
    flat = [f for s in shards for f in s]
    if sorted(flat) != sorted(set(files)):
        raise SystemExit("gut_shard_plan: partition lost or duplicated a file")
    print(jobs)


def _junit_files(paths):
    out = {}
    for path in paths:
        if not os.path.exists(path):
            continue
        root = ET.parse(path).getroot()
        for ts in root.iter("testsuite"):
            name = ts.get("name", "")
            if not name.endswith(".gd"):
                continue
            rel = name[6:] if name.startswith("res://") else name
            try:
                t = float(ts.get("time", "0"))
            except ValueError:
                t = 0.0
            out[rel] = out.get(rel, 0.0) + t
    return out


def cmd_timings(a):
    measured = _junit_files(a.junit)
    if not measured:
        raise SystemExit("gut_shard_plan: no per-script times found in the JUnit files")
    prev, default = load_timings(a.previous)
    merged = dict(prev)
    merged.update({k: round(v, 2) for k, v in measured.items()})
    data = {
        "_comment": "Per-file seconds for tools/run_tests_sharded.sh LPT scheduling. Written by run_tests_sharded.sh --write-timings from GUT JUnit output.",
        "_default": default,
        "files": dict(sorted(merged.items())),
    }
    tmp = a.out + ".tmp"
    json.dump(data, open(tmp, "w"), indent=1)
    os.replace(tmp, a.out)
    print(f"gut_shard_plan: wrote {len(measured)} measured file times ({len(merged)} total) to {a.out}")


def cmd_selftest(_a):
    fails = 0
    n = 0

    def check(cond, msg):
        nonlocal fails, n
        n += 1
        if cond:
            print(f"ok    {msg}")
        else:
            fails += 1
            print(f"FAIL  {msg}")

    files = [f"test/unit/test_{i:03d}.gd" for i in range(200)]
    timings = {files[0]: 400.0, files[1]: 150.0, files[2]: 120.0, files[3]: 90.0}
    shards, load, _ = plan(files, 8, timings, 0.6, [])
    flat = [f for s in shards for f in s]
    check(sorted(flat) == sorted(files), "every file lands in exactly one shard")
    check(len(shards) == 8, "8 shards produced")
    total = sum(timings.get(f, 0.6) for f in files)
    check(max(load) >= 400.0 and max(load) <= max(400.0, total / 8) + 0.6,
          f"LPT makespan {max(load):.1f}s is bounded by the largest file / even split")
    even = [f"test/unit/test_e{i}.gd" for i in range(80)]
    _, eload, _ = plan(even, 8, {}, 1.0, [])
    check(max(eload) - min(eload) < 1e-9, "equal files split evenly")
    check(len([s for s in shards if files[0] in s][0]) < len(files) / 8 + 1, "the 400 s file's shard carries fewer files")
    pinned = [files[10], files[11], files[12]]
    shards, load, ps = plan(files, 4, timings, 0.6, pinned)
    where = {f: i for i, s in enumerate(shards) for f in s}
    check(all(where[p] == 0 for p in pinned), "pinned files all share shard 0")
    flat = [f for s in shards for f in s]
    check(sorted(flat) == sorted(files), "pinning neither loses nor duplicates a file")
    s4, _, _ = plan(files, 1, timings, 0.6, pinned)
    check(sorted(s4[0]) == sorted(files), "jobs=1 puts everything on one shard, pinned included")
    s1, _, _ = plan(files, 6, timings, 0.6, pinned)
    s2, _, _ = plan(list(reversed(files)), 6, timings, 0.6, pinned)
    check(s1 == s2, "plan is deterministic regardless of input order")
    s3, _, _ = plan(files[:3], 3, {}, 0.6, [])
    check(all(len(s) == 1 for s in s3), "one file per shard when jobs == files")
    d = tempfile.mkdtemp()
    try:
        x = os.path.join(d, "j.xml")
        open(x, "w").write('<testsuites><testsuite name="res://test/unit/test_a.gd" time="3.5"/>'
                           '<testsuite name="InnerThing" time="9"/>'
                           '<testsuite name="res://test/unit/test_b.gd" time="0.25"/></testsuites>')
        got = _junit_files([x])
        check(got == {"test/unit/test_a.gd": 3.5, "test/unit/test_b.gd": 0.25}, "JUnit per-script times parsed, inner suites ignored")
    finally:
        shutil.rmtree(d)
    print(f"gut_shard_plan selftest: {n - fails}/{n} arms as expected")
    return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("plan")
    p.add_argument("--jobs", type=int, required=True)
    p.add_argument("--files", required=True)
    p.add_argument("--timings", default="")
    p.add_argument("--pinned", default="")
    p.add_argument("--out", required=True)
    t = sub.add_parser("timings")
    t.add_argument("--junit", action="append", required=True)
    t.add_argument("--out", required=True)
    t.add_argument("--previous", default="")
    sub.add_parser("selftest")
    a = ap.parse_args()
    if a.cmd == "plan":
        cmd_plan(a)
    elif a.cmd == "timings":
        cmd_timings(a)
    else:
        sys.exit(cmd_selftest(a))


if __name__ == "__main__":
    main()
