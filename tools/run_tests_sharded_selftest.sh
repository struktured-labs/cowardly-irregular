#!/usr/bin/env bash
# run_tests_sharded_selftest.sh — arms for the sharded runner that need no Godot:
# the planner (LPT, pinning), and the aggregator's verdicts on fabricated shard logs
# (green, failing, crashed shard, short shard, missing file, wedged shard).
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"
fails=0; n=0
ok()  { n=$((n+1)); echo "ok    $1"; }
bad() { n=$((n+1)); fails=$((fails+1)); echo "FAIL  $1"; }

python3 tools/gut_shard_plan.py selftest || fails=$((fails+1))

T="$(mktemp -d "${TMPDIR:-/tmp}/sharded_selftest.XXXXXX")"
trap 'rm -rf "$T"' EXIT

mkshard() { # dir name files... ; writes lst
  local d="$1" name="$2"; shift 2
  mkdir -p "$d/$name"
  : > "$d/$name.lst"
  for f in "$@"; do echo "res://$f" >> "$d/$name.lst"; done
}
log_ok() { # file headings... then totals scripts tests passing
  local out="$1"; shift
  : > "$out"
  while [ "$#" -gt 3 ]; do echo "res://$1" >> "$out"; shift; done
  { echo "---- Totals ----"; echo "Scripts           $1"; echo "Tests             $2"; echo "  Passing         $3"; echo "Asserts           10"; echo "Time              1.0s"; } >> "$out"
}
report() { python3 tools/gut_shard_report.py --run-dir "$1" --files "$1/files.txt" --expected "$2" --wall 5 > "$1/report.txt" 2>&1; echo $?; }

# 1. green: two shards, three files
d="$T/green"; mkdir -p "$d"
printf 'test/unit/test_a.gd\ntest/unit/test_b.gd\ntest/unit/test_c.gd\n' > "$d/files.txt"
mkshard "$d" shard_00 test/unit/test_a.gd
mkshard "$d" shard_01 test/unit/test_b.gd test/unit/test_c.gd
log_ok "$d/shard_00/out.log" test/unit/test_a.gd 1 3 3
log_ok "$d/shard_01/out.log" test/unit/test_b.gd test/unit/test_c.gd 2 4 4
echo 0 > "$d/shard_00/ec"; echo 0 > "$d/shard_01/ec"
rc=$(report "$d" 3)
[ "$rc" = 0 ] && grep -q '^Scripts           3$' "$d/report.txt" && grep -q '^Tests             7$' "$d/report.txt" && ok "green shards aggregate to Scripts 3 / Tests 7, exit 0" || bad "green aggregate (rc=$rc): $(tail -3 "$d/report.txt" | tr '\n' ' ')"
last_scripts=$(grep -n '^---- Totals ----' "$d/report.txt" | tail -1 | cut -d: -f1)
[ -n "$last_scripts" ] && [ "$(grep -c '^---- Totals ----' "$d/report.txt")" = 1 ] && ok "exactly one Totals block, the aggregate" || bad "Totals block count"

# 2. failing test in one shard
d="$T/fail"; cp -r "$T/green" "$d"
sed -i 's/^  Passing         4$/  Passing         3\n  Failing         1/' "$d/shard_01/out.log"
echo "    [Failed]:  planted" >> "$d/shard_01/out.log"
echo 1 > "$d/shard_01/ec"
rc=$(report "$d" 3)
[ "$rc" = 1 ] && grep -q '^  Failing         1$' "$d/report.txt" && ok "a failing shard makes the aggregate exit 1" || bad "failing shard (rc=$rc)"

# 3. crashed shard: no exit code file, no totals
d="$T/crash"; cp -r "$T/green" "$d"
rm -f "$d/shard_01/ec"; echo "Segmentation fault" > "$d/shard_01/out.log"
rc=$(report "$d" 3)
[ "$rc" = 3 ] && grep -q 'LOST' "$d/report.txt" && ok "a crashed shard is LOST and the run exits 3" || bad "crashed shard (rc=$rc)"

# 4. shard exits 0 but ran fewer scripts than assigned
d="$T/short"; cp -r "$T/green" "$d"
log_ok "$d/shard_01/out.log" test/unit/test_b.gd 1 2 2
rc=$(report "$d" 3)
[ "$rc" = 3 ] && grep -q 'SHORT' "$d/report.txt" && ok "a shard that ran fewer scripts than assigned is SHORT, exit 3" || bad "short shard (rc=$rc)"

# 5. totals add up but a selected file was never reached
d="$T/missing"; cp -r "$T/green" "$d"
log_ok "$d/shard_01/out.log" test/unit/test_b.gd test/unit/test_b.gd 2 4 4
rc=$(report "$d" 3)
[ "$rc" = 3 ] && grep -q 'missing: test/unit/test_c.gd' "$d/report.txt" && ok "a selected file no shard reached is exit 3" || bad "missing file (rc=$rc)"

# 6. wedged shard
d="$T/wedge"; cp -r "$T/green" "$d"
echo 124 > "$d/shard_01/ec"; echo "wedged" > "$d/shard_01/out.log"
rc=$(report "$d" 3)
[ "$rc" = 124 ] && ok "a wedged shard exits 124" || bad "wedged shard (rc=$rc)"

# A late failure must win over a complete-looking Totals block.
for ec in 3 137; do
  d="$T/late-$ec"; cp -r "$T/green" "$d"
  echo "$ec" > "$d/shard_01/ec"
  rc=$(report "$d" 3)
  [ "$rc" = 3 ] && ok "late $ec is lost" || bad "late $ec (rc=$rc)"
done
d="$T/swapped"; cp -r "$T/green" "$d"
sed -i 's/test_a.gd/test_b.gd/' "$d/shard_00/out.log"
sed -i 's/test_b.gd/test_a.gd/' "$d/shard_01/out.log"
rc=$(report "$d" 3)
[ "$rc" = 3 ] && ok "wrong shard refused even at equal totals" || bad "swapped files (rc=$rc)"

# 7. runner argument checks
bash tools/run_tests_sharded.sh -j 0 > /dev/null 2>&1; [ $? = 2 ] && ok "-j 0 refused" || bad "-j 0 accepted"
bash tools/run_tests_sharded.sh -j x > /dev/null 2>&1; [ $? = 2 ] && ok "-j x refused" || bad "-j x accepted"
bash tools/run_tests_sharded.sh no_such_test_file_xyz > /dev/null 2>&1; [ $? = 2 ] && ok "unknown file refused" || bad "unknown file accepted"
bash tools/run_tests_sharded.sh --isolated > /dev/null 2>&1; [ $? = 2 ] && ok "--isolated refused" || bad "--isolated accepted"

bash tools/run_tests_sharded.sh -j 3 --plan-only >/dev/null 2>&1
[ $? = 2 ] && ok "third worker refused" || bad "third worker accepted"
if python3 -B - <<'PYCAP'
import sys
sys.path.insert(0, "tools")
from gut_shard_capacity import capacity, GIB
for host, free, engines, expected in [
    (20, 12, 0, 2), (19, 12, 0, 1), (14, 6, 0, 1), (13, 12, 0, 0),
    (32, 11, 0, 1), (32, 5, 0, 0), (32, 20, 1, 1), (32, 20, 2, 0),
]:
    if capacity(host * GIB, free * GIB, engines) != expected:
        sys.exit(1)
# Cold sibling after preflight: one engine seat remains but two full
# budgets must still fit. Falling one byte short must force deferral.
for host, free, expected in [(20*GIB, 12*GIB, 1), (20*GIB-1, 12*GIB, 0),
                              (20*GIB, 12*GIB-1, 0)]:
    if capacity(host, free, 1, sibling=True) != expected:
        sys.exit(1)
PYCAP
then ok "host, slice and engine limits admit two, one or zero"
else bad "capacity boundary"; fi

if python3 -B - "$T" <<'PYDEFER'
import os
from pathlib import Path
import sys
from unittest.mock import patch
sys.path.insert(0, "tools")
import gut_shard_capacity as guard

root = Path(sys.argv[1])
first, second = root / "shard_00", root / "shard_01"
first.mkdir()
second.mkdir()
(first / "engine.pid").write_text(str(os.getpid()))
os.environ["SHARD_LOCK"] = str(root / "launch.lock")
args = ["unused", "--headless", "--audio-driver", "Dummy"]
with patch.object(guard.subprocess, "run"), patch.object(guard.os, "execve") as execute, \
        patch.object(guard, "capacity_now", return_value=(0, {})) as probe:
    try:
        guard.launch(args, second)
    except SystemExit as exc:
        if str(exc) != "No capacity for another engine":
            raise
    probe.assert_called_once_with(second, True)
    execute.assert_not_called()
    if not (second / "deferred").exists() or (second / "engine.pid").exists():
        sys.exit(1)
    (first / "engine.pid").unlink()
    (second / "deferred").unlink()
    probe.return_value = (1, {})
    guard.launch(args, second)
    probe.assert_called_with(second, False)
    execute.assert_called_once_with("unused", args, {})
    if not (second / "engine.pid").exists() or (second / "deferred").exists():
        sys.exit(1)
PYDEFER
then ok "late memory loss defers only before exec and permits a later serial launch"
else bad "late capacity deferral"; fi

# 8. plan: pinned files on shard 0, partition complete
p="$T/plan"; ls test/unit/test_*.gd > "$T/all.txt"
python3 tools/gut_shard_plan.py plan --jobs 8 --files "$T/all.txt" --timings tools/gut_shard_timings.json --pinned tools/gut_shard_pinned.txt --out "$p" > /dev/null
cat "$p"/shard_*.lst | sed 's|^res://||' | sort > "$T/flat.txt"; sort "$T/all.txt" > "$T/all.sorted"
cmp -s "$T/flat.txt" "$T/all.sorted" && ok "plan covers every unit file exactly once" || bad "plan partition mismatch"
pin_ok=1
while read -r pf; do grep -qx "res://$pf" "$p/shard_00.lst" || pin_ok=0; done < <(grep -v '^#' tools/gut_shard_pinned.txt | grep .)
[ "$pin_ok" = 1 ] && ok "every pinned file is on shard 0" || bad "a pinned file is not on shard 0"

echo "run_tests_sharded selftest: $((n-fails))/$n arms as expected"
[ "$fails" = 0 ]
