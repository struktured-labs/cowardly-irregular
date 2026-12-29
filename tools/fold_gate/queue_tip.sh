#!/usr/bin/env bash
# queue_tip.sh — record one READY tip for fold NNN, checked against origin, in both files fold.sh is fed from.
#
#   tools/fold_gate/queue_tip.sh NNN <branch> <sha>   (branch with or without the lane/ prefix)
#   tools/fold_gate/queue_tip.sh NNN --first <branch> <sha>   (queued, then moved to the head: it folds before every other tip)
#   tools/fold_gate/queue_tip.sh NNN --list
#   tools/fold_gate/queue_tip.sh NNN --couple <branch> <branch> ...   (all fold together or none do)
#   tools/fold_gate/queue_tip.sh NNN --drop <branch>   (out of BOTH files; a hand edit of one made --list refuse, .862)
#   tools/fold_gate/queue_tip.sh --selftest
#
# Until now each tip was checked with `git ls-remote` by hand and appended to tmp/fold_args_NNN.txt
# (branch:sha) and, separately, tmp/fold_verified_NNN.txt (bare sha). On .801 the second file was written
# in the first file's format and fold.sh silently skipped two tips. This writes both from one input.
#
# Refuses (exit 1, nothing written) unless the sha resolves to a commit that is ON origin/lane/<branch>
# after a fetch of that branch, and is not already on origin/main. A branch already queued is REPLACED, never listed twice (a READY that
# moves its tip names the new sha). Exit 0 = recorded / listed · 1 = refused · 2 = usage.
# Files land in tmp/ of the checkout you are STANDING in (fold.sh reads them from there), not of the
# checkout the script lives in: run from another worktree, the old rule wrote where no fold looked (.803).
# QUEUE_DIR overrides that and QUEUE_NO_FETCH=1 skips the fetch (both for the selftest).
# QUEUE_BASE=<ref> checks the queue against that ref and not origin/main: the play line is a second fold target, and on
# 2026-11-30 nine play tips were dry-merged onto it by hand, pairwise only, because this check knew one base.
set -uo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"

base_ref() { echo "${QUEUE_BASE:-refs/remotes/origin/main}"; }

dest_dir() {
  [ -n "${QUEUE_DIR:-}" ] && { echo "$QUEUE_DIR"; return; }
  local top; top="$(git rev-parse --show-toplevel 2>/dev/null)" || top="$REPO"
  echo "$top/tmp"
}

queue() {
  local nnn="$1" b="${2#lane/}" want="$3" dir="$(dest_dir)" full tip args ver
  case "$nnn" in ''|*[!0-9]*) echo "queue_tip: release number '$nnn' is not a number" >&2; return 2 ;; esac
  [ -n "$b" ] && [ -n "$want" ] || { echo "usage: queue_tip.sh NNN <branch> <sha>" >&2; return 2; }
  if [ "${QUEUE_NO_FETCH:-0}" != 1 ]; then
    git -C "$REPO" fetch -q origin "refs/heads/lane/$b:refs/remotes/origin/lane/$b" 2>/dev/null \
      || { echo "queue_tip: REFUSED $b: origin has no lane/$b" >&2; return 1; }
  fi
  tip="$(git -C "$REPO" rev-parse -q --verify "refs/remotes/origin/lane/$b^{commit}")" \
    || { echo "queue_tip: REFUSED $b: no origin/lane/$b" >&2; return 1; }
  full="$(git -C "$REPO" rev-parse -q --verify "$want^{commit}" 2>/dev/null)" \
    || { echo "queue_tip: REFUSED $b: '$want' names no commit here (unpushed, or a typo)" >&2; return 1; }
  git -C "$REPO" merge-base --is-ancestor "$full" "$tip" \
    || { echo "queue_tip: REFUSED $b: ${full:0:9} is not on origin/lane/$b (tip ${tip:0:9})" >&2; return 1; }
  ! git -C "$REPO" merge-base --is-ancestor "$full" "$(base_ref)" \
    || { echo "queue_tip: REFUSED $b: ${full:0:9} is already on ${QUEUE_BASE:-origin/main} — nothing to fold" >&2; return 1; }
  args="$dir/fold_args_$nnn.txt"; ver="$dir/fold_verified_$nnn.txt"
  mkdir -p "$dir"; touch "$args" "$ver"
  local old; old="$(awk -F: -v b="$b" '$1==b{print $2}' "$args")"
  ## A moved tip that neither holds the queued one nor sits under it is a REWRITE (squash, rebase): what the old READY
  ## vouched for may be gone. Refuse until someone has compared them and names the old sha in QUEUE_REWRITE_CHECKED.
  local oldfull=""; [ -n "$old" ] && oldfull="$(git -C "$REPO" rev-parse -q --verify "$old^{commit}" 2>/dev/null)"
  if [ -n "$old" ] && [ -z "$oldfull" ]; then
    echo "queue_tip: REFUSED $b: cannot resolve queued $old to compare it with ${full:0:9}" >&2
    return 1
  fi
  if [ -n "$oldfull" ] && [ "$oldfull" != "$full" ] \
     && ! git -C "$REPO" merge-base --is-ancestor "$oldfull" "$full" \
     && ! git -C "$REPO" merge-base --is-ancestor "$full" "$oldfull"; then
    if [[ ${QUEUE_REWRITE_CHECKED:-} == "$old" || ${QUEUE_REWRITE_CHECKED:-} == "$oldfull" ]]; then
      echo "queue_tip: $b ${full:0:9} REWRITES $old, compared by hand (QUEUE_REWRITE_CHECKED)" >&2
    else
      echo "queue_tip: REFUSED $b: ${full:0:9} does not hold the queued $old (a squash or rebase?); compare them, then QUEUE_REWRITE_CHECKED=$old" >&2; return 1
    fi
  fi
  awk -F: -v b="$b" '$1!=b' "$args" > "$args.new" && mv "$args.new" "$args"
  [ -n "$old" ] && { grep -vxF "$old" "$ver" > "$ver.new"; mv "$ver.new" "$ver"; }
  echo "$b:${full:0:9}" >> "$args"; echo "${full:0:9}" >> "$ver"
  local note=""; [ "$full" = "$tip" ] || note=" — an older commit than the tip ${tip:0:9}"
  echo "queued $b:${full:0:9}${old:+ (replaces $old)}$note -> $args"
}

list() {
  local dir; dir="$(dest_dir)"; local a v
  a="$(wc -l < "$dir/fold_args_$1.txt" 2>/dev/null || echo 0)"; v="$(wc -l < "$dir/fold_verified_$1.txt" 2>/dev/null || echo 0)"
  local gone=0 line b sha full
  while IFS= read -r line; do
    [ -n "$line" ] || continue; b="${line%%:*}"; sha="${line#*:}"
    # A queued sha is only good while its branch still holds it: a force-push after READY drops it,
    # and fold.sh then SKIPs that branch at fold time. Say so here, before the fold.
    full="$(git -C "$REPO" rev-parse -q --verify "$sha^{commit}" 2>/dev/null)"
    if [ -n "$full" ] && git -C "$REPO" merge-base --is-ancestor "$full" "refs/remotes/origin/lane/$b" 2>/dev/null; then
      echo "$line"
    else echo "$line   <- GONE: no longer on origin/lane/$b (force-pushed or deleted); fold.sh would SKIP it"; gone=1; fi
  done < "$dir/fold_args_$1.txt"
  echo "-- $a tip(s), $v verified sha(s)"; [ "$a" = "$v" ] || { echo "queue_tip: the two files disagree" >&2; return 1; }
  # A COUPLE is a set whose evidence was measured only together (.804: a census green only with
  # threatblock AND toast in the tree). Pulling one member late must pull the rest, so a set that is
  # partly queued is named here and fails the list.
  local cf="$dir/fold_couples_$1.txt" set m have miss
  if [ -f "$cf" ]; then
    while IFS= read -r set; do
      [ -n "$set" ] || continue; have=""; miss=""
      for m in $set; do
        if awk -F: -v b="$m" '$1==b{f=1} END{exit !f}' "$dir/fold_args_$1.txt"; then have="$have $m"; else miss="$miss $m"; fi
      done
      if [ -n "$have" ] && [ -n "$miss" ]; then echo "COUPLE BROKEN: queued$have but not$miss — fold all or none"; gone=1; fi
    done < "$cf"
  fi
  # The fold applies the tips IN THIS ORDER onto origin/main; check that now with merge-tree, chained
  # through commit-tree so each tip meets everything before it (.804: spite x a glacius tip collided in
  # BattleScene.gd, found by hand before the fold). Names the first tip that cannot apply and the
  # earlier queued tip it collides with.
  local base t tree prior
  base="$(git -C "$REPO" rev-parse -q --verify "$(base_ref)^{commit}")" || base=""
  [ -z "${QUEUE_BASE:-}" ] || { [ -n "$base" ] && echo "base: $QUEUE_BASE ${base:0:9}" || { echo "BASE: '$QUEUE_BASE' names no commit here"; gone=1; }; }
  if [ -n "$base" ] && [ "$gone" = 0 ]; then
    while IFS=: read -r b sha; do
      [ -n "$b" ] || continue
      if tree="$(git -C "$REPO" merge-tree --write-tree "$base" "$sha" 2>/dev/null)"; then
        # Said, not refused: a tip whose content reached main another way (.867: #519 via a direct merge) adds nothing here.
        [ "$(printf '%s' "$tree" | head -1)" = "$(git -C "$REPO" rev-parse "$base^{tree}")" ] && echo "NO-OP: $b $sha changes nothing on top of the tips above it (its content is already there)"
        base="$(git -C "$REPO" commit-tree "$(printf '%s' "$tree" | head -1)" -p "$base" -p "$sha" -m "queue_tip preview")"
      else
        prior=""
        while IFS=: read -r pb ps; do
          [ "$pb" = "$b" ] && break
          git -C "$REPO" merge-tree --write-tree "$ps" "$sha" >/dev/null 2>&1 || prior="$prior $pb"
        done < "$dir/fold_args_$1.txt"
        [ -n "$prior" ] || prior=" the base ${QUEUE_BASE:-origin/main}"
        echo "CONFLICT: $b ${sha} does not apply after the tips above it (collides with:$prior)"; gone=1; break
      fi
    done < "$dir/fold_args_$1.txt"
  fi
  return "$gone"
}

drop() {
  local nnn="$1" b="${2#lane/}" dir args ver old; dir="$(dest_dir)"
  [ -n "$b" ] || { echo "usage: queue_tip.sh NNN --drop <branch>" >&2; return 2; }
  args="$dir/fold_args_$nnn.txt"; ver="$dir/fold_verified_$nnn.txt"
  old="$(awk -F: -v b="$b" '$1==b{print $2}' "$args" 2>/dev/null)"
  [ -n "$old" ] || { echo "queue_tip: NOT QUEUED: $b is not in $args" >&2; return 1; }
  awk -F: -v b="$b" '$1!=b' "$args" > "$args.new" && mv "$args.new" "$args"
  grep -vxF "$old" "$ver" > "$ver.new"; mv "$ver.new" "$ver"
  echo "dropped $b:$old from $args and $ver"
}

first() {
  local nnn="$1" b="${2#lane/}" args; queue "$1" "$2" "${3:-}" || return
  args="$(dest_dir)/fold_args_$nnn.txt"
  { awk -F: -v b="$b" '$1==b' "$args"; awk -F: -v b="$b" '$1!=b' "$args"; } > "$args.new" && mv "$args.new" "$args"
  echo "moved $b to the head of $args"
}

couple() {
  local nnn="$1" dir; shift; dir="$(dest_dir)"
  [ "$#" -ge 2 ] || { echo "usage: queue_tip.sh NNN --couple <branch> <branch> ..." >&2; return 2; }
  mkdir -p "$dir"; local m out=""; for m in "$@"; do out="$out ${m#lane/}"; done
  echo "${out# }" >> "$dir/fold_couples_$nnn.txt"; echo "coupled:${out}"
}

selftest() {
  local d fails=0 ref=refs/remotes/origin/lane/zz-queue-selftest base t1 t2 t3 out ec
  d="$REPO/tmp/queue_selftest_$$"; mkdir -p "$d"
  base="$(git -C "$REPO" rev-parse origin/main)"
  t1="$(git -C "$REPO" commit-tree "$base^{tree}" -p "$base" -m "queue selftest 1")"
  t2="$(git -C "$REPO" commit-tree "$base^{tree}" -p "$t1" -m "queue selftest 2")"
  t3="$(git -C "$REPO" commit-tree "$base^{tree}" -p "$base" -m "queue selftest off-branch")"
  git -C "$REPO" update-ref "$ref" "$t2"
  trap 'git -C "$REPO" update-ref -d '"$ref"'; rm -rf "'"$d"'"' RETURN
  arm() { local label="$1" want="$2" pat="$3"; shift 3
    out="$(QUEUE_DIR="$d" QUEUE_NO_FETCH=1 "$@" 2>&1)"; ec=$?
    if [ "$ec" = "$want" ] && printf '%s\n' "$out" | grep -q -- "$pat"; then echo "ok   $label"
    else echo "FAIL $label (ec=$ec, wanted $want and /$pat/): $out"; fails=1; fi; }
  arm "the tip is queued in both files"        0 "queued zz-queue-selftest:${t2:0:9}" queue 990 lane/zz-queue-selftest "${t2:0:9}"
  arm "an older commit on the branch is queued" 0 "an older commit than the tip"      queue 990 zz-queue-selftest "${t1:0:9}"
  arm "the re-queue replaced, not appended"     0 "1 tip(s), 1 verified"              list 990
  [ "$(cat "$d/fold_verified_990.txt")" = "${t1:0:9}" ] && echo "ok   the verified file holds the bare sha" \
    || { echo "FAIL the verified file holds: $(cat "$d/fold_verified_990.txt")"; fails=1; }
  QUEUE_DIR="$d" QUEUE_NO_FETCH=1 queue 994 zz-queue-selftest "${t1:0:9}" >/dev/null
  echo "zz-later:${t2:0:9}" >> "$d/fold_args_994.txt"; echo "${t2:0:9}" >> "$d/fold_verified_994.txt"
  arm "--first moves a re-queued tip to the head" 0 "moved zz-queue-selftest to the head" first 994 zz-queue-selftest "${t2:0:9}"
  [ "$(head -1 "$d/fold_args_994.txt")" = "zz-queue-selftest:${t2:0:9}" ] && [ "$(wc -l < "$d/fold_args_994.txt")" = 2 ] \
    && echo "ok   the head is the --first tip, listed once" || { echo "FAIL --first order: $(tr '\n' ' ' < "$d/fold_args_994.txt")"; fails=1; }
  arm "--first refuses what queue refuses"     1 "is not on origin/lane/zz-queue-selftest" first 994 zz-queue-selftest "${t3:0:9}"
  [ "$(head -1 "$d/fold_args_994.txt")" = "zz-queue-selftest:${t2:0:9}" ] && echo "ok   a refused --first left the order alone" \
    || { echo "FAIL a refused --first changed the order"; fails=1; }
  local t4; t4="$(git -C "$REPO" commit-tree "$base^{tree}" -p "$base" -m "queue selftest squash of 1+2")"
  QUEUE_DIR="$d" QUEUE_NO_FETCH=1 queue 995 zz-queue-selftest "${t2:0:9}" >/dev/null
  git -C "$REPO" update-ref "$ref" "$t4"
  arm "a rewrite of the queued tip is refused" 1 "does not hold the queued ${t2:0:9}"  queue 995 zz-queue-selftest "${t4:0:9}"
  arm "...and the refusal kept the old tip"    0 "zz-queue-selftest:${t2:0:9}"          bash -c "cat '$d/fold_args_995.txt'"
  arm "one digit cannot acknowledge a rewrite" 1 "does not hold the queued" env QUEUE_REWRITE_CHECKED="${t2:0:1}" "$REPO/tools/fold_gate/queue_tip.sh" 995 zz-queue-selftest "${t4:0:9}"
  echo "zz-queue-selftest:missing-sha" > "$d/fold_args_996.txt"; echo "missing-sha" > "$d/fold_verified_996.txt"
  arm "unresolved old tip blocks replacement" 1 "cannot resolve queued missing-sha" queue 996 zz-queue-selftest "${t4:0:9}"
  arm "both files survive failed comparison" 0 "missing-sha" bash -c "grep -qx zz-queue-selftest:missing-sha '$d/fold_args_996.txt' && grep -x missing-sha '$d/fold_verified_996.txt'"
  arm "a rewrite named as checked is queued"   0 "REWRITES ${t2:0:9}, compared by hand" env QUEUE_REWRITE_CHECKED="${t2:0:9}" "$REPO/tools/fold_gate/queue_tip.sh" 995 zz-queue-selftest "${t4:0:9}"
  local t5; t5="$(git -C "$REPO" commit-tree "$base^{tree}" -p "$base" -m "queue selftest second rewrite")"; git -C "$REPO" update-ref "$ref" "$t5"
  arm "a check naming another sha is refused"  1 "does not hold the queued ${t4:0:9}"  env QUEUE_REWRITE_CHECKED="${t2:0:9}" "$REPO/tools/fold_gate/queue_tip.sh" 995 zz-queue-selftest "${t5:0:9}"
  git -C "$REPO" update-ref "$ref" "$t2"
  arm "a sha off the branch is refused"        1 "is not on origin/lane/zz-queue-selftest" queue 990 zz-queue-selftest "${t3:0:9}"
  arm "a sha already on main is refused"       1 "already on origin/main"             queue 990 zz-queue-selftest "${base:0:9}"
  arm "a sha that names nothing is refused"    1 "names no commit"                    queue 990 zz-queue-selftest 0000000feedface
  arm "a missing branch is refused"            1 "no origin/lane/zz-no-such"          queue 990 zz-no-such "${t2:0:9}"
  arm "a refusal wrote nothing"                0 "1 tip(s), 1 verified"              list 990
  git -C "$REPO" update-ref "$ref" "$t3"
  arm "a queued sha the branch lost is GONE"   1 "GONE: no longer on origin/lane/zz-queue-selftest" list 990
  git -C "$REPO" update-ref "$ref" "$t2"
  local c1 c2 blob1 blob2 tr1 tr2
  blob1="$(printf 'one\n' | git -C "$REPO" hash-object -w --stdin)"; blob2="$(printf 'two\n' | git -C "$REPO" hash-object -w --stdin)"
  tr1="$(printf '100644 blob %s\tzz_queue_selftest.txt\n' "$blob1" | git -C "$REPO" mktree)"; tr2="$(printf '100644 blob %s\tzz_queue_selftest.txt\n' "$blob2" | git -C "$REPO" mktree)"
  c1="$(git -C "$REPO" commit-tree "$tr1" -p "$base" -m "queue selftest conflict 1")"; c2="$(git -C "$REPO" commit-tree "$tr2" -p "$base" -m "queue selftest conflict 2")"
  git -C "$REPO" update-ref refs/remotes/origin/lane/zz-queue-c1 "$c1"; git -C "$REPO" update-ref refs/remotes/origin/lane/zz-queue-c2 "$c2"
  arm "a clean pair passes the merge check"   0 "1 tip(s)"                                 list 990
  arm "a tip that adds nothing is named NO-OP" 0 "NO-OP: zz-queue-selftest"               list 990
  QUEUE_DIR="$d" QUEUE_NO_FETCH=1 queue 991 zz-queue-c1 "${c1:0:9}" >/dev/null
  QUEUE_DIR="$d" QUEUE_NO_FETCH=1 queue 991 zz-queue-c2 "${c2:0:9}" >/dev/null
  arm "a tip that cannot apply is a CONFLICT"  1 "CONFLICT: zz-queue-c2 .* (collides with: zz-queue-c1)" list 991
  QUEUE_DIR="$d" QUEUE_NO_FETCH=1 list 991 2>&1 | grep -q "NO-OP: zz-queue-c1" && { echo "FAIL a tip that changes a file was called NO-OP"; fails=1; } || echo "ok   a tip that changes a file is not NO-OP"
  printf 'zz-queue-c2:%s\n' "${c2:0:9}" > "$d/fold_args_992.txt"; echo "${c2:0:9}" > "$d/fold_verified_992.txt"
  arm "CONTROL the same tip alone applies to main" 0 "1 tip(s), 1 verified"                 list 992
  arm "a named base is the one checked against" 1 "CONFLICT: zz-queue-c2 .* (collides with: the base $c1)" env QUEUE_BASE="$c1" "$REPO/tools/fold_gate/queue_tip.sh" 992 --list
  arm "a named base is printed"                1 "^base: $c1 ${c1:0:9}"                     env QUEUE_BASE="$c1" "$REPO/tools/fold_gate/queue_tip.sh" 992 --list
  arm "a base that names nothing is said"      1 "BASE: 'zz-no-such-ref' names no commit"   env QUEUE_BASE=zz-no-such-ref "$REPO/tools/fold_gate/queue_tip.sh" 992 --list
  arm "a sha on the named base is refused"     1 "already on $c1"                           env QUEUE_BASE="$c1" "$REPO/tools/fold_gate/queue_tip.sh" 992 zz-queue-c1 "${c1:0:9}"
  git -C "$REPO" update-ref -d refs/remotes/origin/lane/zz-queue-c1; git -C "$REPO" update-ref -d refs/remotes/origin/lane/zz-queue-c2
  QUEUE_DIR="$d" QUEUE_NO_FETCH=1 queue 993 zz-queue-selftest "${t2:0:9}" >/dev/null
  printf 'zz-other:%s\n' "${t1:0:9}" >> "$d/fold_args_993.txt"; echo "${t1:0:9}" >> "$d/fold_verified_993.txt"
  arm "a dropped tip leaves both files"        0 "dropped zz-queue-selftest:${t2:0:9}"   drop 993 lane/zz-queue-selftest
  [ "$(cat "$d/fold_args_993.txt")" = "zz-other:${t1:0:9}" ] && [ "$(cat "$d/fold_verified_993.txt")" = "${t1:0:9}" ] \
    && echo "ok   the drop kept the other tip in both files" || { echo "FAIL after drop: $(cat "$d/fold_args_993.txt") / $(cat "$d/fold_verified_993.txt")"; fails=1; }
  arm "a branch not queued is NOT QUEUED"      1 "NOT QUEUED: zz-queue-selftest"          drop 993 zz-queue-selftest
  arm "a couple is recorded"                   0 "coupled: zz-queue-selftest zz-partner"  couple 990 lane/zz-queue-selftest zz-partner
  arm "a half-queued couple is BROKEN"         1 "COUPLE BROKEN: queued zz-queue-selftest but not zz-partner" list 990
  echo "zz-partner:${t2:0:9}" >> "$d/fold_args_990.txt"; echo "${t2:0:9}" >> "$d/fold_verified_990.txt"
  out="$(QUEUE_DIR="$d" "$REPO/tools/fold_gate/queue_tip.sh" 990 --list 2>&1)"
  printf '%s\n' "$out" | grep -q "COUPLE BROKEN" && { echo "FAIL a whole couple still reads BROKEN: $out"; fails=1; } || echo "ok   a whole couple is not BROKEN"
  local other="$d/other_checkout"; mkdir -p "$other"
  out="$(cd "$other" && env -u QUEUE_DIR GIT_WORK_TREE="$other" bash -c "source '$REPO/tools/fold_gate/queue_tip.sh' --source-only; dest_dir")"
  [ "$out" = "$other/tmp" ] && echo "ok   files land in the checkout you stand in" \
    || { echo "FAIL dest from another checkout was '$out', wanted '$other/tmp'"; fails=1; }
  echo "queue_tip selftest: $([ $fails = 0 ] && echo 'every arm as expected' || echo 'an arm FAILED')"
  return "$fails"
}

case "${1:-}" in
  --source-only) return 0 2>/dev/null || exit 0 ;;
  --selftest) selftest ;;
  *) [ "${2:-}" = "--list" ] && { list "$1"; exit; }; [ "${2:-}" = "--drop" ] && { drop "$1" "${3:-}"; exit; }; [ "${2:-}" = "--first" ] && { first "$1" "${3:-}" "${4:-}"; exit; }; [ "${2:-}" = "--couple" ] && { n="$1"; shift 2; couple "$n" "$@"; exit; }; [ "$#" = 3 ] || { sed -n 3,5p "$0" >&2; exit 2; }; queue "$@" ;;
esac
