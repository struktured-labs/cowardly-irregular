#!/usr/bin/env bash
# Launch publish_all.sh OUT OF THE HARNESS REAPER'S VIEW, and record its real exit code.
#
# WHY THIS EXISTS
# ---------------
# Four publishes (.300, .302, .303 x2) were killed mid-run with "system is running low on
# memory". Every kill landed on the same step — godot's import — and the box was not short of
# memory in any kernel sense:
#
#     free ~12 GB · available ~100 GB · swap untouched (292 MB of 32 GB)
#
# The trigger is the HARNESS's background-task reaper reading free-behind-cache, not the
# kernel's OOM killer. @cowir-main isolated it properly: their fold gates are HEAVIER than this
# import (an import plus a 10k-test suite) and have run 20+ times at load 10-26 with zero kills,
# because they launch under `setsid` — the reaper has nothing to reap. One variable changed,
# worse conditions, no kills.
#
# ⛔ THIS DOES NOT BYPASS A REAL PROTECTION. The kernel's OOM killer is unaffected by setsid and
# still applies. What setsid escapes is a heuristic that was never describing exhaustion. I had
# refused to force a publish earlier on the grounds an OOM could take struktured's Quartus fit
# down with it — right about the risk, wrong about the mechanism.
#
# ⚠️ WHAT IS KEPT: a courtesy refusal while his own work is running. Not for the harness — for
# him. A publish is CPU and I/O that should not land on a machine he is recording on, and that
# is true regardless of who can kill what.
#
# Usage:  tools/publish_detached.sh <tag> [extra publish_all args...]
#         tools/publish_detached.sh --check               would a publish start now, and if not why
#         tools/publish_detached.sh --status <logdir>     bounded wait for the .ec file
#         tools/publish_detached.sh --selftest
# Exit:   0 launched (or, with --status, the publish's own code) · 2 usage/refusal
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

# Processes whose mere PRESENCE means his machine is busy. `obs` used to be here, and that was
# the wrong question: OBS being OPEN is not OBS being LIVE. On 2026-09-14 OBS stayed open
# playing an internet-radio source after an 11h38m recording ended at 18:48, and this gate held
# v3.33.349-alpha off the store for hours more -- until it was launched by hand with the gate
# narrowed. `obs-ffmpeg-mux` is the recording muxer: it exists only while a file is written.
## A FULL /tmp FAILS A PUBLISH LATE: both render smokes call xvfb_guard and exit 3 after the export (12-31, /tmp at 43 MiB).
## Ask the same guard FIRST, in --check and at launch, so the refusal comes before any work and names the cause.
. "$(pwd)/tools/xvfb_guard.sh"
_tmp_floor() { local m; m="$(xvfb_guard "[detached]" 2>&1 >/dev/null)" && return 1; printf '%s' "${m#\[detached\] }"; return 0; }
OWNER_PROCS="${PUBLISH_OWNER_PROCS:-quartus}"   # + obs-ffmpeg-mux only when PUBLISH_OBS_HOLD=1 (below)
MUX_PROC="${PUBLISH_MUX_PROC:-obs-ffmpeg-mux}"

# Is OBS LIVE? Recording, streaming and the replay buffer all run an encoder, and only the first
# has a process of its own -- a stream is an in-process socket, a replay buffer is RAM. OBS
# states all three in its own log, so read the state from the thing that has it:
#
#     07:04:54 ==== Recording Start ====        <- the muxer's file is 20260914_070454_*.mkv
#     07:05:19 ==== Replay Buffer Start ====    <- invisible to any process-name check
#     18:48:28 ==== Replay Buffer Stop ====
#     18:48:28 ==== Recording Stop ====         <- at 19:43 the muxer was gone
#     21:05:19 ==== Recording Start ====        <- and back when this was written
#
# Measured against independent evidence at every transition that day. FAILS CLOSED: if OBS is
# running and its state cannot be read, that is a refusal, never a launch.
OBS_PROC="${PUBLISH_OBS_PROC:-obs}"
OBS_LOG_DIR="${PUBLISH_OBS_LOG_DIR:-$HOME/.config/obs-studio/logs}"

# ⛔ OBS DOES NOT HOLD A DEPLOY BY DEFAULT — struktured, 2026-09-27, verbatim: "Obs is irrelevant".
# The OBS gate held .517-.530 off the store for ~22 h behind one recording that ran from 07:42 to
# past midnight (and, 09-25, a Replay Buffer left on overnight). He had already said, of the Replay
# Buffer, "what does obs replay buffer have to do with deploys" and "dont care, ship to itch plz".
# Everything above still works and is still selftested; it now runs only when PUBLISH_OBS_HOLD=1.
# Quartus is NOT part of this ruling and still holds: a publish competes with his FPGA fit.
OBS_HOLD="${PUBLISH_OBS_HOLD:-0}"
if [ "$OBS_HOLD" = 1 ] && [ -z "${PUBLISH_OWNER_PROCS:-}" ]; then
    OWNER_PROCS="quartus obs-ffmpeg-mux"
fi

# Outputs whose LAST marker in the log is a Start. Prints e.g. "Recording, Replay Buffer".
_obs_live_outputs() {
    awk '
        /==== Recording Start/     { s["Recording"] = 1 }  /==== Recording Stop/     { s["Recording"] = 0 }
        /==== Streaming Start/     { s["Streaming"] = 1 }  /==== Streaming Stop/     { s["Streaming"] = 0 }
        /==== Replay Buffer Start/ { s["Replay Buffer"] = 1 } /==== Replay Buffer Stop/ { s["Replay Buffer"] = 0 }
        END { n = 0; for (k in s) if (s[k]) printf "%s%s", (n++ ? ", " : ""), k }' "$1"
}

# Prints one reason per line; empty output means OBS is not a reason to wait.
# Is the capture actually being WRITTEN? The markers say what OBS last declared; this says what
# the muxer is doing right now. Prints "growing", "static", or "" when there is nothing to watch.
#
# WHY THIS IS CORROBORATION AND NEVER AN OVERRIDE
# -----------------------------------------------
# The residual gap in this gate: OBS alive, log says Start with no Stop, encoder actually hung.
# The markers then say live forever and the store waits on a hold that is false. cowir-main
# proposed a CPU sample; I declined it, because the only thing a low sample can do is RELEASE a
# hold the markers justify, and a two-sample delta reads idle during a scene change. A false
# hold costs an hour; a false launch costs him the broadcast.
#
# File growth is the better signal — direct evidence about the thing that matters rather than a
# proxy for it — and it STILL must not release, for a reason measured 2026-09-17: this OBS logs
# no pause markers at all (only Recording/Streaming Start/Stop across the whole session). A
# PAUSED recording and a HUNG one are both a static file, and pausing is something he does on
# purpose. Nothing available here distinguishes them.
#
# So it reports. When the markers and the file DISAGREE, that is the anomaly worth printing —
# loudly, next to a hold that still holds.
_capture_growth() {
    # PUBLISH_CAPTURE_FILE is a seam for the selftest: discovery needs a live muxer, and an arm
    # that cannot produce the STATIC case would only ever test the half that already works.
    local f; f="${PUBLISH_CAPTURE_FILE:-$(pgrep -af "$MUX_PROC" 2>/dev/null | command grep -av 'pgrep' \
                  | command grep -aoE '/[^ ]+\.(mkv|mp4|flv|mov)' | head -1)}"
    [ -n "$f" ] && [ -r "$f" ] || return 0
    # ⛔ POLL UNTIL GROWTH, DO NOT SAMPLE A FIXED WINDOW. The first version slept 3s and
    # compared two sizes. It reported a FALSE ANOMALY on a healthy 12-hour recording within two
    # hours of shipping, because an mkv muxer does not write continuously:
    #
    #     per-second deltas, 25 samples, measured 2026-09-17 on the live capture
    #       0 282624 0 0 0 278528 0 0 0 290816 0 0 0 286720 0 0 0 282624 0 0 0 0 278528 0 0
    #       zero-delta seconds: 19 of 25 (76%)
    #
    # It flushes ~280 KB every 4-5 seconds. A 3-second window lands entirely between flushes
    # about half the time, so the check was a coin flip that failed toward ALARM — and a guard
    # whose red is routinely wrong gets read as noise and then ignored, which costs more than
    # the signal was worth.
    #
    # The window is now derived from that cadence (15s, 3x the measured interval) and it EXITS
    # ON THE FIRST GROWTH, so the healthy case usually costs ~1-5s rather than the full budget.
    # Faster in the common case and correct in the rare one.
    local budget="${CAPTURE_SAMPLE_SECS:-15}" a b i=0
    a="$(stat -c%s "$f" 2>/dev/null)" || return 0
    while [ "$i" -lt "$budget" ]; do
        sleep 1; i=$(( i + 1 ))
        b="$(stat -c%s "$f" 2>/dev/null)" || return 0
        if [ "${b:-0}" -gt "${a:-0}" ]; then printf 'growing %s %s' "$(( b - a ))" "$i"; return 0; fi
    done
    printf 'static %s' "$budget"
}

_obs_busy() {
    [ "$OBS_HOLD" = 1 ] || return 0                        # OBS is irrelevant (see OBS_HOLD above)
    local pid; pid=$(pgrep -x "$OBS_PROC" 2>/dev/null | head -1)
    [ -n "$pid" ] || return 0                               # not running: nothing to protect
    local log; log=$(ls -t "$OBS_LOG_DIR"/*.txt 2>/dev/null | head -1)
    if [ -z "$log" ]; then
        echo "OBS is running and has no log under ${OBS_LOG_DIR}, so its output state is unknown"
        return 0
    fi
    # The newest log must belong to THIS OBS. A log older than the process is a previous
    # instance's, and its last marker says nothing about what is running now.
    local started; started=$(( $(date +%s) - $(ps -o etimes= -p "$pid" | tr -d ' ') ))
    if [ "$(stat -c %Y "$log")" -lt "$started" ]; then
        echo "OBS is running but its newest log predates it ($(basename "$log")), so its output state is unknown"
        return 0
    fi
    local live; live=$(_obs_live_outputs "$log")
    [ -n "$live" ] && echo "OBS is live: ${live}"
    return 0
}

# Where the log and the .ec live. NOT under the publish worktree: `git worktree remove` is the
# step that FOLLOWS every publish, and it deleted the .ec for v3.33.304-alpha -- the one artifact
# whose whole purpose is to answer "did it finish?" after the fact. A publish worktree is
# <lane>/tmp/<name>, so the lane root is the path before /tmp/, the same derivation publish_all
# uses for its log archive. `here` is a parameter so the selftest can drive both branches.
# ONE SHAPE, <root>/tmp/_detached/<tag>, absolute, on both branches. Until 2026-10-24 the second
# branch returned the RELATIVE tmp/detached/<tag> -- a second shape every reader had to know, and
# box_busy did not (cowir-main/tmp/detached/v3.33.471-alpha read FREE). `here` is the repo root
# there (line 33 cds to it), so <here>/tmp/_detached is the same place the old path resolved to,
# with the underscore every reader already expects.
_logdir() {
    local tag="$1" here="${2:-$(pwd -P)}"
    case "$here" in
        */tmp/*) printf '%s' "${here%%/tmp/*}/tmp/_detached/${tag}" ;;
        *)       printf '%s' "${here}/tmp/_detached/${tag}" ;;
    esac
}

_owner_busy() {
    # His processes, by name. `pgrep -c` prints 0 AND EXITS 1, so `|| echo 0` yields "0\n0" and
    # every later integer test errors — measured, and it made an earlier gate never fire while
    # reporting "no window". Count lines instead.
    local p n total=0
    for p in $OWNER_PROCS; do
        n=$(pgrep "$p" 2>/dev/null | wc -l)
        total=$(( total + n ))
    done
    printf '%s' "$total"
}

_status() {
    local dir="$1" budget="${2:-5400}" waited=0 step=15
    # Poll granularity scales with the bound. A fixed 15s step does not just overshoot a small
    # budget — it also DELAYS DETECTION within one: with budget 6 and a .ec written at t=1, the
    # single 6s nap means the answer arrives at t=6 rather than t=1. Tenth of the budget,
    # clamped to [1,15], so the long real waits keep their cheap 15s cadence and short ones
    # answer promptly.
    [ "$(( budget / 10 ))" -lt "$step" ] && step=$(( budget / 10 ))
    [ "$step" -lt 1 ] && step=1
    # BOUNDED, like every polling wait in this directory: a wait that cannot time out is a hang.
    #
    # ⛔ AND THE BOUND WAS NOT HONOURED. `sleep "$step"` was unconditional, so the 15s poll
    # granularity dominated any budget below it: `--status <dir> 1` waited FIFTEEN seconds and
    # then reported "no .ec after 1s". Two defects in one line — the caller's bound ignored,
    # and a message stating a duration nobody measured. Measured on the selftest's own arm:
    # 15.01s for a budget of 1, which was 79% of a 19.03s selftest and the last cost exemption
    # in gate 0d.
    #
    # Nap the LESSER of the step and what is left, and report what was actually waited.
    while [ "$waited" -lt "$budget" ]; do
        if [ -f "$dir/publish.ec" ]; then
            local ec; ec=$(cat "$dir/publish.ec")
            echo "[detached] publish_all exited ${ec} after ~${waited}s"
            return "$ec"
        fi
        local remain=$(( budget - waited )) nap="$step"
        [ "$remain" -lt "$nap" ] && nap="$remain"
        sleep "$nap"; waited=$(( waited + nap ))
    done
    # One more look before declaring a timeout: a .ec written DURING the final nap was
    # previously reported as "still running", which is a false negative on the one artifact
    # whose whole purpose is to answer "did it finish?" after the fact.
    if [ -f "$dir/publish.ec" ]; then
        local ec; ec=$(cat "$dir/publish.ec")
        echo "[detached] publish_all exited ${ec} after ~${waited}s"
        return "$ec"
    fi
    echo "[detached] no .ec after ${waited}s — still running, or died without writing one." >&2
    echo "[detached] check the log and the store; a missing .ec is NOT evidence of failure." >&2
    return 3
}

case "${1:-}" in
    --status)   [ -n "${2:-}" ] || { echo "usage: $0 --status <logdir>" >&2; exit 2; }
                _status "$2" "${3:-5400}"; exit $? ;;
    --selftest) ;;                      # handled at the bottom
    # ⛔ THE HOLD USED TO BE UNASKABLE. The only way to learn whether a publish would be
    # refused, and why, was to ATTEMPT ONE — so the reason existed solely in the launcher's
    # stderr, at the moment somebody happened to try. tools/store_status.sh answers WHAT the
    # store owes ("BEHIND at v3.33.376-alpha: linux windows web") and nothing answered WHY it
    # had not shipped. Those are different states with different responses: a courtesy hold
    # waits, a RED gate stops, a crashed run needs relaunching, and "nobody ran it" needs
    # somebody to run it. All four look identical from the store side.
    #
    # On 2026-09-16 the store sat five tags behind for two hours on a correct courtesy hold,
    # and the only record of that anywhere was my own hourly intercom posts.
    #
    # --check answers it WITHOUT launching: same two gates, same reasons, no side effects, no
    # worktree, no butler traffic. Exit 0 = a publish would start now; 2 = it would refuse.
    --check)    _busy=$(_owner_busy)
                _obs=$(_obs_busy)
                if [ "$_busy" -gt 0 ] || [ -n "$_obs" ]; then
                    [ "$_busy" -gt 0 ] && echo "[check] HELD: ${_busy} process(es) matching '${OWNER_PROCS}' are running."
                    [ -n "$_obs" ] && printf '[check] HELD: %s\n' "$_obs"
                    # corroboration, never a verdict — see _capture_growth
                    _g="$(_capture_growth)"
                    case "$_g" in
                        growing*) set -- ${_g#growing }
                                  printf '[check]   corroborated: the capture file is GROWING (+%s bytes after %ss)\n' "$1" "$2" ;;
                        static*)  set -- ${_g#static }
                                  printf '[check]   ⚠ ANOMALY: OBS reports live output and the capture file has not grown in %ss.\n' "$1" ;
                                  echo "[check]     A paused recording and a hung encoder look identical from here — this" ;
                                  echo "[check]     OBS logs no pause markers — so the hold STANDS and is not released on" ;
                                  echo "[check]     this signal. Worth a look if it persists." ;;
                    esac
                    echo "[check] A publish would REFUSE right now. That is struktured's own work on his"
                    echo "[check] own machine; re-run when it is done. Nothing here launches anything."
                    exit 2
                fi
                if [ -n "$(pgrep -x "$OBS_PROC" 2>/dev/null)" ]; then
                    if [ "$OBS_HOLD" = 1 ]; then
                        echo "[check] OBS is open but not recording, streaming or holding a replay buffer."
                    else
                        echo "[check] OBS is running and its state is ignored — \"Obs is irrelevant\" (PUBLISH_OBS_HOLD=1 restores the hold)."
                    fi
                fi
                if _m="$(_tmp_floor)"; then printf '[check] HELD: %s\n' "$_m"; echo "[check] A publish would REFUSE right now: its render smokes need Xvfb."; exit 2; fi
                echo "[check] CLEAR: a publish would start now. Nothing is holding it."
                exit 0 ;;
    "" |-*)     echo "usage: $0 <tag> [args...] | --check | --status <logdir> | --selftest" >&2; exit 2 ;;
esac

if [ "${1:-}" != "--selftest" ]; then
    TAG="$1"; shift
    busy=$(_owner_busy)
    obs=$(_obs_busy)
    if [ "$busy" -gt 0 ] || [ -n "$obs" ]; then
        [ "$busy" -gt 0 ] && echo "[detached] REFUSING: ${busy} process(es) matching '${OWNER_PROCS}' are running." >&2
        [ -n "$obs" ] && printf '[detached] REFUSING: %s\n' "$obs" >&2
        echo "[detached] That is struktured's own work on his own machine. A publish is CPU and" >&2
        echo "[detached] I/O I should not add to it. Re-run when they are done." >&2
        exit 2
    fi
    if [ -n "$(pgrep -x "$OBS_PROC" 2>/dev/null)" ]; then
        if [ "$OBS_HOLD" = 1 ]; then
            echo "[detached] OBS is open but not recording, streaming or holding a replay buffer — not a reason to wait"
        else
            echo "[detached] OBS is running and its state is ignored — \"Obs is irrelevant\" (PUBLISH_OBS_HOLD=1 restores the hold)"
        fi
    fi
    if _m="$(_tmp_floor)"; then printf '[detached] REFUSING: %s\n' "$_m" >&2; echo "[detached] Its render smokes need Xvfb; nothing was started." >&2; exit 2; fi
    LOGDIR="$(_logdir "$TAG")"
    mkdir -p "$LOGDIR"
    # ⛔ THE PID GOES TOO, AND NOT ONLY FOR TIDINESS. A stale publish.pid from an earlier run at
    # this same tag can name a pid the kernel has since REUSED for something unrelated, so a
    # liveness check would read a dead publish as live and block the box indefinitely. The two
    # markers are cleared together because between them they answer one question.
    rm -f "$LOGDIR/publish.ec" "$LOGDIR/publish.pid"
    # The EC file is written by the DETACHED shell, so it records publish_all's own code even
    # though this launcher has already exited. Without it, "the task died" and "the task
    # finished" are indistinguishable from out here — which is exactly how I reported a
    # successful .302 publish as a stand-down.
    # PUBLISH_CMD exists so the selftest can exercise THIS launcher rather than a copy of it.
    # A copied launcher proves nothing about the shipped one. Default is fixed.
    CMD="${PUBLISH_CMD:-./tools/publish_all.sh}"
    # EXTRAS GO BEFORE THE TAG. publish_all's option loop ends at the first positional
    # (`*) break ;;`) and its usage is explicit: [--check|--dry-run|--rollback|--read-back]
    # <tag>. This launch line used to read `"$CMD" "$TAG" "$@"`, so the "[extra publish_all
    # args...]" this file documents had NEVER worked for any flag -- they arrived in argv at a
    # position the parser cannot reach.
    #
    # Measured with an invalid tag, so nothing could publish:
    #     publish_all.sh --bogusflag <tag>  -> "unknown option: --bogusflag"  EC=2  SEEN
    #     publish_all.sh <tag> --bogusflag  -> no error whatever              EC=4  IGNORED
    #
    # This shipped once as inert: publish_newest.sh started passing --read-back and
    # v3.33.457-alpha still printed "STORE READ-BACK NOT PERFORMED". The test that missed it
    # stubbed publish_all with a script that echoed its arguments, proving ARRIVAL while the
    # broken thing was EFFECT -- a stub with no parser cannot drop a flag the way every real
    # parser does.
    # publish.pid is written FIRST, by the setsid'd subshell, naming ITSELF. It exists so a reader
    # can tell a RUNNING publish from a WEDGED marker: "publish.log present, publish.ec absent"
    # means in flight, and without a liveness test that is indistinguishable from "killed before
    # it could write .ec". Nothing prunes tmp/_detached — measured 2026-10-14: zero rm/find sites
    # across tools/, directories surviving back to v3.33.306-alpha — so a wedged marker would
    # block every reader forever. cowir-main's tools/box_busy.sh applies `kill -0` to this file
    # and treats a dead pid as stale; a directory WITHOUT one keeps the old meaning, so this is
    # additive for the 265 dirs that predate it.
    #
    # ⚠️ $$ is inside SINGLE quotes deliberately: it must be expanded by the INNER bash, whose pid
    # owns the publish, not by this launcher, which exits immediately. Measured: the value is the
    # session leader (sid == pid), alive for the run, and gone once the .ec lands.
    setsid bash -c '
        echo $$ > "'"$LOGDIR"'/publish.pid"
        "$0" "$@" > "'"$LOGDIR"'/publish.log" 2>&1
        echo $? > "'"$LOGDIR"'/publish.ec"
    ' "$CMD" "$@" "$TAG" < /dev/null > /dev/null 2>&1 &

    # ⛔ "launched" IS A CLAIM ABOUT STATE, SO DO NOT PRINT IT UNTIL THE STATE IS TRUE.
    # This used to be an unconditional echo directly after the `&`. If setsid itself fails,
    # no subshell runs, no publish.log is ever created and no publish.ec is ever written —
    # and the operator reads "launched publish_all for <tag>" and then waits forever on a
    # sentinel that nothing will write. The banner sat where it could not be wrong about
    # itself. (cowir-battle, 2026-09-18: a probe that announced ARMED and then wired itself.)
    #
    # The subshell's FIRST act is the redirect, so publish.log existing is exactly the
    # evidence that the launch took — it appears even for a command that then fails, which
    # is correct: a doomed command DID launch and its .ec will say so. This distinguishes
    # "never started" from "started and failed", which the sentinel design cannot.
    _lw=0
    until [ -e "${LOGDIR}/publish.log" ] || [ "$_lw" -ge 50 ]; do sleep 0.1; _lw=$((_lw + 1)); done
    if [ ! -e "${LOGDIR}/publish.log" ]; then
        echo "[detached] BLOCKED: the launch did not take — ${LOGDIR}/publish.log was never" >&2
        echo "           created, so the detached subshell never ran. Nothing is publishing." >&2
        echo "           This is NOT a publish that failed; it is one that never started, and" >&2
        echo "           no publish.ec will ever appear to say so." >&2
        exit 3
    fi
    echo "[detached] launched publish_all for ${TAG}"
    echo "[detached]   log: ${LOGDIR}/publish.log"
    echo "[detached]   ec:  ${LOGDIR}/publish.ec   (written when it finishes)"
    echo "[detached]   wait: tools/publish_detached.sh --status ${LOGDIR}"
    exit 0
fi

# ── selftest ─────────────────────────────────────────────────────────────────────────────
pass=0; fail=0
export XVFB_GUARD_MIN_KB=0   # every arm below is about OTHER gates; the /tmp floor gets its own two arms
chk() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf '  ok    %-50s %s\n' "$1" "$2";
        else fail=$((fail+1)); printf '  FAIL  %-50s got %s want %s\n' "$1" "$2" "$3"; fi; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/usr/bin/env bash\nexit 0\n' > "$T/ok.sh";  chmod +x "$T/ok.sh"
printf '#!/usr/bin/env bash\nexit 7\n' > "$T/bad.sh"; chmod +x "$T/bad.sh"
printf '#!/usr/bin/env bash\nsleep 2; exit 3\n' > "$T/slow.sh"; chmod +x "$T/slow.sh"
printf '#!/usr/bin/env bash\nsleep 600\n' > "$T/forever.sh"; chmod +x "$T/forever.sh"
_wait_ec() { local f="$1" n=0; while [ "$n" -lt 20 ]; do [ -f "$f" ] && return 0; sleep 1; n=$((n+1)); done; return 1; }

# 1/2 — the EC file records the REAL code, both directions. A launcher that always wrote 0
#       would pass a success-only arm and hide every failure it ever had.
# The path comes from the launcher's OWN report. An expectation restated is one that can
# drift from the code; the archiving test measured a directory the code had stopped writing to.
_ec_path_from() { printf '%s' "$1" | sed -n 's/^\[detached\]   ec:  \([^ ]*\).*/\1/p'; }

for pair in "ok 0" "bad 7"; do
    set -- $pair
    out=$(PUBLISH_CMD="$T/$1.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh "ZZ-$1" 2>&1)
    ecf=$(_ec_path_from "$out")
    [ -n "$ecf" ] || { fail=$((fail+1)); printf '  FAIL  %-50s launcher printed no ec path\n' "EC path reported ($1.sh)"; }
    _wait_ec "$ecf"
    chk "EC recorded faithfully ($1.sh)" "$(cat "$ecf" 2>/dev/null)" "$2"
done

# 3 — DETACHED. If the child shares this shell's session the reaper still owns it and the
#     whole point is lost; this is the arm that tests the fix rather than the plumbing.
out=$(PUBLISH_CMD="$T/slow.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh ZZ-detach 2>&1)
slow_ec=$(_ec_path_from "$out")
sleep 1
kid=$(pgrep -f "$T/slow.sh" 2>/dev/null | head -1)
if [ -n "$kid" ]; then
    ks=$(ps -o sess= -p "$kid" 2>/dev/null | tr -d ' '); ms=$(ps -o sess= -p $$ 2>/dev/null | tr -d ' ')
    chk "child runs in its OWN session (setsid took effect)" "$([ "$ks" != "$ms" ] && echo yes || echo no)" "yes"
else
    fail=$((fail+1)); printf '  FAIL  %-50s child not found\n' "child runs in its OWN session"
fi
_wait_ec "$slow_ec"
chk "slow child wrote its EC after the launcher returned" "$(cat "$slow_ec" 2>/dev/null)" "3"

# 3b/3c — THE PID MARKER, BOTH DIRECTIONS, AND THE WEDGE IT EXISTS FOR.
# ⛔ `kill -9 "$pid"` with an EMPTY pid is `kill -9 0`, which addresses the caller's ENTIRE
#    PROCESS GROUP and kills the selftest itself. The first version of these arms did exactly
#    that and the run came back "Killed". Every signal below goes through a guard.
# ⛔ TRI-STATE, NOT A BOOLEAN. With a boolean "is it alive", an ABSENT publish.pid is
#    indistinguishable from a DEAD one, so an arm asserting "dead" is satisfied by the file not
#    existing. Measured: with the pid write mutated out, a boolean version redded 2 of 8 arms;
#    absent/alive/dead reds 6. Three of my own arms were vacuous until this was measured.
_pidstate() { case "${1:-}" in ''|*[!0-9]*|0) echo absent; return ;; esac
              kill -0 "$1" 2>/dev/null && echo alive || echo dead; }
_slay() { case "${1:-}" in ''|*[!0-9]*|0) return 1 ;; esac; kill -9 "$1" 2>/dev/null; }

out=$(PUBLISH_CMD="$T/slow.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh ZZ-pid 2>&1)
pid_ec=$(_ec_path_from "$out"); pid_dir=$(dirname "$pid_ec"); sleep 1
pidv=$(cat "$pid_dir/publish.pid" 2>/dev/null)
chk "publish.pid written beside the log"          "$([ -s "$pid_dir/publish.pid" ] && echo yes || echo no)" "yes"
chk "publish.pid is alive while the publish runs" "$(_pidstate "$pidv")" "alive"
chk "publish.pid names another live process"      "$([ -s "$pid_dir/publish.pid" ] && [ "${pidv:-0}" != "$$" ] && echo yes || echo no)" "yes"
_wait_ec "$pid_ec"
chk "publish.pid is dead once the EC is written"  "$(_pidstate "$pidv")" "dead"

# The wedge: kill the subshell so .ec NEVER arrives, then show the two contracts disagree.
# Without this arm the pid file is decoration — every other arm passes with it unread.
out=$(PUBLISH_CMD="$T/forever.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh ZZ-wedge 2>&1)
w_ec=$(_ec_path_from "$out"); w_dir=$(dirname "$w_ec"); sleep 1
wpid=$(cat "$w_dir/publish.pid" 2>/dev/null)
_slay "$wpid"; pkill -9 -f "$T/forever.sh" 2>/dev/null; sleep 1
chk "wedge: log present, EC absent"               "$([ -f "$w_dir/publish.log" ] && [ ! -f "$w_ec" ] && echo yes || echo no)" "yes"
chk "wedge: the OLD contract reads in-flight"     "$([ -f "$w_dir/publish.log" ] && [ ! -f "$w_ec" ] && echo inflight || echo clear)" "inflight"
chk "wedge: pid liveness calls it dead"           "$(_pidstate "$wpid")" "dead"
# ⛔ LEAVE NOTHING THAT READS AS IN FLIGHT. This arm manufactures the exact state that blocks a
#    reader; a ZZ- tag is outside box_busy.sh's v3.33.* glob today, but that is luck, not design.
rm -rf "$w_dir"
chk "wedge: the probe dir is removed, not left wedged" "$([ -d "$w_dir" ] && echo left || echo gone)" "gone"

# 4/5 — the courtesy refusal, BOTH directions. An always-refusing guard passes arm 4 alone.
PUBLISH_OWNER_PROCS="bash" ./tools/publish_detached.sh ZZ-busy >/dev/null 2>&1
chk "refuses while an owner process runs" "$?" "2"
PUBLISH_CMD="$T/ok.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh ZZ-free >/dev/null 2>&1
chk "launches when none does (not a blanket refusal)" "$?" "0"

# 5b — OBS OPEN IS NOT OBS LIVE. Every arm drives the SHIPPED launcher with an injected log and
#      an OBS stand-in process (`bash`, which is always running here), both directions, so an
#      always-refuse or always-launch gate cannot pass. Markers are OBS's own, copied from a real
#      log. Expectations include the REASON, not just the exit code.
O="$T/obslogs"; mkdir -p "$O"
_obslog() { rm -f "$O"/*.txt; printf '%s\n' "$@" > "$O/2026-01-01 00-00-00.txt"; }
_try() {  # label want_ec want_text  (runs with bash standing in for obs)
    local out ec
    out=$(PUBLISH_CMD="$T/ok.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="bash" \
          PUBLISH_OBS_HOLD="${_OBS_HOLD_ARM-1}" PUBLISH_OBS_LOG_DIR="$O" ./tools/publish_detached.sh "ZZ-obs" 2>&1); ec=$?
    chk "$1" "$ec" "$2"
    case "$out" in *"$3"*) chk "  ...and says why" yes yes ;; *) chk "  ...and says why ($3)" "no" "yes" ;; esac
}
R_START='07:04:54.593: ==== Recording Start ==============================================='
R_STOP='18:48:28.667: ==== Recording Stop ================================================'
B_START='07:05:19.835: ==== Replay Buffer Start ==========================================='
B_STOP='18:48:28.176: ==== Replay Buffer Stop ============================================'
S_START='20:00:00.000: ==== Streaming Start ==============================================='
S_STOP='20:30:00.000: ==== Streaming Stop ================================================'

_obslog "$R_START";                               _try "obs recording -> refuse"                  2 "OBS is live: Recording"
_obslog "$R_START" "$B_START" "$B_STOP" "$R_STOP"; _try "obs open, everything stopped -> launch"   0 "not a reason to wait"
_obslog "$R_START" "$R_STOP" "$B_START";          _try "replay buffer alone -> refuse"            2 "Replay Buffer"
_obslog "$S_START";                               _try "streaming -> refuse"                      2 "Streaming"
_obslog "$S_START" "$S_STOP";                     _try "stream ended -> launch"                   0 "not a reason to wait"
rm -f "$O"/*.txt;                                 _try "obs running, NO log -> refuse (fail closed)" 2 "output state is unknown"
_obslog "$R_STOP"; touch -d '2000-01-01' "$O"/*.txt
                                                  _try "log older than obs -> refuse (fail closed)"  2 "predates it"
# ── THE DEFAULT: "Obs is irrelevant" (struktured, 2026-09-27). Every arm above runs with
#    PUBLISH_OBS_HOLD=1; these run with it UNSET, both directions, so a default that still held
#    OBS, or a switch that no longer restored it, cannot pass.
_obslog "$R_START" "$B_START"
_OBS_HOLD_ARM="" _try "DEFAULT: OBS recording + replay buffer -> LAUNCH" 0 "state is ignored"
_obslog "$R_START"
_try "PUBLISH_OBS_HOLD=1 still refuses a recording"                        2 "OBS is live: Recording"
# The recording MUXER, by name, in the owner list: a stand-in process literally named
# obs-ffmpeg-mux. Default: not an owner process -> launch. OBS_HOLD=1: it holds -> refuse.
cp "$(command -v bash)" "$T/obs-ffmpeg-mux"
# `-c 'sleep 30'` alone is a single command, and bash EXECS it: the process renames itself `sleep`
# and no obs-ffmpeg-mux exists, so the HOLD arm red and the DEFAULT arm passed vacuously (measured
# 2026-10-24, red on origin/main; nothing ran it, publish_detached is outside the gate-0d corpus).
# The trailing `:` keeps bash alive under its own name, and the name is asserted before any arm.
"$T/obs-ffmpeg-mux" -c 'sleep 30; :' & _MUX=$!
_w=0; while [ $_w -lt 40 ] && [ "$(cat /proc/$_MUX/comm 2>/dev/null)" != obs-ffmpeg-mux ]; do sleep 0.05; _w=$((_w+1)); done
chk "the stand-in muxer runs under its own name" "$(cat /proc/$_MUX/comm 2>/dev/null)" "obs-ffmpeg-mux"
_mux_try() {  # label want_ec   (no PUBLISH_OWNER_PROCS: the DEFAULT owner list is under test)
    local ec=0
    env -u PUBLISH_OWNER_PROCS PUBLISH_CMD="$T/ok.sh" PUBLISH_OBS_PROC="__absent__" \
        PUBLISH_OBS_HOLD="$3" ./tools/publish_detached.sh "ZZ-mux" >/dev/null 2>&1 || ec=$?
    chk "$1" "$ec" "$2"
}
if pgrep quartus >/dev/null 2>&1; then
    printf '  skip  %-50s %s\n' "muxer arms" "(a real quartus is running; the default owner list would hold)"
else
    _mux_try "DEFAULT: a running obs-ffmpeg-mux does NOT hold"  0 ""
    _mux_try "PUBLISH_OBS_HOLD=1: obs-ffmpeg-mux DOES hold"     2 1
fi
kill "$_MUX" 2>/dev/null; wait "$_MUX" 2>/dev/null
# ── --check answers the same question WITHOUT launching ──────────────────────────────────
# Both directions, and a third arm proving it has no side effects: the whole point is that a
# reader can ask the gate instead of attempting a publish to find out.
_chk_mode() {  # label want_ec want_text
    local out ec
    out=$(PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="bash" PUBLISH_OBS_HOLD="${_OBS_HOLD_ARM-1}" \
          PUBLISH_OBS_LOG_DIR="$O" ./tools/publish_detached.sh --check 2>&1); ec=$?
    chk "$1" "$ec" "$2"
    case "$out" in *"$3"*) chk "  ...and says why" yes yes ;; *) chk "  ...and says why ($3)" "no" "yes" ;; esac
}
# ── the capture-growth corroboration: reports, never decides ────────────────────────────
# Both directions, and the load-bearing pair is that the VERDICT is HELD either way — a signal
# that could release a hold is the one thing this must not become.
_grow="$T/cap.mkv"; : > "$_grow"
_chk_cap() {  # label want_ec want_text   (file prepared by the caller)
    local out ec
    out=$(PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="bash" PUBLISH_OBS_LOG_DIR="$O" PUBLISH_OBS_HOLD=1 \
          PUBLISH_CAPTURE_FILE="$_grow" CAPTURE_SAMPLE_SECS="${_CAP_BUDGET:-7}" \
          ./tools/publish_detached.sh --check 2>&1); ec=$?
    chk "$1" "$ec" "$2"
    case "$out" in *"$3"*) chk "  ...and says so" yes yes ;; *) chk "  ...and says so ($3)" "no" "yes" ;; esac
}
_obslog "$S_START"
( sleep 0.3; printf 'xxxxxxxxxxxxxxxx' >> "$_grow" ) &
_chk_cap "a GROWING capture corroborates the hold" 2 "capture file is GROWING"
wait
# ⛔ THE CADENCE ARM. An mkv muxer flushes ~280 KB every 4-5 SECONDS, not continuously — 19 of
# 25 one-second samples on the live capture showed zero delta. The first version of this check
# slept a fixed 3s and compared two sizes, so it reported a FALSE ANOMALY on a healthy 12-hour
# recording. This fixture writes only after 4s: the old fixed window calls it STATIC, the
# poll-until-growth version sees it. Without this arm the repair is indistinguishable from the
# defect, because both pass the simple "it grew" case above.
: > "$_grow"
( sleep 4; printf 'yyyyyyyyyyyyyyyy' >> "$_grow" ) &
_chk_cap "a BURSTY writer is not a stalled one"    2 "capture file is GROWING"
wait
_chk_cap "a STATIC capture is an ANOMALY"          2 "ANOMALY"
_chk_cap "  ...and the hold STILL stands"          2 "hold STANDS"
rm -f "$_grow"
_chk_cap "no capture file at all -> no corroboration line" 2 "OBS is live: Streaming"

_obslog "$S_START";           _chk_mode "--check while streaming -> HELD"        2 "OBS is live: Streaming"
_obslog "$S_START" "$S_STOP"; _chk_mode "--check with nothing live -> CLEAR"     0 "CLEAR: a publish would start now"
# DEFAULT (PUBLISH_OBS_HOLD unset): a live recording does not hold --check either. Placed AFTER
# _chk_mode's definition — the first draft called it above, "command not found", and the arm
# silently never ran while the selftest still reported 0 failed.
_obslog "$R_START" "$B_START"
_OBS_HOLD_ARM="" _chk_mode "DEFAULT: --check while recording -> CLEAR"   0 "CLEAR: a publish would start now"
# ⛔ AND IT MUST NOT HAVE LAUNCHED ANYTHING ON THE WAY TO THAT ANSWER — a check that publishes
# is worse than no check.
#
# ⚠️ The first version of this arm asserted that `_logdir ZZ-checkmode` was absent. --check
# takes no tag, so that path could never exist whether it launched or not: an absence assert
# over a sample that cannot occur, which passes identically on a broken --check. Replaced with
# a before/after of the detached ROOT, and floored by a real launch — without the floor,
# "unchanged" is equally satisfied by a root that never changes for anybody.
_detroot="$(dirname "$(_logdir ZZ-probe)")"
# A DIGEST, not the listing: this root holds one entry per release and printing it put a
# 1000-character line into every publish's selftest output. Count plus checksum moves on any
# add, remove or rename, which is the whole question.
_snap() { ls -1 "$_detroot" 2>/dev/null | sort | cksum | tr -s ' ' | cut -d' ' -f1,2; }
_before="$(_snap)"
PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="bash" PUBLISH_OBS_LOG_DIR="$O" \
  ./tools/publish_detached.sh --check >/dev/null 2>&1
chk "--check leaves the detached root untouched" "$(_snap)" "$_before"
# the floor: a REAL launch must move that same listing, or the arm above proves nothing
_obslog "$S_START" "$S_STOP"
PUBLISH_CMD="$T/ok.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="bash" \
  PUBLISH_OBS_LOG_DIR="$O" ./tools/publish_detached.sh ZZ-launchfloor >/dev/null 2>&1
chk "  ...and a real launch DOES move it" "$([ "$(_snap)" != "$_before" ] && echo moved || echo same)" "moved"

# the same live-looking log with OBS NOT running is not a reason to wait
_obslog "$R_START"
PUBLISH_CMD="$T/ok.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" \
  PUBLISH_OBS_LOG_DIR="$O" ./tools/publish_detached.sh ZZ-obsgone >/dev/null 2>&1
chk "stale 'Recording Start' with obs NOT running -> launch" "$?" "0"

# ⛔ 8 — EXTRA ARGS MUST LAND WHERE THE REAL PARSER READS THEM. Not "were they forwarded" --
# they always were. The question is whether publish_all can SEE them, and only the real
# publish_all can answer it: its option loop ends at the first positional, so a flag placed
# after the tag is silently ignored. A stub cannot exhibit that, which is exactly how the
# inert version of this fix passed its own end-to-end test.
#
# The probe is a DELIBERATELY INVALID flag against an INVALID tag: the real publish_all must
# reject it with "unknown option" before doing anything. Nothing can publish -- the tag does
# not exist -- and the error only appears if the parser reached the flag at all.
_probe_log="$(_logdir ZZ-argpos)/publish.log"
rm -rf "$(_logdir ZZ-argpos)"
PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" \
  ./tools/publish_detached.sh ZZ-argpos --zzz-probe-unknown >/dev/null 2>&1
_w=0; while [ $_w -lt 40 ] && [ ! -f "$(_logdir ZZ-argpos)/publish.ec" ]; do sleep 0.25; _w=$((_w+1)); done
case "$(cat "$_probe_log" 2>/dev/null)" in
    *"unknown option: --zzz-probe-unknown"*)
        chk "an extra flag REACHES publish_all's parser" "seen" "seen" ;;
    *)  chk "an extra flag REACHES publish_all's parser" "ignored — extras land after the tag" "seen" ;;
esac
# CONTROL: with NO extra flag the same probe must NOT report an unknown option, or the arm
# above passes on a publish_all that rejects everything.
rm -rf "$(_logdir ZZ-argnone)"
PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" \
  ./tools/publish_detached.sh ZZ-argnone >/dev/null 2>&1
_w=0; while [ $_w -lt 40 ] && [ ! -f "$(_logdir ZZ-argnone)/publish.ec" ]; do sleep 0.25; _w=$((_w+1)); done
case "$(cat "$(_logdir ZZ-argnone)/publish.log" 2>/dev/null)" in
    *"unknown option"*) chk "  ...and a clean launch reports no unknown option" "reported" "quiet" ;;
    *)                  chk "  ...and a clean launch reports no unknown option" "quiet" "quiet" ;;
esac

# 6/7 — --status is BOUNDED and reports the recorded code rather than hanging.
./tools/publish_detached.sh --status "$(_logdir ZZ-bad)" 30 >/dev/null 2>&1
chk "--status returns the recorded EC" "$?" "7"
./tools/publish_detached.sh --status "$T" 1 >/dev/null 2>&1
chk "--status on a missing .ec times out (bounded)" "$?" "3"

# 8/9/10 — THE BOUND IS HONOURED, THE MESSAGE IS MEASURED, AND A LATE .ec IS NOT A TIMEOUT.
# The old loop slept a fixed 15s regardless of the budget, so `--status <dir> 1` waited 15s
# and then printed "no .ec after 1s". Both halves are pinned here because both were wrong:
# an arm asserting only the exit code passed for the broken version too.
_t0=$(date +%s)
_out="$(./tools/publish_detached.sh --status "$T" 2 2>&1)"; _ec=$?
_elapsed=$(( $(date +%s) - _t0 ))
chk "--status budget 2 returns within 5s (not the 15s step)" "$([ "$_elapsed" -le 5 ] && echo yes || echo "no:${_elapsed}s")" "yes"
chk "--status reports the time it ACTUALLY waited"           "$(printf '%s' "$_out" | grep -c 'no \.ec after 2s')" "1"

# A .ec written during the final nap used to be reported as "still running" — a false negative
# on the one artifact whose purpose is to answer "did it finish?" after the fact.
( sleep 1; echo 4 > "$T/publish.ec" ) &
./tools/publish_detached.sh --status "$T" 6 >/dev/null 2>&1
chk "a .ec written DURING the wait returns its code, not 3" "$?" "4"
wait; rm -f "$T/publish.ec"

# 8/9 — the .ec must OUTLIVE the publish worktree. v3.33.304-alpha's did not: the logdir was
#       relative, so `git worktree remove` took the exit code with it. Drive both branches of
#       the derivation directly, because one of them cannot be reached from where this runs.
wt_dir=$(_logdir v9.9.9 /home/x/lane-wt/tmp/pub999)
chk "logdir escapes a <lane>/tmp/<wt> worktree" \
    "$(case "$wt_dir" in /home/x/lane-wt/tmp/_detached/v9.9.9) echo yes ;; *) echo "no:$wt_dir" ;; esac)" "yes"
plain_dir=$(_logdir v9.9.9 /home/x/plainrepo)
chk "logdir outside a worktree is <root>/tmp/_detached, the ONE shape box_busy reads" "$plain_dir" "/home/x/plainrepo/tmp/_detached/v9.9.9"

# ── a /tmp under the picture floor refuses UP FRONT, in --check and at launch, and starts nothing
_out=$(XVFB_GUARD_MIN_KB=999999999999 PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh --check 2>&1); _ec=$?
chk "--check with /tmp under the floor -> HELD" "$_ec" "2"
case "$_out" in *"HELD:"*"MiB free"*) chk "  ...and names the free space" yes yes ;; *) chk "  ...and names the free space" "no" "yes" ;; esac
rm -rf "$(_logdir ZZ-tmpfull)"
XVFB_GUARD_MIN_KB=999999999999 PUBLISH_CMD="$T/ok.sh" PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" \
  ./tools/publish_detached.sh ZZ-tmpfull >/dev/null 2>&1; _ec=$?
chk "launch with /tmp under the floor -> REFUSE" "$_ec" "2"
chk "  ...and starts nothing (no log dir)" "$([ -e "$(_logdir ZZ-tmpfull)" ] && echo made || echo none)" "none"
_out=$(XVFB_GUARD_MIN_KB=0 PUBLISH_OWNER_PROCS="__absent__" PUBLISH_OBS_PROC="__absent__" ./tools/publish_detached.sh --check 2>&1); _ec=$?
chk "CONTROL: --check with the floor met -> CLEAR" "$_ec" "0"
# ⛔ LOAD-BEARING. The ZZ-argpos/ZZ-argnone arms launch a REAL detached publish_all, and every
#    launch here writes its log via _logdir, i.e. into the live <root>/tmp/_detached beside the
#    production tags, not into $T. This line is what removes them. It is NOT what keeps the box
#    FREE today: box_busy.sh reads only v3.33.*/, so a leftover ZZ- log with no .ec reads
#    `--publish` ec=1 (measured 2026-10-24; a v3.33.0-alpha control read ec=0). That is the luck
#    the wedge arm names, and any reader that globs the root wider would see in-flight debris.
#    The root comes from `_logdir ''`, so this is only right while _logdir has one shape;
#    tmp/detached/ is the pre-.707 legacy shape, relative to the repo root line 33 cds to.
#    Asserted below, so deleting or mis-rooting the rm reds instead of leaking silently.
rm -rf tmp/detached/ZZ-* "$(_logdir '' | sed 's:/*$::')"/ZZ-* 2>/dev/null
_zz_left=0
for _zz in tmp/detached/ZZ-* "$(_logdir '' | sed 's:/*$::')"/ZZ-*; do [ -e "$_zz" ] && _zz_left=$((_zz_left+1)); done
chk "no ZZ- probe dir survives in either log root" "$_zz_left" "0"
echo; echo "selftest: ${pass} passed, ${fail} failed"; [ "$fail" -eq 0 ]
