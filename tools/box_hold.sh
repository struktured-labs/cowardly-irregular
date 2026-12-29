#!/usr/bin/env bash
# box_hold.sh — hold the box for a lane's CLAIMED slot, so tools/box_busy.sh says BUSY for the whole slot.
#
#   tools/box_hold.sh <lane> -- <command> [args...]   run <command> holding the box; exit with ITS exit code
#   tools/box_hold.sh --selftest                      watch every arm flip (no engine, scratch markers only)
#
# WHY. 2026-11-11: box_busy said "FREE (other lanes' godot up: 2)" while cowir-adhoc's claimed slot was mid-run, and
# cowir-battle started an engine beside it. box_busy judges a gate marker and a publish; a lane's slot wrote nothing, and
# BETWEEN its steps there is no process to count. This writes the slot marker box_busy reads (--slot-marker names the
# path): pid, lane, what, since. The channel CLAIM/RELEASE is still the protocol; this makes the claim visible to a script.
#
# It REFUSES to start (exit 3, nothing run) when box_busy reads BUSY: a gate, a publish, or another lane's live hold;
# and when the slot would be the THIRD godot on the box: struktured's box-wide limit is two (2026-12-28, after the 14:15
# freeze), so with two engines up that hold no slot (a playtest, say) it waits. One playtest beside one slot stays allowed
# (cowir-main 40390). box_busy only REPORTS such engines and exits 0, so a hold started beside them; box_busy is unchanged.
# The marker is taken with noclobber, so two lanes starting in the same second cannot both get it. A marker whose pid is
# dead is stale: it is replaced, and said. The marker is removed on exit by a trap, and ONLY if it is still this hold's
# own (a later holder's marker is never deleted). The command's own steps may ask box_busy: a process inside its own hold
# reads free (box_busy decides that by ancestry).
# Exit: the command's exit code · 2 usage · 3 refused (the reason is printed).
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
BB="${BOX_HOLD_BUSY:-$HERE/box_busy.sh}"

if [ "${1:-}" = "--selftest" ]; then
  mkdir -p "$HERE/../tmp"; T="$(mktemp -d "$HERE/../tmp/box_hold_selftest.XXXXXX")"; T="$(cd "$T" && pwd)"; trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
  STAY=900  # a stand-in is killed by its arm; its lifetime must never decide a verdict (box_busy arm 18a, .930 chain)
  fails=0; arms=0; EXPECT_ARMS=13; A() { arms=$((arms + 1)); }
  export BOX_MAX_ENGINES=2
  export BOX_GUT_LOCK="$T/gut.lock"  # a SCRATCH GUT flock: never the real one a seat or a flock run holds
  ## every arm runs against SCRATCH markers and a fold tree that does not exist: nothing here can see or touch a real hold
  E=(BOX_SLOT_MARKER="$T/slot" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" DEPLOY_GLOB="$T/none" FOLD_TREE="$T/none" BOX_BUSY_ENGINE="$T/no-engine")
  A  # arm 1  the command runs, its exit code comes back, and the marker is gone afterwards
  env "${E[@]}" "$0" cowir-zz -- sh -c 'exit 7'; e=$?
  [ "$e" = 7 ] || { echo "FAIL arm1a: exit code not passed through (got $e, want 7)"; fails=1; }
  [ ! -e "$T/slot" ] || { echo "FAIL arm1b: the marker outlived its hold"; fails=1; }
  A  # arm 2  WHILE it runs, box_busy reads BUSY and names the lane; a process INSIDE the hold reads free
  ## wait for the marker itself, bounded, never a fixed sleep (the holder's own box_busy check walks /proc for seconds,
  ## and arm 8 is about exactly that window); the held command then stays up until this arm releases it
  env "${E[@]}" "$0" cowir-zz -- sh -c "\"$BB\" > \"$T/inside.out\" 2>&1; echo \$? > \"$T/inside.ec\"; while [ ! -e \"$T/go\" ]; do sleep 0.2; done" & hp=$!
  n=0; while [ ! -e "$T/slot" ] && [ "$n" -lt 300 ]; do sleep 0.2; n=$((n + 1)); done
  [ -e "$T/slot" ] || { echo "FAIL arm2: the hold never wrote its marker (60 s)"; fails=1; }
  out="$(env "${E[@]}" "$BB" 2>/dev/null)"; e=$?
  case "$e/$out" in "1/BUSY: slot cowir-zz running"*) ;; *) echo "FAIL arm2a: box_busy did not read BUSY for the held slot (ec=$e): $out"; fails=1 ;; esac
  A  # arm 3  a second hold is REFUSED while the first lives, and runs nothing
  env "${E[@]}" "$0" cowir-yy -- sh -c "touch \"$T/second.ran\"" > "$T/second.out" 2>&1; e=$?
  [ "$e" = 3 ] || { echo "FAIL arm3a: a second hold was not refused (ec=$e): $(cat "$T/second.out")"; fails=1; }
  [ ! -e "$T/second.ran" ] || { echo "FAIL arm3b: the refused hold ran its command"; fails=1; }
  command grep -a -q 'cowir-zz' "$T/second.out" || { echo "FAIL arm3c: the refusal did not name the holder: $(cat "$T/second.out")"; fails=1; }
  command grep -a -q 'lane=cowir-zz' "$T/slot" 2>/dev/null || { echo "FAIL arm3d: the refused hold damaged the first holder's marker"; fails=1; }
  n=0; while [ ! -e "$T/inside.ec" ] && [ "$n" -lt 300 ]; do sleep 0.2; n=$((n + 1)); done
  A  # arm 9  WHILE its command runs, the hold has the GUT flock: an outside `flock -n` fails (a flock-gated run would wait)
  flock -n "$T/gut.lock" true; [ "$?" = 1 ] || { echo "FAIL arm9: the hold's command ran without the GUT flock"; fails=1; }
  : > "$T/go"; wait "$hp"
  [ "$(cat "$T/inside.ec" 2>/dev/null)" = 0 ] || { echo "FAIL arm2b: a process inside its own hold read BUSY: $(cat "$T/inside.out" 2>/dev/null)"; fails=1; }
  A  # arm 4  CONTROL for arm 3: with the first hold over, the same second hold runs
  env "${E[@]}" "$0" cowir-yy -- sh -c "touch \"$T/second.ran\"" > /dev/null 2>&1; e=$?
  { [ "$e" = 0 ] && [ -e "$T/second.ran" ]; } || { echo "FAIL arm4: a hold was refused on a free box (ec=$e)"; fails=1; }
  A  # arm 5  a STALE marker (dead pid) is replaced, and said
  printf 'pid=999999\nlane=cowir-dead\n' > "$T/slot"
  out="$(env "${E[@]}" "$0" cowir-zz -- sh -c 'exit 0' 2>&1)"; e=$?
  case "$e/$out" in 0/*"stale"*"cowir-dead"*) ;; *) echo "FAIL arm5: a stale marker was not replaced and named (ec=$e): $out"; fails=1 ;; esac
  A  # arm 13  a second claimant must not reap a stale marker while the first is replacing it
  printf 'pid=99999999\nlane=cowir-old\n' > "$T/slot"
  env "${E[@]}" flock -n "$T" "$0" cowir-zz -- touch "$T/reaper.ran" > "$T/reaper.out" 2>&1; e=$?
  if [ "$e" != 3 ] || [ -e "$T/reaper.ran" ] || ! command grep -a -q '^lane=cowir-old$' "$T/slot"; then
    echo "FAIL arm13: contender disturbed a claim in progress (ec=$e): $(cat "$T/reaper.out")"; fails=1
  fi
  rm -f "$T/slot"
  A  # arm 6  a live GATE marker refuses the hold too (the fold's marker, a different file)
  sleep "$STAY" & gp=$!; printf 'pid=%s\nwhat=chain\n' "$gp" > "$T/gate.m"
  out="$(env "${E[@]}" BOX_MARKER="$T/gate.m" "$0" cowir-zz -- sh -c "touch \"$T/gate.ran\"" 2>&1)"; e=$?
  kill "$gp" 2>/dev/null; wait "$gp" 2>/dev/null
  { [ "$e" = 3 ] && [ ! -e "$T/gate.ran" ]; } || { echo "FAIL arm6: a hold started beside a live gate marker (ec=$e): $out"; fails=1; }
  [ ! -e "$T/slot" ] || { echo "FAIL arm6b: a REFUSED hold left its marker behind (it takes the marker before it looks)"; fails=1; }
  A  # arm 8  THE WINDOW: while the hold is still ASKING box_busy, a sibling reader already reads BUSY naming it
  ## The holder's box_busy is a stub that waits (bounded) for this arm to finish reading, then runs the real one: so the
  ## sibling read below lands, deterministically, inside the check. Before the fix it read FREE there (no marker yet).
  printf '#!/usr/bin/env bash\ncase "${1:-}" in "") n=0; while [ ! -e "%s/sib.done" ] && [ "$n" -lt 300 ]; do sleep 0.2; n=$((n + 1)); done ;; esac\nexec "%s" "$@"\n' "$T" "$BB" > "$T/slowbb"; chmod +x "$T/slowbb"
  env "${E[@]}" BOX_HOLD_BUSY="$T/slowbb" "$0" cowir-race -- sh -c "touch \"$T/race.ran\"" > "$T/race.out" 2>&1 & rp=$!
  n=0; while [ ! -e "$T/slot" ] && kill -0 "$rp" 2>/dev/null && [ "$n" -lt 300 ]; do sleep 0.2; n=$((n + 1)); done
  out="$(env "${E[@]}" "$BB" 2>/dev/null)"; e=$?
  : > "$T/sib.done"; wait "$rp"; re=$?
  case "$e/$out" in "1/BUSY: slot cowir-race running"*) ;; *) echo "FAIL arm8a: a sibling read the box mid-check as not BUSY (ec=$e): $out"; fails=1 ;; esac
  { [ "$re" = 0 ] && [ -e "$T/race.ran" ]; } || { echo "FAIL arm8b: the hold did not go on to run once its check said free (ec=$re): $(cat "$T/race.out")"; fails=1; }
  [ ! -e "$T/slot" ] || { echo "FAIL arm8c: the marker outlived the raced hold"; fails=1; }
  A  # arm 10  an OUTSIDE holder of the GUT flock refuses the hold, runs nothing, names it; and when box_busy misses it
  ## (a stub that answers FREE), flock -n itself still refuses: the check and the take cannot be raced apart
  flock -o "$T/gut.lock" sleep "$STAY" & fp=$!
  n=0; until awk '$2 == "FLOCK"' /proc/locks | command grep -a -q " $fp "; do [ "$n" -lt 600 ] || break; sleep 0.1; n=$((n + 1)); done
  out="$(env "${E[@]}" "$0" cowir-zz -- sh -c "touch \"$T/gl.ran\"" 2>&1)"; e=$?
  { [ "$e" = 3 ] && [ ! -e "$T/gl.ran" ]; } || { echo "FAIL arm10a: a hold ran beside an outside GUT flock (ec=$e): $out"; fails=1; }
  case "$out" in *"GUT lock"*"$fp"*) ;; *) echo "FAIL arm10b: the refusal did not name the GUT lock holder: $out"; fails=1 ;; esac
  printf '#!/usr/bin/env bash\ncase "${1:-}" in --*) exec "%s" "$@" ;; esac\necho FREE; exit 0\n' "$BB" > "$T/blindbb"; chmod +x "$T/blindbb"
  out="$(env "${E[@]}" BOX_HOLD_BUSY="$T/blindbb" "$0" cowir-zz -- sh -c "touch \"$T/gl.ran\"" 2>&1)"; e=$?
  { [ "$e" = 3 ] && [ ! -e "$T/gl.ran" ]; } || { echo "FAIL arm10c: with box_busy blind to it, a hold still ran beside the GUT flock (ec=$e): $out"; fails=1; }
  pkill -P "$fp" sleep 2>/dev/null; kill "$fp" 2>/dev/null; wait "$fp" 2>/dev/null
  [ ! -e "$T/slot" ] || { echo "FAIL arm10d: a refused hold left its marker"; fails=1; }
  A  # arm 11  THE BOX-WIDE LIMIT: 0 and 1 unheld engines run, 2 refuse (naming them, running nothing, no marker left)
  ## a stand-in engine keeps the NAME sleep (the box's coreutils dispatch on argv[0]), copied so it is no other process's exe
  mkdir -p "$T/bin" "$T/lane"; cp "$(readlink -f "$(command -v sleep)")" "$T/bin/sleep"; SI="$T/bin/sleep"
  _up() { local n=0; until [ "$(readlink "/proc/$1/exe" 2>/dev/null)" = "$SI" ]; do [ "$n" -lt 600 ] || return 1; sleep 0.1; n=$((n + 1)); done; }
  pids=""
  for k in 0 1 2; do
    if [ "$k" -gt 0 ]; then ( cd "$T/lane" && exec "$SI" "$STAY" ) & p=$!; pids="$pids $p"; _up "$p"; fi
    rm -f "$T/k$k.ran"
    out="$(env "${E[@]}" BOX_BUSY_ENGINE="$SI" "$0" cowir-zz -- sh -c "touch \"$T/k$k.ran\"" 2>&1)"; e=$?
    case "$k" in
      0|1) { [ "$e" = 0 ] && [ -e "$T/k$k.ran" ]; } || { echo "FAIL arm11-$k: with $k unheld engine(s) the hold did not run (ec=$e): $out"; fails=1; } ;;
      2) { [ "$e" = 3 ] && [ ! -e "$T/k$k.ran" ]; } || { echo "FAIL arm11-2: with 2 unheld engines up the slot ran as the third (ec=$e): $out"; fails=1; }
         case "$out" in *"$T/lane"*) ;; *) echo "FAIL arm11-2b: the refusal did not name where the engines run: $out"; fails=1 ;; esac ;;
    esac
    [ ! -e "$T/slot" ] || { echo "FAIL arm11-$k: the marker outlived the hold"; fails=1; }
  done
  ## and the held-slot case is untouched: with 2 unheld engines up, a live hold still reads as that hold (arm 3's refusal)
  sleep "$STAY" & hp2=$!; printf 'pid=%s\nlane=cowir-held\n' "$hp2" > "$T/slot"
  out="$(env "${E[@]}" BOX_BUSY_ENGINE="$SI" "$0" cowir-zz -- true 2>&1)"; e=$?
  { [ "$e" = 3 ] && case "$out" in *cowir-held*) true ;; *) false ;; esac; } || { echo "FAIL arm11-held: a live hold was not what refused (ec=$e): $out"; fails=1; }
  kill "$hp2" $pids 2>/dev/null; wait "$hp2" $pids 2>/dev/null; rm -f "$T/slot"
  A  # arm 12  a bad cap or a broken engine scan never authorises a start
  cat > "$T/bad-scan" <<'STUB'
#!/usr/bin/env bash
if [ "$1" = --engines ]; then
  echo "$SCAN_REPLY"
  exit "$SCAN_STATUS"
fi
exec "$REAL_BUSY" "$@"
STUB
  chmod +x "$T/bad-scan"
  for failure in limit raised malformed failed; do
    cap=2; status=0; reply="0 "
    case "$failure" in
      limit) cap=oops ;;
      raised) cap=3 ;;
      malformed) reply="FREE" ;;
      failed) status=2 ;;
    esac
    out="$(env "${E[@]}" BOX_MAX_ENGINES="$cap" BOX_HOLD_BUSY="$T/bad-scan" REAL_BUSY="$BB" SCAN_REPLY="$reply" SCAN_STATUS="$status" "$0" cowir-zz -- touch "$T/bad.ran" 2>&1)"; e=$?
    if [ "$e" != 3 ] || [ -e "$T/bad.ran" ] || [ -e "$T/slot" ]; then
      echo "FAIL arm12-$failure: unsafe engine check (ec=$e): $out"; fails=1
    fi
  done
  A  # arm 7  usage: no lane, no --, no command, a lane with a space
  for bad in "" "cowir-zz" "cowir-zz --" "cowir zz -- true"; do
    # shellcheck disable=SC2086
    env "${E[@]}" "$0" $bad > /dev/null 2>&1; e=$?
    [ "$e" = 2 ] || { echo "FAIL arm7: '$bad' exited $e, want 2"; fails=1; }
  done
  [ "$arms" = "$EXPECT_ARMS" ] || { echo "FAIL: $arms of $EXPECT_ARMS arms ran"; fails=1; }
  [ "$fails" = 0 ] && echo "box_hold selftest: $arms/$EXPECT_ARMS arms ran, every assertion held"
  exit "$fails"
fi

LANE="${1:-}"; SEP="${2:-}"
case "$LANE" in ''|*[!A-Za-z0-9_-]*) echo "usage: tools/box_hold.sh <lane> -- <command> [args...]   (lane: letters, digits, - and _)" >&2; exit 2 ;; esac
[ "$SEP" = "--" ] && [ $# -ge 3 ] || { echo "usage: tools/box_hold.sh <lane> -- <command> [args...]" >&2; exit 2; }
shift 2

MARK="$("$BB" --slot-marker)" || { echo "box_hold: REFUSED: $BB --slot-marker failed, cannot name the marker" >&2; exit 3; }
# Two contenders can both read a dead PID. Without serialization, the slower one
# can unlink the faster one's live marker. Lock the parent only through creation:
# the marker itself is replaced, and no descriptor should reach the held command.
mark_dir="$(dirname "$MARK")"
claim_fd=""  # Bash assigns the descriptor on successful redirection
if ! mkdir -p "$mark_dir" || ! exec {claim_fd}<"$mark_dir" || ! flock -n "$claim_fd"; then
  echo "box_hold: REFUSED for $LANE, cannot lock slot directory for claim: $mark_dir" >&2; exit 3
fi
if [ -f "$MARK" ]; then
  opid="$(sed -n 's/^pid=//p' "$MARK" | head -1)"
  if [ -z "$opid" ] || ! kill -0 "$opid" 2>/dev/null; then
    echo "box_hold: replacing a stale slot marker (pid ${opid:-?} not alive, lane $(sed -n 's/^lane=//p' "$MARK" | head -1)): $MARK" >&2
    rm -f "$MARK"
  fi
fi
## ⛔ TAKE THE MARKER FIRST, THEN LOOK. It used to ask box_busy and THEN write the marker. box_busy's FREE path walks /proc
## (~4 s on this box, measured 2026-11-13), and for those seconds a hold that was about to run read FREE to every other
## reader: a sibling lane's check, or the fold chain's. Now the marker exists before the question is asked, so a reader
## anywhere in that window reads BUSY. The question is still asked: box_busy runs as OUR child, reads our own marker as free
## by ancestry, and still judges a gate, a publish and a fold-tree engine. A refusal takes the marker back (the trap).
body="$(printf 'pid=%s\nlane=%s\nwhat=%s\nsince=%s\n' "$$" "$LANE" "$(printf '%s ' "$@" | cut -c1-120)" "$(date -u +%H:%M:%SZ)")"
if ! ( set -C; printf '%s\n' "$body" > "$MARK" ) 2>/dev/null; then
  echo "box_hold: REFUSED for $LANE, nothing run: another hold took the marker first: $(tr '\n' ' ' < "$MARK" 2>/dev/null)" >&2; exit 3
fi
_release() { [ "$(sed -n 's/^pid=//p' "$MARK" 2>/dev/null | head -1)" = "$$" ] && rm -f "$MARK"; return 0; }
trap _release EXIT
trap 'exit 130' INT; trap 'exit 143' TERM
exec {claim_fd}<&-
r="$("$BB" 2>/dev/null)"; bec=$?
[ "$bec" = 0 ] || { echo "box_hold: REFUSED for $LANE, nothing run: ${r:-box_busy exit $bec with no reason}" >&2; exit 3; }
## A player is not a gate, but uses one of the two seats. --others excludes players.
MAX_ENGINES="${BOX_MAX_ENGINES:-2}"
case "$MAX_ENGINES" in
  1|2) ;;
  *) echo "box_hold: REFUSED for $LANE, BOX_MAX_ENGINES must be 1 or 2" >&2; exit 3 ;;
esac
if ! o="$("$BB" --engines)" || [[ ! "$o" =~ ^(0|[1-9][0-9]{0,8})" " ]]; then
  echo "box_hold: REFUSED for $LANE, nothing run: cannot read box_busy --engines: $o" >&2; exit 3
fi
n="${o%% *}"
if [ "$n" -ge "$MAX_ENGINES" ]; then
  echo "box_hold: REFUSED for $LANE, nothing run: this would be godot number $((n + 1)) on the box, the limit is $MAX_ENGINES. Up: ${o#* }" >&2; exit 3
fi
## THE GUT FLOCK (main 30304): the command runs under flock(1) on the lock the 12-01 auto-merge order gates GUT on, so a
## flock-gated run waits for this seat. flock stays up as the command's parent, so /proc/locks names an ANCESTOR of every
## step and the seat's own box_busy checks still read free. -n: an outside holder refuses the hold instead of queueing it
## behind the channel order. A ran-file tells flock's refusal (75) from a command that itself exits 75.
GL="$("$BB" --gut-lock)" || { echo "box_hold: REFUSED: $BB --gut-lock failed, cannot name the GUT lock" >&2; exit 3; }
RAN="$(dirname "$MARK")/.box_hold_ran.$$"; rm -f "$RAN"
echo "box_hold: $LANE holds the box ($MARK) and the GUT lock ($GL) for: $*" >&2
flock -n -E 75 "$GL" sh -c ': > "$1"; shift; exec "$@"' sh "$RAN" "$@"; e=$?
if [ "$e" = 75 ] && [ ! -e "$RAN" ]; then
  echo "box_hold: REFUSED for $LANE, nothing run: GUT lock held ($GL) by $(BOX_GUT_LOCK="$GL" "$BB" 2>/dev/null | sed -n 's/^BUSY: //p' | head -1)" >&2
  exit 3
fi
rm -f "$RAN"
exit "$e"
