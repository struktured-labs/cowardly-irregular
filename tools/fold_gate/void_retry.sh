#!/usr/bin/env bash
# void_retry.sh — a selftest corpus that failed ONLY on VOID arms gets each of those tools re-asked once.
#
#   tools/fold_gate/void_retry.sh <run_publish_selftests log>    exit 0 = every failure was VOID-only and re-ran clean
#   tools/fold_gate/void_retry.sh --selftest
#
# WHY. A VOID is "this arm could not be measured here" (reap_probe.sh), not a pass, and the runner rightly
# counts it as a FAIL. But origin answers SHORT in bursts (tools/origin_tags.sh), so reap_probe's blind arm
# VOIDs and the whole fold chain refuses to start its gate: .863 and .865 both, 2026-12-02/03, each re-run
# 18/18 seconds later. This re-MEASURES rather than excuses: the tool runs again, and only a clean re-run counts.
# Any non-VOID failure in the log, or a re-run that fails again, exits 1 and the pre-gate stays red.
# A block is VOID-only when its summary reads "N failed (N of them VOID" with the same N.
set -u

void_only_tools() {  # <log>: prints "name kind" per failing tool; exit 1 if any failure is not VOID-only
  awk '
    function close_block() {
      if (name == "") return
      if (!voidonly) bad = 1; else print name, kind
      name = ""
    }
    /^FAIL  / { close_block(); name = $2; kind = $(NF); sub(/\)$/, "", kind); voidonly = 0; next }
    /^(ok|FAIL|SKIP) / || /^run_publish_selftests:/ { close_block(); next }
    name != "" && match($0, /([0-9]+) failed \(([0-9]+) of them VOID/, m) { voidonly = (m[1] == m[2] && m[1] > 0) }
    END { close_block(); exit bad }
  ' "$1"
}

rerun() {  # <name> <kind>
  case "$2" in
    exec)    "${VOID_RETRY_TOOLS:-tools}/$1" --selftest ;;
    py-flag) python3 "${VOID_RETRY_TOOLS:-tools}/$1" --selftest ;;
    *)       echo "void_retry: unknown kind '$2' for $1" >&2; return 1 ;;
  esac
}

main() {
  local log="$1" list rc=0 n k
  [ -r "$log" ] || { echo "void_retry: no log $log" >&2; return 1; }
  list="$(void_only_tools "$log")" || { echo "void_retry: a failure in $log is not VOID-only; nothing re-run"; return 1; }
  [ -n "$list" ] || { echo "void_retry: no FAIL block in $log"; return 1; }
  while read -r n k; do
    if rerun "$n" "$k" > /dev/null 2>&1; then echo "void_retry: $n VOIDed, re-run clean"
    else echo "void_retry: $n failed again on re-run"; rc=1; fi
  done <<< "$list"
  return "$rc"
}

selftest() {
  local T fails=0 out
  mkdir -p tmp; T="$(mktemp -d tmp/void_retry.XXXXXX)" || exit 1
  printf '#!/bin/sh\nexit 0\n' > "$T/good.sh"; printf '#!/bin/sh\nexit 1\n' > "$T/bad.sh"; chmod +x "$T/good.sh" "$T/bad.sh"
  printf 'ok    a.sh (exec)\nFAIL  good.sh (exit 1, exec)\n        ok x\n      selftest: 13 passed, 1 failed (1 of them VOID: origin unreachable)\nok    b.sh (exec)\nrun_publish_selftests: 3 tool(s) run, 1 failed\n' > "$T/voidonly.log"
  printf 'FAIL  good.sh (exit 1, exec)\n      selftest: 12 passed, 2 failed (1 of them VOID: origin unreachable)\nrun_publish_selftests: 1 tool(s) run, 1 failed\n' > "$T/mixed.log"
  printf 'FAIL  good.sh (exit 1, exec)\n      selftest: 13 passed, 1 failed\nrun_publish_selftests: 1 tool(s) run, 1 failed\n' > "$T/plain.log"
  printf 'FAIL  bad.sh (exit 1, exec)\n      selftest: 13 passed, 1 failed (1 of them VOID: x)\nrun_publish_selftests: 1 tool(s) run, 1 failed\n' > "$T/voidagain.log"
  printf 'FAIL  good.sh (exit 1, exec)\n      selftest: 13 passed, 1 failed (1 of them VOID: x)\nFAIL  good.sh (exit 2, exec)\n      boom\nrun_publish_selftests: 2 tool(s) run, 2 failed\n' > "$T/twoblocks.log"
  printf 'run_publish_selftests: 3 tool(s) run, 0 failed\n' > "$T/clean.log"
  arm() {  # <label> <log> <want ec>
    out="$(VOID_RETRY_TOOLS="$T" main "$T/$2" 2>&1)"; local ec=$?
    if [ "$ec" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1 (wanted $3, got $ec): $out"; fails=1; fi
  }
  arm "a VOID-only failure that re-runs clean passes"               voidonly.log  0
  arm "a block with a VOID AND a real failure is not re-run"        mixed.log     1
  arm "a plain failure (no VOID) is not re-run"                     plain.log     1
  arm "a VOID that fails again on re-run stays red"                 voidagain.log 1
  arm "one VOID block beside one plain block stays red"             twoblocks.log 1
  arm "a log with no FAIL block is not a pass of this tool"         clean.log     1
  rm -rf "$T"
  [ "$fails" = 0 ] && { echo "void_retry selftest: 6/6 arms as expected"; exit 0; }
  echo "void_retry selftest: an arm FAILED"; exit 1
}

[ "${1:-}" = --selftest ] && selftest
[ $# -eq 1 ] || { sed -n 4,5p "$0" >&2; exit 2; }
main "$1"
