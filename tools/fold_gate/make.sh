#!/usr/bin/env bash
# make.sh — write the four fold-gate scripts for release NNN into tmp/.
#
# cowir-main's fold pipeline gates every release with tmp/gateNNN.sh, tmp/rungateNNN.sh and
# tmp/wedgewatchNNN.sh. Until 2026-10-13 those existed only as untracked files, each made by
# `sed`-ing the previous release's copy, with the authored test count edited by hand. One lost
# tmp/ or one missed sed and the gate that every tag rests on is gone or wrong. The templates
# beside this file are that pipeline, tracked.
#
#   tools/fold_gate/make.sh 681      writes tmp/{chain,gate,rungate,wedgewatch}681.sh, prints the count
#                                    (run tmp/chain681.sh: pre-gate checks, then the gate only if clean)
#   tools/fold_gate/make.sh 681 --after cowir-sfx
#                                    also writes tmp/wait681.sh: tools/after_release.sh waits for a post BEGINNING
#                                    "cowir-sfx RELEASE" and a free box, then runs the chain (never hand-roll the waiter:
#                                    2026-12-02 a hand-rolled one looped `while box_busy` and another deadlocked)
#   tmp/launch681.sh                 the release gate as run since .941: suite, staged web build and smoke, then the
#                                    pre-gate checks, as a systemd unit in devjobs.slice (writes tmp/webgate681.out)
#   tools/fold_gate/make.sh --check  proves the templates still carry both placeholders
#
# The authored count is DERIVED (test/unit/test_*.gd on disk), never typed: a gate whose
# Scripts total differs from it ran a truncated suite.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
ARG="${1:-}"
AFTER=""
if [ "${2:-}" = "--after" ]; then AFTER="${3:-}"; [ -n "$AFTER" ] || { echo "make.sh: --after needs a lane name" >&2; exit 2; }; case "$AFTER" in *[!a-z0-9_-]*) echo "make.sh: bad lane name '$AFTER'" >&2; exit 2 ;; esac; fi

check_templates() {
  local bad=0 f
  for f in chain gate rungate wedgewatch webgate launch; do
    grep -q '@NNN@' "$HERE/$f.sh.tmpl" || { echo "make.sh: $f.sh.tmpl has no @NNN@ placeholder" >&2; bad=1; }
    grep -q '^cd @REPO@$' "$HERE/$f.sh.tmpl" || { echo "make.sh: $f.sh.tmpl does not cd to @REPO@" >&2; bad=1; }
  done
  grep -q 'authored: @AUTHORED@' "$HERE/gate.sh.tmpl" || { echo "make.sh: gate.sh.tmpl has no @AUTHORED@ placeholder" >&2; bad=1; }
  # A gate run without a chain pre-gate must SAY so: .702 was tagged over a broken tools/ corpus
  # because rungate was invoked directly, skipping chain's import/smoke/selftests/sweep.
  grep -q 'rungate waiting' "$HERE/rungate.sh.tmpl" || { echo "make.sh: rungate.sh.tmpl no longer says what its box wait is waiting for (.866 waited 35 min silently)" >&2; bad=1; }
  grep -q 'PRE-GATE:' "$HERE/rungate.sh.tmpl" || { echo "make.sh: rungate.sh.tmpl no longer reports whether a chain pre-gate covered this tree" >&2; bad=1; }
  grep -q 'run_publish_selftests' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl no longer runs the publish selftest corpus" >&2; bad=1; }
  # The runner is NOT in the derived corpus -- publish_all's closure never names it -- so the chain
  # is the only caller that ever runs its arms, and its fail-open direction fails silently.
  grep -q 'run_publish_selftests.sh --selftest' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl no longer runs the corpus runner's own selftest arms" >&2; bad=1; }
  # The fold tools are in no selftest corpus either; the chain is the only caller of their arms.
  grep -q 'fold_selftest.sh >' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl no longer runs fold.sh's selftest arms" >&2; bad=1; }
  grep -q 'queue_tip.sh --selftest' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl no longer runs queue_tip.sh's selftest arms" >&2; bad=1; }
  # The box protocol has ONE source, tools/box_busy.sh. A template that scans one lane's _detached
  # by literal path could not see a publish from any other lane (the box_busy defect of 2026-10-17).
  for f in chain rungate; do
    grep -q 'box_busy.sh --publish' "$HERE/$f.sh.tmpl" || { echo "make.sh: $f.sh.tmpl no longer asks tools/box_busy.sh --publish for in-flight publishes" >&2; bad=1; }
    grep -q 'box_busy.sh --marker' "$HERE/$f.sh.tmpl" || { echo "make.sh: $f.sh.tmpl no longer takes its marker path from tools/box_busy.sh --marker" >&2; bad=1; }
    if grep -q '_detached/v3' "$HERE/$f.sh.tmpl"; then echo "make.sh: $f.sh.tmpl scans a _detached directory itself; ask tools/box_busy.sh --publish" >&2; bad=1; fi
  done
  grep -q '^if xvfb_guard ' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl runs its render smoke without xvfb_guard (#515: a full /tmp opens godot on his live display)" >&2; bad=1; }
  grep -q 'CHAIN_PRE_ONLY' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl lost its pre-only mode, which webgate.sh.tmpl runs" >&2; bad=1; }
  grep -q 'devjob' "$HERE/launch.sh.tmpl" || { echo "make.sh: launch.sh.tmpl no longer runs the gate inside devjob (struktured, 2026-12-28)" >&2; bad=1; }
  grep -q 'systemd-run --user --unit' "$HERE/launch.sh.tmpl" || { echo "make.sh: launch.sh.tmpl no longer runs the gate as its own unit; a session exit would kill it" >&2; bad=1; }
  grep -q 'SCRIPTS MISMATCH' "$HERE/chain.sh.tmpl" || { echo "make.sh: chain.sh.tmpl no longer refuses a gate whose Scripts differ from authored" >&2; bad=1; }
  # A typed budget goes stale as the suite grows: 1200 wedged .692 when green runs reached 1119s.
  grep -q 'GATE VERDICT EC=0' "$HERE/webgate.sh.tmpl" || { echo "make.sh: webgate.sh.tmpl no longer prints the block tools/gate_line.py reads" >&2; bad=1; }
  if grep -q 'RUN_TESTS_TIMEOUT=' "$HERE/gate.sh.tmpl"; then echo "make.sh: gate.sh.tmpl types its own RUN_TESTS_TIMEOUT; leave the budget to run_tests.sh" >&2; bad=1; fi
  return "$bad"
}

if [ "$ARG" = "--check" ]; then
  check_templates && echo "make.sh: templates OK"
  exit $?
fi

case "$ARG" in
  ''|*[!0-9]*) echo "usage: tools/fold_gate/make.sh <release number, e.g. 681> | --check" >&2; exit 2 ;;
esac

check_templates
cd "$REPO"
AUTHORED_FILES="$(find test/unit -name 'test_*.gd' -type f | wc -l)"
AUTHORED_EXPLAIN="$(tools/authored_scripts.sh test/unit --explain)"
AUTHORED="${AUTHORED_EXPLAIN%% *}"
if [ "$AUTHORED_FILES" -lt 1000 ]; then
  echo "make.sh: only $AUTHORED_FILES test files under test/unit — wrong directory or a broken checkout" >&2
  exit 1
fi
mkdir -p tmp
for f in chain gate rungate wedgewatch webgate launch; do
  sed -e "s/@NNN@/$ARG/g" -e "s/@AUTHORED@/$AUTHORED/g" -e "s|@REPO@|$REPO|g" "$HERE/$f.sh.tmpl" > "tmp/$f$ARG.sh"
  chmod +x "tmp/$f$ARG.sh"
  bash -n "tmp/$f$ARG.sh"
done
if [ -n "$AFTER" ]; then
  [ -x tools/after_release.sh ] || { echo "make.sh: --after needs tools/after_release.sh" >&2; exit 1; }
  printf '#!/bin/bash\ncd %s\ntools/after_release.sh %q -- bash -c %q\n' "$REPO" "$AFTER" \
    "date -u +%H:%M:%SZ > tmp/chain$ARG.start; bash tmp/chain$ARG.sh > tmp/chain$ARG.out 2>&1; echo \"CHAIN EXIT \$?\" >> tmp/chain$ARG.out" > "tmp/wait$ARG.sh"
  chmod +x "tmp/wait$ARG.sh"; bash -n "tmp/wait$ARG.sh"
  echo "make.sh: wrote tmp/wait$ARG.sh (starts the chain after a post beginning '$AFTER RELEASE' and a free box)"
fi
echo "make.sh: wrote tmp/chain$ARG.sh tmp/gate$ARG.sh tmp/rungate$ARG.sh tmp/wedgewatch$ARG.sh tmp/webgate$ARG.sh tmp/launch$ARG.sh (authored: $AUTHORED_EXPLAIN)"
