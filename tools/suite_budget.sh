#!/usr/bin/env bash
# tools/suite_budget.sh [--selftest] — print the OUTER suite budget (seconds) a deploy wraps tools/gate.sh in.
#
# SUITE_BUDGET_S, when set, wins (it must be a positive integer). Otherwise: run_tests.sh's own budget + 600 s, where
# run_tests.sh's budget is RUN_TESTS_TIMEOUT if set, else the default its source declares (`RUN_TESTS_TIMEOUT:-N`).
# So run_tests.sh's timeout -- which ends a wedge with a judged "KILLED ... not judged" verdict -- always fires before
# the deploy's, which can only say "HUNG". Exit 0 printed · 2 no usable budget (said on stderr; the caller must block).
#
# Why (2026-12-14): deploy_desktop.sh and deploy_web.sh typed SUITE_BUDGET_S=2700 while run_tests.sh's budget had been
# 5400 since 2026-11-30. The suite grew past 2700 (the .892 gate took 2974 s), and the .892 publish stopped on linux at
# 2700 s with the suite still passing. A typed copy of another tool's limit drifts; this reads the source.
set -u
RT="${SUITE_BUDGET_RUN_TESTS:-$(dirname "$0")/run_tests.sh}"   # hook for the selftest
MARGIN=600
budget() {
  local rt
  if [ -n "${SUITE_BUDGET_S:-}" ]; then
    case "$SUITE_BUDGET_S" in *[!0-9]*|0*) echo "suite_budget: SUITE_BUDGET_S='$SUITE_BUDGET_S' is not a positive integer" >&2; return 2 ;; esac
    echo "$SUITE_BUDGET_S"; return 0; fi
  rt="${RUN_TESTS_TIMEOUT:-$(sed -n 's/.*RUN_TESTS_TIMEOUT:-\([0-9][0-9]*\).*/\1/p' "$RT" 2>/dev/null | head -1)}"
  case "$rt" in ''|*[!0-9]*|0*) echo "suite_budget: no run_tests.sh budget (RUN_TESTS_TIMEOUT unset, no 'RUN_TESTS_TIMEOUT:-N' default in $RT; got '$rt')" >&2; return 2 ;; esac
  echo $(( rt + MARGIN )); }
if [ "${1:-}" = --selftest ]; then
  T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; f=0; n=0
  printf 'x\n  local _budget="${RUN_TESTS_TIMEOUT:-5400}" _t0\n' > "$T/rt"; : > "$T/none"
  chk() { n=$((n + 1)); [ "$2" = "$3" ] || { echo "FAIL: $1 (got '$2' want '$3')"; f=1; }; }
  r() { local o e; o="$(env -u SUITE_BUDGET_S -u RUN_TESTS_TIMEOUT "$@" bash "$0" 2>/dev/null)"; e=$?; echo "$o/$e"; }
  chk "derived from run_tests.sh's default + 600"        "$(r SUITE_BUDGET_RUN_TESTS="$T/rt")"                              "6000/0"
  chk "RUN_TESTS_TIMEOUT moves it"                         "$(r SUITE_BUDGET_RUN_TESTS="$T/rt" RUN_TESTS_TIMEOUT=100)"        "700/0"
  chk "SUITE_BUDGET_S wins"                                "$(r SUITE_BUDGET_RUN_TESTS="$T/rt" SUITE_BUDGET_S=2700)"          "2700/0"
  chk "SUITE_BUDGET_S not an integer -> 2"                 "$(r SUITE_BUDGET_RUN_TESTS="$T/rt" SUITE_BUDGET_S=45m)"           "/2"
  chk "no default in run_tests.sh -> 2, never a guess"     "$(r SUITE_BUDGET_RUN_TESTS="$T/none")"                            "/2"
  chk "run_tests.sh missing -> 2"                          "$(r SUITE_BUDGET_RUN_TESTS="$T/nope")"                            "/2"
  chk "the REAL run_tests.sh yields a budget above its own" "$(b="$(env -u SUITE_BUDGET_S -u RUN_TESTS_TIMEOUT bash "$0")" && rt="$(sed -n 's/.*RUN_TESTS_TIMEOUT:-\([0-9][0-9]*\).*/\1/p' "$(dirname "$0")/run_tests.sh" | head -1)" && [ "$b" -gt "$rt" ] && echo above)" "above"
  [ "$f" = 0 ] && echo "suite_budget --selftest: $n/$n ok"; exit "$f"
fi
budget
