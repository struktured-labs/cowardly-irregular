#!/usr/bin/env bash
# chain_when_quiet.sh NNN — wait (bounded) for a quiet box, then run tmp/chainNNN.sh, DETACHED from the caller.
#
# Why: .880's chain was armed as a background job of cowir-main's session that waited on load; the session
# ended (and the box rebooted) before load fell, so the chain never ran and nothing said so (2026-12-11).
# This re-execs itself under setsid+nohup, so the wait and the chain outlive the session that armed them.
# A reboot still kills it: the log is written at once ("waiting since …"), so a missing CHAINNNN EC line says it died.
#
#   tools/fold_gate/chain_when_quiet.sh 880                  # 5-min load < 25, wait at most 4 h
#   CWQ_MAX_LOAD=20 CWQ_MAX_WAIT=7200 tools/fold_gate/chain_when_quiet.sh 880
#   tools/fold_gate/chain_when_quiet.sh --selftest
#
# Writes tmp/chainNNN.out ("waiting since …" at once, then "start load=… waited=…s", last line "CHAINNNN EC=<n>") and
# tmp/chainNNN.cwq.pid. Exit (attached part): 0 launched · 2 bad use or no tmp/chainNNN.sh.
# Exit (detached part, in the log): the chain's own EC, or 3 if the box never got quiet (chain NOT run).
set -uo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
TMPD="${CWQ_TMP:-$REPO/tmp}"
LOADAVG="${CWQ_LOADAVG:-/proc/loadavg}"
MAX_LOAD="${CWQ_MAX_LOAD:-25}"
MAX_WAIT="${CWQ_MAX_WAIT:-14400}"
STEP="${CWQ_STEP:-30}"

selftest() ( # a subshell, so the EXIT trap cleans up and no RETURN trap fires on nested helpers
  local T fails=0 out
  T="$(mktemp -d "$REPO/tmp/cwq_selftest.XXXXXX")"; trap 'sleep 3; rm -rf "$T"' EXIT
  printf '#!/usr/bin/env bash\necho ran >> "%s/ran"; sleep 2; exit 7\n' "$T" > "$T/chain991.sh"
  echo "3.00 4.00 5.00 1/1 1" > "$T/quiet"; echo "90.00 90.00 90.00 1/1 1" > "$T/loud"
  wait_for() { local n=0; while [ ! -f "$1" ] || ! grep -q "$2" "$1"; do sleep 0.2; n=$((n+1)); [ $n -gt 100 ] && return 1; done; return 0; }
  # Arm 1: quiet box -> the chain runs, its EC lands in the log, and the attached part returned before it finished.
  local t0=$SECONDS
  CWQ_TMP="$T" CWQ_LOADAVG="$T/quiet" CWQ_STEP=0.2 "$0" 991 >/dev/null 2>&1; local ec=$? dt=$((SECONDS - t0))
  if [ $ec = 0 ] && [ $dt -lt 2 ]; then echo "ok   quiet: launches and returns before the chain ends"; else echo "FAIL quiet: launch ec=$ec after ${dt}s (want 0, <2s)"; fails=1; fi
  if wait_for "$T/chain991.out" "CHAIN991 EC=7" && [ "$(cat "$T/ran" 2>/dev/null)" = ran ]; then echo "ok   quiet: the chain ran once and its EC=7 is logged"; else echo "FAIL quiet: no 'CHAIN991 EC=7' in the log"; fails=1; fi
  # Arm 2: the detached part is in its own session, so the arming shell's session ending cannot take it down.
  rm -f "$T/ran" "$T/chain991.out" "$T/chain991.cwq.pid"
  CWQ_TMP="$T" CWQ_LOADAVG="$T/quiet" CWQ_STEP=0.2 "$0" 991 >/dev/null 2>&1
  local pid; wait_for "$T/chain991.cwq.pid" "[0-9]"; pid="$(cat "$T/chain991.cwq.pid" 2>/dev/null)"
  if [ -n "$pid" ] && [ "$(ps -o sid= -p "$pid" | tr -d ' ')" = "$pid" ] && [ "$(ps -o sid= -p "$pid" | tr -d ' ')" != "$(ps -o sid= -p $$ | tr -d ' ')" ]; then
    echo "ok   detached: the runner leads its own session"; else echo "FAIL detached: runner pid '$pid' is not a session leader apart from ours"; fails=1; fi
  wait_for "$T/chain991.out" "CHAIN991 EC="
  # Arm 3: a box that never gets quiet -> exit 3 in the log and the chain is NOT run.
  rm -f "$T/ran" "$T/chain991.out" "$T/chain991.cwq.pid"
  CWQ_TMP="$T" CWQ_LOADAVG="$T/loud" CWQ_STEP=0.2 CWQ_MAX_WAIT=1 "$0" 991 >/dev/null 2>&1
  if wait_for "$T/chain991.out" "CHAIN991 EC=3" && [ ! -f "$T/ran" ] && grep -q "never quiet" "$T/chain991.out"; then echo "ok   loud: gives up with EC=3 and never runs the chain"; else echo "FAIL loud: wanted EC=3, never quiet, chain not run"; fails=1; fi
  # Arm 5: a waiter that dies mid-wait still leaves a log saying it was waiting (.880's silent case).
  rm -f "$T/chain991.out" "$T/chain991.cwq.pid"
  CWQ_TMP="$T" CWQ_LOADAVG="$T/loud" CWQ_STEP=0.2 "$0" 991 >/dev/null 2>&1
  wait_for "$T/chain991.cwq.pid" "[0-9]"; local w; w="$(cat "$T/chain991.cwq.pid")"
  if wait_for "$T/chain991.out" "waiting since"; then echo "ok   mid-wait: the log says it is waiting before the box is quiet"; else echo "FAIL mid-wait: no 'waiting since' line while waiting"; fails=1; fi
  # Arm 6: arming the same NNN while that waiter lives is refused, attached, exit 2.
  out="$(CWQ_TMP="$T" CWQ_LOADAVG="$T/loud" "$0" 991 2>&1)"; ec=$?
  if [ $ec = 2 ] && printf '%s' "$out" | grep -q "already armed (pid $w)"; then echo "ok   second arming: refused while pid $w waits"; else echo "FAIL second arming: ec=$ec ($out)"; fails=1; fi
  kill "$w" 2>/dev/null
  # Arm 7: a pid file naming a live process that is NOT a waiter (a recycled pid after a reboot) does not block arming.
  rm -f "$T/chain991.out"; sleep 30 & local stranger=$!; echo "$stranger" > "$T/chain991.cwq.pid"
  CWQ_TMP="$T" CWQ_LOADAVG="$T/quiet" CWQ_STEP=0.2 "$0" 991 >/dev/null 2>&1; ec=$?
  if [ $ec = 0 ] && wait_for "$T/chain991.out" "CHAIN991 EC=7"; then echo "ok   recycled pid: a live non-waiter pid does not block arming"; else echo "FAIL recycled pid: arming ec=$ec with an unrelated pid $stranger in the file"; fails=1; fi
  kill "$stranger" 2>/dev/null
  # Arm 4: no chain script -> refused at once, attached, exit 2.
  out="$(CWQ_TMP="$T" "$0" 992 2>&1)"; ec=$?
  if [ $ec = 2 ] && printf '%s' "$out" | grep -q "no .*chain992.sh"; then echo "ok   missing chain: refused with exit 2"; else echo "FAIL missing chain: ec=$ec"; fails=1; fi
  [ $fails = 0 ] && echo "chain_when_quiet selftest: 8/8 arms as expected"
  exit $fails
)

[ "${1:-}" = "--selftest" ] && { selftest; exit $?; }
NNN="${1:-}"
[[ "$NNN" =~ ^[0-9]+$ ]] || { echo "usage: $0 NNN | --selftest" >&2; exit 2; }
CHAIN="$TMPD/chain$NNN.sh"; OUT="$TMPD/chain$NNN.out"
[ -f "$CHAIN" ] || { echo "chain_when_quiet: no $CHAIN (run fold.sh $NNN first)" >&2; exit 2; }

if [ -z "${CWQ_DETACHED:-}" ]; then
  old="$(cat "$TMPD/chain$NNN.cwq.pid" 2>/dev/null)"
  # A recycled pid (after a reboot) is not a waiter: only a live chain_when_quiet for this NNN counts.
  if [ -n "$old" ] && tr "\0" " " < "/proc/$old/cmdline" 2>/dev/null | grep -q "chain_when_quiet.sh $NNN"; then
    echo "chain_when_quiet: $NNN is already armed (pid $old); refusing a second" >&2; exit 2
  fi
  CWQ_DETACHED=1 setsid nohup "$0" "$NNN" </dev/null >/dev/null 2>&1 &
  echo "chain_when_quiet: launched for $NNN (load<$MAX_LOAD, wait<=${MAX_WAIT}s); log $OUT"
  exit 0
fi

echo $$ > "$TMPD/chain$NNN.cwq.pid"
echo "waiting since $(date -u +%FT%TZ) for 5-min load < $MAX_LOAD (now $(cut -d' ' -f1-3 "$LOADAVG")); no EC line below = this waiter died" > "$OUT"
start=$SECONDS
while :; do
  l="$(cut -d' ' -f2 "$LOADAVG")"
  [[ "$l" =~ ^[0-9.]+$ ]] && awk -v l="$l" -v m="$MAX_LOAD" 'BEGIN{exit !(l<m)}' && break  # an unreadable load is never quiet
  if [ $((SECONDS - start)) -ge "$MAX_WAIT" ]; then
    { echo "start: never quiet (5-min load $l >= $MAX_LOAD for ${MAX_WAIT}s); chain NOT run"; echo "CHAIN$NNN EC=3"; } > "$OUT"
    exit 3
  fi
  sleep "$STEP"
done
echo "start load=$(cat "$LOADAVG") waited=$((SECONDS - start))s (chain_when_quiet, sid=$$)" > "$OUT"
bash "$CHAIN" >> "$OUT" 2>&1; ec=$?
echo "CHAIN$NNN EC=$ec" >> "$OUT"
exit $ec
