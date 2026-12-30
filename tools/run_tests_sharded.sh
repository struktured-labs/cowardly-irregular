#!/usr/bin/env bash
# run_tests_sharded.sh — run the GUT unit suite as up to two parallel headless Godot shards.
#
# tools/run_tests.sh is unchanged and stays the canonical single-process runner: every shard is
# one ordinary tools/run_tests.sh <files...>, so the sandbox, the pad jail, the player-data net,
# the wedge bounds and the vacuity checks all still apply per shard.
#
# Usage (run in a free slot, after checking Claude release order):
#   tools/box_hold.sh codex-sq-gate -- tools/run_tests_sharded.sh
#   tools/box_hold.sh codex-sq-gate -- tools/run_tests_sharded.sh -j 1 test_a test_b
#   tools/run_tests_sharded.sh --plan-only -j 2
#   tools/run_tests_sharded.sh --selftest
#
# SHARD_JOBS or -j selects 1 or 2 shards. One remaining engine seat or less than
# 20 GiB available forces sequential execution. Below 14 GiB even one is refused.
# Each shard requires devjob, 6 GiB max, no swap. SHARD_KEEP=1 retains logs on
# success. --write-timings refreshes estimates from successful JUnit reports.
#
# Exit codes follow run_tests.sh: 0 pass · 1 test failures · 2 bad invocation · 3 nothing ran /
# a shard was lost or ran fewer scripts than it was assigned · 124 a shard wedged.
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$PWD"

JOBS="${SHARD_JOBS:-2}"
PLAN_ONLY=0
WRITE_TIMINGS=0
SELFTEST=0
INPUTS=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    -j|--jobs) [ "$#" -ge 2 ] || { echo "run_tests_sharded.sh: $1 needs a number" >&2; exit 2; }; JOBS="$2"; shift 2 ;;
    --jobs=*) JOBS="${1#--jobs=}"; shift ;;
    -j*) JOBS="${1#-j}"; shift ;;
    --plan-only) PLAN_ONLY=1; shift ;;
    --write-timings) WRITE_TIMINGS=1; shift ;;
    --selftest) SELFTEST=1; shift ;;
    --isolated) echo "run_tests_sharded.sh: test/isolated is quarantined by design; run tools/run_tests.sh --isolated" >&2; exit 2 ;;
    -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
    --*) echo "run_tests_sharded.sh: unknown option: $1" >&2; exit 2 ;;
    *) INPUTS+=("$1"); shift ;;
  esac
done
case "$JOBS" in 1|2) ;; *) echo "run_tests_sharded.sh: -j must be 1 or 2, got '$JOBS'" >&2; exit 2 ;; esac

if [ "$SELFTEST" -eq 1 ]; then
  exec bash tools/run_tests_sharded_selftest.sh
fi

TIMINGS="${SHARD_TIMINGS:-tools/gut_shard_timings.json}"
PINNED="tools/gut_shard_pinned.txt"

# ---- discover the files -------------------------------------------------------------------
mkdir -p tmp
RUN_DIR="$(mktemp -d "$ROOT/tmp/sharded.XXXXXX")" || exit 3
FILES="$RUN_DIR/files.txt"
: > "$FILES"
if [ "${#INPUTS[@]}" -eq 0 ]; then INPUTS=("test/unit"); fi
for n in "${INPUTS[@]}"; do
  rel="${n#res://}"
  if [[ "$rel" == test/isolated* || "$rel" == *..* ]]; then
    rm -rf "$RUN_DIR"; exit 2
  elif [ -d "$rel" ] && [[ "$rel" == test/unit || "$rel" == test/unit/* ]]; then
    find "$rel" -name 'test_*.gd' -type f >> "$FILES" || exit 3
  elif [ -f "$rel" ] && [[ "$rel" == test/unit/test_*.gd ]]; then
    echo "$rel" >> "$FILES"
  else
    base="$(basename "$rel")"; base="${base#test_}"; base="${base%.gd}"
    if [ -f "test/unit/test_${base}.gd" ]; then
      echo "test/unit/test_${base}.gd" >> "$FILES"
    else
      echo "run_tests_sharded.sh: no such test file or directory: $n" >&2
      rm -rf "$RUN_DIR"; exit 2
    fi
  fi
done
sort -u -o "$FILES" "$FILES"
NFILES="$(wc -l < "$FILES" | tr -dc '0-9')"
if [ "$NFILES" -eq 0 ]; then echo "run_tests_sharded.sh: no test files selected" >&2; rm -rf "$RUN_DIR"; exit 2; fi

# Expected Scripts = files + inner Test classes, the same count tools/authored_scripts.sh makes.
EXPECTED=$(python3 - "$FILES" <<'PYCOUNT'
import re, sys
inner = re.compile(r'^class Test[A-Za-z0-9_]* extends (GutTest|"res://addons/gut/test.gd")', re.M)
print(sum(1 + len(inner.findall(open(f.rstrip()).read())) for f in open(sys.argv[1])))
PYCOUNT
) || exit 3

JOBS_EFF="$(python3 tools/gut_shard_plan.py plan --jobs "$JOBS" --files "$FILES" --timings "$TIMINGS" --pinned "$PINNED" --out "$RUN_DIR")" || { rm -rf "$RUN_DIR"; exit 2; }
cat "$RUN_DIR/plan.txt"
[ "$PLAN_ONLY" -eq 1 ] && { rm -rf "$RUN_DIR"; exit 0; }

# Refuse direct launches and foreign holds. box_busy verifies ancestry too.
marker=$(tools/box_busy.sh --slot-marker) || exit 3
if ! grep -qx 'lane=codex-sq-gate' "$marker" || ! tools/box_busy.sh; then
  echo "Run inside tools/box_hold.sh codex-sq-gate --" >&2
  rm -rf "$RUN_DIR"; exit 3
fi
export SHARD_LOCK="$RUN_DIR/launch.lock"

# ---- godot shim: adds GUT's JUnit export (per-script timing) without touching run_tests.sh ----
REAL_GODOT="$(command -v godot || true)"
[ -n "$REAL_GODOT" ] || { echo "run_tests_sharded.sh: godot not on PATH" >&2; rm -rf "$RUN_DIR"; exit 2; }
mkdir -p "$RUN_DIR/shim"
cat > "$RUN_DIR/shim/godot" <<EOF
#!/usr/bin/env bash
if [ -n "\${SHARD_JUNIT:-}" ] && printf '%s\n' "\$@" | grep -qx 'addons/gut/gut_cmdln.gd'; then
  exec python3 "$ROOT/tools/gut_shard_capacity.py" "$REAL_GODOT" "\$@" "-gjunit_xml_file=\$SHARD_JUNIT"
fi
exec python3 "$ROOT/tools/gut_shard_capacity.py" "$REAL_GODOT" "\$@"
EOF
chmod +x "$RUN_DIR/shim/godot"

# devjob supplies nice 19 and the capped slice. Tighten swap only in this
# transient scope, before any test starts. Never fall back to an uncapped run.
cat > "$RUN_DIR/worker" <<'WORKER'
set -eu
scope=$(cut -d: -f3 /proc/self/cgroup)
[[ "$scope" == */devjobs.slice/*.scope ]]
systemctl --user set-property --runtime "${scope##*/}" MemorySwapMax=0
[[ $(cat "/sys/fs/cgroup$scope/memory.swap.max") == 0 ]]
[[ $(cat "/sys/fs/cgroup$scope/memory.max") == 6442450944 ]]
exec /usr/bin/time -f "%e %M" -o "$SHARD_DIR/time.txt" bash tools/run_tests.sh "$@"
WORKER

echo "run_tests_sharded.sh: HEAD $(git rev-parse --short=9 HEAD) tree $(git rev-parse 'HEAD^{tree}') ($(git rev-parse --abbrev-ref HEAD)) dirty=$(git status --porcelain | wc -l | tr -dc '0-9') at $(date -Is)"
echo "run_tests_sharded.sh: $NFILES files ($EXPECTED scripts expected) across $JOBS_EFF shard(s); per-shard MemoryMax=6G; run dir ${RUN_DIR#$ROOT/}"

T0=$(date +%s.%N)
# ---- memory sampler: summed RSS of the godot processes whose cwd is this worktree -----------
(
  peak=0
  while [ ! -f "$RUN_DIR/done" ] && kill -0 "$$" 2>/dev/null; do
    tot=0
    for p in $(ps -eo pid=,comm= | awk '$2 == "godot" {print $1}'); do
      [ "$(readlink /proc/$p/cwd 2>/dev/null)" = "$ROOT" ] || continue
      r=$(awk '/VmRSS/{print $2}' /proc/$p/status 2>/dev/null || echo 0)
      tot=$(( tot + ${r:-0} ))
    done
    [ "$tot" -gt "$peak" ] && peak=$tot
    echo "$peak" > "$RUN_DIR/peak_rss_kb"
    sleep 0.5
  done
) &
SAMPLER=$!

declare -a PIDS=()
for lst in "$RUN_DIR"/shard_*.lst; do
  i="$(basename "$lst" .lst)"; i="${i#shard_}"
  mapfile -t sel < "$lst"
  [ "${#sel[@]}" -gt 0 ] || continue
  sd="$RUN_DIR/shard_$i"; mkdir -p "$sd/xdg" || exit 3
  capacity=$(python3 tools/gut_shard_capacity.py) || capacity=0
  if (( ${#PIDS[@]} && capacity < 2 )); then
    echo "Limited capacity, waiting for the previous shard"
    wait "${PIDS[0]}"
    PIDS=()
    capacity=$(python3 tools/gut_shard_capacity.py) || capacity=0
  fi
  if (( capacity < 1 )); then
    echo "No capacity for $i" >&2
    break
  fi
  (
    export SHARD_DIR="$sd"
    export XDG_DATA_HOME="$sd/xdg"
    export SHARD_JUNIT="$sd/junit.xml"
    export PATH="$RUN_DIR/shim:$PATH"
    DEVJOB_MEM=6G "$HOME/.local/bin/devjob" bash "$RUN_DIR/worker" "${sel[@]}" > "$sd/out.log" 2>&1
    echo "$?" > "$sd/ec"
  ) &
  PIDS+=("$!")
done

for p in "${PIDS[@]}"; do wait "$p"; done
touch "$RUN_DIR/done"
kill "$SAMPLER" 2>/dev/null || true
T1=$(date +%s.%N)
WALL=$(python3 -c "print(f'{$T1 - $T0:.1f}')")

python3 tools/gut_shard_report.py --run-dir "$RUN_DIR" --files "$FILES" --expected "$EXPECTED" --wall "$WALL"
RC=$?

if [ "$RC" -eq 0 ] && [ "$WRITE_TIMINGS" -eq 1 ]; then
  J=()
  for x in "$RUN_DIR"/shard_*/junit.xml; do [ -f "$x" ] && J+=(--junit "$x"); done
  if [ "${#J[@]}" -gt 0 ]; then
    python3 tools/gut_shard_plan.py timings "${J[@]}" --previous "$TIMINGS" --out "$TIMINGS"
  else
    echo "run_tests_sharded.sh: no JUnit files written; timings not updated" >&2
  fi
fi

if [ "$RC" -eq 0 ] && [ "${SHARD_KEEP:-0}" != 1 ]; then
  rm -rf "$RUN_DIR"
else
  echo "run_tests_sharded.sh: shard logs kept in ${RUN_DIR#$ROOT/}" >&2
fi
exit "$RC"
