#!/usr/bin/env bash
# fold_selftest.sh — prove fold.sh's refusal/accept arms on a throwaway worktree. Pushes nothing.
#
# Arms: an unpushed sha is skipped · an older READYed commit on the branch is folded (not the tip) · a missing branch is skipped · an undeclared file
# deletion is skipped · the same deletion, declared in FOLD_ALLOW_DELETE, merges · a tip whose HISTORY holds an [UNVERIFIED] commit is skipped · a branch:sha vouch counts · a vouch naming no commit exits 2 · a stale fold in the tree still bumps · a skipped tip writes no gate scripts · FOLD_EXPECT accepts the swept tree, refuses another and refuses a name that is no commit. Probe tips are
# LOCAL refs under refs/remotes/origin/lane/zz-selftest-*, removed on exit with the worktree.
# Exit 0 = every arm behaved; 1 = an arm did not.
set -uo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO"
WT="$REPO/tmp/fold_selftest_$$"
REF=refs/remotes/origin/lane/zz-selftest-del
REF2=refs/remotes/origin/lane/zz-selftest-label
cleanup() { git -C "$REPO" worktree remove --force "$WT" >/dev/null 2>&1; git -C "$REPO" update-ref -d "$REF" 2>/dev/null; git -C "$REPO" update-ref -d "$REF2" 2>/dev/null; git -C "$REPO" branch -D zz-selftest-base fold/v3.33.997 >/dev/null 2>&1; }
trap cleanup EXIT
git worktree add -q -b zz-selftest-base "$WT" origin/main || { echo "selftest: worktree add failed" >&2; exit 1; }
cd "$WT"
VICTIM="$(git ls-files 'test/unit/test_*.gd' | head -1)"
git rm -q "$VICTIM" && git commit -qm "selftest: delete one file" || exit 1
DEL="$(git rev-parse HEAD)"
git commit -q --allow-empty -m "selftest: a later commit on the same branch"
git update-ref "$REF" "$(git rev-parse HEAD)"
git checkout -q --detach origin/main
git commit -q --allow-empty -m "[UNVERIFIED] selftest: a labelled commit below the tip"
git commit -q --allow-empty -m "selftest: an unlabelled tip on top"
git update-ref "$REF2" "$(git rev-parse HEAD)"
git checkout -q --detach origin/main

FAILS=0
run() {  # $1 label, $2 expected EC, $3 expected line pattern, rest = env + fold.sh args
  local label="$1" want_ec="$2" pat="$3"; shift 3
  local out ec
  out="$(env "$@" 2>&1)"; ec=$?
  git checkout -q --detach origin/main; git branch -D fold/v3.33.997 >/dev/null 2>&1
  if [ "$ec" = "$want_ec" ] && printf '%s\n' "$out" | grep -q "$pat"; then echo "ok   $label"; else
    echo "FAIL $label (ec=$ec, wanted $want_ec and /$pat/)"; printf '%s\n' "$out" | sed 's/^/     /'; FAILS=1; fi
}
F="$REPO/tools/fold_gate/fold.sh"
run "unpushed sha is skipped"        1 "is not on origin/lane/zz-selftest-del"      FOLD_REPO="$WT" FOLD_ALLOW_DELETE= "$F" 997 zz-selftest-del:deadbeef0
run "missing branch is skipped"      1 "SKIP zz-no-such-branch: no origin"    FOLD_REPO="$WT" FOLD_ALLOW_DELETE= "$F" 997 zz-no-such-branch:abc123456
run "undeclared deletion is skipped" 1 "undeclared deletion(s): $VICTIM"      FOLD_REPO="$WT" FOLD_ALLOW_DELETE= "$F" 997 "zz-selftest-del:${DEL:0:9}"
run "an older READYed commit is folded, not the tip" 0 "folding the READYed ${DEL:0:9}"   FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM" "$F" 997 "zz-selftest-del:${DEL:0:9}"
run "declared deletion merges"       0 "MERGED zz-selftest-del"               FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM" "$F" 997 "zz-selftest-del:${DEL:0:9}"
run "a labelled ancestor is skipped" 1 "SKIP zz-selftest-label: an \[UNVERIFIED\] commit would ride in" FOLD_REPO="$WT" FOLD_ALLOW_DELETE= "$F" 997 "zz-selftest-label:$(git rev-parse --short=9 "$REF2")"
run "a labelled tip vouched by FOLD_VERIFIED merges" 0 "VOUCHED by FOLD_VERIFIED" FOLD_REPO="$WT" FOLD_ALLOW_DELETE= FOLD_VERIFIED="$(git rev-parse --short=9 "$REF2")" "$F" 997 "zz-selftest-label:$(git rev-parse --short=9 "$REF2")"
run "a vouch for ANOTHER sha does not cover it" 1 "SKIP zz-selftest-label: an \[UNVERIFIED\] commit would ride in" FOLD_REPO="$WT" FOLD_ALLOW_DELETE= FOLD_VERIFIED="${DEL:0:9}" "$F" 997 "zz-selftest-label:$(git rev-parse --short=9 "$REF2")"
run "a branch:sha vouch (the args-file form) merges" 0 "VOUCHED by FOLD_VERIFIED" FOLD_REPO="$WT" FOLD_ALLOW_DELETE= FOLD_VERIFIED="zz-selftest-label:$(git rev-parse --short=9 "$REF2")" "$F" 997 "zz-selftest-label:$(git rev-parse --short=9 "$REF2")"
run "a vouch naming no commit refuses the fold" 2 "names no commit" FOLD_REPO="$WT" FOLD_ALLOW_DELETE= FOLD_VERIFIED="zz-selftest-label:0000000feedface" "$F" 997 "zz-selftest-label:$(git rev-parse --short=9 "$REF2")"
## A skipped tip writes no gate scripts and removes stale ones; FOLD_GATE_PARTIAL=1 writes them (.917).
touch "$WT/tmp/chain997.sh"
env FOLD_REPO="$WT" FOLD_ALLOW_DELETE= "$F" 997 "zz-selftest-del:${DEL:0:9}" >/dev/null 2>&1; PEC=$?
PNO=0; [ -e "$WT/tmp/chain997.sh" ] || PNO=1
git checkout -q --detach origin/main; git branch -D fold/v3.33.997 >/dev/null 2>&1
env FOLD_REPO="$WT" FOLD_ALLOW_DELETE= FOLD_GATE_PARTIAL=1 "$F" 997 "zz-selftest-del:${DEL:0:9}" >/dev/null 2>&1; PEC2=$?
PYES=0; [ -e "$WT/tmp/chain997.sh" ] && PYES=1
git checkout -q --detach origin/main; git branch -D fold/v3.33.997 >/dev/null 2>&1; rm -f "$WT"/tmp/{chain,gate,rungate,wedgewatch}997.sh
if [ "$PEC" = 1 ] && [ "$PNO" = 1 ] && [ "$PEC2" = 1 ] && [ "$PYES" = 1 ]; then echo "ok   a skipped tip writes no gate scripts (and removes a stale one); FOLD_GATE_PARTIAL=1 writes them"
else echo "FAIL a skipped tip writes no gate scripts (ec=$PEC removed=$PNO; partial ec=$PEC2 written=$PYES)"; FAILS=1; fi
## FOLD_EXPECT: the fold of DEL alone is DEL's own tree plus the bump; origin/main still holds VICTIM, so it differs.
EX=(FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM")
run "a fold equal to the swept tree passes" 0 "equals the swept tree ${DEL:0:9}" "${EX[@]}" FOLD_EXPECT="$DEL" "$F" 997 "zz-selftest-del:${DEL:0:9}"
touch "$WT/tmp/chain997.sh"
run "a fold that is not the swept tree is refused by file" 1 "^D.*$VICTIM" "${EX[@]}" FOLD_EXPECT=origin/main "$F" 997 "zz-selftest-del:${DEL:0:9}"
if [ -e "$WT/tmp/chain997.sh" ]; then echo "FAIL a fold that is not the swept tree leaves no gate scripts"; FAILS=1; else echo "ok   a fold that is not the swept tree leaves no gate scripts"; fi
run "a FOLD_EXPECT naming no commit refuses the fold" 2 "names no commit" "${EX[@]}" FOLD_EXPECT=0000000feedface "$F" 997 "zz-selftest-del:${DEL:0:9}"
rm -f "$WT"/tmp/{chain,gate,rungate,wedgewatch}997.sh
## No tips named: fold.sh folds the queue_tip.sh files, and refuses when the queue's --list fails.
mkdir -p "$WT/tmp"; echo "zz-selftest-del:${DEL:0:9}" > "$WT/tmp/fold_args_997.txt"; echo "${DEL:0:9}" > "$WT/tmp/fold_verified_997.txt"
run "no tips named folds the queue"   0 "MERGED zz-selftest-del"               FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM" "$F" 997
echo "zz-selftest-del zz-selftest-partner" > "$WT/tmp/fold_couples_997.txt"
run "a queue whose --list fails is refused" 2 "list failed — fix the queue first" FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM" "$F" 997
rm -f "$WT"/tmp/fold_args_997.txt "$WT"/tmp/fold_verified_997.txt "$WT"/tmp/fold_couples_997.txt
## A first tip that could fast-forward must still land as a merge commit, or release_note.sh never names it (.767: Mordaine's re-cast).
env FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM" "$F" 997 "zz-selftest-del:${DEL:0:9}" >/dev/null 2>&1
P2="$(git -C "$WT" log -1 --format=%P fold/v3.33.997~1 2>/dev/null | wc -w)"
git checkout -q --detach origin/main; git branch -D fold/v3.33.997 >/dev/null 2>&1
if [ "$P2" = 2 ]; then echo "ok   a fast-forwardable first tip lands as a merge commit"; else echo "FAIL a fast-forwardable first tip lands as a merge commit (parents=$P2, want 2)"; FAILS=1; fi
## The tree is still the LAST fold, whose SEMVER main never got (.865: tree said .864, main .863): the bump must still apply.
git checkout -q --detach origin/main; sed -i 's/^const SEMVER := ".*"$/const SEMVER := "3.33.996-alpha"/' src/meta/Version.gd
git commit -qam "selftest: a stale fold's version bump"
env FOLD_REPO="$WT" FOLD_ALLOW_DELETE="$VICTIM" "$F" 997 "zz-selftest-del:${DEL:0:9}" >/dev/null 2>&1; SEC=$?
SV="$(git -C "$WT" show fold/v3.33.997:src/meta/Version.gd 2>/dev/null | grep -c '"3.33.997-alpha"')"
git checkout -q --detach origin/main; git branch -D fold/v3.33.997 >/dev/null 2>&1
if [ "$SEC" = 0 ] && [ "$SV" = 1 ]; then echo "ok   a stale last fold in the tree does not stop the version bump"; else echo "FAIL a stale last fold in the tree does not stop the version bump (ec=$SEC, bumped=$SV)"; FAILS=1; fi
rm -f "$WT"/tmp/chain997.sh tmp/gate997.sh tmp/rungate997.sh tmp/wedgewatch997.sh
exit "$FAILS"
