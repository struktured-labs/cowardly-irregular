#!/usr/bin/env bash
# fold.sh — build fold/v3.33.NNN from origin/main and the announced lane tips, then write its gate scripts.
#
#   tools/fold_gate/fold.sh NNN branch:sha [branch:sha ...]     (branch without the lane/ prefix)
#   tools/fold_gate/fold.sh NNN      (no tips: reads the queue_tip.sh files tmp/fold_args_NNN.txt and
#                                     tmp/fold_verified_NNN.txt, and refuses if queue_tip.sh NNN --list fails)
#   FOLD_ALLOW_DELETE="path1 path2" declares deletions a READY said were intentional.
#   FOLD_VERIFIED="sha1 sha2" vouches for tips whose READY carried the evidence while their history still
#   holds an [UNVERIFIED] subject. Lanes label before verifying and post the numbers after, and striking a
#   label needs a force-push, so 16 of 41 tips in the .746 batch carried one. Exact commit only: a tip
#   named under any other sha is still skipped. A token may be a bare sha or the args form branch:sha; a
#   token that names no commit refuses the whole fold (exit 2) — it used to vouch for nothing in silence (.801).
#   FOLD_EXPECT=<commit> names the merge the wide sweep ran on (the RELEASE's corrected merge). The finished fold
#   must equal it in every file but src/meta/Version.gd, or no gate scripts are written and the exit is 1.
#
# Each tip is merged only if the announced sha is ON origin/lane/<branch> (the READYed commit is merged
# even when the branch has moved on since), and its three-dot diff deletes nothing undeclared (a stale tree reverts a release that
# way, .681). A conflicting merge is aborted and reported, never committed. Exit 0 = every tip merged;
# 1 = some tip was skipped (the fold still exists, built from the rest, but NO gate scripts are written unless
#     FOLD_GATE_PARTIAL=1, so chain_when_quiet cannot gate it by accident); 2 = usage.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
## FOLD_REPO points the fold at another checkout (fold_selftest.sh uses a throwaway worktree).
cd "${FOLD_REPO:-$(cd "$(dirname "$0")/../.." && pwd)}" || exit 2

## True when FOLD_VERIFIED names exactly this commit. Each token is resolved (a branch: prefix dropped), so a
## short sha matches; the check after fetch has already refused any token that resolves to nothing.
vouched() {
  local want tok full
  want="$(git rev-parse -q --verify "$1^{commit}")" || return 1
  for tok in ${FOLD_VERIFIED:-}; do
    full="$(git rev-parse -q --verify "${tok##*:}^{commit}" 2>/dev/null)" || continue
    [ "$full" = "$want" ] && return 0
  done
  return 1
}
NNN="${1:-}"
case "$NNN" in ''|*[!0-9]*) echo "usage: tools/fold_gate/fold.sh <release number> branch:sha ..." >&2; exit 2 ;; esac
shift
[ -z "$(git status --porcelain)" ] || { echo "fold.sh: working tree is dirty — refusing to start a fold on it" >&2; exit 2; }

git fetch -q origin || { echo "fold.sh: git fetch failed — tips cannot be verified" >&2; exit 2; }
## No tips named: fold the queue. --list must pass first (no GONE sha, no half-queued couple, both files
## agree), and FOLD_VERIFIED comes from the same queue unless the caller set it.
if [ "$#" -eq 0 ] && [ -s "tmp/fold_args_$NNN.txt" ]; then
  "$HERE/queue_tip.sh" "$NNN" --list || { echo "fold.sh: queue_tip.sh $NNN --list failed — fix the queue first" >&2; exit 2; }
  [ -n "${FOLD_VERIFIED:-}" ] || FOLD_VERIFIED="$(tr '\n' ' ' < "tmp/fold_verified_$NNN.txt")"
  set -- $(cat "tmp/fold_args_$NNN.txt")
fi
[ "$#" -gt 0 ] || { echo "fold.sh: no tips given" >&2; exit 2; }
## PREV is read from origin/main itself, not the working tree: the tree is still the LAST fold (.865 read .864, main said .863).
PREV="$(git show origin/main:src/meta/Version.gd | sed -n 's/^const SEMVER := "\(.*\)"$/\1/p')"
[ -n "$PREV" ] || { echo "fold.sh: no SEMVER line in origin/main:src/meta/Version.gd" >&2; exit 2; }
NEXT="3.33.$NNN-alpha"
[ "$PREV" != "$NEXT" ] || { echo "fold.sh: origin/main is already $NEXT" >&2; exit 2; }
## A vouch that resolves to nothing is a typo or a wrong file, never an intent: refuse before anything is built.
for tok in ${FOLD_VERIFIED:-}; do
  git rev-parse -q --verify "${tok##*:}^{commit}" >/dev/null 2>&1 \
    || { echo "fold.sh: FOLD_VERIFIED token '$tok' names no commit — refusing (fix the list, it would vouch for nothing)" >&2; exit 2; }
done
FOLD_EXPECT="${FOLD_EXPECT:-}"
if [ -n "${FOLD_EXPECT:-}" ]; then
  EXPECT="$(git rev-parse -q --verify "$FOLD_EXPECT^{commit}")" \
    || { echo "fold.sh: FOLD_EXPECT '$FOLD_EXPECT' names no commit — refusing" >&2; exit 2; }
fi
git checkout -q -b "fold/v3.33.$NNN" origin/main || exit 2

SKIPPED=0
for pair in "$@"; do
  b="${pair%%:*}"; want="${pair##*:}"
  have="$(git rev-parse --verify -q "origin/lane/$b" || true)"
  if [ -z "$have" ]; then echo "SKIP $b: no origin/lane/$b"; SKIPPED=1; continue; fi
  ## The READYed commit must be ON the origin branch; it, not a later tip, is what gets merged.
  sha="$(git rev-parse --verify -q "${want}^{commit}" || true)"
  if [ -z "$sha" ] || ! git merge-base --is-ancestor "$sha" "$have"; then
    echo "SKIP $b: $want is not on origin/lane/$b (tip ${have:0:9}) — a READY must name a pushed commit"; SKIPPED=1; continue
  fi
  [ "$sha" = "$have" ] || echo "NOTE $b: folding the READYed ${sha:0:9}, not the newer tip ${have:0:9}"
  have="$sha"
  dels="$(git diff --name-status origin/main..."$have" | sed -n 's/^D\t//p')"
  bad=""
  for d in $dels; do case " ${FOLD_ALLOW_DELETE:-} " in *" $d "*) ;; *) bad="$bad $d" ;; esac; done
  if [ -n "$bad" ]; then echo "SKIP $b: undeclared deletion(s):$bad"; SKIPPED=1; continue; fi
  ## Every commit the tip brings is checked, not just the tip: a labelled ancestor rides in silently (overworld, 2026-10-14).
  lab="$(git log --format='%h %s' origin/main.."$have" | grep -m1 -E '^[0-9a-f]+ \[UNVERIFIED\]' || true)"
  if [ -n "$lab" ]; then
    if vouched "$have"; then echo "NOTE $b: [UNVERIFIED] subject(s) ride in, VOUCHED by FOLD_VERIFIED (its READY carried the evidence): $lab"
    else echo "SKIP $b: an [UNVERIFIED] commit would ride in: $lab"; SKIPPED=1; continue; fi
  fi
  if git merge -q --no-ff --no-edit "$have" >/dev/null 2>&1; then
    echo "MERGED $b ${have:0:9}"
  else
    git merge --abort; echo "SKIP $b: conflicts with the fold so far"; SKIPPED=1
  fi
done

sed -i "s/^const SEMVER := \"$PREV\"$/const SEMVER := \"$NEXT\"/" src/meta/Version.gd
grep -q "^const SEMVER := \"$NEXT\"$" src/meta/Version.gd || { echo "fold.sh: SEMVER bump did not apply" >&2; exit 2; }
TRAILER="Co-Authored-By: Claude Code <noreply@anthropic.com>"
git commit -qam "chore: bump to v$NEXT" -m "$TRAILER" || exit 2
echo "fold v$NEXT @ $(git rev-parse --short HEAD) · deletions vs main: $(git diff --name-status origin/main...HEAD | grep -c '^D')"
## A skipped tip leaves no gate scripts, so chain_when_quiet refuses (.917: a gate launched on a 6-of-7 fold).
if [ "$SKIPPED" != 0 ] && [ -z "${FOLD_GATE_PARTIAL:-}" ]; then
  rm -f "tmp/chain$NNN.sh" "tmp/gate$NNN.sh" "tmp/rungate$NNN.sh" "tmp/wedgewatch$NNN.sh"
  echo "fold.sh: gate scripts NOT written — a tip was skipped; fix or drop it and rebuild (FOLD_GATE_PARTIAL=1 gates this fold as is)"
  exit 1
fi
## The sweep's green is about ITS tree: a fold that differs from it is not gated on that evidence.
if [ -n "${FOLD_EXPECT:-}" ]; then
  DIFF="$(git diff --no-renames --name-status "$EXPECT" HEAD -- . ':(exclude)src/meta/Version.gd')" \
    || { echo "fold.sh: could not compare the fold with FOLD_EXPECT" >&2; exit 2; }
  if [ -n "$DIFF" ]; then
    rm -f "tmp/chain$NNN.sh" "tmp/gate$NNN.sh" "tmp/rungate$NNN.sh" "tmp/wedgewatch$NNN.sh"
    echo "fold.sh: gate scripts NOT written — the fold is not the swept tree ${EXPECT:0:9}; $(printf '%s\n' "$DIFF" | wc -l) file(s) differ:"
    printf '%s\n' "$DIFF" | head -20
    exit 1
  fi
  echo "fold.sh: equals the swept tree ${EXPECT:0:9} in every file but Version.gd"
fi
tools/fold_gate/make.sh "$NNN" || exit 2
exit "$SKIPPED"
