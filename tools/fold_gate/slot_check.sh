#!/usr/bin/env bash
# slot_check.sh — check one serial-slot READY: the four facts cowir-main checked by hand for every slot.
#
#   tools/fold_gate/slot_check.sh <branch> <sha> <prev-slot-sha> <release-tag>
#   tools/fold_gate/slot_check.sh --selftest
#
# A slot is ONE sha stacked on the slot before it, on the last release. Accepting one meant typing
#   ls-remote == sha · merge-base --is-ancestor prev sha · diff --diff-filter=D tag...sha · merge-tree tag sha
# by hand, and a slip in any line passes silently (a wrong ref gives exit 128 and empty output, read as "0 deletions").
# Every line here prints its verdict and the final line names each failure. Git only; no godot.
# Exit 0 = all four hold · 1 = a check failed (each named) · 2 = usage or a ref that does not resolve.
# SLOT_NO_FETCH=1 skips the fetch and SLOT_REMOTE names the remote (both for the selftest).
set -uo pipefail
REMOTE="${SLOT_REMOTE:-origin}"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"

check() { # branch sha prev tag
  local b="${1#lane/}" s="$2" p="$3" t="$4" fails=() r
  b="lane/$b"
  [ "${SLOT_NO_FETCH:-0}" = 1 ] || git fetch -q "$REMOTE" "$b" 2>/dev/null
  for r in "$s" "$p" "$t"; do
    git rev-parse -q --verify "$r^{commit}" >/dev/null || { echo "slot_check: '$r' does not resolve to a commit" >&2; return 2; }
  done
  s="$(git rev-parse "$s^{commit}")"
  local on; on="$(git ls-remote "$REMOTE" "refs/heads/$b" | cut -f1)"
  if [ "$on" = "$s" ]; then echo "ON_ORIGIN    $b = ${s:0:9}"; else echo "NOT_ON_ORIGIN $b is '${on:0:9}', not ${s:0:9}"; fails+=(origin); fi
  if git merge-base --is-ancestor "$p" "$s"; then echo "ON_PREV      holds ${p:0:9}"; else echo "NOT_ON_PREV  ${p:0:9} is not in it"; fails+=(prev); fi
  local del; del="$(git diff --diff-filter=D --name-only "$t...$s")" || { echo "slot_check: diff failed" >&2; return 2; }
  if [ -z "$del" ]; then echo "NO_DELETIONS vs $t"; else echo "DELETES      $(printf '%s\n' "$del" | wc -l) file(s) vs $t:"; printf '  %s\n' "$del"; fails+=(deletions); fi
  if git merge-tree --write-tree "$t" "$s" >/dev/null 2>&1; then echo "MERGES_CLEAN onto $t"; else echo "CONFLICTS    with $t"; fails+=(merge); fi
  [ ${#fails[@]} = 0 ] && { echo "SLOT OK ${s:0:9}"; return 0; }
  echo "SLOT REFUSED ${s:0:9}: ${fails[*]}"; return 1
}

selftest() ( # a throwaway repo with a bare remote; every arm must give its expected exit code
  mkdir -p "$REPO/tmp" && T="$(mktemp -d "$REPO/tmp/slot_check_selftest.XXXXXX")"; trap 'rm -rf "$T"' EXIT
  cd "$T" && git init -q --bare remote.git && git init -q w && cd w || exit 2
  git config user.email t@t && git config user.name t
  echo a > a && echo k > keep && git add . && git commit -qm base && B=$(git rev-parse HEAD)
  echo r > a && git commit -qam rel && git tag rel
  git switch -qc lane/x && echo 1 >> a && git commit -qam s1 && P=$(git rev-parse HEAD)
  echo 2 > b && git add b && git commit -qm s2 && S=$(git rev-parse HEAD)
  git remote add o ../remote.git && git push -q o lane/x
  git switch -qc lane/del && git rm -q keep && git commit -qm del && D=$(git rev-parse HEAD) && git push -q o lane/del
  git switch -qc lane/side rel && echo 9 > c && git add c && git commit -qm side && X=$(git rev-parse HEAD) && git push -q o lane/side
  git switch -qc lane/clash "$B" && echo zz > a && git commit -qam clash && C=$(git rev-parse HEAD) && git push -q o lane/clash
  git switch -qc lane/local "$S" && echo 3 > d && git add d && git commit -qm unpushed && L=$(git rev-parse HEAD) && git push -q o "$S":refs/heads/lane/local
  export SLOT_NO_FETCH=1 SLOT_REMOTE=o
  local_fails=0
  arm() { local want=$1 name=$2; shift 2; local out ec; out="$("$SELF" "$@" 2>&1)"; ec=$?
    [ $ec = "$want" ] && echo "ok   $name (exit $ec)" || { echo "FAIL $name: want $want got $ec"; printf '%s\n' "$out"; local_fails=$((local_fails+1)); }; }
  arm 0 "a good slot"                    x "$S" "$P" rel
  arm 1 "not stacked on the prev slot"   side "$X" "$P" rel
  arm 1 "deletes a file"                 del "$D" "$S" rel
  arm 1 "tip not on the remote"          local "$L" "$S" rel
  arm 1 "conflicts with the release"     clash "$C" "$B" rel
  arm 2 "a misspelt release tag"         x "$S" "$P" rel-nope
  arm 2 "a misspelt sha"                 x deadbeef "$P" rel
  out="$("$SELF" del "$D" "$S" rel 2>&1)"; case "$out" in *"SLOT REFUSED"*deletions*) echo "ok   the refusal names its cause";; *) echo "FAIL refusal text: $out"; local_fails=$((local_fails+1));; esac
  [ $local_fails = 0 ] && echo "slot_check selftest: 8/8 arms as expected" || { echo "slot_check selftest: $local_fails FAILED"; exit 1; }
)

case "${1:-}" in
  --selftest) selftest; exit $? ;;
  -h|--help|"") sed -n '2,13p' "$0"; exit 2 ;;
esac
[ $# = 4 ] || { echo "usage: $0 <branch> <sha> <prev-slot-sha> <release-tag> | --selftest" >&2; exit 2; }
check "$@"
