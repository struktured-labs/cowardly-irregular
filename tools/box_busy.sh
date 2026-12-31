#!/usr/bin/env bash
# box_busy.sh — may a lane run a godot sweep right now? A script can read this; it cannot read the channel.
#
#   tools/box_busy.sh            exit 0 = box free · 1 = busy (the reason is printed) · 2 = usage
#   tools/box_busy.sh --wait N   poll every 20s for up to N seconds, then answer as above
#   tools/box_busy.sh --publish  exit 0 = a publish is in flight (named, with its lane) · 1 = none
#   tools/box_busy.sh --is-player PID  exit 0 = that pid is a player instance (bare `godot`, or
#                                `godot --path <dir>` alone: a preview build), 1 = not
#   tools/box_busy.sh --others   exit 0 = another lane has an engine up (count printed) · 1 = none
#   tools/box_busy.sh --marker   print the BOX_MARKER path every box-protocol script must use
#   tools/box_busy.sh --slot-marker  print the path tools/box_hold.sh writes a lane's claimed slot to
#   tools/box_busy.sh --gut-lock print the GUT flock path tools/box_hold.sh takes (BOX_GUT_LOCK overrides)
#   tools/box_busy.sh --roots    print each _detached dir the publish scan reads (exit 1 = none exist)
#   tools/box_busy.sh --selftest watch each arm flip (exit 0 = every arm RAN and held;
#                                the run prints the count it derived, not a literal)
#
# ONE SOURCE. The fold templates used to carry their own copies of the marker path AND their own
# publish scan, hardcoded to cowir-deploy-wt/tmp/_detached: the single-publisher defect this file
# fixed on 2026-10-17, still live in chain.sh.tmpl and rungate.sh.tmpl, so the fold's engine wait
# could not see a publish launched from any other lane. They now ask --publish and --marker.
#
# Busy means either of the two states that broke the .691 web publish: cowir-main's fold chain or
# gate is running (it writes BOX_MARKER with its PID and removes it on exit), or cowir-deploy has a
# ANY lane has a publish in flight (publish.log without publish.ec), or a godot is running in the fold tree itself.
# A marker whose PID is dead (fold marker, or a publish.pid beside the log) is reported as stale and
# does not block — a crashed chain or killed publish must not close the box forever.
set -u
FOLD_TREE="${FOLD_TREE:-/home/struktured/projects/cowir-main}"
## What an engine LOOKS like, injectable so the engine arms have a positive control that does not
## need a real godot: a negative from --others is not evidence until the answer has been watched
## flipping to YES, and starting an engine to prove it is exactly what the tool exists to prevent.
## Resolved to an ABSOLUTE path: /proc/<pid>/exe is always absolute, so a relative
## BOX_BUSY_ENGINE never matches and the control reads FREE while its stand-in is running —
## measured. A no-op for production: /usr/bin/godot is a real file, not a symlink.
ENGINE_EXE="$(readlink -f "${BOX_BUSY_ENGINE:-/usr/bin/godot}" 2>/dev/null || echo "${BOX_BUSY_ENGINE:-/usr/bin/godot}")"
BOX_MARKER="${BOX_MARKER:-$FOLD_TREE/tmp/BOX_BUSY}"
## A LANE'S CLAIMED SLOT (tools/box_hold.sh writes it). 2026-11-11: this said "FREE (other lanes' godot up: 2)" while
## cowir-adhoc's claimed slot was mid-run, and cowir-battle started an engine on that reading. A slot is invisible BETWEEN
## its steps to any process count, so it gets a marker of its own, beside the fold's and resolved the same way.
BOX_SLOT_MARKER="${BOX_SLOT_MARKER:-$(dirname "$BOX_MARKER")/BOX_SLOT}"
## THE GUT FLOCK. struktured's 12-01 order (auto-merged PRs) gates every GUT run on `flock /tmp/cowir-gut.lock`, a lock
## neither marker above could see: play-build-1201's full suite ran beside a held seat that day. A holder is BUSY here,
## and tools/box_hold.sh takes the same lock for its command, so a flock run waits for a seat and a seat for a flock run.
GUT_LOCK="${BOX_GUT_LOCK:-/tmp/cowir-gut.lock}"
## Is PID $1 this process or one of its ancestors? A slot's own steps (run_publish_selftests, pre_ready_guards) ask
## box_busy first, and must not be refused by the hold they run under. Ancestry, not an env var: a variable survives into
## a detached child and would exempt it for ever.
_is_self_or_ancestor() {
  local p="$$" n=0
  while [ -n "$p" ] && [ "$p" != 0 ] && [ "$n" -lt 64 ]; do
    [ "$p" = "$1" ] && return 0
    p="$(awk '{print $4}' "/proc/$p/stat" 2>/dev/null)"; n=$((n + 1))
  done
  return 1
}
## DEPLOY_DIR named ONE publisher, so a publish launched from any other lane's worktree was
## INVISIBLE: measured 2026-10-17, this said FREE while v3.33.697-alpha published from
## cowir-sprites. A glob over every lane adds 1 true positive and 0 false ones (270 marker
## dirs on disk, 269 carry publish.ec so the log-without-ec predicate excludes them).
DEPLOY_DIR="${DEPLOY_DIR:-}"
## publish_detached.sh's _logdir writes ONE shape, <root>/tmp/_detached/<tag> (arm 11 asks _logdir
## itself). tmp/detached is the LEGACY shape its second branch wrote until 2026-10-24: kept, because
## --rollback publishes an old tag with that tag's own tools, and an old producer still writes it.
DEPLOY_GLOB="${DEPLOY_GLOB:-/home/struktured/projects/*/tmp/_detached /home/struktured/projects/*/tmp/detached}"

## The dirs the publish scan reads. A glob matching nothing expands to itself, which names no real
## dir, so the scan finds no publish and answers FREE: the one fail-OPEN direction here. --roots
## and arm 11 exist so that answer is never silent.
deploy_roots() {
  if [ -n "$DEPLOY_DIR" ]; then echo "$DEPLOY_DIR"; else echo $DEPLOY_GLOB; fi
}

## A publish in flight in ANY lane: publish.log without publish.ec, unless its publish.pid is dead.
publish_reason() {
  local d who
  for d in $(for r in $(deploy_roots); do printf '%s\n' "$r"/v3.33.*/; done); do
    [ -f "$d/publish.log" ] && [ ! -f "$d/publish.ec" ] || continue
    if [ -f "$d/publish.pid" ] && ! kill -0 "$(head -1 "$d/publish.pid")" 2>/dev/null; then
      echo "box_busy: stale publish marker (pid not alive), ignoring: $(basename "$d")" >&2; continue
    fi
    case "$d" in
      */tmp/_detached/*) who="${d%%/tmp/_detached/*}"; who="$(basename "$who")" ;;
      */tmp/detached/*)  who="${d%%/tmp/detached/*}"; who="$(basename "$who")" ;;
      *) who="" ;;
    esac
    if [ -n "$who" ]; then echo "publish in flight: $(basename "$d") (from $who)"
    else echo "publish in flight: $(basename "$d")"; fi
    return 0
  done
  return 1
}

## Argv entries of a live pid. Unreadable (gone, or not ours) yields 0, which is NOT 1, so the
## caller treats it as a gate: the fail-closed direction.
argv_len() {
  local n=0 a
  while IFS= read -r -d "" a; do n=$((n + 1)); done < "/proc/$1/cmdline" 2>/dev/null
  printf "%s\n" "$n"
}

## THE PLAYER TEST, ONE PLACE. A human-launched game is argv of exactly 1 (launch.sh's bare `godot`)
## OR exactly `godot --path <dir>` and nothing else: cowir-main starts his PREVIEW builds that way from
## tmp/preview<N>/. On 2026-11-04 his .760 preview (pid 1335547, cwd cowir-main/tmp/preview760) read
## "fold-tree godot running" to every lane for hours, and two lanes declined a free box over it.
## Still narrow: `git grep -- --path` over tools/ finds NO automated godot invocation passing --path
## at all, and every automated one passes some other flag, so any extra argument is still a gate.
## ⛔ SHAPE ALONE IS TOO WIDE (cowir-adhoc 21558): rungate.sh.tmpl asks --is-player of EVERY godot on
## the box, so a lane opening a windowed `godot --path <its own tree>` to eyeball a build would be
## waved through as "his game". So <dir> must resolve (realpath, against the process's own cwd when
## relative) INSIDE "$FOLD_TREE"/tmp/preview*: the trees main builds for him and nothing else. The
## pid cannot be told apart by ancestry: his preview is reparented to init (PPID 1). Reads a cmdline FILE
## so the selftest can feed it argv fixtures without starting anything shaped like an engine.
## Unreadable or empty -> not a player: the fail-closed direction.
argv_is_player() {  # <cmdline file> <cwd of that process>
  local -a a=(); local x d
  while IFS= read -r -d "" x; do a+=("$x"); done 2>/dev/null < "$1"
  [ "${#a[@]}" = 1 ] && return 0
  [ "${#a[@]}" = 3 ] && [ "${a[1]}" = --path ] || return 1
  case "${a[2]}" in /*) d="${a[2]}" ;; "") return 1 ;; *) d="$2/${a[2]}" ;; esac
  [ -d "$d" ] || return 1
  d="$(realpath "$d")"
  [ "$d" = "$(realpath -m "$FOLD_TREE")" ] && return 0  # his `godot --path .` from the fold tree's root (12-05: read as "fold-tree godot" for hours); no lane works here
  case "$d/" in "$(realpath -m "$FOLD_TREE")"/tmp/preview*/*) return 0 ;; esac
  return 1
}
is_player() { argv_is_player "/proc/$1/cmdline" "$(readlink "/proc/$1/cwd" 2>/dev/null)"; }
## 2026-11-12: cowir-main relaunched his game from ../cowir-preview793 (a SIBLING of the fold tree: the tested branches of a
## release not yet tagged), and every lane read "lanes' godot up: 1" for it and had to tell it from a lane's engine by pid.
## A preview tree is a sibling of the fold tree named <fold tree's name minus its last word>-preview*; override the glob
## with BOX_PREVIEW_GLOB. Only a PLAYER-shaped engine there is his: an import or a test run in a preview tree passes flags
## and is still counted as an engine.
PREVIEW_GLOB="${BOX_PREVIEW_GLOB:-$(dirname "$FOLD_TREE")/$(basename "$FOLD_TREE" | sed 's/-[^-]*$//')-preview*}"
in_preview_tree() { case "$1/" in $PREVIEW_GLOB/*) return 0 ;; esac; return 1; }  # <cwd>; the glob is meant to expand as a pattern

## WHO STARTED IT. "fold-tree godot running" named only the tree, so on 2026-12-02 cowir-autogrind read a full suite that
## struktured's ssh/flock tooling had started under tmp/ as cowir-main's chain and asked main to stand down. Walk the
## ancestors (at most 12) and name the launcher when it is one we know; print nothing when it is not.
## 2026-12-09 (cowir-adhoc 31549): a plain `tools/run_tests.sh` in cowir-main/tmp/wt-auto-heal named no owner, so it read as
## "fold-tree godot running" and lanes took it for a fold. A gate's own suite ALSO runs under run_tests.sh, so seeing it is
## not an answer: keep walking, and name it only when nothing above it is a chain, gate, seat or gut-lock run. A run_tests.sh
## with NO file args is the whole suite, which is how a gate runs (cowir-main 31559), so it is never called "not a fold". Still BUSY:
## this changes the NAME, not the verdict (an unmarked engine in the fold tree keeps the box closed).
owner_of() {  # <pid>: matches what each ancestor RUNS (argv 0-1), never words anywhere in its argv
  local p="$1" i a0 a1 rt=""
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    p="$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/$p/status" 2>/dev/null)"
    case "$p" in ''|0|1) break ;; esac
    { IFS= read -r -d '' a0; IFS= read -r -d '' a1; } < "/proc/$p/cmdline" 2>/dev/null
    case "${a0##*/} ${a1:-}" in
      "bash "*tmp/chain[0-9]*.sh|"bash "*tmp/rungate[0-9]*.sh|"bash "*tmp/gate[0-9]*.sh) echo "cowir-main fold chain"; return 0 ;;
      "bash "*box_hold.sh) echo "a lane seat (box_hold)"; return 0 ;;
      "flock "*cowir-gut.lock|"bash "*gut-wrapper.sh) echo "a cowir-gut.lock run, not a lane seat or a cowir-main chain"; return 0 ;;
      "bash "*tools/run_tests.sh) [ "$(tr -cd '\0' < "/proc/$p/cmdline" 2>/dev/null | wc -c)" -gt 2 ] && rt=files || rt=suite ;;
    esac
    a0=""; a1=""
  done
  case "$rt" in
    files) echo "tools/run_tests.sh with file args and no fold chain or gate above it: a test run in this tree, not a fold" ;;
    suite) echo "tools/run_tests.sh with NO file args (the whole suite, the shape of a fold gate) and no chain above it" ;;
  esac
  return 0
}

marker_reason() {  # the two markers alone: fast, no /proc walk
  if [ -f "$BOX_MARKER" ]; then
    local pid; pid="$(sed -n 's/^pid=//p' "$BOX_MARKER" | head -1)"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      echo "fold chain/gate running: $(tr '\n' ' ' < "$BOX_MARKER")"; return 0
    fi
    echo "box_busy: stale marker (pid ${pid:-?} not alive), ignoring: $BOX_MARKER" >&2
  fi
  if [ -f "$BOX_SLOT_MARKER" ]; then
    local spid; spid="$(sed -n 's/^pid=//p' "$BOX_SLOT_MARKER" | head -1)"
    if [ -n "$spid" ] && kill -0 "$spid" 2>/dev/null; then
      _is_self_or_ancestor "$spid" || { echo "slot $(sed -n 's/^lane=//p' "$BOX_SLOT_MARKER" | head -1) running: $(tr '\n' ' ' < "$BOX_SLOT_MARKER")"; return 0; }
    else
      echo "box_busy: stale slot marker (pid ${spid:-?} not alive), ignoring: $BOX_SLOT_MARKER" >&2
    fi
  fi
  gut_lock_reason && return 0
  return 1
}

## Who holds GUT_LOCK, from /proc/locks (no probe: taking the lock to test it would block a real taker). The key is the
## file's major:minor:inode as /proc/locks prints it; a blocked waiter's line carries "->" and is skipped. A holder that is
## this process or an ancestor (box_hold runs its command under flock(1), so the lock's pid is the command's parent) is
## our own seat: free. A holder pid that has EXITED still holds the lock through a child's inherited fd: still BUSY.
gut_lock_reason() {
  [ -e "$GUT_LOCK" ] || return 1
  local d ino key pid
  d="$(stat -c %d "$GUT_LOCK" 2>/dev/null)" && ino="$(stat -c %i "$GUT_LOCK" 2>/dev/null)" || return 1
  key="$(printf '%02x:%02x:%s' $(( (d >> 8) & 0xfff )) $(( (d & 0xff) | ((d >> 12) & 0xfff00) )) "$ino")"
  pid="$(awk -v k="$key" '$2 == "FLOCK" && $6 == k { print $5; exit }' /proc/locks 2>/dev/null)"
  [ -n "$pid" ] || return 1
  _is_self_or_ancestor "$pid" && return 1
  if [ -d "/proc/$pid" ]; then
    echo "GUT lock held ($GUT_LOCK): pid $pid $(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | cut -c1-100)"
  else
    echo "GUT lock held ($GUT_LOCK): pid $pid (exited) $(_gut_lock_live_holder)"
  fi
  return 0
}

## The lock's pid has exited and a child still holds its fd: name the oldest live process that has the file open, and its folder.
_gut_lock_live_holder() {
  local d f best="" bt="" want
  want="$(readlink -f "$GUT_LOCK" 2>/dev/null)"
  for d in /proc/[0-9]*; do
    for f in "$d"/fd/*; do
      [ "$(readlink "$f" 2>/dev/null)" = "$want" ] || continue
      local p="${d#/proc/}" t
      t="$(awk '{print $22}' "$d/stat" 2>/dev/null)" || break
      { [ -z "$bt" ] || [ "${t:-0}" -lt "$bt" ]; } && { best="$p"; bt="$t"; }
      break
    done
  done 2>/dev/null
  [ -n "$best" ] || { echo "(no live process has it open)"; return 0; }
  echo "held by pid $best cwd=$(readlink "/proc/$best/cwd" 2>/dev/null) $(tr '\0' ' ' < "/proc/$best/cmdline" 2>/dev/null | cut -c1-100)"
}

busy_reason() {
  marker_reason && return 0
  ## A godot running in the fold tree IS the chain or gate, marker or not — so a missing marker
  ## cannot turn a running gate into FREE (cowir-autogrind: it said FREE beside the .692 chain).
  ## EXCEPT struktured's own game: launch.sh starts it as bare `godot &` from this very tree, so
  ## while he plays, every lane read BUSY and the whole fleet stalled on his play session.
  ## The discriminator is ARGV LENGTH, not --headless: 5 of 20 real invocations in tools/ omit
  ## --headless (the xvfb screenshot and render-smoke paths), while EVERY automated invocation
  ## passes at least one flag. Argv of exactly 1 is the player and nothing else. An unreadable
  ## argv counts as a gate, so the unknown case still closes the box.
  local p c pid
  PLAYER_PIDS=""
  for p in /proc/[0-9]*; do
    [ "$(readlink "$p/exe" 2>/dev/null)" = "$ENGINE_EXE" ] || continue
    c="$(readlink "$p/cwd" 2>/dev/null)"
    pid="${p#/proc/}"
    case "$c" in "$FOLD_TREE"|"$FOLD_TREE"/*) ;; *)
      if in_preview_tree "$c" && is_player "$pid"; then PLAYER_PIDS="${PLAYER_PIDS}${PLAYER_PIDS:+ }$pid"; fi
      continue ;; esac
    if is_player "$pid"; then PLAYER_PIDS="${PLAYER_PIDS}${PLAYER_PIDS:+ }$pid"; continue; fi
    local own; own="$(owner_of "$pid")"
    echo "fold-tree godot running: pid $pid cwd=$c${own:+ (started by $own)}"; return 0
  done
  publish_reason && return 0
  ## ⛔ RE-READ THE MARKERS AFTER THE SCAN. They were read first, then /proc was walked (~4 s on this box), and a hold or
  ## gate that took its marker DURING the walk was missed: this answered FREE about a box that was already held. A test
  ## hook (selftest only) plants a marker at exactly this point.
  [ -n "${BOX_BUSY_TEST_AFTER_SCAN:-}" ] && sh -c "$BOX_BUSY_TEST_AFTER_SCAN"
  marker_reason && return 0
  return 1
}

## A FULL /tmp IS NOT A BUSY BOX, BUT IT REFUSES EVERY PICTURE: xvfb_guard (same env, same floor) blocks Xvfb, and on 12-31 four slots
## learned that one at a time, mid-run. Said on STDERR beside the verdict, never in it: the exit code and the verdict line keep their meaning.
tmp_note() {
  local path="${XVFB_GUARD_PATH:-/tmp}" min_kb="${XVFB_GUARD_MIN_KB:-1048576}" avail_kb
  avail_kb="$(df -Pk "$path" 2>/dev/null | awk 'NR==2{print $4}')"
  case "$avail_kb" in ''|*[!0-9]*) echo "NOTE: cannot read free space of $path; Xvfb pictures may be refused" >&2; return 0 ;; esac
  [ "$avail_kb" -lt "$min_kb" ] && echo "NOTE: $path has $((avail_kb / 1024)) MiB free (< $((min_kb / 1024)) MiB): xvfb_guard refuses pictures; run headless and say PICTURES NOT TAKEN" >&2
  return 0
}

others() {  # other lanes' engines: reported, not judged. With --who, one "pid N in <cwd>, up <elapsed>" per engine instead of the count
  local n=0 p c who=""
  for p in /proc/[0-9]*; do
    [ "$(readlink "$p/exe" 2>/dev/null)" = "$ENGINE_EXE" ] || continue
    c="$(readlink "$p/cwd" 2>/dev/null)"; case "$c" in "$FOLD_TREE"|"$FOLD_TREE"/*) continue ;; esac
    in_preview_tree "$c" && is_player "${p#/proc/}" && continue  # his game in a preview tree is not a lane's engine
    n=$((n+1)); who="${who}${who:+; }pid ${p#/proc/} in ${c:-?}, up $(ps -o etime= -p "${p#/proc/}" 2>/dev/null | tr -d ' ')"
  done
  if [ "${1:-}" = --who ]; then echo "$who"; else echo "$n"; fi
}

if [ "${1:-}" = "--selftest" ]; then  # watch the answer flip, so a FREE is never trusted unseen
  mkdir -p "$(dirname "$0")/../tmp"; T="$(mktemp -d "$(dirname "$0")/../tmp/box_busy_selftest.XXXXXX")"; trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
  fails=0
  ## STAND-INS are killed by their arm, so their lifetime must never decide a verdict: at load ~100 one call outlived a 25 s stand-in
  ## and arm 18a read an empty box (.930 chain). And an arm waits for its stand-in to be UP, not for a fixed second.
  STAY=900
  _until() { local n=0; until "$@"; do [ "$n" -lt 600 ] || return 1; sleep 0.1; n=$((n + 1)); done; }
  _runs() { [ "$(readlink "/proc/$1/exe" 2>/dev/null)" = "$(readlink -f "$2")" ]; }
  _asleep() { [ -n "$(pgrep -P "$1" -x sleep)" ]; }
  _child_asleep() { local k; k="$(pgrep -P "$1" | head -1)"; [ -n "$k" ] && _asleep "$k"; }
  ## ⛔ THE COUNT USED TO BE THE STRING "12/12", WHICH PRINTED ON SUCCESS WHETHER TWELVE ARMS RAN OR
  ## NONE. I added arm 12 and updated that literal in ONE edit, ran it, and read my own string back
  ## as proof the arm was wired (@cowir-music, 2026-10-27, on the first run of this selftest by
  ## anything but my own hand). Arm 12 was in fact reached -- it RED on its first run, which a
  ## literal cannot fake -- but reach rested on that historical accident rather than on the run.
  ## `Scripts == authored` applied one level down: count arms as they run, check the derived total,
  ## print the derived number.
  ##
  ## ⚠️ THE UNIT IS AN ARM, NOT AN ASSERTION, AND THAT IS A REAL LIMIT: the 12 arms hold 21 `FAIL:`
  ## sites, so a check dropped from INSIDE an arm still passes this. Stated rather than implied --
  ## the grouping into arms is a judgement the output cannot settle, which is half of why the old
  ## literal went unexamined for so long.
  arms=0
  EXPECT_ARMS=25
  ## every arm reads a SCRATCH GUT lock: the real one is held by any seat or flock run, and must not colour these answers
  export BOX_GUT_LOCK="$T/gut.lock"
  A() { arms=$((arms + 1)); }
  A  # arm 1  nothing set -> FREE
  BOX_MARKER="$T/m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" >/dev/null || { echo "FAIL: not FREE with nothing set"; fails=1; }
  A  # arm 2  live marker -> BUSY
  printf 'pid=%s\n' "$$" > "$T/m"
  out="$(BOX_MARKER="$T/m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0")"
  case "$out" in "BUSY: fold chain/gate running"*) ;; *) echo "FAIL: a live marker did not read BUSY for THAT reason: $out"; fails=1 ;; esac
  A  # arm 3  dead marker does not block
  printf 'pid=999999\n' > "$T/m"
  BOX_MARKER="$T/m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" >/dev/null 2>&1 || { echo "FAIL: a dead marker blocked"; fails=1; }
  A  # arm 4  publish in flight -> BUSY, named
  rm -f "$T/m"; mkdir -p "$T/d/v3.33.0-alpha"; : > "$T/d/v3.33.0-alpha/publish.log"
  out="$(BOX_MARKER="$T/m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0")"
  case "$out" in "BUSY: publish in flight: v3.33.0-alpha") ;; *) echo "FAIL: a publish in flight did not read BUSY naming its tag: $out"; fails=1 ;; esac
  A  # arm 5  dead publish.pid does not block
  echo 999999 > "$T/d/v3.33.0-alpha/publish.pid"
  BOX_MARKER="$T/m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" >/dev/null 2>&1 || { echo "FAIL: a dead publish.pid blocked"; fails=1; }
  ## ARM 6 — THE REGRESSION ARM. DEPLOY_DIR used to name ONE publisher, so a publish from any
  ## other lane's worktree read FREE. This arm takes the GLOB path (DEPLOY_DIR empty) and plants a
  ## marker in a lane that is not the old hardcoded one; it also pins that the lane is NAMED, since
  ## a BUSY you cannot attribute is a BUSY nobody can clear.
  A  # arm 6  another lane via the GLOB
  mkdir -p "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha"
  : > "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha/publish.log"
  out="$(DEPLOY_DIR= DEPLOY_GLOB="$T/lanes/*/tmp/_detached" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0")"
  case "$out" in
    "BUSY: publish in flight: v3.33.0-alpha (from some-other-lane)") ;;
    *) echo "FAIL: a publish in ANOTHER lane's worktree did not read BUSY naming that lane: $out"; fails=1 ;;
  esac
  ## and the glob must not invent a publish where none is in flight
  : > "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha/publish.ec"
  DEPLOY_DIR= DEPLOY_GLOB="$T/lanes/*/tmp/_detached" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" >/dev/null 2>&1 \
    || { echo "FAIL: a FINISHED publish (ec present) still blocked under the glob"; fails=1; }
  ## ARMS 7-10 — the two one-source modes the fold templates call. --publish must see the SAME
  ## lane-glob publish arm 6 sees, and must not see a finished or dead one.
  A  # arm 7  --publish sees it
  rm -f "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha/publish.ec"
  out="$(DEPLOY_DIR= DEPLOY_GLOB="$T/lanes/*/tmp/_detached" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --publish)"; e=$?
  { [ "$e" = 0 ] && [ "$out" = "publish in flight: v3.33.0-alpha (from some-other-lane)" ]; } \
    || { echo "FAIL: --publish did not report another lane's publish (ec=$e): $out"; fails=1; }
  A  # arm 8  --publish ignores a dead pid
  echo 999999 > "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha/publish.pid"
  DEPLOY_DIR= DEPLOY_GLOB="$T/lanes/*/tmp/_detached" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --publish >/dev/null 2>&1 \
    && { echo "FAIL: --publish reported a publish whose pid is dead"; fails=1; }
  ## ... and --publish ignores the fold marker: the chain asks it while HOLDING that marker.
  A  # arm 9  --publish ignores the fold marker
  rm -f "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha/publish.pid"
  : > "$T/lanes/some-other-lane/tmp/_detached/v3.33.0-alpha/publish.ec"; printf 'pid=%s\n' "$$" > "$T/m"
  DEPLOY_DIR= DEPLOY_GLOB="$T/lanes/*/tmp/_detached" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --publish >/dev/null 2>&1 \
    && { echo "FAIL: --publish read the fold marker as a publish (the chain would wait on itself)"; fails=1; }
  ## --marker: the default derives from FOLD_TREE (one literal), and an explicit BOX_MARKER wins.
  A  # arm 10 --marker derives and is overridable
  out="$(env -u BOX_MARKER FOLD_TREE="$T/ft" "$0" --marker)"
  [ "$out" = "$T/ft/tmp/BOX_BUSY" ] || { echo "FAIL: --marker default not derived from FOLD_TREE: $out"; fails=1; }
  out="$(BOX_MARKER="$T/x" FOLD_TREE="$T/ft" "$0" --marker)"
  [ "$out" = "$T/x" ] || { echo "FAIL: --marker ignored an explicit BOX_MARKER: $out"; fails=1; }
  ## ARM 11 — THE SHIPPED DEFAULT. Arms 1-10 all override DEPLOY_GLOB, so a typo in its default
  ## passed 10/10 while the scan read FREE beside every publish. This arm must run UNOVERRIDDEN to
  ## mean anything: it asks the real filesystem whether the default names at least one real dir.
  A  # arm 11 the SHIPPED default, unoverridden
  out="$(env -u DEPLOY_DIR -u DEPLOY_GLOB "$0" --roots)" \
    || { echo "FAIL: the shipped DEPLOY_GLOB default names no existing _detached dir (the scan would read FREE beside any publish): $out"; fails=1; }
  ## ... and an existing dir is not enough: a typo'd tmp/_detached -> tmp/detached passed the line
  ## above, because that dir exists too. So the default must also MATCH where _logdir writes. The
  ## shapes come from publish_detached.sh's OWN _logdir, driven down both branches, not a hand copy;
  ## the legacy shape is listed by hand because no current producer writes it.
  dflt="$(env -u DEPLOY_GLOB bash -c 'eval "$(command grep -m1 "^DEPLOY_GLOB=" "$1")"; printf "%s" "$DEPLOY_GLOB"' _ "$0")"
  pd="$(dirname "$0")/publish_detached.sh"
  shapes="$(bash -c 'eval "$(sed -n "/^_logdir() {/,/^}/p" "$1")"; declare -F _logdir >/dev/null || exit 9
                     dirname "$(_logdir v /home/struktured/projects/some-lane/tmp/pub1)"
                     dirname "$(_logdir v /home/struktured/projects/some-lane)"' _ "$pd")" \
    || { echo "FAIL: could not drive _logdir from $pd, so where publishes write is unknown"; fails=1; }
  [ "$(printf '%s\n' "$shapes" | command grep -c '^/')" = 2 ] \
    || { echo "FAIL: _logdir did not return two absolute dirs: $shapes"; fails=1; }
  for shape in $shapes /home/struktured/projects/some-lane/tmp/detached; do
    hit=0; set -f; for g in $dflt; do case "$shape" in $g) hit=1 ;; esac; done; set +f  # patterns, not paths
    [ "$hit" = 1 ] || { echo "FAIL: the shipped DEPLOY_GLOB ($dflt) does not cover $shape, a dir a publish writes"; fails=1; }
  done
  ## and the lane is NAMED for the second shape too
  mkdir -p "$T/l2/root-lane/tmp/detached/v3.33.0-alpha"; : > "$T/l2/root-lane/tmp/detached/v3.33.0-alpha/publish.log"
  out="$(DEPLOY_DIR= DEPLOY_GLOB="$T/l2/*/tmp/detached" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --publish)"
  [ "$out" = "publish in flight: v3.33.0-alpha (from root-lane)" ] || { echo "FAIL: a tmp/detached publish was not named with its lane: $out"; fails=1; }
  ## ARM 12 — --others, BOTH directions, with `sleep` standing in for the engine so the arm needs no
  ## godot. The fold chain now WAITS on this answer, so a mode that could only ever say FREE would
  ## silently restore the overlap it was added to prevent — and a negative is not evidence until the
  ## answer has been watched flipping to YES.
  ##
  ## ⛔ RESOLVE the stand-in: /usr/bin/sleep is a symlink to uutils (/usr/lib/cargo/bin/coreutils/
  ## sleep) and /proc/<pid>/exe reads the RESOLVED target, so comparing against /usr/bin/sleep can
  ## never match and this arm failed on its first run. A real godot is not a symlink — its exe reads
  ## /usr/bin/godot directly, measured — so production was never affected, only the control.
  ## And a UNIQUE COPY, because the resolved path is shared: every `sleep` on the box runs
  ## /usr/lib/cargo/bin/coreutils/sleep, including this file's own waiters, so the arm read
  ## "engines up: 4" with no stand-in started at all. The basename stays `sleep` because uutils is a
  ## multicall binary that dispatches on argv[0].
  A  # arm 12 --others, both directions
  mkdir -p "$T/bin"; cp "$(readlink -f /usr/bin/sleep)" "$T/bin/sleep"
  STANDIN="$T/bin/sleep"
  out="$(BOX_BUSY_ENGINE="$STANDIN" DEPLOY_DIR="$T/d" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --others)"; e=$?
  [ "$e" = 1 ] || { echo "FAIL: --others reported busy with no stand-in engine: $out"; fails=1; }
  "$STANDIN" "$STAY" & SLEEPER=$!
  _until _runs "$SLEEPER" "$STANDIN"
  out="$(BOX_BUSY_ENGINE="$STANDIN" DEPLOY_DIR="$T/d" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --others)"; e=$?
  case "$out" in *"pid $SLEEPER in "*) ;; *) echo "FAIL: --others did not name the stand-in engine (pid $SLEEPER): $out"; fails=1 ;; esac
  case "$out" in "other lanes' engines up: "*) [ "$e" = 0 ] || { echo "FAIL: --others printed a count but exited $e"; fails=1; } ;;
                 *) echo "FAIL: --others did not see a running stand-in engine (ec=$e): $out"; fails=1 ;; esac
  kill "$SLEEPER" 2>/dev/null; wait "$SLEEPER" 2>/dev/null
  out="$(BOX_BUSY_ENGINE="$STANDIN" DEPLOY_DIR="$T/d" BOX_MARKER="$T/m" FOLD_TREE="$T/none" "$0" --others)"; e=$?
  [ "$e" = 1 ] || { echo "FAIL: --others still busy after the stand-in engine exited: $out"; fails=1; }

  ## The player/gate split. DEPLOY_GLOB is isolated too: publish_reason runs AFTER the engine
  ## loop, so a real publish in flight would make the FREE arm fail for an unrelated reason.
  ## The blocker is a copy of `cat` on a fifo because it is the one long-lived process whose argv
  ## is exactly 1 — `sleep` needs an argument, which is the very thing under test.
  A  # arm 13 a bare-argv engine in the fold tree is the PLAYER: FREE, and NAMED
  ## T is RELATIVE (mktemp under dirname $0), so the stand-in path must be absolutised before any
  ## `cd` — and the marker must be a path NO earlier arm has written, or its live pid answers first.
  TA="$(cd "$T" && pwd)"
  mkdir -p "$TA/bin" "$TA/fold"
  cp "$(readlink -f /usr/bin/cat)" "$TA/bin/cat"
  mkfifo "$TA/fifo"
  ( cd "$TA/fold" && exec "$TA/bin/cat" ) < "$TA/fifo" & PLAYER=$!
  exec 9> "$TA/fifo"
  _until _runs "$PLAYER" "$TA/bin/cat"
  PENV=(BOX_BUSY_ENGINE="$TA/bin/cat" DEPLOY_DIR="$TA/d" DEPLOY_GLOB="$TA/none" BOX_MARKER="$TA/m_player_none" FOLD_TREE="$TA/fold")
  out="$(env "${PENV[@]}" "$0")"; e=$?
  [ "$e" = 0 ] || { echo "FAIL arm13: a bare-argv engine in the fold tree read BUSY (ec=$e): $out"; fails=1; }
  case "$out" in *"a player instance, not a gate"*) ;; *) echo "FAIL arm13b: FREE did not name the player: $out"; fails=1 ;; esac
  "$0" --is-player "$PLAYER" || { echo "FAIL arm13c: --is-player said no to a bare-argv engine"; fails=1; }
  kill "$PLAYER" 2>/dev/null; wait "$PLAYER" 2>/dev/null

  A  # arm 14 THE CONTROL: same binary, ONE flag, same tree -> BUSY. Without it arm 13 passes for
     #        any reason at all, including a scan that never saw the process.
  ( cd "$TA/fold" && exec "$TA/bin/cat" -u ) < "$TA/fifo" & GATE=$!
  _until _runs "$GATE" "$TA/bin/cat"
  out="$(env "${PENV[@]}" "$0")"; e=$?
  [ "$e" = 1 ] || { echo "FAIL arm14: a FLAGGED engine in the fold tree read FREE (ec=$e) — the player skip is too wide: $out"; fails=1; }
  case "$out" in *"fold-tree godot running"*) ;; *) echo "FAIL arm14b: BUSY did not name the fold-tree engine: $out"; fails=1 ;; esac
  "$0" --is-player "$GATE" && { echo "FAIL arm14c: --is-player said yes to a flagged engine"; fails=1; }
  kill "$GATE" 2>/dev/null; wait "$GATE" 2>/dev/null
  exec 9>&-

  A  # arm 15 the PREVIEW player: argv fixtures through the same predicate the scan and --is-player use.
     #        Each case is the argv a real process carried; the -s case is the shape of cowir-main's
     #        bare GUT run from tmp/preview760 on 2026-11-02 (main 21546), which must stay a GATE.
  ## Fixtures live under a FAKE fold tree ($TA/fold, as arms 13/14), so the preview rule is exercised
  ## against FOLD_TREE and never against the real cowir-main.
  mkdir -p "$TA/fold/tmp/preview760" "$TA/fold/tmp/preview760/sub" "$TA/fold/tmp/notpreview" "$TA/lanes/cowir-sprites" "$TA/pv/cwd"
  ln -s "$TA/lanes/cowir-sprites" "$TA/fold/tmp/preview999"   # a "preview" that is really a lane tree
  ln -s "$TA/fold/tmp/preview760" "$TA/pv/cwd/rel"
  _argv() { local f="$TA/pv/argv.$1"; shift; : > "$f"; local x; for x in "$@"; do printf '%s\0' "$x" >> "$f"; done; printf '%s' "$f"; }
  _pl() { # label want(yes|no) argv...
    local label="$1" want="$2" f got; shift 2; f="$(_argv "$label" "$@")"
    if FOLD_TREE="$TA/fold" argv_is_player "$f" "$TA/pv/cwd"; then got=yes; else got=no; fi
    [ "$got" = "$want" ] || { echo "FAIL arm15 $label: player=$got, want $want (argv: $*)"; fails=1; }
  }
  ## The engine name comes from a variable: these lines are argv DATA for the predicate, and a literal
  ## `godot --` in command position is what check_user_data_sandboxed.py (rightly) reads as a launch.
  G=godot
  _pl bare            yes "$G"
  _pl preview_abs     yes "$G" --path "$TA/fold/tmp/preview760"
  _pl preview_sub     yes "$G" --path "$TA/fold/tmp/preview760/sub"
  _pl preview_rel     yes "$G" --path rel
  _pl lane_tree       no  "$G" --path "$TA/lanes/cowir-sprites"
  _pl fold_root       yes "$G" --path "$TA/fold"
  mkdir -p "$TA/pv/foldcwd"; ln -sfn "$TA/fold" "$TA/pv/foldcwd/f"
  _pl_cwd() { local label="$1" want="$2" cwd="$3" f got; shift 3; f="$(_argv "$label" "$@")"
    if FOLD_TREE="$TA/fold" argv_is_player "$f" "$cwd"; then got=yes; else got=no; fi
    [ "$got" = "$want" ] || { echo "FAIL arm15 $label: player=$got, want $want (cwd $cwd, argv: $*)"; fails=1; }; }
  _pl_cwd fold_root_dot   yes "$TA/fold" "$G" --path .
  _pl_cwd fold_sub_dot    no  "$TA/fold/tmp/notpreview" "$G" --path .
  _pl_cwd fold_root_flags no  "$TA/fold" "$G" --path . --headless
  _pl fold_tmp_other  no  "$G" --path "$TA/fold/tmp/notpreview"
  _pl preview_symlink_to_lane no "$G" --path "$TA/fold/tmp/preview999"
  _pl preview_missing no  "$G" --path "$TA/fold/tmp/preview404"
  _pl preview_empty   no  "$G" --path ""
  _pl path_no_dir     no  "$G" --path
  _pl gut_from_tree   no  "$G" --path "$TA/fold/tmp/preview760" -s addons/gut/gut_cmdln.gd
  _pl headless_first  no  "$G" --headless --path "$TA/fold/tmp/preview760"
  _pl other_flag      no  "$G" --rendering-driver "$TA/fold/tmp/preview760"
  : > "$TA/pv/argv.empty"
  FOLD_TREE="$TA/fold" argv_is_player "$TA/pv/argv.empty" "$TA/pv/cwd" && { echo "FAIL arm15 empty: an empty cmdline read as a player"; fails=1; }
  FOLD_TREE="$TA/fold" argv_is_player "$TA/pv/argv.gone" "$TA/pv/cwd" && { echo "FAIL arm15 gone: an unreadable cmdline read as a player"; fails=1; }

  A  # arm 16  a HELD slot reads BUSY, names its lane; a dead one does not block
  sleep "$STAY" & hp=$!
  printf 'pid=%s\nlane=cowir-zz\nwhat=slot.sh\nsince=00:00:00Z\n' "$hp" > "$T/slot"
  out="$(BOX_SLOT_MARKER="$T/slot" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0")"; e=$?
  case "$e/$out" in "1/BUSY: slot cowir-zz running"*) ;; *) echo "FAIL arm16a: a live slot marker did not read BUSY naming its lane (ec=$e): $out"; fails=1 ;; esac
  kill "$hp" 2>/dev/null; wait "$hp" 2>/dev/null
  BOX_SLOT_MARKER="$T/slot" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" >/dev/null 2>&1 || { echo "FAIL arm16b: a dead slot marker blocked"; fails=1; }
  A  # arm 17  the holder's OWN descendants still read free (a slot's steps ask box_busy first)
  printf 'pid=%s\nlane=cowir-zz\n' "$$" > "$T/slot"
  BOX_SLOT_MARKER="$T/slot" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" >/dev/null 2>&1 || { echo "FAIL arm17: a process inside its own hold read BUSY"; fails=1; }
  A  # arm 18  another lane's engine with no hold: exit 0, and never the bare word FREE
  ## the stand-in keeps the NAME sleep: on this box coreutils is one multi-call binary that dispatches on argv[0], so a copy
  ## named anything else exits "function/utility not found" at once (my first arm 18 read FREE for that reason)
  "$STANDIN" "$STAY" & ep=$!; _until _runs "$ep" "$STANDIN"
  out="$(BOX_BUSY_ENGINE="$STANDIN" BOX_SLOT_MARKER="$T/none.s" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0")"; e=$?
  kill "$ep" 2>/dev/null; wait "$ep" 2>/dev/null
  case "$e/$out" in "0/NO GATE/PUBLISH/HELD SLOT (lanes' godot up: 1;"*) ;; *) echo "FAIL arm18a: an unheld lane engine was not reported as such (ec=$e): $out"; fails=1 ;; esac
  out="$(BOX_BUSY_ENGINE="$STANDIN" BOX_SLOT_MARKER="$T/none.s" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0")"
  case "$out" in "FREE (other lanes' godot up: 0)") ;; *) echo "FAIL arm18b: with no engine up it did not read plain FREE: $out"; fails=1 ;; esac

  A  # arm 20  his game in a PREVIEW tree (a sibling of the fold tree) is named as his, never counted as a lane's engine;
     #         an engine WITH arguments in that same tree is still counted
  ## a player is argv of exactly 1, so the stand-in is a copy of the multi-call binary named `cat`, blocked on a fifo
  TA="$(cd "$T" && pwd)"   # this arm changes directory, so it needs the absolute path
  mkdir -p "$TA/pv/cowir-preview1" "$TA/pv/cowir-zz" "$TA/catbin"; cp "$(readlink -f "$(command -v cat)")" "$TA/catbin/cat"; mkfifo "$TA/pv/fifo"
  exec 9<>"$TA/pv/fifo"
  PE=(BOX_BUSY_ENGINE="$TA/catbin/cat" BOX_SLOT_MARKER="$TA/none.s" BOX_MARKER="$TA/none.m" DEPLOY_DIR="$TA/d" FOLD_TREE="$TA/pv/cowir-zz")
  (cd "$TA/pv/cowir-preview1" && exec "$TA/catbin/cat" <&9) & pp=$!; _until _runs "$pp" "$TA/catbin/cat"
  out="$(env "${PE[@]}" "$0")"; e=$?
  case "$e/$out" in "0/FREE (struktured's game is up: pid $pp "*"other lanes' godot up: 0)") ;; *) echo "FAIL arm20a: a player in a preview tree was not named as his (ec=$e): $out"; fails=1 ;; esac
  env "${PE[@]}" "$0" --others >/dev/null; e=$?
  [ "$e" = 1 ] || { echo "FAIL arm20b: --others counted his preview game as a lane's engine (ec=$e, want 1)"; fails=1; }
  kill "$pp" 2>/dev/null; wait "$pp" 2>/dev/null
  (cd "$TA/pv/cowir-preview1" && exec "$TA/catbin/cat" - <&9) & pp=$!; _until _runs "$pp" "$TA/catbin/cat"   # CONTROL: the same binary and tree, WITH an argument
  out="$(env "${PE[@]}" "$0")"
  case "$out" in "NO GATE/PUBLISH/HELD SLOT (lanes' godot up: 1;"*) ;; *) echo "FAIL arm20c: an engine with arguments in a preview tree was not counted: $out"; fails=1 ;; esac
  kill "$pp" 2>/dev/null; wait "$pp" 2>/dev/null
  (cd "$TA/pv" && exec "$TA/catbin/cat" <&9) & pp=$!; _until _runs "$pp" "$TA/catbin/cat"                     # CONTROL: player-shaped, but NOT in a preview tree
  out="$(env "${PE[@]}" "$0")"
  case "$out" in "NO GATE/PUBLISH/HELD SLOT (lanes' godot up: 1;"*) ;; *) echo "FAIL arm20d: a bare engine outside any preview tree was waved through as his: $out"; fails=1 ;; esac
  kill "$pp" 2>/dev/null; wait "$pp" 2>/dev/null; exec 9>&-

  A  # arm 21  a slot marker taken DURING the /proc walk still reads BUSY (the hook plants it right after the scan)
  sleep "$STAY" & lp=$!
  out="$(BOX_BUSY_TEST_AFTER_SCAN="printf 'pid=$lp\\nlane=cowir-late\\n' > '$T/late.s'" BOX_SLOT_MARKER="$T/late.s" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" 2>"$T/late.err")"; e=$?
  case "$e/$out" in "1/BUSY: slot cowir-late running"*) ;; *) echo "FAIL arm21a: a marker taken mid-scan was missed (ec=$e): $out"; fails=1 ;; esac
  rm -f "$T/late.s"
  out="$(BOX_BUSY_TEST_AFTER_SCAN="true" BOX_SLOT_MARKER="$T/late.s" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none" "$0" 2>"$T/late.err")"; e=$?
  [ "$e" = 0 ] || { echo "FAIL arm21b: CONTROL: with the hook planting nothing it did not read free (ec=$e): $out"; fails=1; }
  kill "$lp" 2>/dev/null; wait "$lp" 2>/dev/null

  A  # arm 24  an outside GUT flock holder reads BUSY naming it; released reads free; held by our OWN ancestor reads free
  G=(BOX_SLOT_MARKER="$T/none.s" BOX_MARKER="$T/none.m" DEPLOY_DIR="$T/d" FOLD_TREE="$T/none")
  ## -o: the holder is flock ALONE (its sleep child does not inherit the fd), so killing flock releases the lock
  flock -o "$T/gut.lock" sleep "$STAY" & gp=$!
  n=0; until awk '$2 == "FLOCK"' /proc/locks | command grep -a -q " $gp "; do [ "$n" -lt 600 ] || break; sleep 0.1; n=$((n + 1)); done
  out="$(env "${G[@]}" "$0" 2>/dev/null)"; e=$?
  case "$e/$out" in "1/BUSY: GUT lock held ($T/gut.lock): pid $gp "*) ;; *) echo "FAIL arm24a: a held GUT lock did not read BUSY naming its pid $gp (ec=$e): $out"; fails=1 ;; esac
  pkill -P "$gp" sleep 2>/dev/null; kill "$gp" 2>/dev/null; wait "$gp" 2>/dev/null
  env "${G[@]}" "$0" >/dev/null 2>&1 || { echo "FAIL arm24b: a released GUT lock still blocked"; fails=1; }
  out="$(env "${G[@]}" flock -n "$T/gut.lock" "$0" 2>&1)"; e=$?
  [ "$e" = 0 ] || { echo "FAIL arm24c: a process under its own flock read BUSY (ec=$e): $out"; fails=1; }
  ## arm 24d: the flock(1) that took the lock exits and its child keeps the fd: BUSY names the LIVE child, not the dead pid
  mkdir -p "$T/held"; TA="$(cd "$T" && pwd)"; ( cd "$TA/held" && exec flock "$TA/gut.lock" bash -c "sleep $STAY & wait" ) & hp=$!
  n=0; until awk '$2 == "FLOCK"' /proc/locks | command grep -a -q " $hp "; do [ "$n" -lt 600 ] || break; sleep 0.1; n=$((n + 1)); done
  hc="$(pgrep -P "$hp" | head -1)"; kill -STOP "$hp" 2>/dev/null
  out="$(env "${G[@]}" "$0" 2>/dev/null)"; e=$?
  case "$e/$out" in "1/BUSY: GUT lock held ($T/gut.lock): pid $hp "*) ;; *) echo "FAIL arm24d: CONTROL: a live holder was not named first (ec=$e): $out"; fails=1 ;; esac
  kill -CONT "$hp" 2>/dev/null
  if [ -n "$hc" ]; then
    gc="$(pgrep -P "$hc" | head -1)"; kill -9 "$hp" 2>/dev/null; wait "$hp" 2>/dev/null
    _until _asleep "${gc:-$hc}" 2>/dev/null || true
    out="$(env "${G[@]}" "$0" 2>/dev/null)"; e=$?
    case "$e/$out" in "1/BUSY: GUT lock held ($T/gut.lock): pid "*"(exited) held by pid "*" cwd=$TA/held "*) ;; *) echo "FAIL arm24e: an exited holder's live child was not named with its folder (ec=$e): $out"; fails=1 ;; esac
    pkill -P "$hc" 2>/dev/null; kill "$hc" 2>/dev/null
  else echo "FAIL arm24e: no child under the held flock to test with"; fails=1; fi
  A  # arm 19  the tool that WRITES the slot marker passes its own selftest against THIS box_busy (so the pair cannot drift)
  if [ -x "$(dirname "$0")/box_hold.sh" ]; then
    hs="$(BOX_HOLD_BUSY="$(cd "$(dirname "$0")" && pwd)/box_busy.sh" "$(dirname "$0")/box_hold.sh" --selftest 2>&1)" \
      || { echo "FAIL arm19: tools/box_hold.sh --selftest failed: $(printf '%s' "$hs" | tail -3)"; fails=1; }
  else echo "FAIL arm19: tools/box_hold.sh is missing or not executable beside box_busy.sh"; fails=1; fi

  A  # arm 22  a busy engine names WHO started it: a gut-lock wrapper, a fold chain, and nothing for an unknown parent
  mkdir -p "$T/own"; printf 'sleep %s\n' "$STAY" > "$T/own/gut-wrapper.sh"; printf 'sleep %s\n' "$STAY" > "$T/own/tmp_chain.sh"
  bash "$T/own/gut-wrapper.sh" & ow=$!
  ( cd "$T/own" && mkdir -p tmp && cp tmp_chain.sh tmp/chain999.sh && exec bash tmp/chain999.sh ) & oc=$!
  ( sleep "$STAY" & echo $! > "$T/own/plain.pid" ); on="$(cat "$T/own/plain.pid")"  # orphaned to init: no ancestor of ours to match
  _until _asleep "$ow"; _until _asleep "$oc"
  ow_c="$(pgrep -P "$ow" | head -1)"; oc_c="$(pgrep -P "$oc" | head -1)"
  out="$("$0" --owner "${ow_c:-0}")"; case "$out" in *"cowir-gut.lock run"*) ;; *) echo "FAIL arm22a: a gut-wrapper child was not named: '$out'"; fails=1 ;; esac
  out="$("$0" --owner "${oc_c:-0}")"; case "$out" in "cowir-main fold chain") ;; *) echo "FAIL arm22b: a chain child was not named: '$out'"; fails=1 ;; esac
  out="$("$0" --owner "$on")"; [ -z "$out" ] || { echo "FAIL arm22c: CONTROL: a plain child was given an owner: '$out'"; fails=1; }
  kill "$ow" "$oc" "$on" $ow_c $oc_c 2>/dev/null; wait "$ow" "$oc" "$on" 2>/dev/null

  A  # arm 23  run_tests.sh <file> is named a test run, bare run_tests.sh the whole suite (a gate's shape), and under a chain the chain
  mkdir -p "$T/rt/tools" "$T/rt/tmp"; printf 'sleep %s\n' "$STAY" > "$T/rt/tools/run_tests.sh"; printf 'bash tools/run_tests.sh\n' > "$T/rt/tmp/chain998.sh"
  # 23a/23c are ORPHANED to init (as arm 22c's control is): their verdict must not depend on who runs this selftest.
  # As our own children they inherited our ancestry, and inside a fold chain the walk found the REAL chain (.876 pre-gate red).
  rtd="$(cd "$T/rt" && pwd)"  # absolute: $T is relative when this script is called by a relative path, and we cd below
  ( cd "$rtd" && { bash tools/run_tests.sh res://test/unit/x.gd & echo $! > "$rtd/rr.pid"; } ); rr="$(cat "$rtd/rr.pid")"
  ( cd "$rtd" && { bash tools/run_tests.sh & echo $! > "$rtd/rs.pid"; } ); rs="$(cat "$rtd/rs.pid")"
  ( cd "$T/rt" && exec bash tmp/chain998.sh ) & rc=$!
  _until _asleep "$rr"; _until _asleep "$rs"; _until _child_asleep "$rc"
  rr_c="$(pgrep -P "$rr" | head -1)"; rs_c="$(pgrep -P "$rs" | head -1)"; rc_r="$(pgrep -P "$rc" | head -1)"; rc_c="$(pgrep -P "${rc_r:-0}" | head -1)"
  out="$("$0" --owner "${rr_c:-0}")"; case "$out" in "tools/run_tests.sh with file args and no fold chain"*) ;; *) echo "FAIL arm23a: a run_tests.sh <file> child was not named as a test run: '$out'"; fails=1 ;; esac
  out="$("$0" --owner "${rs_c:-0}")"; case "$out" in "tools/run_tests.sh with NO file args"*) ;; *) echo "FAIL arm23c: a whole-suite run_tests.sh (a gate's shape) was not named as one: '$out'"; fails=1 ;; esac
  out="$("$0" --owner "${rc_c:-0}")"; case "$out" in "cowir-main fold chain") ;; *) echo "FAIL arm23b: run_tests.sh under a chain was not named as the chain: '$out'"; fails=1 ;; esac
  kill "$rr" "$rs" "$rc" $rr_c $rs_c $rc_r $rc_c 2>/dev/null; wait "$rc" 2>/dev/null

  A  # arm 25 a /tmp under the picture floor is NOTED on stderr; the verdict line and exit code do not change
  e1="$(XVFB_GUARD_PATH="$T" XVFB_GUARD_MIN_KB=999999999999 BOX_MARKER="$T/m25" DEPLOY_DIR="$T/d25" FOLD_TREE="$T/none" "$0" 2>&1 >/dev/null)"
  o1="$(XVFB_GUARD_PATH="$T" XVFB_GUARD_MIN_KB=999999999999 BOX_MARKER="$T/m25" DEPLOY_DIR="$T/d25" FOLD_TREE="$T/none" "$0" 2>/dev/null)"; c1=$?
  e0="$(XVFB_GUARD_PATH="$T" XVFB_GUARD_MIN_KB=0 BOX_MARKER="$T/m25" DEPLOY_DIR="$T/d25" FOLD_TREE="$T/none" "$0" 2>&1 >/dev/null)"
  case "$e1" in "NOTE: $T has "*"xvfb_guard refuses pictures"*) ;; *) echo "FAIL arm25a: a /tmp under the floor was not NOTED: '$e1'"; fails=1 ;; esac
  case "$o1" in ""|*NOTE:*) echo "FAIL arm25b: the note leaked into the verdict line, or there was none: '$o1'"; fails=1 ;; esac
  [ "$c1" = 0 ] || { echo "FAIL arm25c: a full /tmp changed the exit code to $c1"; fails=1; }
  [ -z "$e0" ] || { echo "FAIL arm25d: a /tmp above the floor was noted anyway: '$e0'"; fails=1; }

  [ "$arms" = "$EXPECT_ARMS" ] \
    || { echo "FAIL: $arms of $EXPECT_ARMS arms ran — one was dropped, never wired, or an earlier arm exited"; fails=1; }
  [ "$fails" = 0 ] && echo "box_busy selftest: $arms/$EXPECT_ARMS arms ran, every assertion held"
  exit "$fails"
fi

case "${1:-}" in
  "") ;;
  --wait) case "${2:-}" in ''|*[!0-9]*) echo "usage: tools/box_busy.sh [--wait SECONDS | --publish | --marker | --roots]" >&2; exit 2 ;; esac ;;
  --publish) publish_reason; exit $? ;;
  ## ⛔ others() is "reported, not judged" for a HUMAN reading FREE, but the fold chain needs it as a
  ## DECISION: it waits for an in-flight publish and ignored other lanes' engines, so a lane that
  ## checked FREE correctly and then ran a 250s sweep got a gate launched into it seconds later
  ## (@cowir-music, 2026-10-26). Neither instrument was wrong — there was no mutual exclusion at all,
  ## only a point-in-time check on each side. Exit 0 = busy, matching --publish.
  ## The player test as a QUESTION, so the gate templates ask it instead of carrying a copy. rungate
  ## had its own godot scan, and it held the .746 gate 35 min on struktured's game after this file
  ## had already learned to tell a player from a gate. Two scans, one fact, and only one was fixed.
  --is-player) [ -n "${2:-}" ] && is_player "$2" && exit 0; exit 1 ;;
  --owner) [ -n "${2:-}" ] && owner_of "$2"; exit 0 ;;
  --others) n="$(others)"; [ "${n:-0}" -gt 0 ] && { echo "other lanes' engines up: $n ($(others --who))"; exit 0; }; exit 1 ;;
  --marker) printf '%s\n' "$BOX_MARKER"; exit 0 ;;
  --slot-marker) printf '%s\n' "$BOX_SLOT_MARKER"; exit 0 ;;
  --gut-lock) printf '%s\n' "$GUT_LOCK"; exit 0 ;;
  --roots) n=0; for r in $(deploy_roots); do [ -d "$r" ] && { echo "$r"; n=$((n+1)); }; done
           [ "$n" -gt 0 ] || { echo "no existing dir in: $(deploy_roots)"; exit 1; }; exit 0 ;;
  *) echo "usage: tools/box_busy.sh [--wait SECONDS | --publish | --marker | --roots]" >&2; exit 2 ;;
esac

tmp_note
if [ "${1:-}" = "--wait" ]; then
  ## The bound sits in the loop condition, where check_polling_bounded can read it (.693 pre-gate).
  waited=0
  while [ "$waited" -lt "$2" ]; do
    r="$(busy_reason)" || { echo "FREE"; exit 0; }
    sleep 20
    waited=$(( waited + 20 ))
  done
  if r="$(busy_reason)"; then echo "BUSY (gave up after ${2}s): $r"; exit 1; fi
  echo "FREE"; exit 0
fi

if r="$(busy_reason)"; then echo "BUSY: $r"; exit 1; fi
## busy_reason ran in a subshell above, so re-derive PLAYER_PIDS here rather than read a variable
## that cannot have crossed back. Named, not silent: a FREE beside a running engine must say why.
busy_reason >/dev/null || true
_n="$(others)"
## The last look, after every /proc walk on this path (busy_reason twice, others once): a marker taken since is BUSY.
if r="$(marker_reason 2>/dev/null)"; then echo "BUSY: $r"; exit 1; fi
if [ -n "${PLAYER_PIDS:-}" ]; then
  echo "FREE (struktured's game is up: pid $PLAYER_PIDS — a player instance, not a gate; other lanes' godot up: ${_n:-0})"; exit 0
fi
## Never a bare FREE beside another lane's engine (main 23935): the verdict covers a gate, a publish and a HELD slot; an
## engine in a lane tree with no hold is reported, not judged, and the reader is told what that means. Exit 0 either way:
## callers decide on the exit code, and --others is the mode that judges engines.
if [ "${_n:-0}" -gt 0 ]; then
  echo "NO GATE/PUBLISH/HELD SLOT (lanes' godot up: $_n; an unheld slot may be running: the channel RELEASE is the gate, and tools/box_hold.sh makes a slot visible here)"; exit 0
fi
echo "FREE (other lanes' godot up: 0)"; exit 0
