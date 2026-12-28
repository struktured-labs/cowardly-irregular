#!/usr/bin/env bash
# run_tests_sharded.sh — run the GUT unit suite as N parallel headless Godot shards.
#
# tools/run_tests.sh is unchanged and stays the canonical single-process runner: every shard is
# one ordinary tools/run_tests.sh <files...>, so the sandbox, the pad jail, the player-data net,
# the wedge bounds and the vacuity checks all still apply per shard.
#
# Usage:
#   tools/run_tests_sharded.sh                     # all of test/unit, -j 4
#   tools/run_tests_sharded.sh -j 12               # all of test/unit, 12 shards
#   tools/run_tests_sharded.sh -j 4 res://test/unit/test_a.gd test_b   # explicit files
#   tools/run_tests_sharded.sh -j 4 test/unit      # a directory (pre_ready_guards can pass its list)
#   tools/run_tests_sharded.sh --plan-only -j 8    # print the partition, run nothing
#   tools/run_tests_sharded.sh --write-timings     # refresh tools/gut_shard_timings.json from this run
#   tools/run_tests_sharded.sh --selftest
#
# Environment:
#   SHARD_JOBS=N               same as -j N
#   SHARD_MEMORY_MAX=6G        per-shard MemoryMax (systemd-run --user --scope); "none" disables
#   SHARD_MEMORY_SWAP_MAX=0    per-shard MemorySwapMax; 0 keeps a shard from pushing the box into swap
#   SHARD_NICE=19              nice level for each shard
#   SHARD_KEEP=1               keep the run directory (shard logs, sandboxes) after a pass
#
# Exit codes follow run_tests.sh: 0 pass · 1 test failures · 2 bad invocation · 3 nothing ran /
# a shard was lost or ran fewer scripts than it was assigned · 124 a shard wedged.
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$PWD"

JOBS="${SHARD_JOBS:-4}"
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
case "$JOBS" in ''|*[!0-9]*|0) echo "run_tests_sharded.sh: -j must be a positive integer, got '$JOBS'" >&2; exit 2 ;; esac

if [ "$SELFTEST" -eq 1 ]; then
  exec bash tools/run_tests_sharded_selftest.sh
fi

TIMINGS="${SHARD_TIMINGS:-tools/gut_shard_timings.json}"
PINNED="tools/gut_shard_pinned.txt"

# ---- discover the files -------------------------------------------------------------------
mkdir -p tmp
RUN_DIR="$(mktemp -d "$ROOT/tmp/sharded.XXXXXX")"
FILES="$RUN_DIR/files.txt"
: > "$FILES"
if [ "${#INPUTS[@]}" -eq 0 ]; then INPUTS=("test/unit"); fi
for n in "${INPUTS[@]}"; do
  rel="${n#res://}"
  if [ -d "$rel" ]; then
    find "$rel" -name 'test_*.gd' -type f >> "$FILES"
  elif [ -f "$rel" ]; then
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
INNER=0
while IFS= read -r f; do
  c="$(grep -cE '^class Test[A-Za-z0-9_]* extends (GutTest|"res://addons/gut/test.gd")' "$f" 2>/dev/null || true)"
  INNER=$(( INNER + ${c:-0} ))
done < "$FILES"
EXPECTED=$(( NFILES + INNER ))

JOBS_EFF="$(python3 tools/gut_shard_plan.py plan --jobs "$JOBS" --files "$FILES" --timings "$TIMINGS" --pinned "$PINNED" --out "$RUN_DIR")" || { rm -rf "$RUN_DIR"; exit 2; }
cat "$RUN_DIR/plan.txt"
[ "$PLAN_ONLY" -eq 1 ] && { rm -rf "$RUN_DIR"; exit 0; }

# ---- godot shim: adds GUT's JUnit export (per-script timing) without touching run_tests.sh ----
REAL_GODOT="$(command -v godot || true)"
[ -n "$REAL_GODOT" ] || { echo "run_tests_sharded.sh: godot not on PATH" >&2; rm -rf "$RUN_DIR"; exit 2; }
mkdir -p "$RUN_DIR/shim"
cat > "$RUN_DIR/shim/godot" <<EOF
#!/usr/bin/env bash
if [ -n "\${SHARD_JUNIT:-}" ] && printf '%s\n' "\$@" | grep -qx 'addons/gut/gut_cmdln.gd'; then
  exec "$REAL_GODOT" "\$@" "-gjunit_xml_file=\$SHARD_JUNIT"
fi
exec "$REAL_GODOT" "\$@"
EOF
chmod +x "$RUN_DIR/shim/godot"

MEM=()
if [ "${SHARD_MEMORY_MAX:-6G}" != "none" ] && systemd-run --user --scope -q true 2>/dev/null; then
  MEM=(systemd-run --user --scope -q -p "MemoryMax=${SHARD_MEMORY_MAX:-6G}" -p "MemorySwapMax=${SHARD_MEMORY_SWAP_MAX:-0}")
fi
NICE=(nice -n "${SHARD_NICE:-19}")

echo "run_tests_sharded.sh: HEAD $(git rev-parse --short=9 HEAD) tree $(git rev-parse 'HEAD^{tree}') ($(git rev-parse --abbrev-ref HEAD)) dirty=$(git status --porcelain | wc -l | tr -dc '0-9') at $(date -Is)"
echo "run_tests_sharded.sh: $NFILES files ($EXPECTED scripts expected) across $JOBS_EFF shard(s); per-shard MemoryMax=${SHARD_MEMORY_MAX:-6G}${MEM:+ (enforced)}; run dir ${RUN_DIR#$ROOT/}"

T0=$(date +%s.%N)
declare -a PIDS=()
for lst in "$RUN_DIR"/shard_*.lst; do
  i="$(basename "$lst" .lst)"; i="${i#shard_}"
  sd="$RUN_DIR/shard_$i"; mkdir -p "$sd/xdg"
  mapfile -t sel < "$lst"
  [ "${#sel[@]}" -gt 0 ] || continue
  (
    export XDG_DATA_HOME="$sd/xdg"
    export SHARD_JUNIT="$sd/junit.xml"
    export PATH="$RUN_DIR/shim:$PATH"
    s=$(date +%s.%N)
    "${MEM[@]}" "${NICE[@]}" /usr/bin/time -f "%e %M" -o "$sd/time.txt" \
      bash tools/run_tests.sh "${sel[@]}" > "$sd/out.log" 2>&1
    echo "$?" > "$sd/ec"
    e=$(date +%s.%N)
    echo "$s $e" > "$sd/wall.txt"
  ) &
  PIDS+=("$!")
done

# ---- memory sampler: summed RSS of the godot processes whose cwd is this worktree -----------
(
  peak=0
  while [ ! -f "$RUN_DIR/done" ]; do
    tot=0
    for p in $(ps -eo pid=,comm= | awk '$2 == "godot" {print $1}'); do
      [ "$(readlink /proc/$p/cwd 2>/dev/null)" = "$ROOT" ] || continue
      r=$(awk '/VmRSS/{print $2}' /proc/$p/status 2>/dev/null || echo 0)
      tot=$(( tot + ${r:-0} ))
    done
    [ "$tot" -gt "$peak" ] && peak=$tot
    echo "$peak" > "$RUN_DIR/peak_rss_kb"
    sleep 2
  done
) &
SAMPLER=$!

for p in "${PIDS[@]}"; do wait "$p"; done
touch "$RUN_DIR/done"
kill "$SAMPLER" 2>/dev/null || true
T1=$(date +%s.%N)
WALL=$(python3 -c "print(f'{$T1 - $T0:.1f}')")

python3 tools/gut_shard_report.py --run-dir "$RUN_DIR" --files "$FILES" --expected "$EXPECTED" --wall "$WALL"
RC=$?

if [ "$WRITE_TIMINGS" -eq 1 ]; then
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
