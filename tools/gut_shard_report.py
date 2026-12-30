#!/usr/bin/env python3
"""gut_shard_report.py — aggregate per-shard GUT logs from tools/run_tests_sharded.sh.

Prints one row per shard, then ONE aggregate Totals block in GUT's own format, placed LAST so
every parser that reads the final Totals block (tools/gate_verdict.sh, tools/gate_line.py,
tools/fold_gate/*.tmpl) reads the aggregate. Also writes the combined raw log to
<run-dir>/combined.log so FILES_REACHED-style greps still see every res://test/unit file.

Verdict rules (never silently drop a shard or a script):
  * a shard with no exit code, no Totals block, or exit 3/124/137 is LOST  -> exit 3 (124 if wedged)
  * a shard whose Scripts is below the scripts it was assigned (files + inner classes) -> exit 3
  * summed Scripts != expected -> exit 3
  * a selected file that appears in no shard log -> exit 3
  * any failing test or shard exit 1/4 -> exit 1
"""
import argparse, glob, os, re, sys

ANSI = re.compile(r"\x1b\[[0-9;]*m")


def read(path):
    try:
        return ANSI.sub("", open(path, errors="replace").read().replace("\0", ""))
    except FileNotFoundError:
        return ""


def last_totals(text):
    idx = text.rfind("---- Totals ----")
    if idx < 0:
        return None
    block = text[idx:]
    out = {}
    for key in ("Scripts", "Tests", "Passing", "Failing", "Risky/Pending", "Asserts"):
        m = re.findall(r"^\s*" + re.escape(key) + r"\s+(\d+)\s*$", block, re.M)
        if m:
            out[key] = int(m[-1])
    m = re.findall(r"^Time\s+([0-9.]+)s", block, re.M)
    if m:
        out["Time"] = float(m[-1])
    if "Tests" not in out:
        return None
    for key in ("Scripts", "Passing", "Failing", "Risky/Pending", "Asserts"):
        out.setdefault(key, 0)
    return out


def inner_count(path):
    try:
        return len(re.findall(r'^class Test[A-Za-z0-9_]* extends (GutTest|"res://addons/gut/test.gd")',
                              open(path, errors="replace").read(), re.M))
    except FileNotFoundError:
        return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--files", required=True)
    ap.add_argument("--expected", type=int, required=True)
    ap.add_argument("--wall", default="0")
    a = ap.parse_args()
    rd = a.run_dir
    selected = [l.strip() for l in open(a.files) if l.strip()]

    shards = sorted(glob.glob(os.path.join(rd, "shard_[0-9][0-9]")))
    rows = []
    combined = []
    lost = []
    wedged = []
    failed = []
    sums = {k: 0 for k in ("Scripts", "Tests", "Passing", "Failing", "Risky/Pending", "Asserts")}
    seen_files = set()
    for sd in shards:
        name = os.path.basename(sd)
        lst = os.path.join(rd, name + ".lst")
        assigned = [l.strip()[6:] for l in open(lst) if l.strip()] if os.path.exists(lst) else []
        assigned_scripts = len(assigned) + sum(inner_count(f) for f in assigned)
        text = read(os.path.join(sd, "out.log"))
        combined.append(f"===== {name} ({len(assigned)} files) =====\n" + text)
        ec_s = read(os.path.join(sd, "ec")).strip()
        ec = int(ec_s) if ec_s.isdigit() else None
        tot = last_totals(text)
        wall = None
        # GNU time adds a diagnostic line on nonzero exit. The samples are last.
        tt = read(os.path.join(sd, "time.txt")).split()[-2:]
        if tt:
            try:
                wall = float(tt[0])
            except ValueError:
                pass
        rss = int(tt[1]) if len(tt) > 1 and tt[1].isdigit() else None
        reached = set(re.findall(r"^res://(test/\S+?\.gd)\s*$", text, re.M))
        seen_files |= reached
        status = "ok"
        if ec is None:
            status = "LOST (no exit code)"; lost.append(name)
        elif tot is None:
            status = f"LOST (no Totals block, exit {ec})"; lost.append(name)
            if ec == 124:
                wedged.append(name)
        elif ec in (3, 137) or tot["Tests"] == 0:
            status = f"LOST (exit {ec}, tests {tot['Tests']})"; lost.append(name)
        elif tot["Scripts"] < assigned_scripts:
            status = f"SHORT (Scripts {tot['Scripts']} < assigned {assigned_scripts})"; lost.append(name)
        elif set(assigned) - reached:
            status = "LOST (missing assigned file)"; lost.append(name)
        elif ec == 124:
            status = "WEDGED"; wedged.append(name)
        elif tot["Failing"] > 0 or ec in (1, 4):
            status = f"FAILING (exit {ec})"; failed.append(name)
        elif ec != 0:
            status = f"exit {ec}"; failed.append(name)
        if tot:
            for k in sums:
                sums[k] += tot.get(k, 0)
        rows.append((name, len(assigned), assigned_scripts, ec, tot, wall, rss, status))

    with open(os.path.join(rd, "combined.log"), "w") as fh:
        fh.write("\n".join(combined))

    print()
    print("---- Shards ----")
    print(f"{'shard':<9}{'files':>6}{'scripts':>9}{'tests':>7}{'fail':>6}{'exit':>6}{'wall_s':>9}{'maxrss_MB':>11}  status")
    walls = []
    for name, nf, asg, ec, tot, wall, rss, status in rows:
        if wall is not None:
            walls.append(wall)
        t = tot or {}
        print(f"{name:<9}{nf:>6}{t.get('Scripts', 0):>9}{t.get('Tests', 0):>7}{t.get('Failing', 0):>6}"
              f"{('-' if ec is None else ec):>6}{('-' if wall is None else f'{wall:.1f}'):>9}"
              f"{('-' if rss is None else f'{rss / 1024:.0f}'):>11}  {status}")
    if walls:
        print(f"shard wall: min {min(walls):.1f}s  max {max(walls):.1f}s  avg {sum(walls) / len(walls):.1f}s")
    concurrent = read(os.path.join(rd, "peak_engines")).strip()
    if concurrent.isdigit():
        print(f"peak concurrent shard engines sampled: {concurrent}")
    peak = read(os.path.join(rd, "peak_rss_kb")).strip()
    if peak.isdigit():
        print(f"peak summed godot RSS in this worktree: {int(peak) / 1024 / 1024:.2f} GiB")

    missing = [f for f in selected if f not in seen_files]
    # inner classes print under their own heading, so only file paths are checked here.

    # failures, named
    fails = []
    for sd in shards:
        text = read(os.path.join(sd, "out.log"))
        cur = None
        for line in text.splitlines():
            m = re.match(r"^(res://test/\S+\.gd)\s*$", line)
            if m:
                cur = m.group(1)
            if "[Failed]" in line:
                fails.append((os.path.basename(sd), cur, line.strip()))
    if fails:
        print()
        print(f"---- {len(fails)} [Failed] line(s) ----")
        for s, cur, line in fails[:60]:
            print(f"  {s} {cur}: {line}")

    print()
    print("---- Totals ----")
    print(f"Scripts           {sums['Scripts']}")
    print(f"Tests             {sums['Tests']}")
    print(f"  Passing         {sums['Passing']}")
    if sums["Failing"]:
        print(f"  Failing         {sums['Failing']}")
    if sums["Risky/Pending"]:
        print(f"  Risky/Pending   {sums['Risky/Pending']}")
    print(f"Asserts           {sums['Asserts']}")
    print(f"Time              {float(a.wall):.3f}s")
    print()
    print(f"SHARDED: scripts {sums['Scripts']}/{a.expected} expected · files selected {len(selected)} · "
          f"files reached {len([f for f in selected if f in seen_files])} · shards {len(shards)} · wall {float(a.wall):.1f}s")

    rc = 0
    if lost or sums["Scripts"] != a.expected or missing or not shards:
        rc = 124 if wedged and not [l for l in lost if l not in wedged] else 3
        print(f"SHARDED: RED — incomplete run. lost/short shards: {', '.join(lost) or 'none'}; "
              f"Scripts {sums['Scripts']} vs expected {a.expected}; selected files never reached: {len(missing)}")
        for f in missing[:20]:
            print(f"    missing: {f}")
    elif wedged:
        rc = 124
        print(f"SHARDED: WEDGED — {', '.join(wedged)}")
    elif failed or sums["Failing"]:
        rc = 1
        print(f"SHARDED: RED — Failing {sums['Failing']} (shards: {', '.join(failed) or '-'})")
    else:
        print("SHARDED: GREEN")
    return rc


if __name__ == "__main__":
    sys.exit(main())
